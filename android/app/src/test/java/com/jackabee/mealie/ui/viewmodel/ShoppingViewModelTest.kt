package com.jackabee.mealie.ui.viewmodel

import com.jackabee.mealie.FakeKeyValueStore
import com.jackabee.mealie.data.model.MealieJson
import com.jackabee.mealie.data.model.RecipeIngredient
import com.jackabee.mealie.data.model.ShoppingList
import com.jackabee.mealie.data.model.ShoppingListItem
import com.jackabee.mealie.data.model.ShoppingListPaginatedResponse
import com.jackabee.mealie.data.store.CacheService
import com.jackabee.mealie.data.store.LocalGroceryStore
import com.jackabee.mealie.data.store.PendingGroceryItem
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File
import java.io.IOException

class ShoppingViewModelTest {

    @get:Rule
    val mainRule = MainDispatcherRule()

    @get:Rule
    val tmp = TemporaryFolder()

    private class Env(root: File, rule: MainDispatcherRule) {
        val kv = FakeKeyValueStore()
        val api = FakeMealieApiSource()
        val cache = CacheService(File(root, "cache"), MealieJson)
        val groceryStore = LocalGroceryStore(kv, MealieJson)
        val vm = ShoppingViewModel(api, cache, groceryStore, rule.dispatcher)

        /** Puts an item straight into the on-device queue without triggering an upload. */
        fun queue(listId: String, note: String) =
            groceryStore.addPendingItem(PendingGroceryItem(shoppingListId = listId, note = note), listId)
    }

    private fun env() = Env(tmp.root, mainRule)

    // MARK: Lists loading

    @Test
    fun `loadShoppingLists loads from network and caches`() = runTest(mainRule.dispatcher) {
        val env = env()
        env.api.getShoppingListsHandler = {
            ShoppingListPaginatedResponse(items = listOf(ShoppingList(id = "l1", name = "Groceries")))
        }

        env.vm.loadShoppingLists()

        assertEquals(listOf("Groceries"), env.vm.uiState.value.shoppingLists.map { it.name })
        assertFalse(env.vm.uiState.value.isLoading)
        assertEquals(1, env.cache.loadShoppingLists()?.size)
    }

    @Test
    fun `loadShoppingLists shows cached lists when network fails`() = runTest(mainRule.dispatcher) {
        val env = env()
        env.cache.saveShoppingLists(listOf(ShoppingList(id = "l1", name = "Cached")))
        env.api.getShoppingListsHandler = { throw IOException("offline") }

        env.vm.loadShoppingLists()

        assertEquals(listOf("Cached"), env.vm.uiState.value.shoppingLists.map { it.name })
        // Errors only surface when nothing is cached
        assertEquals("", env.vm.uiState.value.errorMessage)
    }

    @Test
    fun `loadShoppingLists surfaces error when nothing cached`() = runTest(mainRule.dispatcher) {
        val env = env()
        env.api.getShoppingListsHandler = { throw IOException("offline") }

        env.vm.loadShoppingLists()

        assertEquals("Failed to load shopping lists.", env.vm.uiState.value.errorMessage)
        assertEquals("Network error: offline", env.vm.uiState.value.errorDetail)
    }

    @Test
    fun `createShoppingList appends and deleteShoppingList removes`() = runTest(mainRule.dispatcher) {
        val env = env()

        env.vm.createShoppingList("Weekend")
        assertEquals(1, env.vm.uiState.value.shoppingLists.size)

        val id = env.vm.uiState.value.shoppingLists.first().id!!
        env.vm.deleteShoppingList(id)
        assertTrue(env.vm.uiState.value.shoppingLists.isEmpty())
        assertEquals(listOf(id), env.api.deletedShoppingListIds)
    }

    // MARK: Items

    @Test
    fun `addItem posts note then clears it and reloads the list`() = runTest(mainRule.dispatcher) {
        val env = env()
        env.vm.updateNewItemNote("Milk")

        env.vm.addItem("l1")

        val created = env.api.createdShoppingListItems.single()
        assertEquals("l1", created.shoppingListId)
        assertEquals("Milk", created.note)
        assertEquals("", env.vm.uiState.value.newItemNote)
        assertEquals("l1", env.vm.uiState.value.selectedList?.id)
    }

    @Test
    fun `addItem with empty note does nothing`() = runTest(mainRule.dispatcher) {
        val env = env()

        env.vm.addItem("l1")

        assertTrue(env.api.createdShoppingListItems.isEmpty())
    }

    @Test
    fun `toggleItem flips checked and reloads the list`() = runTest(mainRule.dispatcher) {
        val env = env()
        val item = ShoppingListItem(id = "i1", shoppingListId = "l1", checked = false, note = "Eggs")

        env.vm.toggleItem(item)

        val updated = env.api.updatedShoppingListItems.single()
        assertEquals(true, updated.checked)
        assertEquals("i1", updated.id)
        assertEquals("l1", env.vm.uiState.value.selectedList?.id)
    }

    @Test
    fun `deleteItem deletes by id and reloads the list`() = runTest(mainRule.dispatcher) {
        val env = env()
        val item = ShoppingListItem(id = "i1", shoppingListId = "l1", note = "Eggs")

        env.vm.deleteItem(item)

        assertEquals(listOf("i1"), env.api.deletedShoppingListItemIds)
        assertEquals("l1", env.vm.uiState.value.selectedList?.id)
    }

    @Test
    fun `addRecipeIngredients posts recipe and reloads list`() = runTest(mainRule.dispatcher) {
        val env = env()

        env.vm.addRecipeIngredients("l1", "r1")

        assertEquals(listOf("l1" to "r1"), env.api.addRecipeToListCalls)
        assertEquals("l1", env.vm.uiState.value.selectedList?.id)
    }

    // MARK: Adding ingredients (saved on device, uploaded automatically)

    @Test
    fun `addIngredient saves on device first then uploads in the background`() = runTest(mainRule.dispatcher) {
        val env = env()

        env.vm.addIngredient("l1", RecipeIngredient(quantity = 3.0, note = "apples"))

        // Saved before any network call has run.
        assertEquals(1, env.vm.uiState.value.addedItemCount)
        assertEquals(1, env.vm.pendingCount("l1"))
        val pending = env.groceryStore.pendingItems("l1").single()
        assertEquals("3 apples", pending.note)
        assertEquals(3.0, pending.quantity!!, 0.0)
        assertTrue(env.api.createdShoppingListItems.isEmpty())

        advanceUntilIdle()

        val created = env.api.createdShoppingListItems.single()
        assertEquals("3 apples", created.note)
        assertEquals(3.0, created.quantity!!, 0.0)
        assertTrue(env.groceryStore.pendingItems("l1").isEmpty())
        assertEquals(0, env.vm.pendingCount("l1"))
        assertEquals("", env.vm.uiState.value.syncMessage)
        assertFalse(env.vm.uiState.value.isSyncing)
    }

    @Test
    fun `addIngredient while offline keeps the item waiting without an error`() = runTest(mainRule.dispatcher) {
        val env = env()
        env.api.createShoppingListItemHandler = { throw IOException("offline") }

        env.vm.addIngredient("l1", RecipeIngredient(note = "eggs"))
        advanceUntilIdle()

        assertEquals(listOf("eggs"), env.groceryStore.pendingItems("l1").map { it.note })
        assertEquals(1, env.vm.pendingCount("l1"))
        assertEquals(1, env.vm.uiState.value.addedItemCount)
        assertEquals("", env.vm.uiState.value.errorMessage)
        assertFalse(env.vm.uiState.value.isSyncing)

        // Back online: the next automatic sync uploads it.
        env.api.createShoppingListItemHandler = { item ->
            ShoppingListItem(id = "created", shoppingListId = item.shoppingListId, note = item.note)
        }
        env.vm.syncPendingItems()
        assertEquals(listOf("eggs"), env.api.createdShoppingListItems.map { it.note })
        assertTrue(env.groceryStore.pendingItems("l1").isEmpty())
        assertEquals("", env.vm.uiState.value.syncMessage)
    }

    @Test
    fun `drain stops at the first connectivity or sign-in failure`() = runTest(mainRule.dispatcher) {
        for (failure in listOf<Exception>(IOException("offline"), httpException(401, "expired"))) {
            val env = env()
            env.queue("l1", "a")
            env.queue("l1", "b")
            env.queue("l2", "c")
            var attempts = 0
            env.api.createShoppingListItemHandler = { attempts++; throw failure }

            env.vm.syncPendingItems()

            assertEquals(1, attempts)
            assertEquals(3, env.groceryStore.totalPendingCount())
        }
    }

    @Test
    fun `loading a list uploads what is waiting`() = runTest(mainRule.dispatcher) {
        val env = env()
        env.queue("l1", "butter")

        env.vm.loadShoppingList("l1")
        advanceUntilIdle()

        assertEquals(listOf("butter"), env.api.createdShoppingListItems.map { it.note })
        assertTrue(env.groceryStore.pendingItems("l1").isEmpty())
        assertEquals(0, env.vm.pendingCount("l1"))
    }

    @Test
    fun `automatic sync uploads every list and stays quiet`() = runTest(mainRule.dispatcher) {
        val env = env()
        env.queue("l1", "a")
        env.queue("l2", "b")

        env.vm.syncPendingItems()

        assertEquals(listOf("a", "b"), env.api.createdShoppingListItems.map { it.note })
        assertEquals(0, env.groceryStore.totalPendingCount())
        assertEquals("", env.vm.uiState.value.syncMessage)
        // Nothing on screen was affected, so nothing is reloaded.
        assertEquals(null, env.vm.uiState.value.selectedList)
    }

    // MARK: Requested sync ("Sync Now")

    @Test
    fun `syncPendingItems uploads all and clears queue on full success`() = runTest(mainRule.dispatcher) {
        val env = env()
        env.queue("l1", "apples")
        env.queue("l1", "bananas")

        env.vm.syncPendingItems("l1")

        val state = env.vm.uiState.value
        assertEquals("Uploaded 2 items", state.syncMessage)
        assertFalse(state.isSyncing)
        assertTrue(env.groceryStore.pendingItems("l1").isEmpty())
        assertEquals(0, env.vm.pendingCount("l1"))
        assertEquals(2, env.api.createdShoppingListItems.size)
        // List reloaded after sync
        assertEquals("l1", state.selectedList?.id)
    }

    @Test
    fun `syncPendingItems retries only failed items after partial success`() = runTest(mainRule.dispatcher) {
        val env = env()
        env.queue("l1", "good")
        env.queue("l1", "bad")
        env.api.createShoppingListItemHandler = { item ->
            if (item.note == "bad") throw httpException(500, "err")
            ShoppingListItem(id = "i-${item.note}", shoppingListId = item.shoppingListId, note = item.note)
        }

        env.vm.syncPendingItems("l1")

        val state = env.vm.uiState.value
        assertEquals("Uploaded 1/2 items", state.syncMessage)
        assertFalse(state.isSyncing)
        // Acknowledged entries must not be posted again on retry.
        assertEquals(listOf("bad"), env.groceryStore.pendingItems("l1").map { it.note })
        assertEquals(1, env.vm.pendingCount("l1"))
        env.api.createShoppingListItemHandler = { item ->
            ShoppingListItem(id = "retry", shoppingListId = item.shoppingListId, note = item.note)
        }
        env.vm.syncPendingItems("l1")
        assertEquals("Uploaded 1 item", env.vm.uiState.value.syncMessage)
        assertEquals(listOf("good", "bad"), env.api.createdShoppingListItems.map { it.note })
        assertTrue(env.groceryStore.pendingItems("l1").isEmpty())
    }

    @Test
    fun `requested sync reports failure without losing items`() = runTest(mainRule.dispatcher) {
        val env = env()
        env.queue("l1", "rice")
        env.api.createShoppingListItemHandler = { throw IOException("offline") }

        env.vm.syncPendingItems("l1")

        val state = env.vm.uiState.value
        assertEquals("Couldn't sync items. They'll be retried automatically.", state.errorMessage)
        assertEquals("", state.syncMessage)
        assertFalse(state.isSyncing)
        assertEquals(listOf("rice"), env.groceryStore.pendingItems("l1").map { it.note })
    }

    @Test
    fun `items added while a drain is running are uploaded exactly once`() = runTest(mainRule.dispatcher) {
        val env = env()
        env.queue("l1", "first")
        var calls = 0
        env.api.createShoppingListItemHandler = { item ->
            calls++
            if (calls == 1) {
                env.vm.addIngredient("l1", RecipeIngredient(note = "later"))
                // Re-entry while a drain is running must not start a second one.
                env.vm.syncPendingItems()
            }
            ShoppingListItem(id = "created", shoppingListId = item.shoppingListId, note = item.note)
        }

        env.vm.syncPendingItems("l1")
        advanceUntilIdle()

        assertEquals(2, calls)
        assertEquals(listOf("first", "later"), env.api.createdShoppingListItems.map { it.note })
        assertTrue(env.groceryStore.pendingItems("l1").isEmpty())
        assertFalse(env.vm.uiState.value.isSyncing)
    }

    @Test
    fun `syncPendingItems does nothing when queue is empty`() = runTest(mainRule.dispatcher) {
        val env = env()

        env.vm.syncPendingItems("l1")

        assertEquals("", env.vm.uiState.value.syncMessage)
        assertEquals("", env.vm.uiState.value.errorMessage)
        assertTrue(env.api.createdShoppingListItems.isEmpty())
    }

    @Test
    fun `refreshPendingCounts reflects store contents per list`() = runTest(mainRule.dispatcher) {
        val env = env()
        env.queue("l1", "a")
        env.queue("l1", "b")
        env.queue("l2", "c")

        env.vm.refreshPendingCounts()

        assertEquals(2, env.vm.pendingCount("l1"))
        assertEquals(1, env.vm.pendingCount("l2"))
        assertEquals(0, env.vm.pendingCount("l3"))
    }

    // MARK: List detail cache-first

    @Test
    fun `loadShoppingList shows cached detail when network fails`() = runTest(mainRule.dispatcher) {
        val env = env()
        env.cache.saveShoppingListDetail(ShoppingList(id = "l1", name = "Cached"), "l1")
        env.api.getShoppingListHandler = { throw IOException("offline") }

        env.vm.loadShoppingList("l1")

        assertNotNull(env.vm.uiState.value.selectedList)
        assertEquals("Cached", env.vm.uiState.value.selectedList?.name)
        assertEquals("", env.vm.uiState.value.errorMessage)
    }

    @Test
    fun `removing pending items updates state and cancels hung sync`() = runTest(mainRule.dispatcher) {
        val env = env()
        env.queue("l1", "first")
        env.queue("l1", "second")
        env.vm.refreshPendingCounts()
        assertEquals(listOf("first", "second"), env.vm.pendingItems("l1").map { it.note })

        val started = CompletableDeferred<Unit>()
        val gate = CompletableDeferred<Unit>()
        val attempted = mutableListOf<String>()
        env.api.createShoppingListItemHandler = { item ->
            attempted += item.note
            started.complete(Unit)
            gate.await()
            ShoppingListItem(id = "created", shoppingListId = item.shoppingListId, note = item.note)
        }

        env.vm.syncPendingItemsInBackground("l1")
        started.await()
        assertTrue(env.vm.uiState.value.isSyncing)

        val items = env.vm.pendingItems("l1")
        env.vm.removePendingItem(items[1].id, "l1")
        assertEquals(listOf("first"), env.vm.pendingItems("l1").map { it.note })

        env.vm.removePendingItem(items[0].id, "l1")
        assertTrue(env.vm.pendingItems("l1").isEmpty())

        advanceUntilIdle()
        assertFalse(env.vm.uiState.value.isSyncing)
        assertEquals(listOf("first"), attempted)
    }

    @Test
    fun `gateway and missing-list errors stop redundant pending uploads`() = runTest(mainRule.dispatcher) {
        val env = env()
        env.queue("l1", "a1")
        env.queue("l1", "a2")
        env.queue("l2", "b1")

        var attempts = 0
        env.api.createShoppingListItemHandler = { attempts++; throw httpException(503, "down") }
        env.vm.syncPendingItems()
        assertEquals(1, attempts)
        assertEquals(3, env.groceryStore.totalPendingCount())
        assertFalse(env.vm.uiState.value.isSyncing)

        val posted = mutableListOf<String>()
        env.api.createShoppingListItemHandler = { item ->
            posted += item.note
            if (item.shoppingListId == "l1") throw httpException(404, "missing")
            ShoppingListItem(id = "created", shoppingListId = item.shoppingListId, note = item.note)
        }
        env.vm.syncPendingItems()
        assertEquals(listOf("a1", "b1"), posted)
        assertEquals(listOf("a1", "a2"), env.vm.pendingItems("l1").map { it.note })
        assertTrue(env.vm.pendingItems("l2").isEmpty())
        assertFalse(env.vm.uiState.value.isSyncing)
    }
}
