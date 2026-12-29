import CommonCrypto
import Foundation

/// What is stored. Never contains the secret itself.
struct SecretRecord: Codable, Equatable {
    var method: UnlockMethod
    var length: Int
    var salt: Data
    var hash: Data
    var iterations: Int
    var failures = 0
    var lastFailure: TimeInterval = 0

    var attempts: FailedAttempts {
        get { FailedAttempts(failures: failures, lastFailure: lastFailure) }
        set { (failures, lastFailure) = (newValue.failures, newValue.lastFailure) }
    }
}

enum VerifyResult: Equatable {
    case match
    case mismatch
    case mustWait(seconds: Int)
}

/// Creates and checks the stored secret, and slows down guessing.
struct SecretVault: Sendable {
    let storage: any SecretStorage
    var limit = AttemptLimit()
    var iterations = 600_000
    var uptime = Uptime.now

    func record() throws -> SecretRecord? {
        try storage.load().map { try JSONDecoder().decode(SecretRecord.self, from: $0) }
    }

    func create(_ symbols: [Int], method: UnlockMethod) async throws {
        let salt = Data((0..<16).map { _ in UInt8.random(in: .min ... .max) })
        let hash = try await Self.hash(symbols, method: method, salt: salt, iterations: iterations)
        try save(SecretRecord(method: method, length: symbols.count, salt: salt, hash: hash, iterations: iterations))
    }

    func verify(_ symbols: [Int]) async throws -> VerifyResult {
        let wait = try secondsToWait()
        if wait > 0 { return .mustWait(seconds: wait) }
        guard var record = try record() else { return .mismatch }

        // Count the attempt before checking it, so killing the app cannot hide a wrong guess.
        record.failures += 1
        record.lastFailure = uptime()
        try save(record)

        let hash = try await Self.hash(symbols, method: record.method, salt: record.salt, iterations: record.iterations)
        guard Self.constantTimeEqual(hash, record.hash) else { return .mismatch }
        record.failures = 0
        try save(record)
        return .match
    }

    /// Whole seconds until the next attempt is allowed.
    func secondsToWait() throws -> Int {
        guard var record = try record() else { return 0 }
        let saved = record
        let seconds = record.attempts.secondsToWait(limit, now: uptime())
        if record != saved { try save(record) }
        return seconds
    }

    private func save(_ record: SecretRecord) throws {
        try storage.save(JSONEncoder().encode(record))
    }

    static func constantTimeEqual(_ a: Data, _ b: Data) -> Bool {
        a.count == b.count && zip(a, b).reduce(0) { $0 | ($1.0 ^ $1.1) } == 0
    }

    /// PBKDF2-HMAC-SHA256, off the main thread because it is slow on purpose.
    private static func hash(_ symbols: [Int], method: UnlockMethod, salt: Data, iterations: Int) async throws -> Data {
        try await Task.detached(priority: .userInitiated) {
            let password = "\(method.rawValue):" + symbols.map(String.init).joined(separator: ",")
            var output = [UInt8](repeating: 0, count: 32)
            let status = CCKeyDerivationPBKDF(
                CCPBKDFAlgorithm(kCCPBKDF2), password, password.utf8.count,
                [UInt8](salt), salt.count,
                CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), UInt32(iterations),
                &output, output.count
            )
            guard status == kCCSuccess else { throw KeychainError(status: status) }
            return Data(output)
        }.value
    }
}
