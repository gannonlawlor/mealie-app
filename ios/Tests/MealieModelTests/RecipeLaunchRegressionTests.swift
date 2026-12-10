import Foundation
import SwiftData
import XCTest
@testable import MealieModel

private final class LaunchURLProtocol: URLProtocol, @unchecked Sendable {
    typealias Handler = @MainActor @Sendable (URLRequest) async throws -> (Int, String)
    private static let lock = NSLock()
    nonisolated(unsafe) private static var handler: Handler?
    private var responseTask: Task<Void, Never>?
    static func install(_ handler: Handler?) { lock.withLock { self.handler = handler } }
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let handler = Self.lock.withLock { Self.handler! }
        responseTask = Task {
            do {
                let (code, body) = try await handler(request)
                guard !Task.isCancelled else { return }
                client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: code,
                    httpVersion: nil, headerFields: nil)!, cacheStoragePolicy: .notAllowed)
                client?.urlProtocol(self, didLoad: Data(body.utf8))
                client?.urlProtocolDidFinishLoading(self)
            } catch { client?.urlProtocol(self, didFailWithError: error) }
        }
    }
    override func stopLoading() { responseTask?.cancel() }
}

@MainActor
final class RecipeLaunchRegressionTests: XCTestCase {
    private var suite = ""
    private var defaults: UserDefaults!
    private var directory: URL!
    private var session: URLSession!
    private var api: MealieAPI!
    private var sync: RecipeSyncService!
    private var store: LocalRecipeStore!

    override func setUp() async throws {
        suite = UUID().uuidString
        defaults = UserDefaults(suiteName: suite)!
        directory = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [LaunchURLProtocol.self]
        session = URLSession(configuration: config)
        api = MealieAPI(session: session)
        api.configure(baseURL: "https://launch-test.invalid", token: "disposable-test-token")
        sync = RecipeSyncService(api: api, defaults: defaults, directory: directory)
        let schema = Schema([RecipeEntity.self, FavoriteEntity.self])
        store = LocalRecipeStore(store: try SwiftDataRecipeStore(configuration:
            ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)))
    }

    override func tearDown() async throws {
        session.invalidateAndCancel()
        LaunchURLProtocol.install(nil)
        defaults.removePersistentDomain(forName: suite)
        try? FileManager.default.removeItem(at: directory)
    }

    private func recipe(_ id: String, slug: String = "soup", description: String = "") throws -> Recipe {
        let data = try JSONSerialization.data(withJSONObject: ["id": id, "slug": slug, "name": "Soup", "description": description])
        return try JSONDecoder().decode(Recipe.self, from: data)
    }

    func testImageSaveFailureRetainsEditsAndRetryReplacesOfflineImage() async throws {
        let offline = OfflineRecipeStore(defaults: defaults, directory: directory.appendingPathComponent("offline"))
        let original = try recipe("photo")
        try offline.saveRecipe(original, imageData: Data([1]))
        let vm = RecipeViewModel(localStore: store, api: api, syncService: sync, offlineStore: offline)
        LaunchURLProtocol.install { request in
            if request.url!.path.hasSuffix("/image") { return (500, "{}") }
            return (200, #"{"id":"photo","slug":"soup","name":"Soup"}"#)
        }
        let failed = await vm.saveRecipeEdits(slug: "soup", data: original, imageData: Data([2]))
        XCTAssertFalse(failed)
        XCTAssertEqual(vm.selectedRecipe?.id, "photo")
        XCTAssertTrue(vm.errorMessage.hasPrefix("Recipe saved, but"))
        XCTAssertEqual(vm.imageRevision, 0)
        LaunchURLProtocol.install { request in
            if request.url!.path.hasSuffix("/image") { return (200, "{}") }
            return (200, #"{"id":"photo","slug":"soup","name":"Soup"}"#)
        }
        let saved = await vm.saveRecipeEdits(slug: "soup", data: original, imageData: Data([2]))
        XCTAssertTrue(saved)
        XCTAssertEqual(vm.imageRevision, 1)
        XCTAssertEqual(try Data(contentsOf: URL(fileURLWithPath: offline.imageFilePath(recipeId: "photo")!)), Data([2]))
    }

    func testNewRecipeDraftIsOnlyPersistedOnSave() async throws {
        let vm = RecipeViewModel(localStore: store)
        vm.isLocalMode = true
        let draft = vm.makeLocalRecipeDraft(name: "Draft Soup")
        XCTAssertTrue(store.loadAllRecipes().isEmpty)
        // Cancelling releases the draft; creating another draft must still leave storage empty.
        let second = vm.makeLocalRecipeDraft(name: "Draft Soup")
        XCTAssertNotEqual(draft.id, second.id)
        XCTAssertTrue(store.loadAllRecipes().isEmpty)
        let saved = await vm.updateRecipe(slug: second.slug!, data: second)
        XCTAssertTrue(saved)
        XCTAssertEqual(store.loadAllRecipes().compactMap(\.id), [second.id!])
    }

    func testInterruptedShareRemainsDurableAfterRestart() async throws {
        let queue = SharedImportQueue(defaults: defaults)
        queue.enqueue("https://test.invalid/one")
        let started = expectation(description: "parser started")
        let vm = RecipeViewModel(localStore: store, importQueue: queue, parseRecipe: { _ in
            started.fulfill()
            try await Task.sleep(nanoseconds: 10_000_000_000)
            throw URLError(.cancelled)
        })
        vm.isLocalMode = true
        let drain = Task { await vm.processPendingImports() }
        await fulfillment(of: [started], timeout: 2)
        drain.cancel()
        await drain.value
        XCTAssertEqual(SharedImportQueue(defaults: defaults).pendingURLs(), ["https://test.invalid/one"])
        XCTAssertFalse(vm.isImporting)
        let recovered = RecipeViewModel(localStore: store, importQueue: queue, parseRecipe: { _ in
            try JSONDecoder().decode(Recipe.self, from: Data(#"{"id":"recovered","name":"Soup"}"#.utf8))
        })
        recovered.isLocalMode = true
        await recovered.processPendingImports()
        XCTAssertTrue(queue.pendingURLs().isEmpty)
        XCTAssertEqual(store.loadAllRecipes().compactMap(\.id), ["recovered"])
    }

    func testSharedDuplicateIsDurableUntilDecision() async throws {
        let queue = SharedImportQueue(defaults: defaults)
        queue.enqueue("https://test.invalid/one")
        queue.enqueue("https://test.invalid/two")
        try store.saveRecipe(recipe("existing"))
        let vm = RecipeViewModel(localStore: store, importQueue: queue, parseRecipe: { url in
            try JSONDecoder().decode(Recipe.self, from: Data("{\"id\":\"new\",\"name\":\"Soup\",\"orgURL\":\"\(url)\"}".utf8))
        })
        vm.isLocalMode = true
        await vm.processPendingImports()
        XCTAssertEqual(vm.pendingImportRecipe?.orgURL, "https://test.invalid/one")
        XCTAssertEqual(SharedImportQueue(defaults: defaults).pendingURLs().count, 2)
        await vm.processPendingImports()
        XCTAssertEqual(vm.pendingImportRecipe?.orgURL, "https://test.invalid/one")
        await vm.confirmImportNew()
        XCTAssertEqual(queue.pendingURLs(), ["https://test.invalid/two"])
    }

    func testOfflineCopySurvivesRestartAndRescuesMissingSync() async throws {
        let offlineDirectory = directory.appendingPathComponent("offline")
        let offline = OfflineRecipeStore(defaults: defaults, directory: offlineDirectory)
        try offline.saveRecipe(recipe("saved"), imageData: nil)
        let reopened = OfflineRecipeStore(defaults: defaults, directory: offlineDirectory)
        XCTAssertNotNil(reopened.loadRecipeBySlug(slug: "soup"))
        LaunchURLProtocol.install { _ in throw URLError(.notConnectedToInternet) }
        let vm = RecipeViewModel(localStore: store, api: api, syncService: sync, offlineStore: reopened)
        await vm.loadRecipeDetail(slug: "soup")
        XCTAssertEqual(vm.selectedRecipe?.id, "saved")
        XCTAssertFalse(vm.isLoadingDetail)
    }

    func testFailedOfflineWriteDoesNotPublishSavedMarker() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let blocked = directory.appendingPathComponent("blocked")
        try Data("blocks directory".utf8).write(to: blocked)
        let offline = OfflineRecipeStore(defaults: defaults, directory: blocked)
        XCTAssertThrowsError(try offline.saveRecipe(recipe("saved"), imageData: nil))
        XCTAssertFalse(offline.isRecipeSavedOffline(id: "saved"))
    }

    func testPartialSyncCountsReadableDetailsAndRetriesMissingFiles() async throws {
        LaunchURLProtocol.install { request in
            if request.url!.path == "/api/recipes" {
                return (200, #"{"items":[{"id":"a","slug":"a","dateUpdated":"1"},{"id":"b","slug":"b","dateUpdated":"1"}],"page":1,"per_page":50,"total":2,"total_pages":1}"#)
            }
            if request.url!.path.hasSuffix("/b") { return (500, "{}") }
            return (200, #"{"id":"a","slug":"a","dateUpdated":"1"}"#)
        }
        let partial = await sync.syncAll()
        XCTAssertFalse(partial)
        XCTAssertEqual(sync.syncedRecipeCount, 1)
        XCTAssertEqual(sync.totalRecipeCount, 2)
        XCTAssertEqual(sync.pendingRecipeCount, 1)
        XCTAssertNil(sync.lastSyncDate)
        LaunchURLProtocol.install { request in
            if request.url!.path == "/api/recipes" {
                return (200, #"{"items":[{"id":"a","slug":"a","dateUpdated":"1"},{"id":"b","slug":"b","dateUpdated":"1"}],"page":1,"per_page":50,"total":2,"total_pages":1}"#)
            }
            let id = request.url!.lastPathComponent
            return (200, "{\"id\":\"\(id)\",\"slug\":\"\(id)\",\"dateUpdated\":\"1\"}")
        }
        let complete = await sync.syncAll()
        XCTAssertTrue(complete)
        XCTAssertEqual(sync.syncedRecipeCount, 2)
        XCTAssertEqual(sync.pendingRecipeCount, 0)
        try Data("corrupt".utf8).write(to: directory.appendingPathComponent("recipe_a.json"))
        let repaired = await sync.syncAll()
        XCTAssertTrue(repaired)
        XCTAssertNotNil(sync.loadRecipe(id: "a"))
    }

    func testSameSlugRecipesNavigateEditFavoriteAndDeleteIndependently() async throws {
        try store.saveRecipe(recipe("first", description: "first record"))
        try store.saveRecipe(recipe("second", description: "second record"))
        let vm = RecipeViewModel(localStore: store)
        vm.isLocalMode = true
        await vm.loadRecipes(reset: true)
        let first = try XCTUnwrap(vm.recipes.first { $0.id == "first" }?.slug)
        let second = try XCTUnwrap(vm.recipes.first { $0.id == "second" }?.slug)
        XCTAssertNotEqual(first, second)
        await vm.loadRecipeDetail(slug: second)
        XCTAssertEqual(vm.selectedRecipe?.description, "second record")
        let saved = await vm.updateRecipe(slug: "soup", data: try recipe("second", description: "edited second"))
        XCTAssertTrue(saved)
        XCTAssertEqual(vm.selectedRecipe?.id, "second")
        await vm.toggleFavorite(slug: second, userId: "")
        vm.loadFavorites(user: nil)
        XCTAssertFalse(vm.isFavorite(slug: first))
        XCTAssertTrue(vm.isFavorite(slug: second))
        let deleted = await vm.deleteRecipe(slug: second)
        XCTAssertTrue(deleted)
        XCTAssertEqual(store.loadAllRecipes().compactMap(\.id), ["first"])
    }

    func testRefreshFetchesServerChangesAfterInitialSync() async throws {
        LaunchURLProtocol.install { request in
            if request.url!.path == "/api/recipes" {
                return (200, "{\"items\":[{\"id\":\"old\",\"slug\":\"old\",\"name\":\"Old\"}],\"page\":1,\"per_page\":50,\"total\":1,\"total_pages\":1}")
            }
            return (200, "{\"id\":\"old\",\"slug\":\"old\",\"name\":\"Old\"}")
        }
        await sync.syncAll()
        let vm = RecipeViewModel(localStore: store, api: api, syncService: sync)
        await vm.loadRecipes(reset: true)
        XCTAssertEqual(vm.recipes.compactMap(\.id), ["old"])
        LaunchURLProtocol.install { request in
            if request.url!.path == "/api/recipes" {
                return (200, "{\"items\":[{\"id\":\"new\",\"slug\":\"new\",\"name\":\"New\"}],\"page\":1,\"per_page\":50,\"total\":1,\"total_pages\":1}")
            }
            return (200, "{\"id\":\"new\",\"slug\":\"new\",\"name\":\"New\",\"description\":\"fresh\"}")
        }
        await vm.refreshRecipes()
        XCTAssertEqual(vm.recipes.compactMap(\.id), ["new"])
        await vm.loadRecipeDetail(slug: "new")
        XCTAssertEqual(vm.selectedRecipe?.description, "fresh")
        XCTAssertNil(sync.loadRecipeBySlug(slug: "old"))
    }

    func testLegacyFavoritesMigrateAndStayIndependent() async throws {
        try store.saveRecipe(recipe("first"))
        try store.saveRecipe(recipe("second"))
        try store.saveFavorites(["soup"])
        let vm = RecipeViewModel(localStore: store)
        vm.isLocalMode = true
        vm.loadFavorites(user: nil)
        XCTAssertEqual(vm.favoriteRecipes, ["local:first", "local:second"])
        await vm.toggleFavorite(slug: "local:second", userId: "")
        vm.loadFavorites(user: nil)
        XCTAssertEqual(vm.favoriteRecipes, ["local:first"])
        XCTAssertEqual(store.loadFavorites(), ["local:first"])
    }

    func testRefreshUpdatesOpenRecipeAndRetainsCacheOnFailure() async throws {
        var revision = "1"
        LaunchURLProtocol.install { request in
            if request.url!.path == "/api/recipes" {
                return (200, "{\"items\":[{\"id\":\"soup\",\"slug\":\"soup\",\"name\":\"Soup \(revision)\",\"dateUpdated\":\"\(revision)\"}],\"page\":1,\"per_page\":50,\"total\":1,\"total_pages\":1}")
            }
            return (200, "{\"id\":\"soup\",\"slug\":\"soup\",\"name\":\"Soup\",\"description\":\"revision \(revision)\",\"dateUpdated\":\"\(revision)\"}")
        }
        let vm = RecipeViewModel(localStore: store, api: api, syncService: sync)
        await vm.refreshRecipes()
        await vm.loadRecipeDetail(slug: "soup")
        revision = "2"
        await vm.refreshRecipes()
        XCTAssertEqual(vm.recipes.first?.name, "Soup 2")
        XCTAssertEqual(vm.selectedRecipe?.description, "revision 2")
        LaunchURLProtocol.install { _ in (503, "{}") }
        await vm.refreshRecipes()
        XCTAssertEqual(vm.recipes.first?.name, "Soup 2")
        XCTAssertEqual(vm.selectedRecipe?.description, "revision 2")
        XCTAssertTrue(vm.errorMessage.contains("Failed to refresh"))
        XCTAssertFalse(sync.isSyncing)
    }

    private func note(_ request: URLRequest) throws -> String {
        var data = request.httpBody ?? Data()
        if let stream = request.httpBodyStream {
            stream.open(); defer { stream.close() }
            var buffer = [UInt8](repeating: 0, count: 4096)
            while stream.hasBytesAvailable {
                let count = stream.read(&buffer, maxLength: buffer.count)
                if count <= 0 { break }
                data.append(contentsOf: buffer.prefix(count))
            }
        }
        return try XCTUnwrap((JSONSerialization.jsonObject(with: data) as? [String: Any])?["note"] as? String)
    }

    private func ingredient(_ note: String) -> RecipeIngredient {
        RecipeIngredient(quantity: nil, unit: nil, food: nil, note: note, isFood: nil,
            disableAmount: nil, display: nil, title: nil, originalText: nil, referenceId: nil)
    }

    private func queueItem(_ note: String, in queue: LocalGroceryStore) {
        queue.addPendingItem(PendingGroceryItem(shoppingListId: suite, note: note), forListId: suite)
    }

    func testAddedIngredientUploadsRightAwayAndLeavesNothingWaiting() async throws {
        let queue = LocalGroceryStore(defaults: defaults)
        let vm = ShoppingViewModel(api: api, groceryStore: queue)
        var posted: [String] = []
        LaunchURLProtocol.install { request in
            if request.httpMethod == "POST" { posted.append(try self.note(request)) }
            return (200, "{\"id\":\"test-list\"}")
        }
        await vm.addIngredient(listId: suite, ingredient: ingredient("milk")).value
        XCTAssertEqual(posted, ["milk"])
        XCTAssertEqual(vm.addedItemCount, 1)
        XCTAssertTrue(queue.pendingItems(forListId: suite).isEmpty)
        XCTAssertEqual(vm.pendingCount(forListId: suite), 0)
        XCTAssertEqual(vm.syncMessage, "")
        XCTAssertFalse(vm.isSyncing)
    }

    func testOfflineAddsWaitQuietlyThenUploadOnceServerAnswers() async throws {
        let queue = LocalGroceryStore(defaults: defaults)
        let vm = ShoppingViewModel(api: api, groceryStore: queue)
        var attempts = 0
        var posted: [String] = []
        var offline = true
        LaunchURLProtocol.install { request in
            if request.httpMethod == "POST" {
                attempts += 1
                if offline { throw URLError(.notConnectedToInternet) }
                posted.append(try self.note(request))
            }
            return (200, "{\"id\":\"test-list\"}")
        }
        let first = vm.addIngredient(listId: suite, ingredient: ingredient("eggs"))
        let second = vm.addIngredient(listId: suite, ingredient: ingredient("flour"))
        await first.value
        await second.value
        // Nothing is lost, nothing is reported as an error, and the drain stops
        // at the first connectivity failure instead of timing out per item.
        XCTAssertEqual(queue.pendingItems(forListId: suite).map(\.note), ["eggs", "flour"])
        XCTAssertEqual(vm.pendingCount(forListId: suite), 2)
        XCTAssertEqual(vm.addedItemCount, 2)
        XCTAssertEqual(vm.errorMessage, "")
        XCTAssertEqual(attempts, 1)
        XCTAssertFalse(vm.isSyncing)

        offline = false
        await vm.syncPendingItems()
        XCTAssertEqual(posted, ["eggs", "flour"])
        XCTAssertTrue(queue.pendingItems(forListId: suite).isEmpty)
        XCTAssertEqual(vm.syncMessage, "")
    }

    func testLoadingAListUploadsWhatIsWaiting() async throws {
        let queue = LocalGroceryStore(defaults: defaults)
        let vm = ShoppingViewModel(api: api, groceryStore: queue)
        queueItem("butter", in: queue)
        var posted: [String] = []
        LaunchURLProtocol.install { request in
            if request.httpMethod == "POST" { posted.append(try self.note(request)) }
            return (200, "{\"id\":\"test-list\"}")
        }
        await vm.loadShoppingList(id: suite)
        for _ in 0..<200 where !queue.pendingItems(forListId: suite).isEmpty {
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertEqual(posted, ["butter"])
        XCTAssertTrue(queue.pendingItems(forListId: suite).isEmpty)
    }

    func testRequestedSyncReportsFailureWithoutLosingItems() async throws {
        let queue = LocalGroceryStore(defaults: defaults)
        let vm = ShoppingViewModel(api: api, groceryStore: queue)
        queueItem("rice", in: queue)
        LaunchURLProtocol.install { _ in throw URLError(.notConnectedToInternet) }
        await vm.syncPendingItems(forListId: suite)
        XCTAssertEqual(vm.errorMessage, "Couldn't sync items. They'll be retried automatically.")
        XCTAssertEqual(vm.syncMessage, "")
        XCTAssertEqual(queue.pendingItems(forListId: suite).map(\.note), ["rice"])
        XCTAssertFalse(vm.isSyncing)
    }

    func testShoppingRetryPostsOnlyUnacknowledgedItems() async throws {
        let queue = LocalGroceryStore(defaults: defaults)
        let vm = ShoppingViewModel(api: api, groceryStore: queue)
        queueItem("good", in: queue)
        queueItem("bad", in: queue)
        var posted: [String] = []
        var fail = true
        LaunchURLProtocol.install { request in
            if request.httpMethod == "POST" {
                let note = try self.note(request)
                if note == "bad" && fail { return (500, "{}") }
                posted.append(note)
            }
            return (200, "{\"id\":\"test-list\"}")
        }
        await vm.syncPendingItems(forListId: suite)
        XCTAssertEqual(vm.syncMessage, "Uploaded 1/2 items")
        XCTAssertEqual(LocalGroceryStore(defaults: defaults).pendingItems(forListId: suite).map(\.note), ["bad"])
        fail = false
        await vm.syncPendingItems(forListId: suite)
        XCTAssertEqual(vm.syncMessage, "Uploaded 1 item")
        XCTAssertEqual(posted, ["good", "bad"])
        XCTAssertTrue(queue.pendingItems(forListId: suite).isEmpty)
        XCTAssertFalse(vm.isSyncing)
    }

    func testShoppingDrainUploadsItemsAddedMidDrainExactlyOnce() async throws {
        let queue = LocalGroceryStore(defaults: defaults)
        let vm = ShoppingViewModel(api: api, groceryStore: queue)
        queueItem("first", in: queue)
        var posted: [String] = []
        LaunchURLProtocol.install { request in
            if request.httpMethod == "POST" {
                posted.append(try self.note(request))
                if posted.count == 1 {
                    // Re-entry while a drain is running must not start a second one.
                    await vm.addIngredient(listId: self.suite, ingredient: self.ingredient("later")).value
                }
            }
            return (200, "{\"id\":\"test-list\"}")
        }
        await vm.syncPendingItems(forListId: suite)
        XCTAssertEqual(posted, ["first", "later"])
        XCTAssertTrue(queue.pendingItems(forListId: suite).isEmpty)
        XCTAssertFalse(vm.isSyncing)
    }

    func testRemovingPendingItemUpdatesObservableListAndCancelsHungSync() async throws {
        let queue = LocalGroceryStore(defaults: defaults)
        queueItem("first", in: queue)
        queueItem("second", in: queue)
        let vm = ShoppingViewModel(api: api, groceryStore: queue)
        XCTAssertEqual(vm.pendingItems(forListId: suite).map(\.note), ["first", "second"])

        let started = expectation(description: "upload started")
        var posted: [String] = []
        LaunchURLProtocol.install { request in
            XCTAssertEqual(request.timeoutInterval, 15)
            posted.append(try self.note(request))
            started.fulfill()
            try await Task.sleep(nanoseconds: 10_000_000_000)
            return (200, "{\"id\":\"test-list\"}")
        }

        let sync = Task { await vm.syncPendingItems(forListId: suite) }
        await fulfillment(of: [started], timeout: 2)
        XCTAssertTrue(vm.isSyncing)

        let items = vm.pendingItems(forListId: suite)
        // Remove the second item first, then the in-flight first item.
        vm.removePendingItem(id: items[1].id, forListId: suite)
        XCTAssertEqual(vm.pendingItems(forListId: suite).map(\.note), ["first"])
        XCTAssertEqual(vm.pendingCount(forListId: suite), 1)

        vm.removePendingItem(id: items[0].id, forListId: suite)
        XCTAssertTrue(vm.pendingItems(forListId: suite).isEmpty)
        XCTAssertEqual(vm.pendingCount(forListId: suite), 0)

        await sync.value
        XCTAssertFalse(vm.isSyncing)
        XCTAssertEqual(posted, ["first"])
    }

    func testGatewayAndMissingListErrorsStopRedundantPendingUploads() async throws {
        let queue = LocalGroceryStore(defaults: defaults)
        let listA = "\(suite)-a"
        let listB = "\(suite)-b"
        queue.addPendingItem(PendingGroceryItem(shoppingListId: listA, note: "a1"), forListId: listA)
        queue.addPendingItem(PendingGroceryItem(shoppingListId: listA, note: "a2"), forListId: listA)
        queue.addPendingItem(PendingGroceryItem(shoppingListId: listB, note: "b1"), forListId: listB)
        let vm = ShoppingViewModel(api: api, groceryStore: queue)

        // 503 stops the whole drain on the first attempt.
        var attempts = 0
        LaunchURLProtocol.install { _ in
            attempts += 1
            return (503, "{}")
        }
        await vm.syncPendingItems()
        XCTAssertEqual(attempts, 1)
        XCTAssertEqual(queue.totalPendingCount(), 3)
        XCTAssertFalse(vm.isSyncing)

        // 404 skips the remaining items for listA, but still uploads listB.
        var postedNotes: [String] = []
        LaunchURLProtocol.install { request in
            let note = try self.note(request)
            postedNotes.append(note)
            if note.hasPrefix("a") { return (404, "{}") }
            return (200, "{\"id\":\"created\"}")
        }
        await vm.syncPendingItems()
        XCTAssertEqual(postedNotes, ["a1", "b1"])
        XCTAssertEqual(vm.pendingItems(forListId: listA).map(\.note), ["a1", "a2"])
        XCTAssertTrue(vm.pendingItems(forListId: listB).isEmpty)
        XCTAssertFalse(vm.isSyncing)
    }

    private final class FakeReminders: GroceryReminderWriting, @unchecked Sendable {
        var added: [String] = []
        var failure: Error?
        var failOnText: String?
        func addToGroceryList(text: String) async throws {
            if let failure, failOnText == nil || failOnText == text { throw failure }
            added.append(text)
        }
    }

    func testRemindersModeAddsOnlyToRemindersAndNothingToMealie() async throws {
        let queue = LocalGroceryStore(defaults: defaults)
        let reminders = FakeReminders()
        let vm = ShoppingViewModel(api: api, groceryStore: queue, reminders: reminders)
        var requests: [String] = []
        LaunchURLProtocol.install { request in
            requests.append("\(request.httpMethod ?? "") \(request.url?.path ?? "")")
            return (200, "{}")
        }
        let failure = await vm.addIngredientToReminders(ingredient("2 cups milk"))
        XCTAssertNil(failure)
        XCTAssertEqual(reminders.added, ["2 cups milk"])
        XCTAssertEqual(vm.addedItemCount, 1)
        XCTAssertEqual(queue.totalPendingCount(), 0)
        XCTAssertEqual(requests, [])
    }

    func testRemindersModeReportsDeniedAccessWithoutQueueingForMealie() async throws {
        let queue = LocalGroceryStore(defaults: defaults)
        let reminders = FakeReminders()
        reminders.failure = RemindersError.accessDenied
        let vm = ShoppingViewModel(api: api, groceryStore: queue, reminders: reminders)
        let failure = await vm.addIngredientToReminders(ingredient("eggs"))
        XCTAssertEqual(failure?.message, "Couldn't add to Reminders. Allow access to Reminders in the Settings app.")
        XCTAssertEqual(vm.addedItemCount, 0)
        XCTAssertEqual(queue.totalPendingCount(), 0)
    }

    func testMovePendingItemsToRemindersMovesAllAndClearsQueue() async throws {
        let queue = LocalGroceryStore(defaults: defaults)
        let listA = "\(suite)-a"
        let listB = "\(suite)-b"
        queue.addPendingItem(PendingGroceryItem(shoppingListId: listA, note: "2 tbsp olive oil"), forListId: listA)
        queue.addPendingItem(PendingGroceryItem(shoppingListId: listB, note: "1 onion"), forListId: listB)
        let reminders = FakeReminders()
        let vm = ShoppingViewModel(api: api, groceryStore: queue, reminders: reminders, isRemindersMode: { true })

        var requests: [String] = []
        LaunchURLProtocol.install { request in
            requests.append("\(request.httpMethod ?? "") \(request.url?.path ?? "")")
            return (200, "{}")
        }

        let moved = await vm.movePendingItemsToReminders()
        XCTAssertEqual(moved, 2)
        XCTAssertEqual(reminders.added, ["2 tbsp olive oil", "1 onion"])
        XCTAssertEqual(queue.totalPendingCount(), 0)
        XCTAssertTrue(vm.pendingItemsByList.isEmpty)
        XCTAssertEqual(vm.errorMessage, "")
        XCTAssertFalse(vm.isMovingToReminders)
        XCTAssertEqual(requests, [])
    }

    func testMovePendingItemsToRemindersStopsOnFailureAndKeepsRemaining() async throws {
        let queue = LocalGroceryStore(defaults: defaults)
        queue.addPendingItem(PendingGroceryItem(shoppingListId: suite, note: "milk"), forListId: suite)
        queue.addPendingItem(PendingGroceryItem(shoppingListId: suite, note: "eggs"), forListId: suite)
        queue.addPendingItem(PendingGroceryItem(shoppingListId: suite, note: "bread"), forListId: suite)
        let reminders = FakeReminders()
        reminders.failure = RemindersError.saveFailed(URLError(.cannotWriteToFile))
        reminders.failOnText = "eggs"
        let vm = ShoppingViewModel(api: api, groceryStore: queue, reminders: reminders, isRemindersMode: { true })

        let moved = await vm.movePendingItemsToReminders()
        XCTAssertEqual(moved, 1)
        XCTAssertEqual(reminders.added, ["milk"])
        XCTAssertEqual(vm.pendingItems(forListId: suite).map(\.note), ["eggs", "bread"])
        XCTAssertEqual(vm.errorMessage, "Moved 1 of 3 items to Reminders.")
        XCTAssertFalse(vm.isMovingToReminders)
    }

    func testMovePendingItemsToRemindersReportsDeniedAccessWithoutClearing() async throws {
        let queue = LocalGroceryStore(defaults: defaults)
        queue.addPendingItem(PendingGroceryItem(shoppingListId: suite, note: "milk"), forListId: suite)
        let reminders = FakeReminders()
        reminders.failure = RemindersError.accessDenied
        let vm = ShoppingViewModel(api: api, groceryStore: queue, reminders: reminders, isRemindersMode: { true })

        let moved = await vm.movePendingItemsToReminders()
        XCTAssertEqual(moved, 0)
        XCTAssertEqual(vm.pendingItems(forListId: suite).map(\.note), ["milk"])
        XCTAssertEqual(vm.errorMessage, "Couldn't add to Reminders. Allow access to Reminders in the Settings app.")
        XCTAssertFalse(vm.isMovingToReminders)
    }

    func testRemindersModeSuppressesBackgroundMealieUploadOnListLoad() async throws {
        let queue = LocalGroceryStore(defaults: defaults)
        queue.addPendingItem(PendingGroceryItem(shoppingListId: suite, note: "garlic"), forListId: suite)
        let vm = ShoppingViewModel(api: api, groceryStore: queue, isRemindersMode: { true })

        var postedItems = 0
        LaunchURLProtocol.install { request in
            if request.httpMethod == "POST" { postedItems += 1 }
            return (200, "{\"page\":1,\"per_page\":50,\"total\":0,\"total_pages\":1,\"items\":[]}")
        }

        await vm.loadShoppingLists()
        try? await Task.sleep(nanoseconds: 50_000_000)
        XCTAssertEqual(postedItems, 0)
        XCTAssertEqual(vm.pendingItems(forListId: suite).map(\.note), ["garlic"])
    }

    /// Mealie ignores a DELETE body; sending the id only there returned 200 and deleted nothing.
    func testDeletingAnItemNamesItInThePath() async throws {
        let vm = ShoppingViewModel(api: api, groceryStore: LocalGroceryStore(defaults: defaults))
        let item = try JSONDecoder().decode(ShoppingListItem.self, from: Data(
            "{\"id\":\"item-1\",\"shoppingListId\":\"list-1\",\"note\":\"milk\"}".utf8))
        var deletes: [URLRequest] = []
        LaunchURLProtocol.install { request in
            if request.httpMethod == "DELETE" { deletes.append(request) }
            return (200, "{\"id\":\"list-1\",\"listItems\":[]}")
        }
        await vm.deleteItem(item)
        XCTAssertEqual(deletes.count, 1)
        XCTAssertEqual(deletes.first?.url?.path, "/api/households/shopping/items/item-1")
        XCTAssertNil(deletes.first?.httpBody)
        XCTAssertNil(deletes.first?.httpBodyStream)
        XCTAssertEqual(vm.errorMessage, "")
    }
}
