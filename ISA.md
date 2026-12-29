---
project: AIProofPasscodes
task: Reusable passcode lock that finger-movement inference cannot read
effort: E3
phase: complete
progress: 39/40
mode: algorithm
started: 2026-12-29
updated: 2026-12-29
---

## Problem

A standard keypad has a fixed, public layout. Anyone who recovers where a finger landed (a camera, a model tracking hand pose, smudges) recovers the passcode, even without seeing the screen.

## Vision

An app developer adds one modifier and their app is locked. A model that tracks every tap perfectly, over any number of unlocks, learns nothing about the digits.

## Out of Scope

- Defeating a camera that can read the screen itself. Digits must be visible to the user, so a shuffled keypad cannot hide them; Face ID / Touch ID is the answer there.
- Jailbroken or compromised devices, and encrypting the host app's data.
- Forcing the secret again after a new face or finger is enrolled.
- Alphanumeric passwords, and UI for platforms other than iOS.

## Constraints

- Swift package, no third-party dependencies, iOS 17+.
- Only Apple crypto (CommonCrypto, Security) and the system CSPRNG.
- Storage failures must fail closed.

## Goal

A Swift package whose keypad makes tap positions statistically independent of the passcode, wrapped in a one-modifier app lock with biometrics first, Keychain storage and persistent throttling; proven by a simulated attacker in tests and by driving a demo app in the simulator.

## Criteria

- [x] ISC-1: Every layout contains each digit 0-9 exactly once
- [x] ISC-2: Each digit is uniformly distributed over the ten positions
- [x] ISC-3: Default policy reshuffles after every keystroke
- [x] ISC-4: Attacker with perfect tap positions recovers 100% on a fixed keypad (control)
- [x] ISC-5: Same attacker stays at chance on the default policy after many sessions
- [x] ISC-6: Repeated digits are not detectable from positions on the default policy
- [x] ISC-7: Repeated digits are detectable under per-entry policy (documented tradeoff is real)
- [x] ISC-8: Delete removes the last digit
- [x] ISC-9: Entry reports completion at the configured length
- [x] ISC-10: Anti: the stored record contains the passcode in plain text
- [x] ISC-11: Two records for the same passcode differ (random salt)
- [x] ISC-12: Correct passcode unlocks
- [x] ISC-13: Wrong passcode does not unlock
- [x] ISC-14: Failures are persisted before the comparison runs
- [x] ISC-15: Throttling starts after five failures
- [x] ISC-16: Throttling survives relaunch
- [x] ISC-17: Throttling survives reboot
- [x] ISC-18: Anti: the correct passcode is accepted while throttled
- [x] ISC-19: Success resets the failure count
- [x] ISC-20: Anti: unreadable storage opens the app
- [x] ISC-21: Trivial passcodes are rejected at setup
- [x] ISC-22: Mismatched confirmation does not save
- [x] ISC-23: Biometric success unlocks
- [x] ISC-24: Biometrics are offered once per lock (no prompt loop)
- [x] ISC-25: Missing NSFaceIDUsageDescription disables biometrics rather than crashing
- [x] ISC-26: Backgrounding locks the app
- [x] ISC-27: Grace period is honoured
- [x] ISC-28: Lock covers sheets the host app has open
- [x] ISC-29: Keypad labels visibly move after each key in the demo app
- [x] ISC-30: Passcode persists in the real Keychain across relaunch
- [DEFERRED-VERIFY] ISC-31: Keypad is hidden while the screen is captured
- [x] ISC-32: Demo integrates using the public API only
- [x] ISC-33: README states what the component does not protect against
- [x] ISC-34: Passcode length is set by the app, and saved passcodes keep their length
- [x] ISC-35: Colors are 6 picks from 9, and order matters
- [x] ISC-36: Maze routes shorter than 4 stops are rejected
- [x] ISC-37: Maze lines and stops do not depend on which flags were chosen
- [x] ISC-38: Picked colors are shown above the pad
- [x] ISC-39: Fonts, colors, tints and symbols can be replaced by the app
- [x] ISC-40: Anti: the locked app can be read through accessibility

## Test Strategy

| isc | type | check | tool |
|---|---|---|---|
| 1-25, 27 | unit / simulation | Swift Testing suite passes | `swift test` |
| 12, 26, 28-30 | live | drive the demo app | iOS Simulator |
| 31 | live | needs a real capture session | physical device |
| 32-33 | inspection | read demo and README | Read |

## Features

| name | satisfies | depends_on | parallelizable |
|---|---|---|---|
| Scrambled keypad core | 1-9 | - | yes |
| Vault (hash, Keychain, throttle) | 10-20 | - | yes |
| Lock state and biometrics | 12-27 | both above | no |
| Lock window UI | 26-31 | lock state | no |
| Demo app and README | 29-33 | UI | no |

## Decisions

- 2026-12-29: Reshuffle per keystroke by default. One shuffle per entry leaks which digits repeat.
- 2026-12-29: Layouts are drawn uniformly, with no "avoid the same position" rule. Any such rule would correlate consecutive taps.
- 2026-12-29: Lock UI lives in its own UIWindow. A SwiftUI overlay does not cover sheets.
- 2026-12-29: Throttle uses the monotonic clock, not the date, so changing the device clock does not skip a wait.
- 2026-12-29: Delegation floor not met. Forge needs the `codex` CLI, which is not installed; the work is one small package.
- 2026-12-29: Advisor was attempted once and did not run (`timeout` is missing on macOS). No second opinion was obtained.
- 2026-12-29: refined: four methods (biometrics, passcode, colors, maze) share one vault, throttle and window.
- 2026-12-29: Single-flag mazes and unordered colors were dropped. They allow 7 and 126 secrets.
- 2026-12-29: Picked colors are visible by default, as requested. `showsPickedColors = false` turns this off.
- 2026-12-29: The lock window is one level above normal, not above alerts, so its theme controls the status bar.
- 2026-12-29: `SecretPad` is public for apps that already have a lock. It only collects input; `.appLock` stays the full solution.
- 2026-12-29: refined: the try limit, the texts and the recording check moved into reach of the bare pad (`AttemptLimiter`, `LockText`), so apps don't have to rebuild them.

## Changelog

- 2026-12-29
  - conjectured: SwiftUI's `accessibilityHidden` hides the locked app from VoiceOver
  - refuted by: UI test found "Savings goal" in the accessibility tree while locked
  - learned: it does not reach UIKit-backed lists, so the app's windows must be hidden with `accessibilityElementsHidden`
  - criterion now: ISC-40

## Verification

- ISC-1 to 25, 27, 34 to 37: `swift test`, 30 tests in 3 suites passed
- ISC-12, 13, 15, 16, 21, 22, 26, 28 to 30, 34 to 36, 40: 5 UI tests passed on an iPhone 17 simulator, iOS 27
- ISC-23: Face ID match unlocked and mismatch stayed locked in the simulator
- ISC-38, 39: simulator screenshots of the color pad and a custom theme
- ISC-31: compiles against `isSceneCaptured`; needs a screen recording on a real iPhone
- ISC-32, 33: Demo imports the module without `@testable`; README section "What it does not protect against"
