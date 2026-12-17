// Kopierad från Misoki: Misoki/Features/Home/MoreLanguageView.swift @ 2c4107c7
import SwiftUI
import UIKit

/// Mer › Språk: the phone's language or one of Tona's six, each named in itself and never translated, with a
/// checkmark on the choice. Pushed inside Mer's navigation, so it has no NavigationStack of its own. The choice
/// applies when Tona starts again (`AppLanguage`), which the alert says; the app does not quit itself.
struct MoreLanguageView: View {
    @Binding var choice: AppLanguage.Choice?
    @Environment(\.tona) private var palette
    @State private var restartNote = false

    init(choice: Binding<AppLanguage.Choice?>) {
        _choice = choice
    }

    var body: some View {
        List { Group {
            Section {
                row(nil, id: "system", name: Text("Samma som telefonen"))
                ForEach(AppLanguage.Choice.allCases) { language in
                    row(language, id: language.rawValue, name: Text(verbatim: language.nativeName))
                }
            }
            // iOS's own language row for Tona restarts the app by itself; it shows only on phones with several
            // languages, so the list above stays.
            Section {
                Button("Öppna Inställningar") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                }
                .accessibilityIdentifier("more.language.settings")
            } footer: {
                Text("Har telefonen flera språk kan du också byta under Inställningar › Tona › Språk. Då startar Tona om med det nya språket.")
            }
        }.tonaRows() }
        .tonaListBackground()
        .navigationTitle("Språk")
        .alert("Språket byts när du startar om Tona. Stäng appen helt och öppna den igen.",
               isPresented: $restartNote) {
            Button("OK", role: .cancel) {}
        }
    }

    /// A choice: the name, and a checkmark when it is the chosen one.
    private func row(_ language: AppLanguage.Choice?, id: String, name: Text) -> some View {
        let chosen = choice == language
        return Button { choose(language) } label: {
            HStack {
                name.foregroundStyle(palette.text)
                Spacer()
                if chosen {
                    Image(systemName: "checkmark").font(.body.weight(.semibold)).foregroundStyle(palette.accentText)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(chosen ? .isSelected : [])
        .accessibilityIdentifier("more.language.\(id)")
    }

    private func choose(_ language: AppLanguage.Choice?) {
        guard language != choice else { return }
        AppLanguage().choose(language)
        choice = language
        restartNote = true
    }
}

#Preview {
    NavigationStack { MoreLanguageView(choice: .constant(nil)) }
        .tonaAppearance()
}
