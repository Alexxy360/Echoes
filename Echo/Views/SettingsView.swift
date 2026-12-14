import EchoesCloudKit
import EchoesCore
import MediaPlayer
import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    let services: AppServices
    var openNativeAccount: (() -> Void)? = nil
    var usesNavigationStack = true
    var showDismissButton = true
    var showsGhostMode = false
    var communityAccessReady = true
    var category: AccountCategory? = nil
    @State private var name = ""
    @State private var musicBusy = false
    @State private var confirmDeletion = false
    @State private var deleting = false
    @State private var sheet: SettingsSheet?
    private enum SettingsSheet: Identifiable {
        case editor(GatewayAvatarEditorSession)
        case report(GatewayAvatarReportSession)
        var id: String {
            switch self {
            case .editor(let value): "editor-" + value.id.uuidString
            case .report(let value): "report-" + value.id.uuidString
            }
        }
    }
    @State private var avatarError: String?
    @FocusState private var nameFocused: Bool
    var body: some View {
        Group {
            if usesNavigationStack {
                NavigationStack { settingsContent }
            } else {
                settingsContent
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { closeTransientPresentations() }
        }
        .onChange(of: communityAccessReady) { _, ready in
            if !ready { closeTransientPresentations() }
        }
    }

    private var settingsContent: some View {
        Form {
            if showsGhostMode && (category == nil || category == .visibility) {
                GhostModeSection(services: services, communityAccessReady: communityAccessReady)
            }
            if category == nil || category == .profile {
                Section("Twój profil") {
                    TextField("Pseudonim", text: $name).textContentType(.nickname)
                        .focused($nameFocused).autocorrectionDisabled()
                        .submitLabel(.done).onSubmit { nameFocused = false }
                        .disabled(services.isUpdatingName || (services.privateProfile?.isBusy ?? false))
                        .accessibilityIdentifier("settings.name")
                    Button("Zapisz pseudonim") {
                        guard canUseAccountActions else { return }
                        let draft = name
                        Task { _ = await services.saveName(draft) }
                    }.disabled(
                        (try? InputValidation.name(name)) == nil || !services.canEnterProfile
                    )
                    .accessibilityIdentifier("settings.saveName")
                    if services.privateProfile != nil {
                        Text(
                            "Pseudonim zapisujemy prywatnie w iCloud. Inni widzą go w udostępnionym profilu i wysłanych wiadomościach."
                        ).font(.caption)
                        PrivateProfileStatusView(services: services, alwaysShowRefresh: true)
                    } else if services.usesGateway {
                        Text("Pseudonim jest lokalny do zamknięcia mapy.").font(.caption)
                    }
                    Text(
                        showsGhostMode
                            ? "Nazwa nie jest unikalna. Widocznością zarządzasz w Trybie duszka."
                            : "Nazwa nie jest unikalna. Widoczność włączasz osobno na mapie."
                    ).font(.caption)
                    Text("Używany pseudonim: " + services.session.name).font(.caption)
                        .accessibilityIdentifier("settings.currentName")
                }.listRowBackground(Color.meddleTeal.opacity(0.10)).disabled(!canUseAccountActions)
            }
            if services.canEditAvatar && (category == nil || category == .profile) {
                Section("Zdjęcie profilu") {
                    Button("Zarządzaj swoim zdjęciem", action: openAvatar)
                        .accessibilityIdentifier("settings.avatar")
                    if let avatarError { Text(avatarError).foregroundStyle(Color.meddleCoral) }
                    Text(
                        "Zdjęcie wybierasz i wysyłasz osobno. Publikacja wymaga sprawdzenia przez obsługę i Twojego potwierdzenia."
                    ).font(.caption)
                }.listRowBackground(Color.meddleTeal.opacity(0.10)).disabled(!canUseAccountActions)
            }
            if services.canReportAvatar && (category == nil || category == .profile) {
                Section("Zgłoszenia zdjęć") {
                    Button("Sprawdź zapisane zgłoszenie zdjęcia") {
                        guard canUseAccountActions else { return }
                        do { sheet = .report(try services.openAvatarReport()) } catch {
                            avatarError = error.localizedDescription
                        }
                    }.accessibilityIdentifier("settings.avatarReport")
                    if let avatarError { Text(avatarError).font(.caption).foregroundStyle(.secondary) }
                }.listRowBackground(Color.meddleTeal.opacity(0.10)).disabled(!canUseAccountActions)
            }
            if category == nil || category == .music {
                Section("Muzyka") {
                    Toggle(
                        "Udostępniaj utwór z aplikacji Muzyka",
                        isOn: Binding(get: { services.music.isEnabled }, set: changeMusic)
                    ).disabled(!canUseAccountActions || musicBusy || !services.canUseNativeSensors)
                    if services.music.authorization == .denied || services.music.authorization == .restricted
                    {
                        Text(
                            "Dostęp do biblioteki muzycznej jest wyłączony. Możesz zmienić go w ustawieniach iOS."
                        ).font(.caption)
                    }
                    Text("Działa z aplikacją Muzyka. Spotify i inne odtwarzacze nie są obecnie obsługiwane.")
                        .font(.caption)
                }.listRowBackground(Color.meddleTeal.opacity(0.10))
            }
            if category == nil || category == .privacy {
                Section("Prywatność i dane") {
                    Text(
                        "Dane okolicy odświeżają się podczas korzystania z aplikacji. Po przejściu w tło zatrzymujemy publikowanie i próbujemy ukryć profil; bez połączenia ostatni profil wygaśnie do 10 minut."
                    )
                    if services.usesGateway {
                        Text(
                            "Dokładna pozycja trafia do pośrednika przy wyszukiwaniu okolicy, także gdy profil jest ukryty. Do CloudKit trafia przybliżona pozycja. Wiadomości znikają z kanału po 2 godzinach."
                        )
                        if services.isGatewayDevelopment {
                            Text(
                                "Proces fizycznego kasowania i retencji zgłoszeń nadal wymaga odbioru w tym teście."
                            )
                            .font(.caption)
                        }
                        Text(
                            "Dane są przetwarzane w CloudKit i przez pośrednika Cloudflare. Aplikacja nie korzysta z analityki ani reklam. Mapę dostarcza OpenFreeMap; dostawca map otrzymuje adres IP oraz zapytania o oglądany obszar."
                        )
                        .accessibilityIdentifier("settings.native.privacy")
                        Button("Konto i usuwanie danych") {
                            guard canUseAccountActions else { return }
                            openNativeAccount?()
                            if showDismissButton { dismiss() }
                        }.disabled(!canUseAccountActions || openNativeAccount == nil).accessibilityIdentifier(
                            "settings.native.account")
                    } else {
                        Text(
                            "Tryb demonstracyjny korzysta z przykładowych danych w aplikacji."
                        )
                        Text(
                            "Dane demonstracyjne nie są wysyłane do serwera."
                        )
                        Button("Usuń moje dane i konto", role: .destructive) { confirmDeletion = true }
                            .disabled(!canUseAccountActions || deleting)
                    }
                }.listRowBackground(Color.meddleTeal.opacity(0.10))
            }
            if category == nil || category == .blocked {
                Section("Zablokowani użytkownicy") {
                    if services.session.blockedIDs.isEmpty {
                        Text("Nie blokujesz żadnych użytkowników.").foregroundStyle(.secondary)
                    }
                    ForEach(Array(services.session.blockedIDs).sorted(), id: \.self) { id in
                        HStack {
                            Text("Użytkownik \(id.prefix(6))…").font(.caption)
                            Spacer()
                            Button("Odblokuj") {
                                guard canUseAccountActions else { return }
                                Task {
                                    guard services.session.isForeground else { return }
                                    await services.session.block(userID: id, blocked: false)
                                }
                            }.disabled(!canUseAccountActions)
                        }
                    }
                }.listRowBackground(Color.meddleTeal.opacity(0.10))
            }
            if category == nil || category == .help {
                Section("Pomoc i zasady") {
                    Text(
                        "Bez gróźb, nękania i spamu. Zgłoś wiadomość przez jej menu. Zgłoszenia trafiają do obsługi usługi."
                    )
                    if let url = services.session.supportURL { Link("Kontakt z obsługą", destination: url) }
                    NavigationLink("Licencje i źródła mapy") {
                        ScrollView {
                            Text(mapLicenses).font(.caption).textSelection(.enabled).padding(20)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }.background(Color.meddleNavy).navigationTitle("Licencje mapy")
                    }.accessibilityIdentifier("settings.map.licenses")
                }.listRowBackground(Color.meddleTeal.opacity(0.10))
            }
        }
        .safeAreaInset(edge: .top) { SessionFeedback(session: services.session) }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if nameFocused {
                KeyboardDismissControl(identifier: "settings.keyboard.hide") { nameFocused = false }
            }
        }
        .scrollContentBackground(.hidden)
        .toolbarBackground(Color.meddleNavy, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .background(Color.meddleNavy)
        .listRowSpacing(12)
        .navigationTitle(category?.title ?? (showsGhostMode ? "Konto" : "Ustawienia"))
        .toolbar {
            if showDismissButton {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Gotowe") { dismiss() }.accessibilityIdentifier(
                        category == nil ? "settings.close" : "account.category.close")
                }
            }
        }
        .onAppear { name = services.session.name }
        .sheet(item: $sheet) { destination in
            Group {
                switch destination {
                case .editor(let session):
                    AvatarEditorView(
                        session: session, avatars: services.avatars,
                        previewSelection: services.avatarPreviewSelection
                    )
                    .presentationDetents([.large])
                case .report(let session):
                    AvatarReportView(session: session).presentationDetents([.large])
                }
            }
            .disabled(!canUseAccountActions)
            .overlay {
                if scenePhase == .background { Color.meddleNavy.ignoresSafeArea() }
            }
        }
        .confirmationDialog(
            "Usunąć Twoje konto, profil i wiadomości?", isPresented: $confirmDeletion,
            titleVisibility: .visible
        ) {
            Button("Usuń moje dane", role: .destructive, action: deleteData)
        } message: {
            Text(
                "Ta operacja jest nieodwracalna. Pseudonim i szkic na urządzeniu także zostaną usunięte.")
        }
    }
    private var mapLicenses: String {
        guard let url = Bundle.main.url(forResource: "MapLicenses", withExtension: "txt"),
            let value = try? String(contentsOf: url, encoding: .utf8)
        else {
            return
                "MapLibre Native (BSD-2-Clause). Dane © OpenStreetMap contributors, © OpenMapTiles. https://openfreemap.org/"
        }
        return value
    }

    private var canUseAccountActions: Bool { communityAccessReady && scenePhase == .active }

    private func closeTransientPresentations() {
        switch sheet {
        case .editor(let session): session.close()
        case .report(let session): session.close()
        case nil: break
        }
        confirmDeletion = false
        nameFocused = false
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { sheet = nil }
    }

    private func changeMusic(_ enabled: Bool) {
        if !enabled {
            services.music.disable()
            return
        }
        guard canUseAccountActions, services.canUseNativeSensors else { return }
        musicBusy = true
        Task {
            guard services.canUseNativeSensors else {
                musicBusy = false
                return
            }
            await services.music.enable()
            musicBusy = false
        }
    }
    private func openAvatar() {
        guard canUseAccountActions else { return }
        do {
            sheet = .editor(try services.openAvatarEditor())
            avatarError = nil
        } catch { avatarError = "Nie udało się otworzyć edytora zdjęcia. Sprawdź logowanie." }
    }
    private func deleteData() {
        guard canUseAccountActions else { return }
        deleting = true
        Task {
            await services.deleteOwnData()
            deleting = false
            if showDismissButton, !services.hasAcceptedPrivacy { dismiss() }
        }
    }
}
