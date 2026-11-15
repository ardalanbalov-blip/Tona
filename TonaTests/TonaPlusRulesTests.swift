// Kopierad (utdrag) från Misoki: MisokiTests/MisokiPlusRulesTests.swift @ 2c4107c7
import StoreKit
import XCTest
@testable import Tona

final class TonaPlusRulesTests: XCTestCase {
    /// The IDs must match App Store Connect exactly; the yearly plan is shown first.
    func testProductIDs() {
        XCTAssertEqual(TonaPlusProduct.monthly, "com.enovira.tona.plus.monthly")
        XCTAssertEqual(TonaPlusProduct.yearly, "com.enovira.tona.plus.yearly")
        XCTAssertEqual(TonaPlusProduct.all, [TonaPlusProduct.yearly, TonaPlusProduct.monthly])
    }

    func testActiveSubscriptionGrantsAccess() {
        XCTAssertTrue(TonaPlusRules.grantsAccess(productID: TonaPlusProduct.yearly, revocationDate: nil))
        XCTAssertTrue(TonaPlusRules.grantsAccess(productID: TonaPlusProduct.monthly, revocationDate: nil))
    }

    /// Billing Grace Period: StoreKit keeps the subscription in
    /// `Transaction.currentEntitlements` after its expiration date while Apple
    /// retries the renewal, and the rule does not second-guess that.
    func testEntitlementIsTrustedWithoutAnExpirationCheck() {
        XCTAssertTrue(TonaPlusRules.grantsAccess(productID: TonaPlusProduct.monthly, revocationDate: nil))
    }

    func testRevokedOrForeignProductsDoNotGrantAccess() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertFalse(TonaPlusRules.grantsAccess(productID: TonaPlusProduct.monthly, revocationDate: now))
        XCTAssertFalse(TonaPlusRules.grantsAccess(productID: TonaPlusProduct.yearly, revocationDate: now))
        XCTAssertFalse(TonaPlusRules.grantsAccess(productID: "com.enovira.tona.tip.small", revocationDate: nil))
        XCTAssertFalse(TonaPlusRules.grantsAccess(productID: "com.enovira.tona.plus.weekly", revocationDate: nil))
        XCTAssertFalse(TonaPlusRules.grantsAccess(productID: "", revocationDate: nil))
    }

    func testYearlySavingRoundsDown() {
        // 79 kr a month is 948 kr a year; 599 kr saves 36.8 %, shown as 36 %.
        XCTAssertEqual(TonaPlusRules.yearlySavingPercent(monthly: 79, yearly: 599), 36)
        XCTAssertNil(TonaPlusRules.yearlySavingPercent(monthly: 79, yearly: 948))
        XCTAssertNil(TonaPlusRules.yearlySavingPercent(monthly: 0, yearly: 599))
    }

    func testMonthlyEquivalent() {
        XCTAssertEqual(TonaPlusRules.monthlyEquivalent(yearly: 600), 50)
    }

    func testBypassOnlyInSandboxOrDebug() {
        let args = ["Tona", TonaPlusRules.unlockArgument]
        XCTAssertEqual(TonaPlusRules.unlockArgument, "-TonaPlusUnlocked")
        XCTAssertTrue(TonaPlusRules.bypassAllowed(arguments: args, sandboxOrDebug: true))
        XCTAssertFalse(TonaPlusRules.bypassAllowed(arguments: args, sandboxOrDebug: false))
        XCTAssertFalse(TonaPlusRules.bypassAllowed(arguments: ["Tona"], sandboxOrDebug: true))
    }

    /// Fortsätt never does nothing: the picked plan, or the plan that loaded.
    func testPlanFallsBackToTheLoadedPlan() {
        let both = [TonaPlusProduct.yearly, TonaPlusProduct.monthly]
        XCTAssertEqual(TonaPlusRules.planToBuy(selected: TonaPlusProduct.yearly, loaded: both), TonaPlusProduct.yearly)
        XCTAssertEqual(TonaPlusRules.planToBuy(selected: TonaPlusProduct.monthly, loaded: both), TonaPlusProduct.monthly)
        XCTAssertEqual(TonaPlusRules.planToBuy(selected: TonaPlusProduct.yearly, loaded: [TonaPlusProduct.monthly]),
                       TonaPlusProduct.monthly)
        XCTAssertEqual(TonaPlusRules.planToBuy(selected: TonaPlusProduct.monthly, loaded: [TonaPlusProduct.yearly]),
                       TonaPlusProduct.yearly)
        XCTAssertNil(TonaPlusRules.planToBuy(selected: TonaPlusProduct.yearly, loaded: []))
    }

    /// A failed purchase: cancelling says nothing, Screen Time and the store are named, and the connection is
    /// blamed only when it is the connection.
    func testPurchaseFailureMessages() {
        XCTAssertNil(TonaPlusRules.purchaseFailureMessage(StoreKitError.userCancelled))
        XCTAssertEqual(TonaPlusRules.purchaseFailureMessage(StoreKitError.networkError(URLError(.notConnectedToInternet))),
                       String(localized: "Köpet gick inte igenom. Kontrollera anslutningen och försök igen."))
        XCTAssertEqual(TonaPlusRules.purchaseFailureMessage(Product.PurchaseError.purchaseNotAllowed),
                       String(localized: "Köp är avstängda på den här iPhonen. Kontrollera Skärmtid eller fråga den som hanterar kontot."))
        let storefront = String(localized: "Tona Plus kan inte köpas i ditt lands App Store just nu.")
        XCTAssertEqual(TonaPlusRules.purchaseFailureMessage(StoreKitError.notAvailableInStorefront), storefront)
        XCTAssertEqual(TonaPlusRules.purchaseFailureMessage(Product.PurchaseError.productUnavailable), storefront)
        XCTAssertEqual(TonaPlusRules.purchaseFailureMessage(NSError(domain: "x", code: 1)),
                       String(localized: "Köpet gick inte igenom. Försök igen om en stund eller kontakta oss."))
    }
}
