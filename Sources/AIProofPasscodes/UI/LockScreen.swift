#if os(iOS)
import SwiftUI

/// Whether the scene this lock window belongs to is in use.
@MainActor
@Observable
final class SceneActivity {
    var isActive = true
    var theme: LockTheme

    init(theme: LockTheme) {
        self.theme = theme
    }
}

/// Everything the lock window can show.
struct LockScreen: View {
    let lock: AppLock
    let activity: SceneActivity

    var body: some View {
        ZStack {
            activity.theme.background.ignoresSafeArea()
            switch lock.state {
            case .unlocked:
                // Hides the app in the app switcher.
                if !activity.isActive {
                    Image(systemName: "lock.fill").font(.largeTitle).foregroundStyle(activity.theme.secondaryText)
                }
            case .locked, .confirming:
                UnlockView(lock: lock)
            case .settingUp:
                SetupView(lock: lock)
            case .storageUnavailable:
                ContentUnavailableView {
                    Label(lock.configuration.text.unreadableTitle, systemImage: "exclamationmark.lock")
                } description: {
                    Text(lock.configuration.text.unreadableMessage)
                } actions: {
                    Button { lock.reload() } label: {
                        Text(lock.configuration.text.tryAgain).foregroundStyle(activity.theme.onTint)
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
        }
        .font(activity.theme.bodyFont)
        .tint(activity.theme.tint)
        .environment(\.lockTheme, activity.theme)
    }
}

/// Title and pad, side by side when the screen is wider than it is tall.
private struct EntryLayout<Header: View, Pad: View>: View {
    @ViewBuilder let header: Header
    @ViewBuilder let pad: Pad

    var body: some View {
        GeometryReader { proxy in
            let layout = proxy.size.width > proxy.size.height
                ? AnyLayout(HStackLayout(spacing: 40)) : AnyLayout(VStackLayout(spacing: 28))
            layout {
                VStack(spacing: 12) { header }
                    .multilineTextAlignment(.center)
                pad
            }
            .padding()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

private struct UnlockView: View {
    let lock: AppLock
    @Environment(\.lockTheme) private var theme
    @State private var attempt = 0
    @State private var message: String?

    var body: some View {
        let method = lock.method ?? .passcode
        EntryLayout {
            Image(systemName: "lock.fill").font(.title).foregroundStyle(theme.text)
            Text(lock.configuration.text.unlock(method, confirming: lock.state == .confirming))
                .font(theme.titleFont).foregroundStyle(theme.text)
            if let message, lock.secondsToWait == 0 {
                Text(message).foregroundStyle(theme.error)
            }
            if let kind = lock.biometricKind {
                Button(lock.configuration.text.useBiometrics(kind.name), systemImage: kind.symbol) {
                    Task { await lock.useBiometrics() }
                }
            }
            if lock.canCancelSetup {
                Button(lock.configuration.text.cancel) { lock.cancelSetup() }
            }
        } pad: {
            if lock.secondsToWait > 0 {
                WaitMessage(seconds: lock.secondsToWait, text: lock.configuration.text)
            } else {
                SecretPad(
                    method: method,
                    lengths: lock.secretLength...lock.secretLength,
                    configuration: lock.configuration,
                    optionalTheme: nil,
                    onComplete: submit
                )
                .id(attempt)
                .disabled(lock.isChecking)
            }
        }
        .task(id: lock.secondsToWait > 0) {
            while lock.secondsToWait > 0, !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                lock.refreshWait()
            }
        }
    }

    private func submit(_ symbols: [Int]) {
        Task {
            let result = await lock.submit(symbols)
            message = result == .wrong ? lock.configuration.text.wrong : nil
            attempt += 1
            if let message { AccessibilityNotification.Announcement(message).post() }
        }
    }
}

private struct SetupView: View {
    let lock: AppLock
    @Environment(\.lockTheme) private var theme
    @State private var method: UnlockMethod?
    private var text: LockText { lock.configuration.text }
    @State private var first: [Int]?
    @State private var attempt = 0
    @State private var message: String?

    init(lock: AppLock) {
        self.lock = lock
        let methods = lock.configuration.methods
        _method = State(initialValue: methods.count == 1 ? methods[0] : nil)
    }

    var body: some View {
        if let method {
            entry(for: method)
        } else {
            choice
        }
    }

    private var choice: some View {
        ScrollView {
            VStack(spacing: 16) {
                Image(systemName: "lock.shield").font(.largeTitle).foregroundStyle(theme.text)
                Text(text.chooseMethod).font(theme.titleFont).foregroundStyle(theme.text)
                if lock.configuration.usesBiometrics {
                    Text(text.biometricsFallback).foregroundStyle(theme.secondaryText)
                }
                ForEach(lock.configuration.methods, id: \.self) { option in
                    Button { method = option } label: {
                        HStack(spacing: 16) {
                            Image(systemName: option.image).font(.title2).frame(width: 36)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(text.name(option)).fontWeight(.semibold)
                                Text(option.explanation(lock.configuration))
                                    .font(theme.captionFont).foregroundStyle(theme.secondaryText)
                            }
                            Spacer(minLength: 0)
                        }
                        .foregroundStyle(theme.text)
                        .padding()
                        .background(theme.surface, in: .rect(cornerRadius: 14))
                    }
                    .buttonStyle(.plain)
                }
                if lock.canCancelSetup {
                    Button(lock.configuration.text.cancel) { lock.cancelSetup() }
                }
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: 480)
            .padding()
            .frame(maxWidth: .infinity)
        }
    }

    private func entry(for method: UnlockMethod) -> some View {
        EntryLayout {
            Text(title(for: method)).font(theme.titleFont).foregroundStyle(theme.text)
            if let message { Text(message).foregroundStyle(theme.error) }
            if lock.configuration.methods.count > 1 || lock.canCancelSetup {
                Button(text.back) { goBack() }
            }
        } pad: {
            SecretPad(
                method: method,
                lengths: first.map { $0.count...$0.count }
                    ?? lock.configuration.lengths(for: method),
                configuration: lock.configuration,
                optionalTheme: nil
            ) { didEnter($0, method: method) }
                .id(attempt)
                .disabled(lock.isChecking)
        }
    }

    private func title(for method: UnlockMethod) -> String {
        switch (method, first == nil) {
        case (.passcode, true): text.createPasscode
        case (.passcode, false): text.repeatPasscode
        case (.colors, true): text.createColors(lock.configuration.colorsLength)
        case (.colors, false): text.repeatColors
        case (.maze, true): text.createMaze(lock.configuration.mazeLength)
        case (.maze, false): text.repeatMaze
        }
    }

    private func goBack() {
        first = nil
        message = nil
        attempt += 1
        if lock.configuration.methods.count > 1 { method = nil } else { lock.cancelSetup() }
    }

    private func didEnter(_ symbols: [Int], method: UnlockMethod) {
        message = nil
        if let expected = first {
            if symbols == expected {
                Task {
                    if await !lock.save(symbols, method: method) { restart(text.saveFailed) }
                }
                return
            }
            restart(text.mismatch)
        } else if method.isTooEasy(symbols) {
            restart(text.tooEasy)
        } else {
            first = symbols
            attempt += 1
        }
    }

    private func restart(_ reason: String) {
        first = nil
        message = reason
        attempt += 1
        AccessibilityNotification.Announcement(reason).post()
    }
}
#endif
