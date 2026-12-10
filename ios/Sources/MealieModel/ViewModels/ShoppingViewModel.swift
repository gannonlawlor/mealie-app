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
    public var isSyncing: Bool = false
    public var syncMessage: String = ""
    private var resyncRequested = false

    private let api: MealieAPI
    private let groceryStore: LocalGroceryStore

    public init() { api = .shared; groceryStore = .shared }
    init(api: MealieAPI, groceryStore: LocalGroceryStore) {
        self.api = api
        self.groceryStore = groceryStore
    }

    public func refreshPendingCounts() {
        let all = groceryStore.loadAllPending()
        var counts: [String: Int] = [:]
        for (key, items) in all {
            counts[key] = items.count
        }
        pendingItemCounts = counts
    }

    public func pendingCount(forListId listId: String) -> Int {
        return pendingItemCounts[listId] ?? 0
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

    /// Uploads every item still waiting on this device, across all lists.
    /// Runs automatically after an add and whenever the server proves reachable;
    /// pass `forListId` for a user-requested sync so the outcome for that list is
    /// reported (`syncMessage` on success, `errorMessage` when nothing went up).
    public func syncPendingItems(forListId announcedListId: String? = nil) async {
        guard !isSyncing else {
            // The running drain picks up whatever was added in the meantime.
            resyncRequested = true
            return
        }
        guard groceryStore.totalPendingCount() > 0 else { return }

        isSyncing = true
        if announcedListId != nil { syncMessage = "" }
        var attempted = Set<String>()
        var uploaded: [String: Int] = [:]
        var lastError: Error?
        var serverReachable = true

        repeat {
            resyncRequested = false
            let all = groceryStore.loadAllPending()
            pass: for listId in all.keys.sorted() {
                for item in all[listId] ?? [] where !attempted.contains(item.id) {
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
                    } catch {
                        logger.error("Failed to sync pending item: \(error)")
                        lastError = error
                        if Self.blocksFurtherUploads(error) {
                            // Offline or signed out: the rest would fail the same way.
                            serverReachable = false
                            break pass
                        }
                    }
                }
            }
        } while resyncRequested && serverReachable

        resyncRequested = false
        isSyncing = false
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

        // Show the new items if the list they landed on is the one on screen.
        if let announcedListId, uploaded[announcedListId] != nil {
            await loadShoppingList(id: announcedListId)
        } else if let selectedId = selectedList?.id, uploaded[selectedId] != nil {
            await loadShoppingList(id: selectedId)
        }
    }

    /// Connectivity and sign-in failures apply to every queued item, so the drain stops.
    private static func blocksFurtherUploads(_ error: Error) -> Bool {
        if error is URLError || error is CancellationError { return true }
        if let apiError = error as? APIError {
            switch apiError {
            case .unauthorized, .invalidURL, .networkError: return true
            case .serverError, .decodingError, .noData: return false
            }
        }
        return false
    }

    /// The server just answered, so anything still waiting on this device can go up.
    private func syncPendingItemsInBackground() {
        guard !isSyncing, groceryStore.totalPendingCount() > 0 else { return }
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

    public func loadShoppingList(id: String) async {
        if let cached = CacheService.shared.loadShoppingListDetail(id: id) {
            selectedList = cached
        }

        isLoading = selectedList == nil
        do {
            let list = try await api.getShoppingList(id: id)
            selectedList = list
            CacheService.shared.saveShoppingListDetail(list, id: id)
            isLoading = false
            syncPendingItemsInBackground()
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
