// Kopierad (utdrag) från Misoki: MisokiTests/MisokiPlusRulesTests.swift @ 2c4107c7
import Foundation
import StoreKit
import Testing
@testable import Tona

/// Tona Plus's pure rules: the product IDs, who gets access, the saving and the
/// monthly equivalent, the unlock argument, the plan Fortsätt buys, the
/// purchase error texts and the free trial's length in words.
struct TonaPlusRulesTests {
    /// The IDs must match App Store Connect exactly; the yearly plan is shown first.
    @Test func productIDs() {
        #expect(TonaPlusProduct.monthly == "com.enovira.tona.plus.monthly")
        #expect(TonaPlusProduct.yearly == "com.enovira.tona.plus.yearly")
        #expect(TonaPlusProduct.all == [TonaPlusProduct.yearly, TonaPlusProduct.monthly])
    }

    @Test func activeSubscriptionGrantsAccess() {
        #expect(TonaPlusRules.grantsAccess(productID: TonaPlusProduct.yearly, revocationDate: nil))
        #expect(TonaPlusRules.grantsAccess(productID: TonaPlusProduct.monthly, revocationDate: nil))
    }

    /// Billing Grace Period: StoreKit keeps the subscription in
    /// `Transaction.currentEntitlements` after its expiration date while Apple
    /// retries the renewal, and the rule does not second-guess that.
    @Test func entitlementIsTrustedWithoutAnExpirationCheck() {
        #expect(TonaPlusRules.grantsAccess(productID: TonaPlusProduct.monthly, revocationDate: nil))
    }

    @Test func revokedOrForeignProductsDoNotGrantAccess() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        #expect(!TonaPlusRules.grantsAccess(productID: TonaPlusProduct.monthly, revocationDate: now))
        #expect(!TonaPlusRules.grantsAccess(productID: TonaPlusProduct.yearly, revocationDate: now))
        #expect(!TonaPlusRules.grantsAccess(productID: "com.enovira.tona.tip.small", revocationDate: nil))
        #expect(!TonaPlusRules.grantsAccess(productID: "com.enovira.tona.plus.weekly", revocationDate: nil))
        #expect(!TonaPlusRules.grantsAccess(productID: "", revocationDate: nil))
    }

    @Test func yearlySavingRoundsDown() {
        // 79 kr a month is 948 kr a year; 599 kr saves 36.8 %, shown as 36 %.
        #expect(TonaPlusRules.yearlySavingPercent(monthly: 79, yearly: 599) == 36)
        #expect(TonaPlusRules.yearlySavingPercent(monthly: 79, yearly: 948) == nil)
        #expect(TonaPlusRules.yearlySavingPercent(monthly: 0, yearly: 599) == nil)
    }

    @Test func monthlyEquivalent() {
        #expect(TonaPlusRules.monthlyEquivalent(yearly: 600) == 50)
    }

    @Test func bypassOnlyInSandboxOrDebug() {
        let args = ["Tona", TonaPlusRules.unlockArgument]
        #expect(TonaPlusRules.unlockArgument == "-TonaPlusUnlocked")
        #expect(TonaPlusRules.bypassAllowed(arguments: args, sandboxOrDebug: true))
        #expect(!TonaPlusRules.bypassAllowed(arguments: args, sandboxOrDebug: false))
        #expect(!TonaPlusRules.bypassAllowed(arguments: ["Tona"], sandboxOrDebug: true))
    }

    /// Fortsätt never does nothing: the picked plan, or the plan that loaded.
    @Test func planFallsBackToTheLoadedPlan() {
        let both = [TonaPlusProduct.yearly, TonaPlusProduct.monthly]
        #expect(TonaPlusRules.planToBuy(selected: TonaPlusProduct.yearly, loaded: both) == TonaPlusProduct.yearly)
        #expect(TonaPlusRules.planToBuy(selected: TonaPlusProduct.monthly, loaded: both) == TonaPlusProduct.monthly)
        #expect(TonaPlusRules.planToBuy(selected: TonaPlusProduct.yearly, loaded: [TonaPlusProduct.monthly])
                == TonaPlusProduct.monthly)
        #expect(TonaPlusRules.planToBuy(selected: TonaPlusProduct.monthly, loaded: [TonaPlusProduct.yearly])
                == TonaPlusProduct.yearly)
        #expect(TonaPlusRules.planToBuy(selected: TonaPlusProduct.yearly, loaded: []) == nil)
    }

    /// A failed purchase: cancelling says nothing, Screen Time and the store are named, and the connection is
    /// blamed only when it is the connection.
    @Test func purchaseFailureMessages() {
        #expect(TonaPlusRules.purchaseFailureMessage(StoreKitError.userCancelled) == nil)
        #expect(TonaPlusRules.purchaseFailureMessage(StoreKitError.networkError(URLError(.notConnectedToInternet)))
                == String(localized: "Köpet gick inte igenom. Kontrollera anslutningen och försök igen."))
        #expect(TonaPlusRules.purchaseFailureMessage(Product.PurchaseError.purchaseNotAllowed)
                == String(localized: "Köp är avstängda på den här iPhonen. Kontrollera Skärmtid eller fråga den som hanterar kontot."))
        let storefront = String(localized: "Tona Plus kan inte köpas i ditt lands App Store just nu.")
        #expect(TonaPlusRules.purchaseFailureMessage(StoreKitError.notAvailableInStorefront) == storefront)
        #expect(TonaPlusRules.purchaseFailureMessage(Product.PurchaseError.productUnavailable) == storefront)
        #expect(TonaPlusRules.purchaseFailureMessage(NSError(domain: "x", code: 1))
                == String(localized: "Köpet gick inte igenom. Försök igen om en stund eller kontakta oss."))
    }

    // MARK: Free trial length

    /// The lengths App Store Connect offers for a trial, in a fixed language. The formatter's exact words can
    /// differ between iOS versions, so the check is that a text comes back and that it names the number.
    @Test func trialLengthNamesTheNumberInSwedishAndEnglish() {
        let lengths: [(value: Int, unit: Product.SubscriptionPeriod.Unit)] = [
            (3, .day), (1, .week), (2, .week), (1, .month), (1, .year),
        ]
        for identifier in ["sv_SE", "en_US"] {
            let locale = Locale(identifier: identifier)
            for length in lengths {
                let text = TonaPlusRules.trialLength(value: length.value, unit: length.unit, locale: locale)
                #expect(text?.isEmpty == false, "\(identifier): \(length.value) \(String(describing: length.unit))")
                #expect(text?.contains(String(length.value)) == true,
                        "\(identifier): \(length.value) \(String(describing: length.unit)) gave \(text ?? "nil")")
            }
        }
    }

    /// Swedish and English say it in their own words.
    @Test func trialLengthFollowsTheLanguage() {
        let swedish = TonaPlusRules.trialLength(value: 3, unit: .day, locale: Locale(identifier: "sv_SE"))
        let english = TonaPlusRules.trialLength(value: 3, unit: .day, locale: Locale(identifier: "en_US"))
        #expect(swedish != nil)
        #expect(english != nil)
        #expect(swedish != english)
    }

    /// Without a fixed language the app's own is used, and it still names the number.
    @Test func trialLengthInTheAppLanguage() {
        let text = TonaPlusRules.trialLength(value: 3, unit: .day)
        #expect(text?.contains("3") == true)
    }

    /// No trial is ever described as zero or negative.
    @Test func trialLengthOfZeroOrLessIsNil() {
        for locale in [Locale(identifier: "sv_SE"), Locale(identifier: "en_US")] {
            #expect(TonaPlusRules.trialLength(value: 0, unit: .day, locale: locale) == nil)
            #expect(TonaPlusRules.trialLength(value: -1, unit: .week, locale: locale) == nil)
            #expect(TonaPlusRules.trialLength(value: -3, unit: .month, locale: locale) == nil)
        }
        #expect(TonaPlusRules.trialLength(value: 0, unit: .year) == nil)
    }
}
