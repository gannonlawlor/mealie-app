package com.jackabee.mealie.ui.viewmodel

import androidx.lifecycle.ViewModel
import androidx.lifecycle.ViewModelProvider
import androidx.lifecycle.viewModelScope
import androidx.lifecycle.viewmodel.initializer
import androidx.lifecycle.viewmodel.viewModelFactory
import com.jackabee.mealie.data.api.MealieApiSource
import com.jackabee.mealie.data.model.CreateShoppingListItem
import com.jackabee.mealie.data.model.RecipeIngredient
import com.jackabee.mealie.data.model.ShoppingList
import com.jackabee.mealie.data.model.ShoppingListItem
import com.jackabee.mealie.data.store.CacheService
import com.jackabee.mealie.data.store.LocalGroceryStore
import com.jackabee.mealie.data.store.PendingGroceryItem
import com.jackabee.mealie.di.AppContainer
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Job
import kotlinx.coroutines.isActive
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import retrofit2.HttpException
import java.io.IOException

private const val TAG = "ShoppingViewModel"

/** UI state for the shopping tab. Port of the Swift ShoppingViewModel's observable properties. */
data class ShoppingUiState(
    val shoppingLists: List<ShoppingList> = emptyList(),
    val selectedList: ShoppingList? = null,
    val isLoading: Boolean = false,
    val errorMessage: String = "",
    val errorDetail: String = "",
    val newItemNote: String = "",
    val addedItemCount: Int = 0,
    val pendingItemCounts: Map<String, Int> = emptyMap(),
    val pendingItemsByList: Map<String, List<PendingGroceryItem>> = emptyMap(),
    val isSyncing: Boolean = false,
    val syncMessage: String = "",
)

/** Port of ios/Sources/MealieModel/ViewModels/ShoppingViewModel.swift. */
class ShoppingViewModel(
    private val api: MealieApiSource,
    private val cache: CacheService,
    private val groceryStore: LocalGroceryStore,
    private val ioDispatcher: CoroutineDispatcher = Dispatchers.IO,
) : ViewModel() {

    private val _uiState = MutableStateFlow(ShoppingUiState())
    val uiState: StateFlow<ShoppingUiState> = _uiState.asStateFlow()

    init {
        refreshPendingCounts()
    }

    fun updateNewItemNote(value: String) = _uiState.update { it.copy(newItemNote = value) }

    // MARK: Local pending queue

    fun refreshPendingCounts() {
        val all = groceryStore.loadAllPending()
        val counts = all.mapValues { (_, items) -> items.size }
        _uiState.update { it.copy(pendingItemCounts = counts, pendingItemsByList = all) }
    }

    fun pendingItems(listId: String): List<PendingGroceryItem> =
        _uiState.value.pendingItemsByList[listId].orEmpty()

    fun pendingCount(listId: String): Int = _uiState.value.pendingItemCounts[listId] ?: 0

    fun removePendingItem(itemId: String, listId: String) {
        groceryStore.removePendingItem(itemId, listId)
        refreshPendingCounts()
        if (groceryStore.totalPendingCount() == 0) {
            activeSyncJob?.cancel()
        }
    }

    fun clearPendingItems(listId: String) {
        groceryStore.clearPendingItems(listId)
        refreshPendingCounts()
        if (groceryStore.totalPendingCount() == 0) {
            activeSyncJob?.cancel()
        }
    }

    /**
     * Saves the ingredient on this device, then uploads it in the background.
     * Anything the server can't take right now stays saved and is retried
     * automatically, so adding works the same online and offline.
     */
    fun addIngredient(listId: String, ingredient: RecipeIngredient) {
        val item = PendingGroceryItem(
            shoppingListId = listId,
            note = ingredient.displayText,
            quantity = ingredient.quantity,
        )
        groceryStore.addPendingItem(item, listId)
        _uiState.update { it.copy(addedItemCount = it.addedItemCount + 1) }
        refreshPendingCounts()
        syncPendingItemsInBackground()
    }

    /**
     * Starts a drain that outlives the calling screen, so leaving mid-upload
     * can't cancel a request the server may already have accepted. Pass
     * [announcedListId] for a user-requested sync.
     */
    fun syncPendingItemsInBackground(announcedListId: String? = null) {
        viewModelScope.launch { syncPendingItems(announcedListId) }
    }

    private val uploadMutex = Mutex()
    private var resyncRequested = false
    private var activeSyncJob: Job? = null

    /**
     * Uploads every item still waiting on this device, across all lists.
     * Runs automatically after an add and whenever the server proves reachable;
     * pass [announcedListId] for a user-requested sync so the outcome for that
     * list is reported (syncMessage on success, errorMessage when nothing went up).
     */
    suspend fun syncPendingItems(announcedListId: String? = null) {
        // Claim the drain before the first suspension, including queue reads.
        if (!uploadMutex.tryLock()) {
            // The running drain picks up whatever was added in the meantime.
            resyncRequested = true
            return
        }
        var reloadListId: String? = null
        var retryAfterCancel = false
        val job = viewModelScope.launch {
            val uploaded = mutableMapOf<String, Int>()
            var lastError: Exception? = null
            try {
                val attempted = mutableSetOf<String>()
                var serverReachable = true
                do {
                    resyncRequested = false
                    val all = withContext(ioDispatcher) { groceryStore.loadAllPending() }
                    val todo = all.toSortedMap().flatMap { (listId, items) ->
                        items.filterNot { it.id in attempted }.map { listId to it }
                    }
                    if (todo.isNotEmpty() && !_uiState.value.isSyncing) {
                        _uiState.update {
                            it.copy(isSyncing = true, syncMessage = if (announcedListId != null) "" else it.syncMessage)
                        }
                    }
                    val missingLists = mutableSetOf<String>()
                    for ((listId, item) in todo) {
                        if (!isActive) {
                            serverReachable = false
                            break
                        }
                        if (listId in missingLists) continue
                        // Skip items removed by the user while an earlier upload was in flight.
                        val stillPending = withContext(ioDispatcher) { groceryStore.contains(item.id, listId) }
                        if (!stillPending) continue
                        attempted += item.id
                        try {
                            withContext(ioDispatcher) {
                                api.createShoppingListItem(CreateShoppingListItem(
                                    shoppingListId = listId, note = item.note, quantity = item.quantity))
                                groceryStore.acknowledge(item.id, listId)
                            }
                            uploaded[listId] = (uploaded[listId] ?: 0) + 1
                            refreshPendingCounts()
                        } catch (e: CancellationException) {
                            throw e
                        } catch (e: Exception) {
                            AppLog.w(TAG, "Failed to sync pending item: $e", e)
                            lastError = e
                            if (blocksFurtherUploads(e)) {
                                // Offline, signed out, or server unavailable: the rest would fail the same way.
                                serverReachable = false
                                break
                            }
                            if (blocksListUploads(e)) {
                                missingLists += listId
                            }
                        }
                    }
                } while (resyncRequested && serverReachable && isActive)

                if (announcedListId != null) {
                    val successCount = uploaded[announcedListId] ?: 0
                    val total = successCount + withContext(ioDispatcher) { groceryStore.pendingCount(announcedListId) }
                    when {
                        total == 0 -> Unit
                        successCount == 0 -> _uiState.update {
                            it.copy(
                                errorMessage = "Couldn't sync items. They'll be retried automatically.",
                                errorDetail = lastError?.let { e -> errorDetail(e) } ?: "",
                            )
                        }
                        else -> {
                            val message = when {
                                successCount != total -> "Uploaded $successCount/$total items"
                                successCount == 1 -> "Uploaded 1 item"
                                else -> "Uploaded $successCount items"
                            }
                            _uiState.update { it.copy(syncMessage = message) }
                        }
                    }
                }
                // Show the new items if the list they landed on is the one on screen.
                val selectedId = _uiState.value.selectedList?.id
                reloadListId = when {
                    announcedListId != null && announcedListId in uploaded -> announcedListId
                    selectedId != null && selectedId in uploaded -> selectedId
                    else -> null
                }
            } finally {
                retryAfterCancel = !isActive && resyncRequested && groceryStore.totalPendingCount() > 0
                resyncRequested = false
                activeSyncJob = null
                refreshPendingCounts()
                _uiState.update { it.copy(isSyncing = false) }
                uploadMutex.unlock()
            }
        }
        activeSyncJob = job
        job.join()
        if (retryAfterCancel) {
            syncPendingItemsInBackground()
        } else {
            reloadListId?.let { loadShoppingList(it, triggerPendingSync = false) }
        }
    }

    /** Connectivity, sign-in, and availability failures apply to every queued item, so the drain stops. */
    private fun blocksFurtherUploads(e: Exception): Boolean =
        e is IOException || (e is HttpException && e.code() in setOf(401, 403, 408, 429, 502, 503, 504))

    /** A missing list applies to every queued item targeting that list. */
    private fun blocksListUploads(e: Exception): Boolean =
        e is HttpException && e.code() == 404

    /** The server just answered, so anything still waiting on this device can go up. */
    private fun syncPendingAfterServerResponse() {
        if (uploadMutex.isLocked || groceryStore.totalPendingCount() == 0) return
        syncPendingItemsInBackground()
    }

    // MARK: Lists

    suspend fun loadShoppingLists() {
        if (_uiState.value.shoppingLists.isEmpty()) {
            withContext(ioDispatcher) { cache.loadShoppingLists() }?.let { cached ->
                _uiState.update { it.copy(shoppingLists = cached) }
            }
        }

        _uiState.update {
            it.copy(isLoading = it.shoppingLists.isEmpty(), errorMessage = "", errorDetail = "")
        }

        try {
            val response = withContext(ioDispatcher) { api.getShoppingLists() }
            withContext(ioDispatcher) { cache.saveShoppingLists(response.items) }
            _uiState.update { it.copy(shoppingLists = response.items, isLoading = false) }
            syncPendingAfterServerResponse()
        } catch (e: Exception) {
            AppLog.w(TAG, "Failed to load shopping lists: $e", e)
            _uiState.update {
                if (it.shoppingLists.isEmpty()) {
                    it.copy(errorMessage = "Failed to load shopping lists.", errorDetail = errorDetail(e), isLoading = false)
                } else {
                    it.copy(isLoading = false)
                }
            }
        }
    }

    suspend fun loadShoppingList(id: String, triggerPendingSync: Boolean = true) {
        withContext(ioDispatcher) { cache.loadShoppingListDetail(id) }?.let { cached ->
            _uiState.update { it.copy(selectedList = cached) }
        }

        _uiState.update { it.copy(isLoading = it.selectedList == null) }
        try {
            val list = withContext(ioDispatcher) { api.getShoppingList(id) }
            withContext(ioDispatcher) { cache.saveShoppingListDetail(list, id) }
            val updatedLists = _uiState.value.shoppingLists.map { existing ->
                if (existing.id == id) list else existing
            }
            if (updatedLists != _uiState.value.shoppingLists) {
                withContext(ioDispatcher) { cache.saveShoppingLists(updatedLists) }
            }
            _uiState.update { it.copy(selectedList = list, shoppingLists = updatedLists, isLoading = false) }
            if (triggerPendingSync) {
                syncPendingAfterServerResponse()
            }
        } catch (e: Exception) {
            AppLog.w(TAG, "Failed to load shopping list: $e", e)
            _uiState.update {
                if (it.selectedList == null) {
                    it.copy(errorMessage = "Failed to load shopping list.", errorDetail = errorDetail(e), isLoading = false)
                } else {
                    it.copy(isLoading = false)
                }
            }
        }
    }

    suspend fun createShoppingList(name: String) {
        try {
            val newList = withContext(ioDispatcher) { api.createShoppingList(name) }
            _uiState.update { it.copy(shoppingLists = it.shoppingLists + newList) }
        } catch (e: Exception) {
            AppLog.w(TAG, "Failed to create shopping list: $e", e)
            _uiState.update {
                it.copy(errorMessage = "Failed to create shopping list.", errorDetail = errorDetail(e))
            }
        }
    }

    suspend fun deleteShoppingList(id: String) {
        try {
            withContext(ioDispatcher) { api.deleteShoppingList(id) }
            _uiState.update { state ->
                state.copy(shoppingLists = state.shoppingLists.filterNot { it.id == id })
            }
        } catch (e: Exception) {
            AppLog.w(TAG, "Failed to delete shopping list: $e", e)
            _uiState.update {
                it.copy(errorMessage = "Failed to delete shopping list.", errorDetail = errorDetail(e))
            }
        }
    }

    // MARK: Items

    suspend fun addItem(listId: String) {
        val note = _uiState.value.newItemNote
        if (note.isEmpty()) return

        val item = CreateShoppingListItem(shoppingListId = listId, note = note)

        try {
            withContext(ioDispatcher) { api.createShoppingListItem(item) }
            _uiState.update { it.copy(newItemNote = "") }
            loadShoppingList(listId)
        } catch (e: Exception) {
            AppLog.w(TAG, "Failed to add item: $e", e)
            _uiState.update {
                it.copy(errorMessage = "Failed to add item.", errorDetail = errorDetail(e))
            }
        }
    }

    suspend fun deleteItem(item: ShoppingListItem) {
        val itemId = item.id ?: return
        try {
            withContext(ioDispatcher) { api.deleteShoppingListItem(itemId) }
            item.shoppingListId?.let { loadShoppingList(it) }
        } catch (e: Exception) {
            AppLog.w(TAG, "Failed to delete item: $e", e)
            _uiState.update {
                it.copy(errorMessage = "Failed to delete item.", errorDetail = errorDetail(e))
            }
        }
    }

    suspend fun toggleItem(item: ShoppingListItem) {
        val updated = item.copy(checked = !(item.checked ?: false))

        try {
            withContext(ioDispatcher) { api.updateShoppingListItem(updated) }
            item.shoppingListId?.let { loadShoppingList(it) }
        } catch (e: Exception) {
            AppLog.w(TAG, "Failed to toggle item: $e", e)
            _uiState.update {
                it.copy(errorMessage = "Failed to update item.", errorDetail = errorDetail(e))
            }
        }
    }

    suspend fun addRecipeIngredients(listId: String, recipeId: String) {
        try {
            withContext(ioDispatcher) { api.addRecipeToShoppingList(listId, recipeId) }
            loadShoppingList(listId)
        } catch (e: Exception) {
            AppLog.w(TAG, "Failed to add recipe ingredients: $e", e)
            _uiState.update {
                it.copy(errorMessage = "Failed to add recipe ingredients.", errorDetail = errorDetail(e))
            }
        }
    }

    companion object {
        fun factory(container: AppContainer): ViewModelProvider.Factory = viewModelFactory {
            initializer {
                ShoppingViewModel(
                    api = container.api,
                    cache = container.cache,
                    groceryStore = container.localGroceryStore,
                )
            }
        }
    }
}
