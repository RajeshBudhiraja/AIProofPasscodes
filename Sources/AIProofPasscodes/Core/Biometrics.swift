import Foundation
import LocalAuthentication

/// Face ID, Touch ID or Optic ID.
struct Biometrics: Sendable {
    enum Kind: Sendable {
        case faceID, touchID, opticID

        var name: String {
            switch self {
            case .faceID: "Face ID"
            case .touchID: "Touch ID"
            case .opticID: "Optic ID"
            }
        }

        var symbol: String {
            switch self {
            case .faceID: "faceid"
            case .touchID: "touchid"
            case .opticID: "opticid"
            }
        }
    }

    /// Nil when biometrics cannot be used right now.
    var available: @Sendable () -> Kind?
    /// Receives the reason to show.
    var authenticate: @Sendable (String) async -> Bool

    static let none = Biometrics(available: { nil }, authenticate: { _ in false })

    static let device = Biometrics(
        available: {
            let context = LAContext()
            guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil) else { return nil }
            switch context.biometryType {
            case .faceID:
                // iOS terminates apps that use Face ID without this Info.plist entry.
                return Bundle.main.object(forInfoDictionaryKey: "NSFaceIDUsageDescription") == nil ? nil : .faceID
            case .touchID: return .touchID
            case .opticID: return .opticID
            default: return nil
            }
        },
        authenticate: { reason in
            let context = LAContext()
            context.localizedFallbackTitle = ""
            return (try? await context.evaluatePolicy(
                .deviceOwnerAuthenticationWithBiometrics, localizedReason: reason
            )) ?? false
        }
    )
}
