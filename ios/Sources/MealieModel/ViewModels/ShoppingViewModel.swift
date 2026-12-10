import Foundation
import Observation

private let logger = Log(category: "Shopping")

@MainActor @Observable public class ShoppingViewModel {
    public var shoppingLists: [ShoppingList] = []
    public var selectedList: ShoppingList? = nil
    public var isLoading: Bool = false
    public var errorMessage: String = ""
    public var errorDetail: String = ""
    public var newItemNote: String = ""
    public var addedItemCount: Int = 0
    public var pendingItemCounts: [String: Int] = [:]
    public var pendingItemsByList: [String: [PendingGroceryItem]] = [:]
    public var isSyncing: Bool = false
    public var isMovingToReminders: Bool = false
    public var syncMessage: String = ""
    private var resyncRequested = false
    private var activeSyncTask: Task<Void, Never>?

    private let api: MealieAPI
    private let groceryStore: LocalGroceryStore
    private let reminders: (any GroceryReminderWriting)?
    private let isRemindersMode: @MainActor () -> Bool

    public init() {
        api = .shared
        groceryStore = .shared
        #if canImport(EventKit)
        reminders = RemindersService.shared
        #else
        reminders = nil
        #endif
        isRemindersMode = { AppSettings.shared.addToReminders }
        refreshPendingCounts()
    }
    init(
        api: MealieAPI,
        groceryStore: LocalGroceryStore,
        reminders: (any GroceryReminderWriting)? = nil,
        isRemindersMode: @escaping @MainActor () -> Bool = { false }
    ) {
        self.api = api
        self.groceryStore = groceryStore
        self.reminders = reminders
        self.isRemindersMode = isRemindersMode
        refreshPendingCounts()
    }

    public func refreshPendingCounts() {
        let all = groceryStore.loadAllPending()
        pendingItemsByList = all
        pendingItemCounts = all.mapValues(\.count)
    }

    public func pendingItems(forListId listId: String) -> [PendingGroceryItem] {
        return pendingItemsByList[listId] ?? []
    }

    public func pendingCount(forListId listId: String) -> Int {
        return pendingItemCounts[listId] ?? 0
    }

    public func removePendingItem(id: String, forListId listId: String) {
        groceryStore.removePendingItem(id: id, forListId: listId)
        refreshPendingCounts()
        if groceryStore.totalPendingCount() == 0 {
            activeSyncTask?.cancel()
        }
    }

    public func clearPendingItems(forListId listId: String) {
        groceryStore.clearPendingItems(forListId: listId)
        refreshPendingCounts()
        if groceryStore.totalPendingCount() == 0 {
            activeSyncTask?.cancel()
        }
    }

    /// Saves the ingredient on this device, then uploads it in the background.
    /// Anything the server can't take right now stays saved and is retried
    /// automatically, so adding works the same online and offline.
    @discardableResult
    public func addIngredient(listId: String, ingredient: RecipeIngredient) -> Task<Void, Never> {
        let item = PendingGroceryItem(
            shoppingListId: listId,
            note: ingredient.displayText,
            quantity: ingredient.quantity
        )
        groceryStore.addPendingItem(item, forListId: listId)
        addedItemCount += 1
        refreshPendingCounts()
        return Task { await syncPendingItems() }
    }

    /// When Reminders is the grocery list, an ingredient goes only to Reminders: nothing
    /// is queued for, or uploaded to, a Mealie shopping list. Returns a message to show
    /// when it could not be added (the underlying error is logged).
    public func addIngredientToReminders(_ ingredient: RecipeIngredient) async -> (message: String, detail: String)? {
        guard let reminders else {
            logger.error("Reminders are not available on this platform")
            return ("Reminders isn't available on this device.", "")
        }
        do {
            try await reminders.addToGroceryList(text: ingredient.displayText)
            addedItemCount += 1
            return nil
        } catch RemindersError.accessDenied {
            logger.error("Failed to add to Reminders: access denied")
            return ("Couldn't add to Reminders. Allow access to Reminders in the Settings app.", "")
        } catch {
            logger.error("Failed to add to Reminders: \(error)")
            return ("Couldn't add to Reminders.", AppEnvironment.errorDetail(error))
        }
    }

    /// Moves every item still saved on this device into the user's Reminders grocery
    /// list, removing each one from the local queue as soon as it is saved. Stops on
    /// the first failure so nothing is lost or duplicated on retry. Returns the number
    /// of items moved.
    @discardableResult
    public func movePendingItemsToReminders() async -> Int {
        guard !isMovingToReminders else { return 0 }
        let all = groceryStore.loadAllPending()
        let items = all.keys.sorted().flatMap { listId in
            (all[listId] ?? []).map { (listId: listId, item: $0) }
        }
        guard !items.isEmpty else { return 0 }

        guard let reminders else {
            logger.error("Reminders are not available on this platform")
            errorMessage = "Reminders isn't available on this device."
            errorDetail = ""
            return 0
        }

        activeSyncTask?.cancel()
        isMovingToReminders = true
        errorMessage = ""
        errorDetail = ""
        defer {
            isMovingToReminders = false
            refreshPendingCounts()
        }

        var moved = 0
        for entry in items {
            guard groceryStore.contains(itemID: entry.item.id, forListId: entry.listId) else {
                continue
            }
            do {
                try await reminders.addToGroceryList(text: entry.item.note)
                groceryStore.acknowledge(itemID: entry.item.id, forListId: entry.listId)
                moved += 1
                refreshPendingCounts()
            } catch RemindersError.accessDenied {
                logger.error("Failed to move pending item to Reminders: access denied")
                errorMessage = "Couldn't add to Reminders. Allow access to Reminders in the Settings app."
                errorDetail = ""
                return moved
            } catch {
                logger.error("Failed to move pending item to Reminders: \(error)")
                errorMessage = moved > 0
                    ? "Moved \(moved) of \(items.count) items to Reminders."
                    : "Couldn't move items to Reminders."
                errorDetail = AppEnvironment.errorDetail(error)
                return moved
            }
        }
        return moved
    }

    /// Uploads every item still waiting on this device, across all lists.
    /// Runs automatically after an add and whenever the server proves reachable;
    /// pass `forListId` for a user-requested sync so the outcome for that list is
    /// reported (`syncMessage` on success, `errorMessage` when nothing went up).
    public func syncPendingItems(forListId announcedListId: String? = nil) async {
        guard !isMovingToReminders else { return }
        guard !isSyncing else {
            // The running drain picks up whatever was added in the meantime.
            resyncRequested = true
            return
        }
        guard groceryStore.totalPendingCount() > 0 else { return }

        isSyncing = true
        if announcedListId != nil { syncMessage = "" }

        let task = Task { @MainActor [weak self] in
            guard let self else { return }
            var uploaded: [String: Int] = [:]
            var lastError: Error?
            var didFinishDrain = false
            defer {
                if !didFinishDrain {
                    self.resyncRequested = false
                    self.isSyncing = false
                    self.activeSyncTask = nil
                    self.refreshPendingCounts()
                }
            }

            var attempted = Set<String>()
            var serverReachable = true

            repeat {
                resyncRequested = false
                let all = groceryStore.loadAllPending()
                pass: for listId in all.keys.sorted() {
                    for item in all[listId] ?? [] where !attempted.contains(item.id) {
                        if Task.isCancelled {
                            serverReachable = false
                            break pass
                        }
                        // Skip items removed by the user while an earlier upload was in flight.
                        guard groceryStore.contains(itemID: item.id, forListId: listId) else {
                            continue
                        }
                        attempted.insert(item.id)
                        let createItem = CreateShoppingListItem(
                            shoppingListId: listId,
                            note: item.note,
                            quantity: item.quantity
                        )
                        do {
                            let _ = try await api.createShoppingListItem(createItem)
                            groceryStore.acknowledge(itemID: item.id, forListId: listId)
                            uploaded[listId, default: 0] += 1
                            refreshPendingCounts()
                        } catch {
                            logger.error("Failed to sync pending item: \(error)")
                            lastError = error
                            if Self.blocksFurtherUploads(error) {
                                // Offline, signed out, or server unavailable: the rest would fail the same way.
                                serverReachable = false
                                break pass
                            }
                            if Self.blocksListUploads(error) {
                                break
                            }
                        }
                    }
                }
            } while resyncRequested && serverReachable && !Task.isCancelled

            let retryAfterCancel = Task.isCancelled && resyncRequested && groceryStore.totalPendingCount() > 0
            didFinishDrain = true
            resyncRequested = false
            isSyncing = false
            activeSyncTask = nil
            refreshPendingCounts()

            if let announcedListId, uploaded[announcedListId] != nil || groceryStore.pendingCount(forListId: announcedListId) > 0 {
                let successCount = uploaded[announcedListId] ?? 0
                let total = successCount + groceryStore.pendingCount(forListId: announcedListId)
                if successCount == 0 {
                    errorMessage = "Couldn't sync items. They'll be retried automatically."
                    errorDetail = lastError.map { AppEnvironment.errorDetail($0) } ?? ""
                } else if successCount == total {
                    syncMessage = successCount == 1 ? "Uploaded 1 item" : "Uploaded \(successCount) items"
                } else {
                    syncMessage = "Uploaded \(successCount)/\(total) items"
                }
            }

            if retryAfterCancel {
                syncPendingItemsInBackground()
                return
            }

            // Show the new items if the list they landed on is the one on screen.
            if let announcedListId, uploaded[announcedListId] != nil {
                await loadShoppingList(id: announcedListId, triggerPendingSync: false)
            } else if let selectedId = selectedList?.id, uploaded[selectedId] != nil {
                await loadShoppingList(id: selectedId, triggerPendingSync: false)
            }
        }
        activeSyncTask = task
        await task.value
    }

    /// Connectivity, sign-in, and availability failures apply to every queued item, so the drain stops.
    private static func blocksFurtherUploads(_ error: Error) -> Bool {
        if error is URLError || error is CancellationError { return true }
        if let apiError = error as? APIError {
            switch apiError {
            case .unauthorized, .invalidURL, .networkError: return true
            case .serverError(let code, _):
                return code == 401 || code == 403 || code == 408 || code == 429
                    || code == 502 || code == 503 || code == 504
            case .decodingError, .noData: return false
            }
        }
        return false
    }

    /// A missing list applies to every queued item targeting that list.
    private static func blocksListUploads(_ error: Error) -> Bool {
        if case .serverError(404, _) = error as? APIError { return true }
        return false
    }

    /// The server just answered, so anything still waiting on this device can go up.
    /// Suppressed while Reminders mode is on so leftover items stay put until the user
    /// moves them to Reminders or deletes them.
    private func syncPendingItemsInBackground() {
        guard !isSyncing, !isMovingToReminders, !isRemindersMode(), groceryStore.totalPendingCount() > 0 else { return }
        Task { await syncPendingItems() }
    }

    public func loadShoppingLists() async {
        if shoppingLists.isEmpty, let cached = CacheService.shared.loadShoppingLists() {
            shoppingLists = cached
        }

        isLoading = shoppingLists.isEmpty
        errorMessage = ""
        errorDetail = ""

        do {
            let response = try await api.getShoppingLists()
            shoppingLists = response.items
            CacheService.shared.saveShoppingLists(response.items)
            isLoading = false
            syncPendingItemsInBackground()
        } catch {
            if shoppingLists.isEmpty {
                errorMessage = "Failed to load shopping lists."
                errorDetail = AppEnvironment.errorDetail(error)
            }
            logger.error("Failed to load shopping lists: \(error)")
            isLoading = false
        }
    }

    public func loadShoppingList(id: String, triggerPendingSync: Bool = true) async {
        if let cached = CacheService.shared.loadShoppingListDetail(id: id) {
            selectedList = cached
        }

        isLoading = selectedList == nil
        do {
            let list = try await api.getShoppingList(id: id)
            selectedList = list
            CacheService.shared.saveShoppingListDetail(list, id: id)
            if let index = shoppingLists.firstIndex(where: { $0.id == id }) {
                shoppingLists[index] = list
                CacheService.shared.saveShoppingLists(shoppingLists)
            }
            isLoading = false
            if triggerPendingSync {
                syncPendingItemsInBackground()
            }
        } catch {
            if selectedList == nil {
                errorMessage = "Failed to load shopping list."
                errorDetail = AppEnvironment.errorDetail(error)
            }
            logger.error("Failed to load shopping list: \(error)")
            isLoading = false
        }
    }

    public func createShoppingList(name: String) async {
        do {
            let newList = try await api.createShoppingList(name: name)
            shoppingLists.append(newList)
        } catch {
            errorMessage = "Failed to create shopping list."
            errorDetail = AppEnvironment.errorDetail(error)
            logger.error("Failed to create shopping list: \(error)")
        }
    }

    public func deleteShoppingList(id: String) async {
        do {
            try await api.deleteShoppingList(id: id)
            shoppingLists.removeAll { $0.id == id }
        } catch {
            errorMessage = "Failed to delete shopping list."
            errorDetail = AppEnvironment.errorDetail(error)
            logger.error("Failed to delete shopping list: \(error)")
        }
    }

    public func addItem(toListId listId: String) async {
        guard !newItemNote.isEmpty else { return }

        let item = CreateShoppingListItem(
            shoppingListId: listId,
            note: newItemNote
        )

        do {
            let _ = try await api.createShoppingListItem(item)
            newItemNote = ""
            await loadShoppingList(id: listId)
        } catch {
            errorMessage = "Failed to add item."
            errorDetail = AppEnvironment.errorDetail(error)
            logger.error("Failed to add item: \(error)")
        }
    }

    public func deleteItem(_ item: ShoppingListItem) async {
        guard let itemId = item.id else { return }
        do {
            try await api.deleteShoppingListItem(id: itemId)
            if let listId = item.shoppingListId {
                await loadShoppingList(id: listId)
            }
        } catch {
            errorMessage = "Failed to delete item."
            errorDetail = AppEnvironment.errorDetail(error)
            logger.error("Failed to delete item: \(error)")
        }
    }

    public func toggleItem(_ item: ShoppingListItem) async {
        var updated = item
        updated.checked = !(item.checked ?? false)

        do {
            try await api.updateShoppingListItem(updated)
            if let listId = item.shoppingListId {
                await loadShoppingList(id: listId)
            }
        } catch {
            errorMessage = "Failed to update item."
            errorDetail = AppEnvironment.errorDetail(error)
            logger.error("Failed to toggle item: \(error)")
        }
    }

    public func addRecipeIngredients(listId: String, recipeId: String) async {
        do {
            try await api.addRecipeToShoppingList(listId: listId, recipeId: recipeId)
            await loadShoppingList(id: listId)
        } catch {
            errorMessage = "Failed to add recipe ingredients."
            errorDetail = AppEnvironment.errorDetail(error)
            logger.error("Failed to add recipe ingredients: \(error)")
        }
    }
}
