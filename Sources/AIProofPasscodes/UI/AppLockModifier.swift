#if os(iOS)
import SwiftUI
import UIKit

extension View {
    /// Locks this view, and everything it presents, with `lock`.
    ///
    /// Attach it once, to the root view of each window:
    ///
    ///     ContentView().appLock(lock)
    public func appLock(_ lock: AppLock, theme: LockTheme = LockTheme()) -> some View {
        modifier(AppLockModifier(lock: lock, theme: theme))
    }
}

private struct AppLockModifier: ViewModifier {
    let lock: AppLock
    let theme: LockTheme
    @State private var window: LockWindow

    init(lock: AppLock, theme: LockTheme) {
        theme.validate()
        self.lock = lock
        self.theme = theme
        _window = State(initialValue: LockWindow(lock: lock, theme: theme))
    }

    func body(content: Content) -> some View {
        let isOpen = lock.state == .unlocked || lock.canCancelSetup
        content
            // The lock window covers the app. This also covers the first frame, before that window exists.
            .opacity(isOpen ? 1 : 0)
            .allowsHitTesting(isOpen)
            .accessibilityHidden(!isOpen)
            .background(SceneReader(onScene: { window.attach(to: $0) }, onUpdate: { window.apply(theme) }))
            .onChange(of: lock.state) { window.refresh() }
    }
}

/// Reports the window scene that the view is shown in.
private struct SceneReader: UIViewRepresentable {
    let onScene: (UIWindowScene) -> Void
    let onUpdate: () -> Void

    final class Reader: UIView {
        var onScene: ((UIWindowScene) -> Void)?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if let scene = window?.windowScene { onScene?(scene) }
        }
    }

    func makeUIView(context: Context) -> Reader {
        let view = Reader()
        view.isUserInteractionEnabled = false
        view.onScene = onScene
        return view
    }

    func updateUIView(_ view: Reader, context: Context) { onUpdate() }
}

/// Shows the lock in its own window. An overlay in the app's window would sit below open sheets.
@MainActor
private final class LockWindow: NSObject {
    private let lock: AppLock
    private let activity: SceneActivity
    private weak var scene: UIWindowScene?
    private var window: UIWindow?

    init(lock: AppLock, theme: LockTheme) {
        self.lock = lock
        activity = SceneActivity(theme: theme)
    }

    func apply(_ theme: LockTheme) {
        activity.theme = theme
        guard let window else { return }
        window.overrideUserInterfaceStyle = switch theme.colorScheme {
        case .light: .light
        case .dark: .dark
        default: .unspecified
        }
        // Set on the UIKit view too, so the app is covered before SwiftUI draws.
        window.rootViewController?.view.backgroundColor = UIColor(theme.background)
    }

    func attach(to scene: UIWindowScene) {
        guard scene !== self.scene else { return }
        self.scene = scene
        activity.isActive = scene.activationState == .foregroundActive

        let host = UIHostingController(rootView: LockScreen(lock: lock, activity: activity))
        host.view.accessibilityViewIsModal = true
        let window = UIWindow(windowScene: scene)
        // Sheets and alerts belong to the app's own window, so one level up covers them.
        // Going above the status bar would leave its text in the app's color.
        window.windowLevel = .normal + 1
        window.rootViewController = host
        self.window = window
        apply(activity.theme)

        let center = NotificationCenter.default
        center.removeObserver(self)
        for (name, action) in [
            (UIScene.didActivateNotification, #selector(didActivate)),
            (UIScene.willDeactivateNotification, #selector(willDeactivate)),
            (UIScene.didEnterBackgroundNotification, #selector(didEnterBackground)),
            (UIScene.willEnterForegroundNotification, #selector(willEnterForeground)),
        ] {
            center.addObserver(self, selector: action, name: name, object: scene)
        }
        refresh()
        if activity.isActive { didActivate() }
    }

    func refresh() {
        guard let window, let scene else { return }
        let shouldShow = lock.state != .unlocked || !activity.isActive
        for other in scene.windows where other !== window {
            if shouldShow, window.isHidden { other.endEditing(true) }
            // SwiftUI's accessibilityHidden does not reach lists or sheets, so VoiceOver
            // could still read the app behind the lock.
            other.accessibilityElementsHidden = shouldShow
        }
        window.isHidden = !shouldShow
    }

    @objc private func didActivate() {
        activity.isActive = true
        // The Keychain may have been unreadable when the app was launched in the background.
        if lock.state == .storageUnavailable { lock.reload() }
        if lock.method != nil { lock.refreshWait() }
        refresh()
        Task { await lock.offerBiometrics() }
    }

    @objc private func willDeactivate() {
        activity.isActive = false
        refresh()
    }

    @objc private func didEnterBackground() {
        // On iPad, keep the app open while another of its windows is still in use.
        let isInUseElsewhere = UIApplication.shared.connectedScenes.contains {
            $0 !== scene && [.foregroundActive, .foregroundInactive].contains($0.activationState)
        }
        if !isInUseElsewhere { lock.didEnterBackground() }
        refresh()
    }

    @objc private func willEnterForeground() {
        lock.willEnterForeground()
        refresh()
    }
}
#endif
