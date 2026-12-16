import SwiftUI

enum AppInformationPage: String, CaseIterable, Identifiable {
    case privacy, rules, support, mapSources, about
    var id: String { rawValue }
    var title: String {
        switch self {
        case .privacy: "Prywatność"
        case .rules: "Zasady społeczności"
        case .support: "Pomoc i kontakt"
        case .mapSources: "Źródła i licencje mapy"
        case .about: "O aplikacji"
        }
    }
    var symbol: String {
        switch self {
        case .privacy: "hand.raised"
        case .rules: "text.book.closed"
        case .support: "questionmark.bubble"
        case .mapSources: "map"
        case .about: "info.circle"
        }
    }
}

struct AppSidePanel: View {
    let close: () -> Void
    let select: (AppInformationPage) -> Void
    #if DEBUG
        var testProfilesVisible: Binding<Bool>? = nil
    #endif

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Color.black.opacity(0.5).ignoresSafeArea()
                    .contentShape(Rectangle()).onTapGesture(perform: close)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 24) {
                    HStack {
                        Label("ECHOES", systemImage: "waveform")
                            .font(.headline.monospaced()).foregroundStyle(Color.meddleTeal)
                        Spacer()
                        Button(action: close) {
                            Image(systemName: "xmark").frame(width: 44, height: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain).accessibilityLabel("Zamknij menu")
                        .accessibilityIdentifier("app.menu.close")
                    }
                    Text("Informacje i pomoc").font(.title2.bold())
                        .accessibilityAddTraits(.isHeader)
                    ScrollView {
                        VStack(spacing: 10) {
                            #if DEBUG
                                if let testProfilesVisible {
                                    Toggle(isOn: testProfilesVisible) {
                                        Label("Pokaż profile testowe", systemImage: "person.2")
                                            .font(.subheadline.weight(.semibold))
                                    }
                                    .padding(16)
                                    .background(
                                        Color.meddleTeal.opacity(0.10), in: RoundedRectangle(cornerRadius: 16)
                                    )
                                    .accessibilityIdentifier("app.menu.testProfiles")
                                }
                            #endif
                            ForEach(AppInformationPage.allCases) { page in
                                Button {
                                    select(page)
                                } label: {
                                    HStack(spacing: 14) {
                                        Image(systemName: page.symbol)
                                            .foregroundStyle(Color.meddleCoral).frame(width: 26)
                                        Text(page.title).font(.subheadline.weight(.semibold))
                                            .foregroundStyle(.white).multilineTextAlignment(.leading)
                                        Spacer(minLength: 0)
                                        Image(systemName: "chevron.right").font(.caption)
                                            .foregroundStyle(Color.meddleTeal)
                                    }
                                    .padding(16).frame(maxWidth: .infinity, alignment: .leading)
                                    .background(
                                        Color.meddleTeal.opacity(0.10), in: RoundedRectangle(cornerRadius: 16)
                                    )
                                }.buttonStyle(.plain)
                                    .accessibilityIdentifier("app.menu." + page.rawValue)
                            }
                        }
                    }
                    Text("Echoes").font(.caption.monospaced()).foregroundStyle(.secondary)
                }
                .padding(20)
                .frame(width: min(340, geometry.size.width * 0.88), height: geometry.size.height)
                .background(Color.meddleNavy.ignoresSafeArea(edges: .bottom))
                .overlay(alignment: .trailing) { Color.meddleTeal.opacity(0.22).frame(width: 1) }
                .accessibilityElement(children: .contain)
                .accessibilityAddTraits(.isModal)
                .accessibilityAction(.escape, close)
            }
        }
    }
}

struct AppInformationView: View {
    @Environment(\.dismiss) private var dismiss
    let page: AppInformationPage
    let supportURL: URL?
    let usesGateway: Bool
    let isDevelopment: Bool

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    Image(systemName: page.symbol).font(.largeTitle).foregroundStyle(Color.meddleCoral)
                    content
                }
                .frame(maxWidth: .infinity, alignment: .leading).padding(24)
            }
            .background(Color.meddleNavy)
            .navigationTitle(page.title).navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Color.meddleNavy, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Gotowe") { dismiss() }.accessibilityIdentifier("app.information.close")
                }
            }
        }
        .tint(Color.meddleCoral).preferredColorScheme(.dark)
        .presentationBackground(Color.meddleNavy)
        .accessibilityIdentifier("app.information." + page.rawValue)
    }

    @ViewBuilder private var content: some View {
        switch page {
        case .privacy:
            information(
                "Lokalizacja i widoczność",
                "Dane okolicy odświeżają się podczas korzystania z aplikacji. Jeśli włączysz udostępnianie w tle, widoczny profil może odświeżać położenie i utwór także przy zablokowanym ekranie. Po zakończeniu udostępniania bez połączenia ostatni profil wygaśnie do 10 minut."
            )
            if usesGateway {
                information(
                    "Przetwarzanie danych",
                    "Dokładna pozycja trafia do pośrednika, gdy korzystasz z funkcji w okolicy. Na mapie inni widzą przybliżony punkt, a jego dokładność wybierasz w zakładce Konto. Jeśli włączysz udostępnianie w tle, Echoes może przesyłać przybliżony punkt i utwór także po zablokowaniu ekranu. Wiadomości znikają z kanału po 2 godzinach."
                )
                information(
                    "Dostawcy usług",
                    "Dane są przetwarzane w CloudKit i przez pośrednika Cloudflare. Aplikacja nie korzysta z analityki ani reklam. Mapę dostarcza OpenFreeMap; dostawca map otrzymuje adres IP oraz zapytania o oglądany obszar."
                )
                if isDevelopment {
                    Text(
                        "To wersja Development. Proces fizycznego kasowania i retencji zgłoszeń nadal wymaga odbioru."
                    )
                    .font(.caption).foregroundStyle(.secondary)
                }
            } else {
                information(
                    "Dane demonstracyjne",
                    "Tryb demonstracyjny korzysta z przykładowych danych w aplikacji. Dane demonstracyjne nie są wysyłane do serwera."
                )
            }
            information(
                "Twoje konto",
                "Tryb duszka, listę blokad i zarządzanie własnymi danymi znajdziesz w zakładce Konto.")
        case .rules:
            information(
                "Szanuj innych",
                "Bez gróźb, nękania i spamu. Zgłoś wiadomość przez jej menu. Zgłoszenia trafiają do obsługi usługi."
            )
            information(
                "Blokowanie",
                "Użytkownika możesz zablokować z jego profilu. Listą blokad zarządzasz w zakładce Konto.")
        case .support:
            information("Potrzebujesz pomocy?", "Tutaj znajdziesz kontakt do obsługi Echoes.")
            if let supportURL {
                Link(destination: supportURL) {
                    Label("Skontaktuj się z pomocą", systemImage: "arrow.up.right.square")
                }.accessibilityIdentifier("app.support.link")
            } else {
                Text("Kontakt do pomocy zostanie dodany przed udostępnieniem aplikacji.")
                    .foregroundStyle(.secondary).accessibilityIdentifier("app.support.pending")
            }
            information("Zgłaszanie treści", "Wiadomość możesz zgłosić bezpośrednio przez jej menu w czacie.")
        case .mapSources:
            information(
                "Mapa Echoes",
                "Mapę wyświetla MapLibre Native. Kafelki dostarcza OpenFreeMap, w schemacie OpenMapTiles, na podstawie danych OpenStreetMap. Styl mapy został przygotowany dla Echoes."
            )
            Link(
                "© OpenStreetMap contributors",
                destination: URL(string: "https://www.openstreetmap.org/copyright")!)
            Link("© OpenMapTiles", destination: URL(string: "https://openmaptiles.org/")!)
            Link("OpenFreeMap", destination: URL(string: "https://openfreemap.org/")!)
            Divider().overlay(Color.meddleTeal)
            Text(mapLicenses).font(.caption).textSelection(.enabled)
                .accessibilityIdentifier("app.map.licenses")
        case .about:
            information("Echoes", "Muzyka i ludzie w Twojej okolicy.")
            information("Wersja", Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—")
        }
    }

    private func information(_ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.headline).foregroundStyle(Color.meddleTeal)
                .accessibilityAddTraits(.isHeader)
            Text(detail).font(.body).foregroundStyle(.white.opacity(0.88))
        }
    }

    private var mapLicenses: String {
        guard let url = Bundle.main.url(forResource: "MapLicenses", withExtension: "txt"),
            let value = try? String(contentsOf: url, encoding: .utf8)
        else { return "MapLibre Native (BSD-2-Clause). Dane © OpenStreetMap contributors, © OpenMapTiles." }
        return value
    }
}
