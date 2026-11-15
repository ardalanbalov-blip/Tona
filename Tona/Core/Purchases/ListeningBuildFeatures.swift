// Kopierad från Misoki: Misoki/Core/Audio/ListeningBuildFeatures.swift @ 2c4107c7
import Foundation
import StoreKit

/// Whether this is a Debug or sandbox (TestFlight, Xcode) build: the only builds where
/// `TonaPlusRules.unlockArgument` is honoured. Call `resolveEnvironment()` once at launch.
enum ListeningBuildFeatures {
    static var experimentsAvailable: Bool {
        #if DEBUG
        return true
        #else
        return decide(signedSandbox: signed.value, receiptName: Bundle.main.appStoreReceiptURL?.lastPathComponent)
        #endif
    }

    /// TestFlight (sandbox) or not: Apple's signed answer once `resolveEnvironment` has it, else the receipt's file
    /// name (appStoreReceiptURL is deprecated since iOS 18 but still works and fails closed). A verified
    /// production answer wins over the receipt, so an App Store build never skips the paywall.
    static func decide(signedSandbox: Bool?, receiptName: String?) -> Bool {
        signedSandbox ?? (receiptName == "sandboxReceipt")
    }

    /// Reads the signed app transaction once (no sign-in prompt; `refresh()` is never called). Only a verified
    /// `.sandbox` counts: `.xcode` (a Release build run from Xcode) and any error keep the receipt's answer.
    static func resolveEnvironment() async {
        guard let result = try? await AppTransaction.shared, case .verified(let transaction) = result else { return }
        switch transaction.environment {
        case .sandbox: signed.set(true)
        case .production: signed.set(false)
        default: break
        }
    }

    /// The signed answer, read from any thread (view bodies, the store's init).
    private static let signed = SignedEnvironment()

    private final class SignedEnvironment: @unchecked Sendable {
        private let lock = NSLock()
        private var sandbox: Bool?

        var value: Bool? {
            lock.lock(); defer { lock.unlock() }
            return sandbox
        }

        func set(_ sandbox: Bool) {
            lock.lock(); defer { lock.unlock() }
            self.sandbox = sandbox
        }
    }
}
