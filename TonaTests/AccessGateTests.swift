import Foundation
import Testing
@testable import Tona

/// AccessGate's rule for starts from Siri, Shortcuts and the controls: the
/// first run comes first, then Tona Plus. And TonaIntentRefusal keeps its own
/// reason when an intent wraps an error. StoreKit is never asked here.
@MainActor
struct AccessGateTests {
    @Test func firstRunUnfinishedWithoutAccessIsSentToTheFirstRun() {
        #expect(AccessGate.refusal(firstRunDone: false, hasAccess: false) == .firstRunUnfinished)
    }

    @Test func firstRunUnfinishedWithAccessIsSentToTheFirstRun() {
        // A subscriber on a new phone still meets the welcome pages and the
        // advice about a comfortable level first.
        #expect(AccessGate.refusal(firstRunDone: false, hasAccess: true) == .firstRunUnfinished)
    }

    @Test func firstRunDoneWithoutAccessNeedsPlus() {
        #expect(AccessGate.refusal(firstRunDone: true, hasAccess: false) == .needsPlus)
    }

    @Test func firstRunDoneWithAccessMayPlay() {
        #expect(AccessGate.refusal(firstRunDone: true, hasAccess: true) == nil)
    }

    @Test func wrappingKeepsARefusalAsItIs() {
        let refusals: [TonaIntentRefusal] = [.firstRunUnfinished, .needsPlus, .sound(.locked), .sound(.noSafeOutput)]
        for refusal in refusals {
            #expect(TonaIntentRefusal(refusal) == refusal)
        }
    }

    @Test func wrappingASoundErrorSaysTheSoundsOwnProblem() {
        #expect(TonaIntentRefusal(SoundSessionError.noSafeOutput) == .sound(.noSafeOutput))
        #expect(TonaIntentRefusal(SoundSessionError.locked) == .sound(.locked))
    }

    /// The text never names a trial length or a price (StoreKit decides both),
    /// and differs from the first run's.
    @Test func needsPlusNamesTonaPlusWithoutANumber() {
        let key = TonaIntentRefusal.needsPlus.localizedStringResource.key
        #expect(key.contains("Tona Plus"))
        #expect(!key.contains(where: { $0.isNumber }))
        #expect(key != TonaIntentRefusal.firstRunUnfinished.localizedStringResource.key)
    }

    /// Before the first run is over the gate refuses without asking StoreKit.
    @Test func checkRefusesBeforeTheFirstRunIsOver() async throws {
        let suite = "AccessGateTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        defer { defaults.removePersistentDomain(forName: suite) }
        do {
            try await AccessGate.check(defaults: defaults)
            Issue.record("AccessGate let a start through before the first run was over")
        } catch {
            #expect((error as? TonaIntentRefusal) == .firstRunUnfinished)
        }
    }
}
