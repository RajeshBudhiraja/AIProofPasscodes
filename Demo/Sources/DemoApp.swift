import AIProofPasscodes
import SwiftUI

@main
struct DemoApp: App {
    @State private var lock: AppLock

    init() {
        var configuration = AppLock.Configuration()
        #if DEBUG
        // Launch options for UI tests: `-pinLength 4`, `-themed` and `-resetLock`.
        let pinLength = UserDefaults.standard.integer(forKey: "pinLength")
        if pinLength > 0 { configuration.passcodeLength = pinLength }
        #endif
        let lock = AppLock(configuration: configuration)
        #if DEBUG
        if CommandLine.arguments.contains("-resetLock") { try? lock.reset() }
        #endif
        _lock = State(initialValue: lock)
    }

    var body: some Scene {
        WindowGroup {
            ContentView(lock: lock).appLock(lock, theme: theme)
        }
    }

    private var theme: LockTheme {
        var theme = LockTheme()
        #if DEBUG
        if CommandLine.arguments.contains("-themed") {
            theme.colorScheme = .dark
            theme.background = Color(red: 0.09, green: 0.07, blue: 0.16)
            theme.surface = Color(red: 0.19, green: 0.15, blue: 0.32)
            theme.tint = .mint
            theme.titleFont = .system(.title, design: .serif, weight: .bold)
            theme.keyFont = .system(size: 34, weight: .light, design: .serif)
        }
        #endif
        return theme
    }
}

struct ContentView: View {
    let lock: AppLock
    @State private var showsSheet = false

    var body: some View {
        NavigationStack {
            List {
                Section("Private notes") {
                    Text("Savings goal")
                    Text("Doctor on Thursday")
                }
                Section {
                    Button("Open a sheet") { showsSheet = true }
                    Button("Change unlock method") { lock.startSetup() }
                    Button("Lock now") { lock.lock() }
                }
            }
            .navigationTitle("Lock Demo")
            .sheet(isPresented: $showsSheet) {
                VStack(spacing: 20) {
                    Text("Secret sheet")
                    Button("Lock now") { lock.lock() }
                }
            }
        }
    }
}
