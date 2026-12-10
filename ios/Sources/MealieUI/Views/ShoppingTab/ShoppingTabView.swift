import Foundation
import SwiftUI
import MealieModel

/// The Shopping tab. With "Use Reminders for Groceries" on, Reminders is the grocery
/// list and the tab leads there; otherwise it shows the Mealie shopping lists.
struct ShoppingTabView: View {
    @Bindable var shoppingVM: ShoppingViewModel
    var isWideLayout: Bool
    @AppStorage(AppSettings.addToRemindersKey) private var usesReminders = false

    var body: some View {
        if usesReminders {
            NavigationStack {
                RemindersGroceryView(shoppingVM: shoppingVM)
            }
        } else if isWideLayout {
            ShoppingSplitView(shoppingVM: shoppingVM)
        } else {
            NavigationStack {
                ShoppingListsView(shoppingVM: shoppingVM)
            }
        }
    }
}

struct RemindersGroceryView: View {
    @Bindable var shoppingVM: ShoppingViewModel
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @State private var hasRemindersAccess = true
    @State private var remindersListName: String? = nil
    @State private var movedMessage = ""

    private static let remindersAppURL = URL(string: "x-apple-reminderkit://")!

    /// Items saved on this device for a Mealie list that haven't been uploaded yet.
    private var pendingItems: [PendingGroceryItem] {
        shoppingVM.pendingItemsByList.keys.sorted().flatMap { shoppingVM.pendingItems(forListId: $0) }
    }

    var body: some View {
        List {
            Section {
                remindersCard
            }

            if !pendingItems.isEmpty {
                pendingSection
            }

            Section {
                NavigationLink {
                    ShoppingListsView(shoppingVM: shoppingVM)
                } label: {
                    Label("Mealie Shopping Lists", systemImage: "cart")
                }
            } footer: {
                Text("Lists on your Mealie server. Ingredients you add from a recipe go to Reminders instead while this is on.")
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            VStack(spacing: 0) {
                if !shoppingVM.errorMessage.isEmpty {
                    ErrorBanner(message: shoppingVM.errorMessage, detail: shoppingVM.errorDetail) {
                        shoppingVM.errorMessage = ""
                        shoppingVM.errorDetail = ""
                    }
                    .padding(.top, 4)
                }

                if !movedMessage.isEmpty {
                    HStack {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                        Text(movedMessage)
                            .font(.subheadline)
                        Spacer()
                        Button {
                            movedMessage = ""
                        } label: {
                            Image(systemName: "xmark")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.horizontal)
                    .padding(.vertical, 8)
                    .background(Color.green.opacity(0.1))
                }
            }
        }
        .navigationTitle("Groceries")
        .refreshable {
            refreshRemindersStatus()
            shoppingVM.refreshPendingCounts()
        }
        .task {
            refreshRemindersStatus()
            shoppingVM.refreshPendingCounts()
        }
        .onChange(of: scenePhase) { _, phase in
            // Access may have been changed in the Settings app.
            if phase == .active { refreshRemindersStatus() }
        }
    }

    private var remindersCard: some View {
        VStack(spacing: 12) {
            Image(systemName: "checklist")
                .font(.system(size: 44))
                .foregroundStyle(Color.accentColor)
                .accessibilityHidden(true)

            Text("Your grocery list is in Reminders")
                .font(.title3)
                .bold()
                .multilineTextAlignment(.center)

            Text(hasRemindersAccess
                 ? "Ingredients you long-press in a recipe are added to “\(remindersListName ?? "Reminders")”."
                 : "Allow access to Reminders so ingredients you long-press in a recipe can be added.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            Button {
                openURL(Self.remindersAppURL)
            } label: {
                Label("Open Reminders", systemImage: "arrow.up.forward.app")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)

            if !hasRemindersAccess, let settingsURL = URL(string: UIApplication.openSettingsURLString) {
                Button("Open Settings") { openURL(settingsURL) }
                    .buttonStyle(.borderless)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
    }

    private var pendingSection: some View {
        Section {
            ForEach(pendingItems) { item in
                HStack(spacing: 12) {
                    Text(item.note)

                    Spacer()

                    Button {
                        shoppingVM.removePendingItem(id: item.id, forListId: item.shoppingListId)
                    } label: {
                        Image(systemName: "trash")
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Remove \(item.note)")
                }
            }

            Button {
                movedMessage = ""
                Task {
                    let moved = await shoppingVM.movePendingItemsToReminders()
                    refreshRemindersStatus()
                    if moved > 0 && shoppingVM.errorMessage.isEmpty {
                        movedMessage = moved == 1
                            ? "Moved 1 item to Reminders"
                            : "Moved \(moved) items to Reminders"
                    }
                }
            } label: {
                HStack {
                    if shoppingVM.isMovingToReminders {
                        ProgressView()
                            .padding(.trailing, 4)
                    }
                    Label(
                        shoppingVM.isMovingToReminders ? "Moving..." : "Move to Reminders",
                        systemImage: "checklist"
                    )
                }
            }
            .disabled(shoppingVM.isMovingToReminders)
        } header: {
            Text("Saved on This Device")
        } footer: {
            Text("Saved before Reminders was turned on. Move them to Reminders or remove them.")
        }
    }

    private func refreshRemindersStatus() {
        #if canImport(EventKit)
        hasRemindersAccess = RemindersService.shared.hasFullAccess
        remindersListName = RemindersService.shared.groceryListName()
        #endif
    }
}
