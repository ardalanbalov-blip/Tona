// Kopierad (utdrag) från Misoki: Misoki/Features/Paywall/PaywallView.swift @ 2c4107c7
import StoreKit
import SwiftUI

/// The subscription rows under Mer: whether Tona Plus is active, Hantera
/// abonnemang (Apple's own sheet), Återställ köp and Lös in kod. A Section, so
/// it sits inside a List (MoreView). Each sheet and alert hangs on its own row,
/// so only one row presents it.
struct TonaPlusSection: View {
    @Environment(TonaPlusStore.self) private var store
    @State private var managing = false
    @State private var redeemingCode = false
    /// Lös in kod first says what the code renews at, then Apple's code sheet opens.
    @State private var codeTermsShown = false

    init() {}

    var body: some View {
        Section {
            LabeledContent {
                Text(store.isSubscribed == true ? String(localized: "Aktivt") : String(localized: "Inte aktivt"))
            } label: {
                Label {
                    Text(verbatim: "Tona Plus")
                } icon: {
                    Image(systemName: "checkmark.seal")
                }
            }
            .accessibilityIdentifier("more.plus.status")
            .alert(Text(verbatim: "Tona Plus"), isPresented: messageShown) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(store.message ?? "")
            }
            Button {
                managing = true
            } label: {
                Label("Hantera abonnemang", systemImage: "creditcard")
            }
            .accessibilityIdentifier("more.plus.manage")
            .manageSubscriptionsSheet(isPresented: $managing)
            Button {
                // Under Mer the paywall does not close, so say that the purchases were found.
                Task { await store.restore(announceSuccess: true) }
            } label: {
                Label("Återställ köp", systemImage: "arrow.clockwise")
            }
            .disabled(store.restoring)
            .accessibilityIdentifier("more.plus.restore")
            Button {
                codeTermsShown = true
            } label: {
                Label("Lös in kod", systemImage: "ticket")
            }
            .accessibilityIdentifier("more.plus.redeem")
            .codeRenewalTerms(isPresented: $codeTermsShown) { redeemingCode = true }
            .offerCodeRedemption(isPresented: $redeemingCode) { _ in
                Task { await store.codeRedemptionFinished() }
            }
        } header: {
            Text("Abonnemang")
        }
        .tonaRows()
    }

    private var messageShown: Binding<Bool> {
        // The paywall shows its own alert while it is up; this one is only for Mer.
        Binding(get: { store.message != nil && store.isSubscribed == true },
                set: { if !$0 { store.message = nil } })
    }
}

#Preview {
    NavigationStack {
        List { TonaPlusSection() }
            .tonaListBackground()
    }
    .environment(TonaPlusStore())
    .tonaAppearance()
}
