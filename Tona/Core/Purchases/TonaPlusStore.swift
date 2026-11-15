// Kopierad (utdrag) från Misoki: Misoki/Core/Purchases/MisokiPlusStore.swift @ 2c4107c7
import Foundation
import Observation
import os
import StoreKit

/// Tona Plus is the subscription Tona's sound needs. There is no free tier:
/// both plans start with a free trial (an introductory offer set up in App
/// Store Connect, which StoreKit applies at purchase), and free access is
/// given with App Store offer codes, which unlock the same subscription and
/// therefore show up in `Transaction.currentEntitlements` like a normal
/// purchase. StoreKit 2 only, no third-party SDK.
///
/// The product IDs must match App Store Connect exactly (subscription group
/// "Tona Plus").
enum TonaPlusProduct {
    static let monthly = "com.enovira.tona.plus.monthly"
    static let yearly = "com.enovira.tona.plus.yearly"
    /// Display order: the yearly plan first.
    static let all = [yearly, monthly]
}

/// Pure rules, kept apart from StoreKit so they can be unit tested.
enum TonaPlusRules {
    /// Launch argument that skips the paywall. Honoured only in Debug and
    /// sandbox (TestFlight, Xcode) builds, never in an App Store build, so UI
    /// tests and screenshots can reach the app without a purchase.
    static let unlockArgument = "-TonaPlusUnlocked"

    static func bypassAllowed(arguments: [String], sandboxOrDebug: Bool) -> Bool {
        sandboxOrDebug && arguments.contains(unlockArgument)
    }

    /// Whether one verified transaction from `Transaction.currentEntitlements`
    /// gives access. StoreKit already leaves expired subscriptions out of
    /// that sequence and keeps one in Billing Grace Period in it, so the
    /// expiration date is not checked again here: a subscriber whose renewal
    /// Apple is retrying keeps listening. A refunded or revoked purchase
    /// never unlocks.
    static func grantsAccess(productID: String, revocationDate: Date?) -> Bool {
        guard revocationDate == nil else { return false }
        return TonaPlusProduct.all.contains(productID)
    }

    /// Whole percent saved by paying for a year instead of twelve months,
    /// rounded down so the app never promises more than the real saving.
    /// nil when the yearly plan is not cheaper.
    static func yearlySavingPercent(monthly: Decimal, yearly: Decimal) -> Int? {
        guard monthly > 0, yearly > 0 else { return nil }
        let twelveMonths = monthly * 12
        guard yearly < twelveMonths else { return nil }
        var share = (twelveMonths - yearly) / twelveMonths * 100
        var rounded = Decimal()
        NSDecimalRound(&rounded, &share, 0, .down)
        let percent = NSDecimalNumber(decimal: rounded).intValue
        return percent > 0 ? percent : nil
    }

    /// The yearly price spread over twelve months, for "motsvarar … i månaden".
    static func monthlyEquivalent(yearly: Decimal) -> Decimal {
        yearly / 12
    }

    /// The plan Fortsätt buys: the one picked, else the monthly plan, else
    /// whichever plan loaded, so the button never does nothing when one of the
    /// two products is missing. nil only when no product loaded, and then the
    /// paywall shows its error and Försök igen.
    static func planToBuy(selected: String, loaded: [String]) -> String? {
        if loaded.contains(selected) { return selected }
        if loaded.contains(TonaPlusProduct.monthly) { return TonaPlusProduct.monthly }
        return loaded.first
    }

    /// What the person reads when `product.purchase()` throws; nil when they cancelled. Purchases turned off (Screen
    /// Time) and a store that does not sell Tona Plus are named rather than blamed on the connection. The error's
    /// type and code go to the log only. Both SDK enums can grow, hence `default`.
    static func purchaseFailureMessage(_ error: Error) -> String? {
        if let storeKit = error as? StoreKitError {
            switch storeKit {
            case .userCancelled: return nil
            case .networkError(_): return String(localized: "Köpet gick inte igenom. Kontrollera anslutningen och försök igen.")
            case .notAvailableInStorefront: return String(localized: "Tona Plus kan inte köpas i ditt lands App Store just nu.")
            default: break
            }
        }
        if let purchase = error as? Product.PurchaseError {
            switch purchase {
            case .purchaseNotAllowed:
                return String(localized: "Köp är avstängda på den här iPhonen. Kontrollera Skärmtid eller fråga den som hanterar kontot.")
            case .productUnavailable: return String(localized: "Tona Plus kan inte köpas i ditt lands App Store just nu.")
            default: break
            }
        }
        return String(localized: "Köpet gick inte igenom. Försök igen om en stund eller kontakta oss.")
    }
}

@MainActor
@Observable
final class TonaPlusStore {
    enum LoadState: Equatable { case idle, loading, loaded, failed }

    private(set) var products: [Product] = []
    private(set) var loadState: LoadState = .idle
    /// nil until the first entitlement check has finished, so a subscriber
    /// never sees the paywall flash at launch.
    private(set) var isSubscribed: Bool?
    /// The product being bought right now, for the spinner on its button.
    private(set) var purchasingID: String?
    private(set) var restoring = false
    /// A message for the person, in their language. Cleared when shown.
    var message: String?

    @ObservationIgnored private var updatesTask: Task<Void, Never>?
    @ObservationIgnored private let bypass: Bool

    init(arguments: [String] = ProcessInfo.processInfo.arguments,
         sandboxOrDebug: Bool = ListeningBuildFeatures.experimentsAvailable) {
        bypass = TonaPlusRules.bypassAllowed(arguments: arguments, sandboxOrDebug: sandboxOrDebug)
        // Renewals, refunds, Ask to Buy approvals and codes redeemed in the
        // App Store all arrive here, also while the app is open.
        updatesTask = Task { [weak self] in
            for await update in Transaction.updates {
                if case .verified(let transaction) = update {
                    await transaction.finish()
                }
                await self?.refreshEntitlement()
            }
        }
    }

    var monthly: Product? { products.first { $0.id == TonaPlusProduct.monthly } }
    var yearly: Product? { products.first { $0.id == TonaPlusProduct.yearly } }

    /// The product Fortsätt buys for the picked plan (`TonaPlusRules.planToBuy`).
    func product(toBuy selected: String) -> Product? {
        guard let id = TonaPlusRules.planToBuy(selected: selected, loaded: products.map(\.id)) else { return nil }
        return products.first { $0.id == id }
    }

    /// The paywall is shown only once we know there is no subscription.
    var needsPaywall: Bool { isSubscribed == false }

    /// Called at launch and whenever the app comes to the foreground.
    func refresh() async {
        await refreshEntitlement()
        if products.isEmpty, loadState != .loading {
            await loadProducts()
        }
    }

    func loadProducts() async {
        guard loadState != .loading else { return }
        loadState = .loading
        do {
            let loaded = try await Product.products(for: TonaPlusProduct.all)
            products = TonaPlusProduct.all.compactMap { id in loaded.first { $0.id == id } }
            loadState = products.isEmpty ? .failed : .loaded
        } catch {
            loadState = .failed
        }
    }

    func refreshEntitlement() async {
        if bypass {
            isSubscribed = true
            return
        }
        var active = false
        for await result in Transaction.currentEntitlements {
            // Unverified transactions never unlock the app.
            guard case .verified(let transaction) = result else { continue }
            if TonaPlusRules.grantsAccess(productID: transaction.productID,
                                          revocationDate: transaction.revocationDate) {
                active = true
            }
        }
        isSubscribed = active
    }

    func purchase(_ product: Product) async {
        guard purchasingID == nil else { return }
        purchasingID = product.id
        defer { purchasingID = nil }
        do {
            switch try await product.purchase() {
            case .success(let verification):
                if case .verified(let transaction) = verification {
                    await transaction.finish()
                } else {
                    message = String(localized: "Köpet kunde inte bekräftas. Försök igen eller kontakta oss.")
                }
                await refreshEntitlement()
            case .pending:
                message = String(localized: "Köpet väntar på godkännande, till exempel från en förälder. Tona låses upp så fort det är godkänt.")
            case .userCancelled:
                break
            @unknown default:
                break
            }
        } catch {
            message = TonaPlusRules.purchaseFailureMessage(error)
            Self.report(error, during: "purchase")
        }
    }

    /// The error's type and code in the device log, never account data.
    private static func report(_ error: Error, during step: String) {
        let code = (error as NSError).code
        let kind = String(describing: type(of: error))
        TonaLog.app.error("\(step, privacy: .public) failed: \(kind, privacy: .public) \(code, privacy: .public)")
    }

    /// Asks the App Store for this Apple Account's purchases. Shows a sign-in
    /// prompt when needed, so it only runs when the person taps the button.
    /// `announceSuccess` (Mer) also says when Plus is active; on the paywall,
    /// closing the paywall is the answer, and a message would show later in Mer.
    func restore(announceSuccess: Bool = false) async {
        guard !restoring else { return }
        restoring = true
        defer { restoring = false }
        do {
            try await AppStore.sync()
        } catch StoreKitError.userCancelled {
            return
        } catch {
            message = String(localized: "Det gick inte att nå App Store. Kontrollera anslutningen och försök igen.")
            Self.report(error, during: "restore")
            return
        }
        await refreshEntitlement()
        if isSubscribed != true {
            message = String(localized: "Vi hittade inget aktivt abonnemang på det här Apple-kontot.")
        } else if announceSuccess {
            message = String(localized: "Köpen är återställda. Tona Plus är aktivt.")
        }
    }

    /// After the system sheet for offer codes closes, whatever the result.
    func codeRedemptionFinished() async {
        await refreshEntitlement()
    }
}
