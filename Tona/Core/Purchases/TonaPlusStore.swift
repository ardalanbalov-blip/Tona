// Kopierad (utdrag) från Misoki: Misoki/Core/Purchases/MisokiPlusStore.swift @ 2c4107c7
import Foundation
import Observation
import os
import StoreKit

/// Tona Plus is the subscription Tona's sound needs. There is no free tier:
/// both plans can start with a free trial (an introductory offer set up in App
/// Store Connect, which StoreKit applies at purchase; its length comes from
/// StoreKit and is shown only while this Apple Account can still get it), and
/// free access is given with App Store offer codes, which unlock the same
/// subscription and therefore show up in `Transaction.currentEntitlements`
/// like a normal purchase. StoreKit 2 only, no third-party SDK.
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

    // MARK: Free trial

    /// The plan's free trial as App Store Connect set it up (its introductory
    /// offer, when that offer is free); nil when the plan has none or the offer
    /// costs something. Whether this Apple Account can still get it is
    /// `TonaPlusStore.trialEligible`, a separate question.
    static func freeTrialPeriod(_ product: Product) -> Product.SubscriptionPeriod? {
        guard let offer = product.subscription?.introductoryOffer, offer.paymentMode == .freeTrial else { return nil }
        return offer.period
    }

    /// The trial's length in words, in the language Tona's texts are shown
    /// in, from StoreKit's period. Tona never names a length of its own.
    static func trialLength(_ period: Product.SubscriptionPeriod) -> String? {
        trialLength(value: period.value, unit: period.unit)
    }

    /// `trialLength(_:)` for a value and a unit, in the language Tona's texts
    /// are shown in (`appLocale`). nil for zero or a negative value.
    static func trialLength(value: Int, unit: Product.SubscriptionPeriod.Unit) -> String? {
        trialLength(value: value, unit: unit, locale: appLocale)
    }

    /// The testable core: the length in `locale`'s language. Whole units only,
    /// as StoreKit gives them (days, weeks, months, years). nil for zero or a
    /// negative value, a unit StoreKit adds later, or an empty result.
    static func trialLength(value: Int, unit: Product.SubscriptionPeriod.Unit, locale: Locale) -> String? {
        guard value > 0 else { return nil }
        var parts = DateComponents()
        switch unit {
        case .day: parts.day = value
        case .week: parts.weekOfMonth = value
        case .month: parts.month = value
        case .year: parts.year = value
        @unknown default: return nil
        }
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = locale
        let formatter = DateComponentsFormatter()
        formatter.calendar = calendar
        formatter.unitsStyle = .full
        formatter.allowedUnits = [.day, .weekOfMonth, .month, .year]
        guard let text = formatter.string(from: parts), !text.isEmpty else { return nil }
        return text
    }

    /// The language Tona's texts are shown in (the bundle's chosen
    /// localization, which follows Mer › Språk), so a trial length reads in
    /// the same language as the sentence around it.
    static var appLocale: Locale {
        Locale(identifier: Bundle.main.preferredLocalizations.first ?? "sv")
    }
}

@MainActor
@Observable
final class TonaPlusStore {
    enum LoadState: Equatable { case idle, loading, loaded, failed }

    /// The app's one store: `TonaApp` injects it, and `AccessGate` brings it
    /// up to date when Siri or a control finds Tona Plus before the app has
    /// seen it (previews and tests make their own).
    static let shared = TonaPlusStore()

    private(set) var products: [Product] = []
    private(set) var loadState: LoadState = .idle
    /// nil until the first entitlement check has finished, so a subscriber
    /// never sees the paywall flash at launch.
    private(set) var isSubscribed: Bool?
    /// The product being bought right now, for the spinner on its button.
    private(set) var purchasingID: String?
    private(set) var restoring = false
    /// A purchase waits for approval (Ask to Buy). Cleared by the next purchase
    /// and when Tona Plus becomes active. StoreKit sends nothing when a request
    /// is declined or runs out, so it can stay set after that: the paywall's
    /// line says what happens if the purchase is approved, never that it waits.
    private(set) var purchasePending = false
    /// False until StoreKit says this Apple Account can still get the free
    /// trial (the introductory offer, once per subscription group); false
    /// hides every trial promise. Refreshed in `refresh()` and at the end of a
    /// successful `loadProducts()`, false again when the products fail to load
    /// and while Tona Plus is active (a trial just bought is used up), so a
    /// paywall that comes back after a refund shows no trial until StoreKit
    /// has been asked again (its `.task` refresh).
    private(set) var trialEligible = false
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
            for await update in StoreKit.Transaction.updates {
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

    /// Called at launch and whenever the app comes to the foreground. The
    /// trial eligibility is asked again each time: someone whose trial or
    /// subscription has ended can no longer get the trial.
    func refresh() async {
        await refreshEntitlement()
        if products.isEmpty, loadState != .loading {
            // A successful load also refreshes the trial eligibility.
            await loadProducts()
        } else {
            await refreshTrialEligibility()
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
        if loadState == .loaded {
            // Försök igen comes here without refresh().
            await refreshTrialEligibility()
        } else {
            trialEligible = false
        }
    }

    /// Asks StoreKit whether this Apple Account can still get the free trial.
    /// The introductory offer counts once per subscription group, so the
    /// group of the first loaded plan answers for both plans. Without loaded
    /// products the answer is false, so the paywall never promises a trial
    /// StoreKit would not give. While Tona Plus is active it is false without
    /// asking: the paywall is not shown then, and when it comes back (a
    /// refund, an expiry) its own refresh asks again.
    func refreshTrialEligibility() async {
        guard isSubscribed != true,
              let subscription = products.first(where: { $0.subscription != nil })?.subscription else {
            trialEligible = false
            return
        }
        trialEligible = await subscription.isEligibleForIntroOffer
    }

    func refreshEntitlement() async {
        if bypass {
            isSubscribed = true
            purchasePending = false
            trialEligible = false
            return
        }
        let active = await Self.hasVerifiedEntitlement()
        isSubscribed = active
        if active {
            purchasePending = false
            trialEligible = false
        }
    }

    /// Whether this Apple Account has Tona Plus now, for code that runs without
    /// a store or a screen (an intent can start the app in the background with
    /// no scene, so RootView's lock never runs there): the unlock argument in a
    /// Debug or sandbox build (`TonaPlusRules.bypassAllowed`, as the store's
    /// init decides it), or a verified, unrevoked Tona Plus entitlement. Reads
    /// StoreKit's entitlements on the phone, so it needs no connection and
    /// never shows a prompt. Touches no main-actor state.
    nonisolated static func hasAccess(arguments: [String] = ProcessInfo.processInfo.arguments) async -> Bool {
        if TonaPlusRules.bypassAllowed(arguments: arguments, sandboxOrDebug: ListeningBuildFeatures.experimentsAvailable) {
            return true
        }
        return await hasVerifiedEntitlement()
    }

    /// A verified transaction in `Transaction.currentEntitlements` that
    /// `TonaPlusRules.grantsAccess` accepts. Unverified transactions never
    /// unlock the app.
    nonisolated private static func hasVerifiedEntitlement() async -> Bool {
        for await result in StoreKit.Transaction.currentEntitlements {
            guard case .verified(let transaction) = result else { continue }
            if TonaPlusRules.grantsAccess(productID: transaction.productID,
                                          revocationDate: transaction.revocationDate) {
                return true
            }
        }
        return false
    }

    /// Buys `product`. A free trial the account can still get is applied by
    /// StoreKit itself; nothing here changes for it.
    func purchase(_ product: Product) async {
        guard purchasingID == nil else { return }
        purchasingID = product.id
        purchasePending = false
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
                purchasePending = true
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
        await refreshTrialEligibility()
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
