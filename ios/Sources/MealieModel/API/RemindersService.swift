import Foundation

/// Writes grocery items to the user's Reminders. A protocol so `ShoppingViewModel`
/// can be tested without EventKit.
public protocol GroceryReminderWriting: Sendable {
    func addToGroceryList(text: String) async throws
}

public enum RemindersError: LocalizedError {
    case accessDenied
    case saveFailed(Error)

    public var errorDescription: String? {
        switch self {
        case .accessDenied: return "Reminders access was not granted."
        case .saveFailed(let error): return "Saving the reminder failed: \(error.localizedDescription)"
        }
    }
}

#if canImport(EventKit)
import EventKit

private let logger = Log(category: "Reminders")

public final class RemindersService: GroceryReminderWriting, @unchecked Sendable {
    public static let shared = RemindersService()

    private let store = EKEventStore()

    private init() {}

    public var hasFullAccess: Bool {
        EKEventStore.authorizationStatus(for: .reminder) == .fullAccess
    }

    public func requestAccess() async -> Bool {
        do {
            return try await store.requestFullAccessToReminders()
        } catch {
            logger.error("Reminders access request failed: \(error)")
            return false
        }
    }

    /// Name of the Reminders list new grocery items go to, or nil without access.
    public func groceryListName() -> String? {
        guard hasFullAccess else { return nil }
        return groceryCalendar()?.title
    }

    public func addToGroceryList(text: String) async throws {
        guard await requestAccess() else { throw RemindersError.accessDenied }

        let reminder = EKReminder(eventStore: store)
        reminder.title = text
        reminder.calendar = groceryCalendar()

        do {
            try store.save(reminder, commit: true)
        } catch {
            throw RemindersError.saveFailed(error)
        }
    }

    /// The first list whose name mentions groceries, else the default reminders list.
    private func groceryCalendar() -> EKCalendar? {
        store.calendars(for: .reminder).first { $0.title.lowercased().contains("grocer") }
            ?? store.defaultCalendarForNewReminders()
    }
}
#endif
