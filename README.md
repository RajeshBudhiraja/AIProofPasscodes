# AIProofPasscodes

![iOS 17+](https://img.shields.io/badge/iOS-17%2B-blue) ![Swift 6](https://img.shields.io/badge/Swift-6-orange) ![Swift Package Manager](https://img.shields.io/badge/SwiftPM-compatible-brightgreen) ![License: MIT](https://img.shields.io/badge/license-MIT-lightgrey)

An app lock for SwiftUI whose secret cannot be worked out from how your fingers move.

| Choose a method | Colors | Maze route | Passcode, custom theme |
|:---:|:---:|:---:|:---:|
| ![Setup screen listing passcode, colors and maze route](docs/setup.png) | ![Nine colored keys with three picks shown above them](docs/colors.png) | ![A maze with seven flags](docs/maze.png) | ![A dark themed keypad with digits in random order](docs/themed.png) |

- [Apps using this](#apps-using-this)
- [Why](#why)
- [Features](#features)
- [Install](#install)
- [Quick start](#quick-start)
- [Settings](#settings)
- [Theming](#theming)
- [Text and translation](#text-and-translation)
- [Using only the pad](#using-only-the-pad)
- [What it does not protect against](#what-it-does-not-protect-against)
- [How it works](#how-it-works)
- [Contributing](#contributing)

## Apps using this

### [SwipeVault](https://apps.apple.com/app/id6805652711)

A photo cleaner with a private vault for photos, files and emails. People unlock it with a PIN, four colors or a four-flag maze route. SwipeVault keeps its own lock and uses [only the pad](#using-only-the-pad), with its own fonts and colors. Coming in the next update.

| PIN | Colors | Maze route |
|:---:|:---:|:---:|
| ![SwipeVault's keypad with digits in random order](docs/swipevault-pin.png) | ![SwipeVault's color pad with two of four colors picked](docs/swipevault-colors.png) | ![SwipeVault's maze with seven flags](docs/swipevault-maze.png) |

[Download SwipeVault on the App Store](https://apps.apple.com/app/id6805652711)

Using it in your app? Open a pull request to add it here.

## Why

A normal keypad never changes. Anyone who can track where a finger lands, including an AI model watching a video, can read the passcode without ever seeing the screen.

Here the keys, colors, flags and maze change after every pick, so a finger's position says nothing about the secret.

## Features

- **Four ways to unlock.** Face ID or Touch ID first, then a passcode, a color sequence or a maze route.
- **One modifier to add it.** It covers the whole app, including sheets and the app switcher.
- **Slows down guessing.** After five wrong tries, users wait 30 seconds, then 1, 5, 15 and 60 minutes. You can change both.
- **Configurable.** Set the lengths, limits, fonts, colors, symbols, sizes and every text.
- **No dependencies.** Only Apple frameworks.

| Method | Secret | Possible secrets |
|---|---|---|
| Passcode | 4 to 12 digits, 6 by default | 1,000,000 at 6 digits |
| Colors | 4 to 8 picks from 9 colors, in order, 6 by default | 531,441 at 6 picks, 6,561 at 4 |
| Maze route | 4 to 8 stops at 7 flags, in order | 2,401 at 4 stops, 16,807 at 5 |

## Install

Requires iOS 17 or later and Xcode 16 or later.

In Xcode, choose **File > Add Package Dependencies** and enter:

```
https://github.com/RajeshBudhiraja/AIProofPasscodes
```

Or add it to `Package.swift`:

```swift
dependencies: [
    .package(url: "https://github.com/RajeshBudhiraja/AIProofPasscodes", branch: "main"),
]
```

Then add `NSFaceIDUsageDescription` to your app's Info.plist. Without it, Face ID is skipped.

## Quick start

```swift
import AIProofPasscodes
import SwiftUI

@main
struct MyApp: App {
    @State private var lock = AppLock()

    var body: some Scene {
        WindowGroup {
            ContentView().appLock(lock)
        }
    }
}
```

On first launch, users choose a method and set their secret. After that, the app locks whenever it goes to the background.

## Settings

```swift
var configuration = AppLock.Configuration(methods: [.passcode, .colors], passcodeLength: 4)
configuration.relockAfter = 60
let lock = AppLock(configuration: configuration)
```

| Setting | Default | What it does |
|---|---|---|
| `methods` | all three | Methods users can choose from. With one, the choice is skipped |
| `passcodeLength` | `6` | Digits in a new passcode, 4 to 12. Saved passcodes keep their length |
| `colorsLength` | `6` | Colors in a new secret, 4 to 8 |
| `mazeLength` | `4...8` | Flags in a new route, within 4 to 8. `4...4` asks for exactly 4 |
| `attemptLimit` | 5 tries, then 30 s to 60 min | Wrong tries before a wait, and how long each wait is |
| `usesBiometrics` | `true` | Offers Face ID or Touch ID first |
| `isRequired` | `true` | When `false`, the app stays open until you call `startSetup()` |
| `relockAfter` | `0` | Seconds the app may spend in the background before it locks |
| `showsPickedColors` | `true` | Shows the colors picked so far. When `false`, shows dots |
| `shuffle` | `.everyTap` | `.everyAttempt` is faster to use but shows an observer which symbols repeat |
| `hidesWhileRecorded` | `true` | Hides the pads while the screen is recorded or mirrored |
| `text` | English | [Every text](#text-and-translation) shown or spoken |
| `keychainService` | bundle ID | Where the secret is stored in the Keychain |

Change the limit on wrong tries, for example to three tries and then one minute every time:

```swift
configuration.attemptLimit = AttemptLimit(freeTries: 3, waits: [60])
```

`AttemptLimit.none` turns it off. Short secrets can then be guessed by trying them all.

Control the lock from your own settings screen:

| Call | What it does |
|---|---|
| `lock.lock()` | Locks now |
| `lock.startSetup()` | Sets or changes the secret. Asks for the current one first |
| `lock.startTurningOff()` | Turns an optional lock off. Asks for the current secret first |
| `try lock.reset()` | Deletes the secret **without asking**. Use it only for "forgot passcode", after checking who the user is another way |

## Theming

```swift
var theme = LockTheme()
theme.tint = .mint
theme.background = .black
theme.colorScheme = .dark
theme.titleFont = .system(.title, design: .serif)
theme.keyFont = .custom("Avenir Next", size: 34)
theme.colors[0] = LockSymbol(name: "Cherry", systemImage: "circle.fill", color: .red)

ContentView().appLock(lock, theme: theme)
```

`theme.colors` needs exactly 9 entries and `theme.flags` needs 7. Secrets are saved by position in these lists, so once your app has users, restyle entries in place and don't reorder them. Give each entry its own shape so that people who can't tell the colors apart can still use them.

`theme.onTint` is the text on buttons filled with `tint`. It is white by default, so set a dark color if your tint is light.

`theme.keySize` and `theme.mazeMaxWidth` set how big the pads are.

## Text and translation

Everything the lock shows or speaks is in `LockText`, in English by default. Change what you need:

```swift
var text = LockText()
text.unlockPasscode = String(localized: "Enter your PIN")
text.wait = { seconds in String(localized: "Try again in \(seconds) seconds") }
configuration.text = text
```

The names VoiceOver uses for colors and flags are in `theme.colors` and `theme.flags`.

## Using only the pad

If your app already has a lock, such as a PIN for a private folder, keep it and replace only its keypad:

```swift
let limiter = AttemptLimiter(keychainService: "com.example.app.folder-pin")

SecretPad(method: .passcode, lengths: 4...4, limiter: limiter, theme: theme) { digits in
    // [Int], for example [1, 2, 3, 4]
    guard limiter.beginTry() else { return }
    if myLock.unlock(with: digits) {
        limiter.succeeded()
    } else {
        attempt += 1
    }
}
.id(attempt)  // a new id starts the pad again
```

The limiter counts wrong tries in the Keychain, and the pad shows a countdown while users have to wait. Without a limiter, tries are unlimited. The pad also hides itself while the screen is recorded.

Saving and checking the secret is up to your app. If a second secret opens a decoy, call `limiter.undoTry()` for it instead of `succeeded()`, so that it can't be used to clear the count.

## What it does not protect against

- **A camera that can read the screen.** You have to see the symbols to pick them, so a camera that sees them too can follow along. Colors are easier to read from a distance than digits. Face ID is the answer here, because nothing is entered.
- **A jailbroken or compromised device.** The lock controls what the app shows. It does not encrypt your app's data.
- **Someone whose face or finger is enrolled on the device.** Adding a new face or finger does not currently force the secret to be entered again.

The claims about finger movement are tested against a simulated attacker who sees every position perfectly, in [AttackerTests.swift](Tests/AIProofPasscodesTests/AttackerTests.swift). They have not been tested against a real hand-tracking model, and the package has not had an independent security review.

## How it works

- **Layouts** are drawn uniformly with the system's secure random number generator.
- **The secret** is stored as a salted PBKDF2-HMAC-SHA256 hash (600,000 rounds) in the Keychain, on this device only.
- **Each try** is counted before it is checked, and waits use time since boot. Force-quitting, restarting or changing the clock does not help.
- **The lock** has its own window, so it covers sheets and hides the app from VoiceOver.
- **Screen recording and mirroring** block entry until they stop.
- **If the Keychain can't be read,** the app stays locked.

Good to know:

- The Keychain survives deleting an app, so a reinstalled app asks for the old secret.
- VoiceOver users pick maze flags by activating them instead of drawing. VoiceOver speaks each symbol aloud, so headphones are a good idea.

## Contributing

Issues and pull requests are welcome. Tests against real hand-tracking models would help most.

Run the unit tests and the simulated attacker:

```sh
swift test
```

The demo app and its UI tests use [XcodeGen](https://github.com/yonaskolb/XcodeGen):

```sh
cd Demo && xcodegen && open AIProofPasscodesDemo.xcodeproj
```

If you find a security problem, please report it privately through the repository's Security tab instead of opening an issue.

## License

MIT. See [LICENSE](LICENSE).
