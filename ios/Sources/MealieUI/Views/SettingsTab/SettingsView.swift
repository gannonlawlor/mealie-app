import Foundation
import SwiftUI
import MealieModel
#if canImport(UIKit)
import UIKit
#endif

private let appIconLog = Log(category: "AppIcon")

struct SettingsView: View {
    @Bindable var authVM: AuthViewModel
    @Bindable var shoppingVM: ShoppingViewModel
    var appVersion: String = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "Unknown"
    var onThemeChange: ((AppTheme) -> Void)? = nil
    @State var showLogoutAlert = false
    @State var showLoginSheet = false
    @State var selectedTheme: AppTheme = AppSettings.shared.theme
    @State var selectedAppIcon: AppIconOption = AppSettings.shared.appIcon
    @State var appIconError: String? = nil
    @State var keepScreenAwake: Bool = AppSettings.shared.keepScreenAwake
    @State var addToReminders: Bool = AppSettings.shared.addToReminders
    @State var localGroceryList: Bool = AppSettings.shared.localGroceryList
    @State var defaultListId: String = AppSettings.shared.defaultShoppingListId ?? ""
    @State var iCloudSync: Bool = AppSettings.shared.iCloudSync
    @State var iCloudSyncInitial: Bool = AppSettings.shared.iCloudSync
    @State var iCloudAvailable: Bool = false

    var body: some View {
        List {
            // Appearance Section
            Section("Appearance") {
                Picker("Theme", selection: $selectedTheme) {
                    Text("System").tag(AppTheme.system)
                    Text("Light").tag(AppTheme.light)
                    Text("Dark").tag(AppTheme.dark)
                }
                .pickerStyle(.segmented)
                .onChange(of: selectedTheme) { _, newValue in
                    AppSettings.shared.theme = newValue
                    onThemeChange?(newValue)
                }
            }

            // App Icon Section
            Section {
                LazyVGrid(
                    columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3),
                    spacing: 14
                ) {
                    ForEach(AppIconOption.allCases) { option in
                        let isSelected = selectedAppIcon == option
                        Button(action: { selectAppIcon(option) }) {
                            VStack(spacing: 6) {
                                ZStack(alignment: .bottomTrailing) {
                                    Image(option.previewImageName, bundle: .module)
                                        .resizable()
                                        .aspectRatio(contentMode: .fit)
                                        .frame(width: 62, height: 62)
                                        .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 15, style: .continuous)
                                                .strokeBorder(
                                                    isSelected ? Color.accentColor : Color.primary.opacity(0.12),
                                                    lineWidth: isSelected ? 2.5 : 0.75
                                                )
                                        )
                                        .shadow(color: Color.black.opacity(0.12), radius: 4, y: 2)

                                    if isSelected {
                                        Image(systemName: "checkmark.circle.fill")
                                            .font(.system(size: 18, weight: .semibold))
                                            .foregroundStyle(.white, Color.accentColor)
                                            .offset(x: 4, y: 4)
                                    }
                                }

                                Text(option.displayName)
                                    .font(.caption)
                                    .fontWeight(isSelected ? .semibold : .regular)
                                    .foregroundStyle(isSelected ? Color.accentColor : .primary)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 4)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel("\(option.displayName) app icon")
                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                    }
                }
                .padding(.vertical, 6)
            } header: {
                Text("App Icon")
            } footer: {
                if let appIconError {
                    Text(appIconError)
                        .foregroundStyle(.red)
                } else {
                    Text("Choose a custom enamel colorway for your home screen icon.")
                }
            }

            Section {
                Toggle("Keep Screen Awake", isOn: $keepScreenAwake)
                    .onChange(of: keepScreenAwake) { _, newValue in
                        AppSettings.shared.keepScreenAwake = newValue
                    }
            } footer: {
                Text("Prevents the screen from dimming while viewing a recipe.")
            }

            if authVM.isServerConnected {
                Section {
                    Picker("Default Shopping List", selection: $defaultListId) {
                        Text("Ask Every Time").tag("")
                        ForEach(shoppingVM.shoppingLists) { list in
                            Text(list.name ?? "Untitled").tag(list.id ?? "")
                        }
                    }
                    .onChange(of: defaultListId) { _, newValue in
                        if newValue.isEmpty {
                            AppSettings.shared.defaultShoppingListId = nil
                            AppSettings.shared.defaultShoppingListName = nil
                        } else {
                            AppSettings.shared.defaultShoppingListId = newValue
                            AppSettings.shared.defaultShoppingListName = shoppingVM.shoppingLists.first(where: { $0.id == newValue })?.name
                        }
                    }

                    Toggle("Queue Items Locally", isOn: $localGroceryList)
                        .onChange(of: localGroceryList) { _, newValue in
                            AppSettings.shared.localGroceryList = newValue
                        }
                } header: {
                    Text("Shopping Lists")
                } footer: {
                    Text("Set a default list to skip the picker when adding ingredients. Queue locally to save items offline and upload later.")
                }
            }

            Section {
                Toggle("Add to iOS Reminders", isOn: $addToReminders)
                    .onChange(of: addToReminders) { _, newValue in
                        AppSettings.shared.addToReminders = newValue
                        if newValue {
                            Task {
                                let granted = await RemindersService.shared.requestAccess()
                                if !granted {
                                    addToReminders = false
                                    AppSettings.shared.addToReminders = false
                                }
                            }
                        }
                    }
            } footer: {
                Text("When adding ingredients to a shopping list, also add them to your Reminders grocery list.")
            }

            if authVM.isLocalMode {
                // Local Mode Info
                Section("Mode") {
                    HStack {
                        Text("Mode")
                        Spacer()
                        Text("Local")
                            .foregroundStyle(.secondary)
                    }
                    HStack {
                        Text("Recipes")
                        Spacer()
                        Text("\(LocalRecipeStore.shared.recipeCount())")
                            .foregroundStyle(.secondary)
                    }
                }

                Section {
                    Toggle("iCloud Sync", isOn: $iCloudSync)
                        .disabled(!iCloudAvailable)
                        .onChange(of: iCloudSync) { _, newValue in
                            AppSettings.shared.iCloudSync = newValue
                        }
                } footer: {
                    if iCloudAvailable {
                        if iCloudSync != iCloudSyncInitial {
                            Text("Restart the app for iCloud sync changes to take effect.")
                        } else {
                            Text("Sync your local recipes across all your iOS devices using iCloud.")
                        }
                    } else {
                        Text("iCloud is not available. Sign in to iCloud in Settings to enable sync.")
                    }
                }
            }

            if authVM.isServerConnected {
                // User Profile Section
                if let user = authVM.currentUser {
                    Section("Profile") {
                        HStack(spacing: 12) {
                            Image(systemName: "person.circle.fill")
                                .font(.system(size: 44))
                                .foregroundStyle(Color.accentColor)

                            VStack(alignment: .leading, spacing: 4) {
                                Text(user.fullName ?? user.username ?? "User")
                                    .font(.headline)
                                Text(user.email ?? "")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }

                // Server Info
                Section("Server") {
                    HStack {
                        Text("URL")
                        Spacer()
                        Text(AuthService.shared.savedServerURL ?? "Not connected")
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }

                    if let info = authVM.serverInfo {
                        HStack {
                            Text("Version")
                            Spacer()
                            Text("v\(info.version)")
                                .foregroundStyle(.secondary)
                        }
                    }

                    HStack {
                        Text("Recipes Cached")
                        Spacer()
                        if RecipeSyncService.shared.isSyncing {
                            HStack(spacing: 6) {
                                Text("Syncing...")
                                    .foregroundStyle(.secondary)
                                ProgressView()
                            }
                        } else {
                            Text("\(RecipeSyncService.shared.syncedRecipeCount) of \(RecipeSyncService.shared.totalRecipeCount)")
                                .foregroundStyle(.secondary)
                        }
                    }
                    if RecipeSyncService.shared.pendingRecipeCount > 0 {
                        Text("\(RecipeSyncService.shared.pendingRecipeCount) recipes need downloading. Some offline content may be missing or out of date.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    Button("Retry Recipe Sync") {
                        Task { await RecipeSyncService.shared.syncAll() }
                    }
                    .disabled(RecipeSyncService.shared.isSyncing)
                }
            }

            // App Info
            Section("About") {
                HStack {
                    Text("App Version")
                    Spacer()
                    Text(appVersion)
                        .foregroundStyle(.secondary)
                }

                HStack {
                    Text("Built with")
                    Spacer()
                    Text("SwiftUI")
                        .foregroundStyle(.secondary)
                }
            }

            Section("Help & Privacy") {
                Link("Privacy Policy", destination: URL(string: "https://github.com/gannonlawlor/mealie-app/blob/main/docs/PRIVACY.md")!)
                Link("Help & Support", destination: URL(string: "https://github.com/gannonlawlor/mealie-app/blob/main/docs/SUPPORT.md")!)
            }

            // Actions
            Section {
                if authVM.isServerConnected {
                    Button(action: {
                        Task { await authVM.loadCurrentUser() }
                    }) {
                        Label("Refresh Profile", systemImage: "arrow.clockwise")
                    }

                    Button(role: .destructive, action: { showLogoutAlert = true }) {
                        Label("Sign Out", systemImage: "rectangle.portrait.and.arrow.right")
                    }
                } else {
                    Button(action: {
                        if authVM.isLocalMode {
                            showLogoutAlert = true
                        } else {
                            authVM.showServerSetup = true
                            authVM.errorMessage = ""
                            authVM.serverInfo = nil
                            showLoginSheet = true
                        }
                    }) {
                        Label("Connect to Server", systemImage: "server.rack")
                    }
                }
            }
        }
        .navigationTitle("Settings")
        .alert(authVM.isLocalMode ? "Connect to Server" : "Sign Out", isPresented: $showLogoutAlert) {
            Button("Cancel", role: .cancel) {}
            if authVM.isLocalMode {
                Button("Continue") {
                    authVM.showServerSetup = true
                    authVM.errorMessage = ""
                    authVM.serverInfo = nil
                    showLoginSheet = true
                }
            } else {
                Button("Sign Out", role: .destructive) {
                    authVM.logout()
                }
            }
        } message: {
            Text(authVM.isLocalMode
                 ? "Your local recipes will be preserved."
                 : "Are you sure you want to sign out?")
        }
        .task {
            if authVM.isServerConnected {
                if authVM.serverInfo == nil {
                    do {
                        authVM.serverInfo = try await MealieAPI.shared.getAppInfo()
                    } catch {
                        // Ignore
                    }
                }
                if shoppingVM.shoppingLists.isEmpty {
                    await shoppingVM.loadShoppingLists()
                }
            }
            iCloudAvailable = ICloudSyncManager.shared.isICloudAvailable()
            syncCurrentAppIcon()
        }
        .sheet(isPresented: $showLoginSheet) {
            LoginView(authVM: authVM, hideLocalMode: authVM.isLocalMode)
        }
        .onChange(of: authVM.isServerConnected) { _, connected in
            if connected { showLoginSheet = false }
        }
        .onChange(of: authVM.isAuthenticated) { _, authenticated in
            if authenticated { showLoginSheet = false }
        }
    }

    private func syncCurrentAppIcon() {
        #if canImport(UIKit)
        if UIApplication.shared.supportsAlternateIcons {
            let current = AppIconOption.from(iosIconName: UIApplication.shared.alternateIconName)
            selectedAppIcon = current
            AppSettings.shared.appIcon = current
        }
        #endif
    }

    private func selectAppIcon(_ option: AppIconOption) {
        guard option != selectedAppIcon else { return }
        appIconError = nil

        #if canImport(UIKit)
        guard UIApplication.shared.supportsAlternateIcons else {
            selectedAppIcon = option
            AppSettings.shared.appIcon = option
            return
        }

        let previous = selectedAppIcon
        selectedAppIcon = option
        Task { @MainActor in
            do {
                try await UIApplication.shared.setAlternateIconName(option.iosIconName)
                AppSettings.shared.appIcon = option
            } catch {
                appIconLog.error("Failed to switch app icon to \(option.rawValue): \(error.localizedDescription)")
                selectedAppIcon = AppIconOption.from(iosIconName: UIApplication.shared.alternateIconName)
                if selectedAppIcon == option {
                    selectedAppIcon = previous
                }
                appIconError = "Could not change app icon. Please try again."
            }
        }
        #else
        selectedAppIcon = option
        AppSettings.shared.appIcon = option
        #endif
    }
}
