# Cookbook / mealie-app launch readiness — November 11, 2026

Reviewed commit: `b48b3e8`, version 1.1.21 (24). Report only; no application code changed.

## PDF sharing follow-up — November 11, 2026

- **Share Recipe** in both recipe overflow menus now opens the system share sheet with a named **PDF attachment by default**, without a text-format selection step. Recipients do not need the app or the Mealie server. Print Recipe remains available.
- iOS reuses the paginated print PDF. Android renders the same escaped printable content through native PDF/text layout, preserving whole lines at page breaks and spacing between steps. Both work from the loaded recipe without network access.
- Exports have safe filenames and unique cache folders. Recent exports remain available while receiving apps read them; subsequent exports remove folders older than one day. Android exposes only the export cache directory through FileProvider and grants read-only URI access.
- Added **4 regression tests** (2 iOS and 2 Android instrumentation) and strengthened the Android overflow-menu assertion. iOS PDF tests passed (3 total including the existing multi-page test). Android PDF instrumentation tests passed on API 36, including readable content on the last page, MIME/URI permissions, safe naming, retained recent files, and expired-file cleanup. Native PDF tests require API 35+ for text extraction and run with `mise exec -- ./gradlew connectedDebugAndroidTest`; Robolectric does not implement Android's PDF engine.
- Both native builds passed. Android full debug/release tests passed (161/140); lint has 0 errors and 63 warnings (57 prior warnings plus 6 dependency-update notices for the instrumentation test libraries). Final Android paragraph-spacing change was rebuilt/linted and both PDF instrumentation tests rerun successfully.
- Native iPad share sheet was verified with a named PDF attachment, Preview/Print/Save to Files, and successful cancellation back to detail. Android’s detail Share Recipe action was also verified to open the native chooser showing “Sharing 1 file” and “Shareable soup.pdf”. The final long Android PDF spans seven pages and preserves instruction 70. Temporary iPad/Android test devices were deleted after verification; existing devices were preserved.

Evidence: [Android PDF share sheet](</Users/gannonlawlor/Library/Mobile Documents/com~apple~CloudDocs/Agents/Screenshots/mealie-app/2026-11-11-133600-android-share-pdf.png>), [iPad PDF share sheet](</Users/gannonlawlor/Library/Mobile Documents/com~apple~CloudDocs/Agents/Screenshots/mealie-app/2026-11-11-133100-ipad-share-pdf.png>), [Android PDF layout](</Users/gannonlawlor/Library/Mobile Documents/com~apple~CloudDocs/Agents/Screenshots/mealie-app/2026-11-11-133500-android-shared-pdf-preview.png>).

## Medium-priority fixes and printing — November 11, 2026

Findings **6–11 are now addressed** on the affected platforms, with equivalent recovery behavior in both native clients. The earlier HIGH fixes were committed and pushed in `46d1bf5`, then released to TestFlight as 1.1.22 (25) in `3515d3b`. This new follow-up remains uncommitted.

- Offline detail loading falls back to explicitly saved copies after a server failure. Offline saves publish their marker only after durable writes; invalid/unreadable records cannot claim to be saved.
- Sync counts reflect readable cached records, track incomplete downloads, retry missing/corrupt files, and preserve the last fully successful sync timestamp. Settings shows cached/total counts and a retry action.
- Shared links remain queued through network, parsing, storage, and interruption failures. Processing pauses at duplicate decisions; successful saves or explicit cancellation acknowledge only that link. Remaining links can be continued with Retry Shared Imports. Links arriving during a drain are included without overlapping imports.
- New local recipes remain unsaved drafts until Save. Both editors guard dismissal of unsaved edits; failures retain edits. iOS uses an alert so Keep Editing remains accessible when the keyboard is visible.
- Ingredient rows have visible shopping buttons and named screen-reader actions. Favorite/offline/overflow labels describe their actual action. New iOS snapshots cover local-mode controls and accessibility-size text; Android tests invoke the semantic shopping action.
- Image save failures explain partial success and retain the editor for retry. Successful replacements refresh image cache identities and explicitly saved offline images. Local iOS image reloads use immutable recipe identity.
- **Print Recipe** is available in the detail overflow menu on both platforms. It uses the currently displayed recipe, escapes its text, and includes description, yield/times, categories/tags/tools, ingredients/section headings, numbered instructions, nutrition, and source. The output is a text-focused print document. iOS generates a paginated PDF for the system print/share screen; Android opens native printing with Save as PDF. No live server is required to print a loaded recipe.

Verification:

- **161 iOS model tests and 4 focused UI/PDF tests passed.** The final dismissal UI change was checked with another focused UI run and a native simulator replay. The iOS app builds successfully.
- **161 Android debug / 140 release tests passed**, APK built, lint **0 errors / 57 existing warnings**. Variant counts overlap. This change adds **27 tests** across both platforms, plus strengthened existing assertions.
- Failure-injection tests reproduced the old offline, partial-sync, queued-duplicate, draft-cancellation, and accessibility behavior before fixes. Interruption/restart recovery is covered on both platforms.
- iPhone replay confirmed cancelled creation leaves no recipe, Keep Editing preserves text, and Print Recipe opens the native preview with Share and returns correctly on Cancel.
- Disposable Android emulator replay confirmed Print Recipe opens native printing, Save as PDF creates a PDF in Downloads, and the app resumes afterward. Printed PDF margins were visually inspected.
- A long-recipe PDF test verifies multiple pages and the final instruction; its rendered first page was inspected. Existing unrelated screenshot goldens were not rerecorded.
- No physical print job, live Mealie server, real CloudKit synchronization, or full physical-device screen-reader audit was performed.

Evidence: `/tmp/mealie-medium/` contains validation logs and disposable PDF fixtures. Saved previews are in iCloud Drive at `/Users/gannonlawlor/Library/Mobile Documents/com~apple~CloudDocs/Agents/Screenshots/mealie-app/`. Both disposable devices and their test data were removed; the pre-existing simulators/emulator were preserved.

Saved evidence: [iOS print screen](</Users/gannonlawlor/Library/Mobile Documents/com~apple~CloudDocs/Agents/Screenshots/mealie-app/2026-11-11-130800-ios-native-print.png>), [Android print screen](</Users/gannonlawlor/Library/Mobile Documents/com~apple~CloudDocs/Agents/Screenshots/mealie-app/2026-11-11-131500-android-print-margins.png>), [multi-page PDF layout](</Users/gannonlawlor/Library/Mobile Documents/com~apple~CloudDocs/Agents/Screenshots/mealie-app/2026-11-11-125800-recipe-pdf-preview.png>), and [large-text ingredient actions](</Users/gannonlawlor/Library/Mobile Documents/com~apple~CloudDocs/Agents/Screenshots/mealie-app/2026-11-11-125800-ingredient-actions-large-text.png>).

## Implementation follow-up — November 11, 2026

The user subsequently requested fixes for the five HIGH findings. Those fixes are now implemented in the working tree, with **30 new regression tests** (13 iOS, 17 Android) plus strengthened existing coverage. The assessment below describes the original reviewed commit; this checkpoint supersedes its unresolved status for findings 1–5.

- **Structured edits:** editor rows retain their original ingredient/step objects. Unchanged rows preserve quantities, units, food and reference IDs; edited instruction text preserves IDs, section titles and ingredient references. Deleting neighboring rows cannot transfer metadata. Associations unavailable in the editor remain attached.
- **Local identity:** local navigation and favorites use UUID-based identifiers. Persisted recipe content/slugs remain intact. Legacy favorites are translated, including existing colliding names, and subsequent favorite changes are independent.
- **Refresh:** phone/tablet pull-to-refresh and connection synchronization fetch the server before updating the list; open recipe details update too. Failed refreshes retain cached content and show an error. Concurrent sync calls wait rather than immediately rereading stale data. Cold-start share processing is not blocked behind the entire library sync.
- **Shopping queue:** successful entries are acknowledged by item ID immediately. Failed and newly added entries remain durable, and overlapping drains from the view model are rejected. This fixes known partial-success duplicates; a server committing a request whose response is lost still requires server-side idempotency/reconciliation for an exactly-once guarantee.
- **Storage failures:** Android local create/edit/delete and duplicate-import writes return recoverable failures, retain pending edits, and permit retry. Editor errors are visible in the active sheet. Favorites update only after persistence succeeds. Failed local image saves and uploads no longer dismiss the editor (also addresses finding 6). Existing iOS storage recovery remains covered, with a new delete-failure regression test.

Verification:

- iOS model tests: **152 passed**; native simulator app build passed.
- Android: **147 debug / 131 release tests passed**, debug APK built, lint **0 errors / 57 warnings**. Variant counts overlap.
- Android Compose interaction tests exercise the real editor save path, visible write-error/retry flow, and duplicate-name row navigation.
- Replayed duplicate-name creation/editing/navigation in a fresh iPhone 18 Pro simulator: the two `QA Soup` entries now show `First recipe` and `Second recipe` independently. The disposable simulator was removed afterward.
- Existing bugs were reproduced by failing tests before their fixes. Server synchronization and partial uploads were tested using isolated HTTP/API fixtures, not a live Mealie installation.
- No commits, pushes, or releases were made. Medium-priority findings other than the adjacent image-save correction, plus physical-device/store release gates, remain outside this change.

Key regression coverage:

- [iOS editing tests](/Users/gannonlawlor/Development/mealie-app/ios/Tests/MealieModelTests/RecipeEditingTests.swift)
- [iOS identity, refresh, and queue tests](/Users/gannonlawlor/Development/mealie-app/ios/Tests/MealieModelTests/RecipeLaunchRegressionTests.swift)
- [iOS storage-failure tests](/Users/gannonlawlor/Development/mealie-app/ios/Tests/MealieModelTests/RecipePersistenceFailureTests.swift)
- [Android editing tests](/Users/gannonlawlor/Development/mealie-app/android/app/src/test/java/com/jackabee/mealie/RecipeEditingTest.kt)
- [Android recipe regression tests](/Users/gannonlawlor/Development/mealie-app/android/app/src/test/java/com/jackabee/mealie/ui/viewmodel/RecipeViewModelTest.kt)
- [Android queue regression tests](/Users/gannonlawlor/Development/mealie-app/android/app/src/test/java/com/jackabee/mealie/ui/viewmodel/ShoppingViewModelTest.kt)
- [Android UI interaction tests](/Users/gannonlawlor/Development/mealie-app/android/app/src/test/java/com/jackabee/mealie/screenshots/LaunchRegressionUiTest.kt)

Saved verification screenshots: [first duplicate](</Users/gannonlawlor/Library/Mobile Documents/com~apple~CloudDocs/Agents/Screenshots/mealie-app/2026-11-11-120500-fixed-duplicate-first.png>) and [second duplicate](</Users/gannonlawlor/Library/Mobile Documents/com~apple~CloudDocs/Agents/Screenshots/mealie-app/2026-11-11-120600-fixed-duplicate-second.png>).

## Original assessment

**Recommendation: continue beta until the main data-integrity and synchronization issues below are fixed.** The existing recipe/import/edit/favorite, meal-planning, shopping, and local-mode scope is sufficient for a focused launch. Additional feature breadth is a lower priority than making those promises reliable.

## Evidence and limits

- Built the current iOS simulator app and Android debug APK successfully.
- iOS model suite: **139 passed**, zero failures.
- Android: **130 debug / 117 release tests passed**, zero failures/errors/skips. These variants overlap; they are not 247 unique tests.
- Android debug lint: **0 errors / 57 warnings**.
- Browser extension: **13 tests passed**.
- Exercised the iOS app on a newly created, disposable iPhone 18 Pro / iOS 27.2 simulator: launch, local recipe creation, cancellation, editing, duplicate names, navigation, and the import screen at accessibility-large text size. Closed the automation session and removed only this disposable simulator afterward.
- Reviewed native models, stores, sync, authentication lifecycle, key screens, release configuration, extension setup, support/privacy documentation, and the previous release assessment.
- **Not tested:** a real Mealie backend, Android device UI, signed physical devices, real CloudKit synchronization, store consoles, a full VoiceOver/TalkBack pass, or browser-extension UI. No production service or real account was used. No fresh screenshot-golden verification was run; historical mismatches in the October review remain unverified.
- Findings labeled **source** are concrete implementation problems with proposed reproduction scenarios, not claims of live-server reproduction. **Runtime** means observed in the disposable simulator. **Test** means existing automated coverage provides additional evidence.

## Fix before public release

### 1. HIGH — Saving a recipe destroys structured ingredient and instruction data

**Evidence: source; both platforms.**

The editors populate plain-text arrays, then rebuild every ingredient with null quantity/unit/food/reference/title and every instruction with null ID/title/ingredient references—even when only the recipe description changed. Existing category/tag associations are also reconstructed from the currently loaded options, so an unavailable options list can drop associations.

- [iOS editor](/Users/gannonlawlor/Development/mealie-app/ios/Sources/MealieUI/Views/RecipesTab/EditRecipeView.swift:235)
- [Android editor](/Users/gannonlawlor/Development/mealie-app/android/app/src/main/java/com/jackabee/mealie/ui/screens/recipes/components/EditRecipeDialog.kt:136)

**Reproduction to verify against a disposable server:** start with a recipe containing structured quantity/unit/food and titled instruction sections; change only its description and save; compare the complete recipe before/after. The outgoing model loses the unrelated structure.

**Fix:** preserve original objects and untouched metadata; modify only the fields the user actually edits. Add round-trip tests proving that editing a name/description does not alter ingredients, instruction IDs/titles, or taxonomy.

### 2. HIGH — Local recipe names collide and open the wrong record

**Evidence: runtime on iOS; corresponding implementation on Android.**

Both slug generators derive identity from the name without a uniqueness suffix. Storage permits multiple UUIDs with the same slug, but detail navigation, favorites, and deletion use the slug. `QA Soup` twice—or punctuation variants that normalize alike—creates ambiguous records.

- [iOS slug generation](/Users/gannonlawlor/Development/mealie-app/ios/Sources/MealieModel/API/LocalRecipeStore.swift:134)
- [iOS lookup](/Users/gannonlawlor/Development/mealie-app/ios/Sources/MealieModel/API/SwiftDataRecipeStore.swift:90)
- [Android slug generation](/Users/gannonlawlor/Development/mealie-app/android/app/src/main/java/com/jackabee/mealie/data/store/LocalRecipeStore.kt:130)
- [Android lookup](/Users/gannonlawlor/Development/mealie-app/android/app/src/main/java/com/jackabee/mealie/data/store/LocalRecipeDatabase.kt:29)

**Observed reproduction:** create two local `QA Soup` entries; open the second and save description `Second-row marker`; return and open each row. Both rows open a detail containing that marker, rather than independent records. Reopening the other row repeated the result. This makes editing, favoriting, and deletion unsafe for same-name recipes.

**Fix:** navigate and mutate local recipes by immutable UUID, or enforce unique slugs with migration/repair for existing duplicates. Include the import “save as new” flow in regression coverage.

### 3. HIGH — Pull-to-refresh does not refresh recipes from the server after initial sync

**Evidence: source; both platforms.**

Refresh calls `loadRecipes(reset: true)`. Once `isSynced` is true, that method reads the local summary/index and returns without a server request. Full synchronization is triggered on connection/startup, not by the refresh action. iOS foreground handling similarly rereads the cache.

- [iOS refresh](/Users/gannonlawlor/Development/mealie-app/ios/Sources/MealieUI/Views/RecipesTab/RecipeListView.swift:48)
- [iOS cached branch](/Users/gannonlawlor/Development/mealie-app/ios/Sources/MealieModel/ViewModels/RecipeViewModel.swift:105)
- [Android refresh](/Users/gannonlawlor/Development/mealie-app/android/app/src/main/java/com/jackabee/mealie/ui/screens/recipes/components/RecipeListContent.kt:193)
- [Android sync trigger](/Users/gannonlawlor/Development/mealie-app/android/app/src/main/java/com/jackabee/mealie/ui/navigation/AppRoot.kt:100)

**Reproduction scenario:** finish initial sync, add/edit/delete a recipe through the Mealie web app, then pull to refresh in the still-running mobile app. The refresh path does not fetch those changes.

**Fix:** distinguish “render cached data” from “refresh from server”; await incremental sync, update the visible list, and show freshness/error state. Refresh after returning to foreground with a reasonable freshness policy.

### 4. HIGH — Partial shopping uploads resend successful items

**Evidence: source plus existing Android test; both platforms.**

The upload loop counts successes but clears the queue only if every request succeeds. With A succeeding and B failing, both remain queued; a retry sends A again. The existing Android test explicitly asserts that both items remain after partial success. There is also a loss window: items added while an upload is running can be removed by the final whole-list clear even though they were not in the upload snapshot.

- [iOS upload](/Users/gannonlawlor/Development/mealie-app/ios/Sources/MealieModel/ViewModels/ShoppingViewModel.swift:44)
- [Android upload](/Users/gannonlawlor/Development/mealie-app/android/app/src/main/java/com/jackabee/mealie/ui/viewmodel/ShoppingViewModel.kt:73)
- [Existing partial-success test](/Users/gannonlawlor/Development/mealie-app/android/app/src/test/java/com/jackabee/mealie/ui/viewmodel/ShoppingViewModelTest.kt:210)

**Reproduction scenario:** queue two items; return success for one and HTTP 500 for the other; retry. Inspect outgoing calls for the previously successful item. Separately append a third item during the first upload and check it remains pending.

**Fix:** acknowledge/remove successful queue entries individually by stable item ID, serialize drains, retain new/failed items, and reconcile uncertain network outcomes to avoid duplicate creates.

### 5. HIGH — Android local storage failures escape the UI save/delete/create flows

**Evidence: source; device failure injection still required.**

Unlike the guarded server branches, local update/delete/create perform Room operations outside a catch. The Compose callers launch these operations without handling storage exceptions. A failing database write can escape the coroutine instead of showing a recoverable error and preserving the editor; the save UI has no `finally` cleanup.

- [Local update](/Users/gannonlawlor/Development/mealie-app/android/app/src/main/java/com/jackabee/mealie/ui/viewmodel/RecipeViewModel.kt:519)
- [Local delete](/Users/gannonlawlor/Development/mealie-app/android/app/src/main/java/com/jackabee/mealie/ui/viewmodel/RecipeViewModel.kt:260)
- [Local create](/Users/gannonlawlor/Development/mealie-app/android/app/src/main/java/com/jackabee/mealie/ui/viewmodel/RecipeViewModel.kt:605)

**Verification scenario:** make the repository/DAO fail on write, then invoke each UI action. Assert no uncaught exception, no success/dismissal, retained input, and a retryable error. Port the iOS persistence-failure coverage to Android.

## Additional correctness and usability work

### 6. MEDIUM — Android dismisses the editor when image saving fails

**Evidence: source.** The editor ignores `uploadImage`'s return value and dismisses based on the recipe-data save alone. Local image saving returns an empty path on failure, but its view model returns true anyway.

- [Editor](/Users/gannonlawlor/Development/mealie-app/android/app/src/main/java/com/jackabee/mealie/ui/screens/recipes/components/EditRecipeDialog.kt:171)
- [Local image result](/Users/gannonlawlor/Development/mealie-app/android/app/src/main/java/com/jackabee/mealie/ui/viewmodel/RecipeViewModel.kt:581)
- [Image storage](/Users/gannonlawlor/Development/mealie-app/android/app/src/main/java/com/jackabee/mealie/data/store/LocalRecipeStore.kt:96)

**Scenario/fix:** fail only the image upload/write after a successful recipe update. Keep the selected image and editor open for retry, explain the partial save, and propagate failure from local storage. Also verify image-cache invalidation after a successful replacement.

### 7. MEDIUM — Explicit offline copies are not used as a recipe-detail fallback

**Evidence: source; both platforms.** Detail loading consults the local-mode store or general sync store, then the API. It never consults `OfflineRecipeStore.loadRecipeBySlug`, although that method exists. A saved offline copy cannot rescue a missing/unreadable general sync entry. This does not mean ordinary offline use always fails; the normal sync cache masks the gap.

- [iOS detail loader](/Users/gannonlawlor/Development/mealie-app/ios/Sources/MealieModel/ViewModels/RecipeViewModel.swift:208)
- [Android detail loader](/Users/gannonlawlor/Development/mealie-app/android/app/src/main/java/com/jackabee/mealie/ui/viewmodel/RecipeViewModel.kt:184)

**Scenario/fix:** retain an explicitly saved recipe, make its general sync entry unavailable, disconnect the API, and open it. Use the saved copy as a fallback and make “Saved offline” mean the recipe was durably written and can be opened after restart.

### 8. MEDIUM — Sync counts include recipes whose details failed to download

**Evidence: source; both platforms.** Individual detail failures are logged, but the final ID set includes all server summaries and the completion timestamp is set. Settings can report recipes as synced even when the content is unavailable offline; ingredient search reads full records and can omit those recipes.

- [iOS sync completion](/Users/gannonlawlor/Development/mealie-app/ios/Sources/MealieModel/API/RecipeSyncService.swift:76)
- [Android sync completion](/Users/gannonlawlor/Development/mealie-app/android/app/src/main/java/com/jackabee/mealie/data/store/RecipeSyncService.kt:97)

**Scenario/fix:** let summary requests succeed and selected detail requests fail. Report actual cached/total counts, retain failed IDs for retry, and distinguish partial from complete sync. Surface a visible retry action.

### 9. MEDIUM — Android removes queued share URLs before a successful import

**Evidence: source.** The startup/authentication drain removes each pending URL before invoking the importer. A network/parser failure loses the durable retry queue entry. The loop also does not pause for a duplicate decision, so subsequent imports can replace the pending duplicate state.

- [Queue drain](/Users/gannonlawlor/Development/mealie-app/android/app/src/main/java/com/jackabee/mealie/ui/navigation/AppRoot.kt:89)

**Scenario/fix:** queue a shared URL while signed out, enter local mode without network, then restart after restoring connectivity. Retain URLs until a durable success or explicit dismissal; pause at duplicates. Test multiple queued links and app termination during processing.

### 10. MEDIUM — Cancel leaves a newly created empty recipe behind

**Evidence: runtime, reproduced twice on iOS; matching Android flow in source.**

**Steps:** Add → Create New Recipe → enter `QA Soup` → Create Recipe → Cancel in the editor. Expected: cancel the unfinished recipe or explicitly retain a labeled draft. Actual: a normal empty recipe remains in the library. Repeating produced two entries.

- [iOS creation before editor](/Users/gannonlawlor/Development/mealie-app/ios/Sources/MealieUI/Views/RecipesTab/RecipeListView.swift:430)
- [Android creation before editor](/Users/gannonlawlor/Development/mealie-app/android/app/src/main/java/com/jackabee/mealie/ui/screens/recipes/components/ImportRecipeSheet.kt:160)

**Fix:** keep an unsaved draft until Save, or explicitly model drafts with discard confirmation. Also protect unsaved edits from accidental sheet dismissal/back navigation.

### 11. MEDIUM — Ingredient actions are hidden behind gestures without accessible actions

**Evidence: source plus iOS accessibility-tree inspection; not a full screen-reader test.** Adding one ingredient relies on a long press. Android implements this through raw `pointerInput` without semantic click/long-click actions; iOS has no explicit accessibility action for it. iOS toolbar icons also expose generic labels such as “Love” and “Add,” rather than their specific state/action.

- [iOS ingredient gesture](/Users/gannonlawlor/Development/mealie-app/ios/Sources/MealieUI/Views/RecipesTab/RecipeDetailView.swift:407)
- [Android ingredient gesture](/Users/gannonlawlor/Development/mealie-app/android/app/src/main/java/com/jackabee/mealie/ui/screens/recipes/components/IngredientRow.kt:73)
- [iOS toolbar](/Users/gannonlawlor/Development/mealie-app/ios/Sources/MealieUI/Views/RecipesTab/RecipeListView.swift:51)

**Fix:** provide a visible/context action and VoiceOver/TalkBack semantic actions; label favorite/filter states precisely. Verify screen-reader navigation, switch access, large text, contrast, and touch targets on both platforms. The iOS import screen remained legible at accessibility-large in the limited check performed here; there is no evidence for claiming the whole app fails text scaling.

## Missing features, ranked by launch value

| Priority | Addition | Why it matters |
|---|---|---|
| Before a broad standalone launch | Export and restore of recipes, photos, and favorites | Currently absent, explicitly acknowledged in support docs. Users need a recovery/portability path independent of a server or optional iCloud. Prove a round-trip onto a fresh install. |
| Soon after core fixes | Local-library transfer to a Mealie server | Connecting changes modes, but there is no user-facing bulk migration workflow. Explain that local recipes are preserved separately. |
| Soon after core fixes | Manual recipe creation in server mode | Manual creation is gated to local mode; server users currently depend on URL import or Mealie's web interface. |
| Next product milestone | Serving scaling and a cooking checklist/step view | Useful daily cooking functionality. Keep-screen-awake already exists, so improve the cooking workflow around it. Preserve structured data first. |
| Next product milestone | Recipe sharing/export, optional print-friendly output | Enables households and users to get recipes out of the app without copying fields manually. |
| Audience-dependent | Native API-token login and/or SSO/OIDC | Native apps currently offer email/password. The extension already accepts an API token. Broaden only if target users need it; state the current limitation clearly. |
| Optional scope expansion | Standalone meal planning/shopping and Android cloud sync | These are product choices, not prerequisites for launching an accurately described Mealie companion. |

## Release preparation and verification gates

These are **unverified release tasks**, not assertions that work in external consoles has not been done.

1. **Signed physical-device validation:** iOS app/share-extension Keychain sharing, upgrade from the current TestFlight build, locked-device behavior and logout; Android Keystore plus backup/device transfer. The previous assessment specifically leaves these open.
2. **iCloud production readiness:** verify the additive photo schema in the correct container/environment and test two devices, images, favorites, conflicts, offline edits, and enable/disable behavior. Confirm actual production schema deployment. Simulator tests cannot certify this.
3. **Mealie compatibility:** publish a tested server-version range and exercise the actual API with disposable data. Cover login/refresh, HTTP/HTTPS and reverse-proxy paths, edits, imports, shopping, and meal planning. “v2-style endpoints” is not a tested compatibility matrix.
4. **Session isolation:** deliberately switch account/server during slow recipe sync and shopping upload. Detached/global sync tasks and caches are not visibly scoped by session in the reviewed paths. Verify that old work cannot refill a cleared cache or use another session. This is a risk requiring reproduction, not a confirmed cross-account leak.
5. **Android distribution:** verify the upload key, signed AAB, Play internal testing, upgrade behavior and pre-launch report. Signing guards and documentation are present; their presence does not prove an artifact has been uploaded.
6. **Store submission package:** confirm listing copy, screenshots, support/privacy URLs, disclosures, reviewer access to server-only functionality, and submission requirements in the actual consoles. Existing privacy/support documents and native links are present; they are not missing anymore.
7. **Continuous integration:** no tracked CI workflow was found. Run native tests and extension tests on PRs, build both clients, and use a pinned simulator/runtime for screenshot baselines. Resolve or explain the historical iOS snapshot mismatches rather than broadly overwriting goldens.
8. **License/notices:** choose the repository's licensing terms and prepare appropriate dependency notices; no standalone LICENSE/NOTICE files were found. This is a packaging decision to resolve, not a legal compliance conclusion.
9. **Extension launch, if included:** the current guide is developer/unpacked installation, temporary Firefox loading, and an unsigned Safari wrapper. Prepare supported public distribution, store assets, privacy disclosures reflecting extension behavior, real-browser tests and a release process that keeps copied Safari resources aligned. Otherwise launch the mobile apps first and label the extension as preview.

## What is already in good shape

- Genuine native SwiftUI/Compose implementations, tablet layouts, and theme support are present.
- Core recipe, import, favorites, meal-plan, and shopping functionality is already substantial.
- Credentials now use Keychain/Keystore-backed storage; special-character form encoding and authentication recovery have tests.
- iOS persistence failures have recovery/rollback coverage; privacy manifests and public support/privacy links exist.
- Android targets API 36, version numbers match across platforms, and release signing has an explicit missing-key guard.
- Unit/build checks pass. The next investment should target untested boundaries rather than adding many more happy-path tests.

## Suggested execution order

1. Fix destructive edits and local recipe identity first.
2. Repair refresh/sync, shopping acknowledgements, and Android persistence/image/share failures; add focused regression coverage.
3. Add standalone export/restore and improve accessibility/recovery affordances.
4. Complete physical-device/server/upgrade testing and the store checklist; put repeatable checks into CI.
5. Release a focused 1.0 scope, then add serving scaling, cooking tools, migration, and broader authentication based on actual user demand.

## Reproduction commands and artifacts

Run from the repository root unless noted:

```sh
cd ios
xcodebuild test -scheme mealie-app-Package \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro' \
  -only-testing:MealieModelTests

cd ../android
mise exec -- ./gradlew test lintDebug assembleDebug

cd ..
mise exec -- node --test extension/test/*.test.mjs
```

The test run used the existing simulator's UUID to avoid ambiguous names. iOS build/model logs and the result bundle are in `/tmp/mealie-launch-review/`; Android XML results and lint output are in `android/app/build/`.

Saved screenshots:

- [Cancelled creation still in library](</Users/gannonlawlor/Library/Mobile Documents/com~apple~CloudDocs/Agents/Screenshots/mealie-app/2026-11-11-launch-review-cancel-keeps-recipe.png>)
- [Shared detail reached from duplicate-name rows](</Users/gannonlawlor/Library/Mobile Documents/com~apple~CloudDocs/Agents/Screenshots/mealie-app/2026-11-11-114500-launch-review-duplicate-slug.png>)
- [Import at accessibility-large text size](</Users/gannonlawlor/Library/Mobile Documents/com~apple~CloudDocs/Agents/Screenshots/mealie-app/2026-11-11-114700-launch-review-large-text-import.png>)

The detail screenshot alone does not establish record identity; the repeated navigation steps above and slug-based lookup implementation provide that evidence.

No fixes or failing tests were left behind. This report is intentionally uncommitted; `.qa-reports/` is not ignored by the repository.

QA/review found 11 implementation issues, fixed 0 (report-only), deferred 11.
