import EchoesCloudKit
import EchoesCore
import SwiftUI

struct WelcomeView: View {
    let services: AppServices
    var enterAction: (@MainActor (String) async -> Void)? = nil
    @State private var name = ""
    @State private var isEntering = false
    @FocusState private var nameFocused: Bool
    private var hasSavedProfile: Bool { services.privateProfile?.profile != nil }
    private var enteringName: String { hasSavedProfile ? services.savedName : name }
    private var accountDescription: String {
        guard services.usesGateway else {
            return
                "Pseudonim nie jest publiczny, dopóki nie opublikujesz profilu lub wiadomości. Konto działa anonimowo — bez hasła."
        }
        let prefix = services.isGatewayDevelopment ? "Test CloudKit Development i Cloudflare. " : ""
        guard services.privateProfile != nil else {
            return prefix + "Pseudonim jest lokalny do zamknięcia mapy."
        }
        return prefix
            + "Konto Echoes jest powiązane z Apple i iCloud. Pseudonim zapisujemy prywatnie w iCloud. Będzie widoczny dla innych po udostępnieniu profilu lub wysłaniu wiadomości."
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Label("ECHOES", systemImage: "waveform").font(.largeTitle.bold().monospaced())
                    .foregroundStyle(Color.meddleTeal)
                Text("Usłysz swoją okolicę").font(.title2.bold())
                Text("Odkrywaj muzykę i rozmawiaj z osobami w promieniu około 3 km.")
                Label(
                    "Pozycja służy do wyszukiwania okolicy. Do serwera trafia podczas korzystania z funkcji lokalnych.",
                    systemImage: "location")
                Label(
                    "Twój profil pozostaje ukryty, dopóki samodzielnie nie włączysz widoczności. Dokładność punktu widocznego dla innych możesz zmienić w zakładce Konto.",
                    systemImage: "eye.slash")
                Label(
                    "Widoczność wygasa po 10 minutach bez odnowienia, a wiadomości po 2 godzinach. Fizyczne usuwanie może nastąpić później.",
                    systemImage: "clock")
                Text(
                    "Szanuj innych: bez gróźb, nękania i spamu. Treści można zgłaszać, a użytkowników blokować. Udostępnianie muzyki jest osobnym wyborem w ustawieniach."
                )
                .font(.subheadline).foregroundStyle(.secondary)
                PrivateProfileStatusView(services: services)
                if hasSavedProfile {
                    LabeledContent("Twój pseudonim", value: services.savedName)
                        .accessibilityIdentifier("onboarding.savedName")
                    Text("Pseudonim możesz zmienić w ustawieniach.")
                        .font(.caption).foregroundStyle(.secondary)
                } else if services.privateProfile?.didLoad ?? true {
                    TextField("Twój pseudonim", text: $name).textContentType(.nickname).textFieldStyle(
                        .roundedBorder
                    )
                    .accessibilityIdentifier("onboarding.name")
                    .focused($nameFocused).autocorrectionDisabled()
                    .submitLabel(.done).onSubmit { nameFocused = false }
                }
                Button(action: enter) {
                    if isEntering {
                        ProgressView("Łączenie…").frame(maxWidth: .infinity)
                    } else {
                        Text("Akceptuję zasady i wchodzę").frame(maxWidth: .infinity)
                    }
                }
                .buttonStyle(.borderedProminent).disabled(
                    (try? InputValidation.name(enteringName)) == nil || isEntering
                        || !services.canEnterProfile
                )
                .accessibilityIdentifier("onboarding.enter")
                Text(accountDescription)
                    .font(.caption).foregroundStyle(.secondary)
            }
            .padding(24).frame(maxWidth: 560).frame(maxWidth: .infinity)
        }
        .background(Color.meddleNavy).onAppear { name = services.savedName }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if nameFocused {
                KeyboardDismissControl(identifier: "onboarding.keyboard.hide") { nameFocused = false }
            }
        }
        .onChange(of: services.savedName) { _, saved in
            if name.isEmpty, !isEntering { name = saved }
        }
    }
    private func enter() {
        isEntering = true
        Task {
            if let enterAction {
                await enterAction(enteringName)
            } else {
                await services.enter(name: enteringName)
            }
            isEntering = false
        }
    }
}
