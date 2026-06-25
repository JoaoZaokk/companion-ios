import SwiftUI
import OpenWebUIKit

/// Companion is **voice-first**: once logged in, the root *is* the voice
/// conversation. Captured ideas live in Notes (server) + on-device memory;
/// private chats live in the encrypted vault.
struct MainView: View {
    let app: AppState
    @Environment(\.theme) private var theme

    var body: some View {
        VoiceView(app: app)
            .tint(theme.accent)
    }
}

/// Shared pt-BR relative-time formatter.
enum RelativeDate {
    private static let fmt: RelativeDateTimeFormatter = {
        let f = RelativeDateTimeFormatter()
        f.locale = Locale(identifier: "pt_BR")
        f.unitsStyle = .abbreviated
        return f
    }()
    static func string(_ epochSeconds: Double) -> String {
        fmt.localizedString(for: Date(timeIntervalSince1970: epochSeconds), relativeTo: Date())
    }
}
