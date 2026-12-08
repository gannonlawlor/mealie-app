import Foundation

public enum AppTheme: String, Sendable {
    case system
    case light
    case dark
}

public enum AppIconOption: String, CaseIterable, Identifiable, Sendable {
    case flame
    case sage
    case cerise
    case cobalt
    case porcelain
    case obsidian

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .flame: return "Flame"
        case .sage: return "Sage"
        case .cerise: return "Cerise"
        case .cobalt: return "Cobalt"
        case .porcelain: return "Porcelain"
        case .obsidian: return "Obsidian"
        }
    }

    /// Alternate icon name registered in `Assets.xcassets`, or `nil` for the primary icon.
    public var iosIconName: String? {
        switch self {
        case .flame: return nil
        case .sage: return "AppIconSage"
        case .cerise: return "AppIconCerise"
        case .cobalt: return "AppIconCobalt"
        case .porcelain: return "AppIconPorcelain"
        case .obsidian: return "AppIconObsidian"
        }
    }

    public var previewImageName: String {
        "AppIconPreview-\(rawValue)"
    }

    public static func from(iosIconName: String?) -> AppIconOption {
        guard let iosIconName else { return .flame }
        return allCases.first { $0.iosIconName == iosIconName } ?? .flame
    }
}

public class AppSettings: @unchecked Sendable {
    public static let shared = AppSettings()

    private let themeKey = "mealie_app_theme"
    private let appIconKey = "mealie_app_icon"
    private let keepAwakeKey = "mealie_keep_screen_awake"
    private let addToRemindersKey = "mealie_add_to_reminders"
    private let localGroceryListKey = "mealie_local_grocery_list"
    private let defaultShoppingListIdKey = "mealie_default_shopping_list_id"
    private let defaultShoppingListNameKey = "mealie_default_shopping_list_name"
    private let iCloudSyncKey = "mealie_icloud_sync"

    private init() {}

    public var theme: AppTheme {
        get {
            guard let raw = UserDefaults.standard.string(forKey: themeKey),
                  let value = AppTheme(rawValue: raw) else {
                return .system
            }
            return value
        }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: themeKey)
        }
    }

    public var appIcon: AppIconOption {
        get {
            guard let raw = UserDefaults.standard.string(forKey: appIconKey),
                  let value = AppIconOption(rawValue: raw) else {
                return .flame
            }
            return value
        }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: appIconKey)
        }
    }

    public var keepScreenAwake: Bool {
        get { UserDefaults.standard.bool(forKey: keepAwakeKey) }
        set { UserDefaults.standard.set(newValue, forKey: keepAwakeKey) }
    }

    public var addToReminders: Bool {
        get { UserDefaults.standard.bool(forKey: addToRemindersKey) }
        set { UserDefaults.standard.set(newValue, forKey: addToRemindersKey) }
    }

    public var localGroceryList: Bool {
        get { UserDefaults.standard.bool(forKey: localGroceryListKey) }
        set { UserDefaults.standard.set(newValue, forKey: localGroceryListKey) }
    }

    public var defaultShoppingListId: String? {
        get { UserDefaults.standard.string(forKey: defaultShoppingListIdKey) }
        set { UserDefaults.standard.set(newValue, forKey: defaultShoppingListIdKey) }
    }

    public var defaultShoppingListName: String? {
        get { UserDefaults.standard.string(forKey: defaultShoppingListNameKey) }
        set { UserDefaults.standard.set(newValue, forKey: defaultShoppingListNameKey) }
    }

    public var iCloudSync: Bool {
        get { UserDefaults.standard.bool(forKey: iCloudSyncKey) }
        set { UserDefaults.standard.set(newValue, forKey: iCloudSyncKey) }
    }
}
