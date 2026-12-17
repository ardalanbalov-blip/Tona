// Kopierad (utdrag) från Misoki: Misoki/Features/Paywall/PaywallView.swift @ 2c4107c7
import StoreKit
import SwiftUI

/// The paywall after the first matching, over the tabs whenever there is no
/// active Tona Plus subscription (RootView puts it in an overlay). It cannot be
/// closed: there is no free tier, and free access is given with offer codes.
/// The yearly plan is preselected; the free trial and its length (from
/// StoreKit) show only while this Apple Account can still get it. Every price
/// is StoreKit's own, and the amount a plan bills is the most prominent one.
struct PaywallView: View {
    @Environment(TonaPlusStore.self) private var store
    @Environment(\.tona) private var palette
    @State private var selectedID = TonaPlusProduct.yearly
    @State private var redeemingCode = false
    /// Lös in kod first says what the code renews at, then Apple's code sheet opens.
    @State private var codeTermsShown = false
    @State private var showingPrivacy = false
    /// VoiceOver starts on the title when the paywall appears.
    @AccessibilityFocusState private var titleFocused: Bool

    init() {}

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: TonaSpace.l) {
                header
                benefits
                plans
                actions
                links
            }
            .padding(.horizontal, TonaSpace.l)
            .padding(.vertical, TonaSpace.xl)
            .frame(maxWidth: 560, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(palette.bg.ignoresSafeArea())
        .task { await store.refresh() }
        .task {
            // Once the paywall has faded in.
            try? await Task.sleep(for: .milliseconds(500))
            titleFocused = true
        }
        .offerCodeRedemption(isPresented: $redeemingCode) { _ in
            Task { await store.codeRedemptionFinished() }
        }
        .alert(Text(verbatim: "Tona Plus"), isPresented: messageShown) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(store.message ?? "")
        }
        .sheet(isPresented: $showingPrivacy) {
            NavigationStack {
                PrivacyView()
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Klar") { showingPrivacy = false }
                                .accessibilityIdentifier("paywall.privacy.done")
                        }
                    }
            }
        }
        // The whole screen for VoiceOver: nothing beneath it is read while it is up.
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityIdentifier("paywall")
    }

    private var messageShown: Binding<Bool> {
        Binding(get: { store.message != nil }, set: { if !$0 { store.message = nil } })
    }

    // MARK: - Sections

    /// A calm hero: Tona's waveform, the name and the promise in the spec's words.
    private var header: some View {
        VStack(spacing: TonaSpace.s) {
            Image(systemName: "waveform")
                .font(.system(size: 36, weight: .light))
                .foregroundStyle(palette.accentText)
                .frame(width: 84, height: 84)
                .background(Circle().fill(palette.accentFaint))
                .padding(.bottom, TonaSpace.xs)
                .accessibilityHidden(true)
            Text(verbatim: "Tona Plus")
                .font(.caption.weight(.semibold))
                .tracking(1.4)
                .textCase(.uppercase)
                .foregroundStyle(palette.accentText)
            Text("Ljud som gör tinnitus lättare att leva med")
                .font(palette.heading(.largeTitle))
                .foregroundStyle(palette.text)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused($titleFocused)
                .accessibilityIdentifier("paywall.title")
            Text("Med Tona Plus får du allt i Tona.")
                .font(.body)
                .foregroundStyle(palette.text2)
                .multilineTextAlignment(.center)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity)
    }

    /// What Tona Plus gives, in the spec's "Skriv" words, and that nothing is kept anywhere but on the phone.
    private var benefits: some View {
        VStack(alignment: .leading, spacing: TonaSpace.m) {
            benefit("slider.horizontal.3",
                    String(localized: "Ditt ljud"),
                    String(localized: "Anpassat efter hur din tinnitus låter."))
            benefit("moon.zzz",
                    String(localized: "Det tjuter nu, Somna och Fokus"),
                    String(localized: "Lugnt ljud med ett tryck när det tjuter, hjälp att somna och ett jämnt ljud när du vill fokusera."))
            benefit("headphones",
                    String(localized: "Följ rummet och Naturlig rymd"),
                    String(localized: "I hörlurar följer ljudet rummets ljudnivå och kan få en naturlig rymd."))
            benefit("book",
                    String(localized: "Dagbok"),
                    String(localized: "Följ hur du mår över tid."))
            Rectangle()
                .fill(palette.hairline)
                .frame(height: 0.5)
                .accessibilityHidden(true)
            benefit("lock.shield",
                    String(localized: "Inget konto"),
                    String(localized: "Det du sparar finns på telefonen, aldrig hos oss."))
                .accessibilityIdentifier("paywall.on-device")
        }
        .tonaCard()
    }

    private func benefit(_ symbol: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: TonaSpace.s) {
            Image(systemName: symbol)
                .font(.title3)
                .foregroundStyle(palette.accentText)
                .frame(width: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(palette.heading(.headline))
                    .foregroundStyle(palette.text)
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(palette.text2)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var plans: some View {
        switch store.loadState {
        case .loaded:
            VStack(spacing: TonaSpace.s) {
                ForEach(store.products, id: \.id) { product in
                    planRow(product)
                }
            }
        case .failed:
            // A visible error with Försök igen, never a silent dead end.
            VStack(alignment: .leading, spacing: TonaSpace.s) {
                HStack(alignment: .firstTextBaseline, spacing: TonaSpace.s) {
                    Image(systemName: "exclamationmark.triangle")
                        .foregroundStyle(palette.warning)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: TonaSpace.xxs) {
                        Text("Priserna kunde inte hämtas från App Store.")
                            .font(.headline)
                            .foregroundStyle(palette.text)
                        Text("Kontrollera internetanslutningen och försök igen.")
                            .font(.subheadline)
                            .foregroundStyle(palette.text2)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("paywall.error")
                Button {
                    Task { await store.loadProducts() }
                } label: {
                    Text("Försök igen")
                        .font(.headline)
                        .foregroundStyle(palette.accentText)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(Capsule().strokeBorder(palette.accent, lineWidth: 1.5))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("paywall.retry")
            }
            .tonaCard()
        case .idle, .loading:
            ProgressView()
                .frame(maxWidth: .infinity, minHeight: 120)
                .accessibilityLabel(Text("Hämtar priserna"))
                .accessibilityIdentifier("paywall.loading")
        }
    }

    /// The plan Fortsätt buys: the picked one, or the one that loaded.
    private var productToBuy: Product? { store.product(toBuy: selectedID) }

    private func planRow(_ product: Product) -> some View {
        let selected = product.id == productToBuy?.id
        let shape = RoundedRectangle(cornerRadius: TonaRadius.card, style: .continuous)
        return Button {
            selectedID = product.id
        } label: {
            HStack(alignment: .center, spacing: TonaSpace.s) {
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(selected ? palette.accent : palette.text3)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: TonaSpace.xxs) {
                    Text(planTitle(product))
                        .font(.headline)
                        .foregroundStyle(palette.text)
                    // The amount billed is the most prominent price on the paywall: larger than the trial line,
                    // the button and everything else, with the monthly equivalent and the saving after it and
                    // smaller (App Review 3.1.2).
                    Text(billedPrice(product))
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(palette.text)
                        .fixedSize(horizontal: false, vertical: true)
                    if isYearly(product) {
                        // The saving moves under the equivalent when both do not fit (large text sizes).
                        TonaFlow(spacing: TonaSpace.xs, lineSpacing: TonaSpace.xxs) {
                            Text(monthlyEquivalent(product))
                                .font(.footnote)
                                .foregroundStyle(palette.text2)
                            if let saving = savingBadge(for: product) {
                                Text(saving)
                                    .font(.caption.weight(.semibold))
                                    .padding(.horizontal, TonaSpace.xs)
                                    .padding(.vertical, 3)
                                    .background(palette.accentSoft, in: Capsule())
                                    .foregroundStyle(palette.accentText)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(TonaSpace.m)
            .frame(minHeight: 44)
            .background(shape.fill(selected ? palette.accentFaint : palette.surface))
            .overlay(shape.strokeBorder(selected ? palette.accent : palette.hairline, lineWidth: selected ? 2 : 1))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier(isYearly(product) ? "paywall.plan.yearly" : "paywall.plan.monthly")
    }

    private var canBuy: Bool { store.loadState == .loaded && store.purchasingID == nil }

    private var actions: some View {
        VStack(alignment: .leading, spacing: TonaSpace.s) {
            if let line = selectedTrialLine {
                // The price after the trial is in the same line as the trial, and the line is smaller than the
                // plan's billed price above (App Review 3.1.2).
                Text(line)
                    .font(.subheadline)
                    .foregroundStyle(palette.text)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity)
                    .accessibilityIdentifier("paywall.trial")
            }
            Button(action: buy) {
                HStack(spacing: TonaSpace.xs) {
                    if store.purchasingID != nil {
                        ProgressView()
                            .tint(palette.onAction)
                    }
                    Text(purchaseTitle)
                        .font(.headline)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .foregroundStyle(palette.onAction)
                .padding(.horizontal, TonaSpace.l)
                .padding(.vertical, TonaSpace.s)
                .frame(maxWidth: .infinity, minHeight: 56)
                .background(Capsule().fill(palette.action))
                .opacity(store.loadState == .loaded ? 1 : 0.4)
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .disabled(!canBuy)
            .accessibilityValue(store.purchasingID != nil ? String(localized: "Köpet pågår") : "")
            .accessibilityIdentifier("paywall.purchase")
            if store.purchasePending {
                // Ask to Buy. StoreKit says nothing when a request is declined or runs out, so the line stays
                // true then too.
                HStack(alignment: .firstTextBaseline, spacing: TonaSpace.xs) {
                    Image(systemName: "hourglass")
                        .accessibilityHidden(true)
                    Text("Om köpet godkänns låses Tona upp automatiskt.")
                        .fixedSize(horizontal: false, vertical: true)
                }
                .font(.subheadline)
                .foregroundStyle(palette.text)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("paywall.pending")
            }
            renewalTerms
            TonaFlow(spacing: TonaSpace.l, lineSpacing: 0) {
                Button { codeTermsShown = true } label: {
                    actionLabel(String(localized: "Lös in kod"))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("paywall.redeem")
                .codeRenewalTerms(isPresented: $codeTermsShown) { redeemingCode = true }
                Button {
                    Task { await store.restore() }
                } label: {
                    if store.restoring {
                        ProgressView()
                            .frame(minWidth: 44, minHeight: 44)
                    } else {
                        actionLabel(String(localized: "Återställ köp"))
                    }
                }
                .buttonStyle(.plain)
                .disabled(store.restoring)
                .accessibilityLabel(Text("Återställ köp"))
                .accessibilityIdentifier("paywall.restore")
            }
        }
    }

    /// The renewal terms under the button, in the ordinary text colour and never smaller than footnote
    /// (App Review 3.1.2). The trial sentence only while the trial is offered.
    private var renewalTerms: some View {
        VStack(alignment: .leading, spacing: TonaSpace.xs) {
            if selectedTrialLength != nil {
                Text("När provperioden är slut övergår den automatiskt till ett betalt abonnemang, om du inte säger upp den senast 24 timmar innan den tar slut.")
            }
            Text("Abonnemanget förnyas automatiskt till det pris som visas tills du säger upp det. Säg upp senast 24 timmar innan perioden tar slut. Betalningen dras från ditt Apple-konto.")
            Text("Du hanterar och säger upp abonnemanget i kontoinställningarna i App Store.")
        }
        .font(.footnote)
        .foregroundStyle(palette.text)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("paywall.renewal")
    }

    /// The terms open in the browser; Integritet is the app's own page, in a sheet.
    private var links: some View {
        TonaFlow(spacing: TonaSpace.l, lineSpacing: 0) {
            Link(destination: TonaLinks.terms) {
                actionLabel(String(localized: "Användarvillkor"))
            }
            .accessibilityHint(Text("Öppnas i webbläsaren."))
            .accessibilityIdentifier("paywall.terms")
            Button { showingPrivacy = true } label: {
                actionLabel(String(localized: "Integritet"))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("paywall.privacy")
        }
    }

    private func actionLabel(_ title: String) -> some View {
        Text(title)
            .font(.subheadline.weight(.medium))
            .foregroundStyle(palette.accentText)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
    }

    private func buy() {
        guard let product = productToBuy else {
            Task { await store.loadProducts() }
            return
        }
        Task { await store.purchase(product) }
    }

    // MARK: - Text for one plan

    private func isYearly(_ product: Product) -> Bool { product.id == TonaPlusProduct.yearly }

    private func planTitle(_ product: Product) -> String {
        isYearly(product) ? String(localized: "Årsvis") : String(localized: "Månadsvis")
    }

    /// The amount the plan bills, with its period: StoreKit's own price.
    private func billedPrice(_ product: Product) -> String {
        if isYearly(product) {
            return String(localized: "\(String(product.displayPrice)) per år")
        }
        return String(localized: "\(String(product.displayPrice)) per månad")
    }

    /// The yearly price spread over twelve months, shown smaller beneath the billed amount.
    private func monthlyEquivalent(_ product: Product) -> String {
        let perMonth = TonaPlusRules.monthlyEquivalent(yearly: product.price).formatted(product.priceFormatStyle)
        return String(localized: "Motsvarar \(String(perMonth)) i månaden")
    }

    private func savingBadge(for product: Product) -> String? {
        guard isYearly(product), let monthly = store.monthly,
              let percent = TonaPlusRules.yearlySavingPercent(monthly: monthly.price, yearly: product.price)
        else { return nil }
        // Formatted as a percent for the locale: "36 %" in Swedish, "36%" in English.
        let share = (Double(percent) / 100).formatted(.percent.precision(.fractionLength(0)))
        return String(localized: "Spara \(String(share))")
    }

    // MARK: - Free trial

    /// The free trial's length in words for `product`, only while StoreKit says this Apple Account can still get
    /// it and the plan has one. Never a length of Tona's own.
    private func trialLength(for product: Product) -> String? {
        guard store.trialEligible, let period = TonaPlusRules.freeTrialPeriod(product) else { return nil }
        return TonaPlusRules.trialLength(period)
    }

    private var selectedTrialLength: String? {
        guard let product = productToBuy else { return nil }
        return trialLength(for: product)
    }

    /// "Gratis i <length>, sedan <price> per år" (or per månad) for the picked plan, or nil without a trial.
    private var selectedTrialLine: String? {
        guard let product = productToBuy, let length = trialLength(for: product) else { return nil }
        if isYearly(product) {
            return String(localized: "Gratis i \(String(length)), sedan \(String(product.displayPrice)) per år")
        }
        return String(localized: "Gratis i \(String(length)), sedan \(String(product.displayPrice)) per månad")
    }

    private var purchaseTitle: String {
        if let length = selectedTrialLength {
            return String(localized: "Prova gratis i \(String(length))")
        }
        return String(localized: "Fortsätt")
    }
}

extension View {
    /// Lös in kod's note before Apple's code sheet: after the code's period the subscription renews at the regular
    /// price. Fortsätt opens the sheet once the alert has gone, so the two are never presented at once. Attached to
    /// the button itself, apart from the screen's other alert. Used by the paywall and by Mer (`TonaPlusSection`).
    func codeRenewalTerms(isPresented: Binding<Bool>, onContinue: @escaping () -> Void) -> some View {
        alert(String(localized: "Lös in kod"), isPresented: isPresented) {
            Button(String(localized: "Fortsätt")) {
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(400))
                    onContinue()
                }
            }
            Button(String(localized: "Avbryt"), role: .cancel) {}
        } message: {
            Text(String(localized: "Efter kodens period förnyas abonnemanget automatiskt till ordinarie pris, tills du säger upp det."))
        }
    }
}

#Preview {
    PaywallView()
        .environment(TonaPlusStore())
        .tonaAppearance()
}
