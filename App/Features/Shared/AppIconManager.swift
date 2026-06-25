#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

/// Switches the home-screen / dock app icon to match the active theme. iOS shows a
/// system alert on each change (unavoidable) — it lands right after the user
/// picks a theme, which is an intentional action.
enum AppIconManager {
    /// Alternate icon name for a theme, or nil for the primary (Hermes blue).
    /// Every theme family maps to a distinct icon so the home-screen icon always
    /// matches the active skin — the non-brand Odysseus themes share the original
    /// Odysseus sail icon (instead of silently inheriting the Hermes-blue primary).
    static func iconName(for themeID: String) -> String? {
        switch themeID {
        case "claude", "claude_code": return "AppIcon-claude"
        case "gpt", "codex":          return "AppIcon-openai"
        case "gemini":                return "AppIcon-gemini"
        case "openwebui":             return "AppIcon-openwebui"
        case "hermes":                return nil   // primary asset-catalog icon (Hermes blue)
        case "hermes_teal":           return "AppIcon-hermesteal"
        case "hermes_noir":           return "AppIcon-hermesnoir"
        default:                      return "AppIcon-odysseus"  // Midnight, Ocean, …
        }
    }

    @MainActor
    static func apply(themeID: String) {
        #if os(iOS)
        let app = UIApplication.shared
        guard app.supportsAlternateIcons else { return }
        let target = iconName(for: themeID)
        guard app.alternateIconName != target else { return }
        app.setAlternateIconName(target)
        #elseif os(macOS)
        // No alternate-icon API on macOS — set the dock icon image directly.
        // The per-theme PNGs ship as named .tiff resources, so NSImage(named:) finds them.
        if let name = iconName(for: themeID), let img = NSImage(named: name) {
            NSApp.applicationIconImage = img
        } else {
            NSApp.applicationIconImage = nil   // primary (asset-catalog) icon
        }
        #endif
    }
}
