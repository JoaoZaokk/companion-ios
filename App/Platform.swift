import SwiftUI

// Cross-platform shims so the same SwiftUI views compile on iOS **and** macOS.
// (Companion is iPhone-first; the Mac target reuses the same source.)

extension ToolbarItemPlacement {
    /// Leading nav-bar slot — `.topBarLeading` on iOS, `.navigation` on macOS.
    static var barLeading: ToolbarItemPlacement {
        #if os(iOS)
        return .topBarLeading
        #else
        return .navigation
        #endif
    }
    /// Trailing nav-bar slot — `.topBarTrailing` on iOS, `.primaryAction` on macOS.
    static var barTrailing: ToolbarItemPlacement {
        #if os(iOS)
        return .topBarTrailing
        #else
        return .primaryAction
        #endif
    }
}

extension View {
    /// `.navigationBarTitleDisplayMode(.inline)` on iOS; no-op on macOS.
    @ViewBuilder func inlineNavTitle() -> some View {
        #if os(iOS)
        self.navigationBarTitleDisplayMode(.inline)
        #else
        self
        #endif
    }

    /// Full-screen presentation on iOS; a sheet on macOS (no `fullScreenCover` there).
    @ViewBuilder func cover<C: View>(isPresented: Binding<Bool>,
                                     onDismiss: (() -> Void)? = nil,
                                     @ViewBuilder content: @escaping () -> C) -> some View {
        #if os(iOS)
        self.fullScreenCover(isPresented: isPresented, onDismiss: onDismiss, content: content)
        #else
        self.sheet(isPresented: isPresented, onDismiss: onDismiss, content: content)
        #endif
    }

    /// Gives a presented sheet/cover a usable, resizable size on macOS (where
    /// sheets otherwise open tiny). No-op on iOS (full-screen / native sheets).
    @ViewBuilder func macWindow(minWidth: CGFloat = 580, minHeight: CGFloat = 640) -> some View {
        #if os(macOS)
        self.frame(minWidth: minWidth, idealWidth: minWidth, maxWidth: .infinity,
                   minHeight: minHeight, idealHeight: minHeight, maxHeight: .infinity)
        #else
        self
        #endif
    }
}
