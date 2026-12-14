import AuthenticationServices
import EchoesCloudKit
import SwiftUI
import UIKit

/// Shared account navigation. The build and bundled configuration select the credential recipient.
struct GatewayAccountRootView: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var runtime: GatewayApplicationRuntime?
    @State private var path: [Destination] = []
    @State private var anchor = GatewayPresentationWindow()
    @State private var configurationFailed = false
    @State private var confirmation: SessionConfirmation?
    @State private var presentationError: String?
    private let isDevelopmentInterface: Bool

    init() { isDevelopmentInterface = false }
    #if DEBUG
        fileprivate init(development: Bool) { isDevelopmentInterface = development }
    #endif

    private var isAuthenticationTrial: Bool {
        #if DEBUG
            Bundle.main.object(forInfoDictionaryKey: "EchoesGatewayAuthenticationTrial") as? Bool == true
        #else
            false
        #endif
    }

    private var isLifecycleTrial: Bool {
        #if DEBUG
            isAuthenticationTrial
                || Bundle.main.object(forInfoDictionaryKey: "EchoesGatewayLifecycleTrial") as? Bool == true
        #else
            false
        #endif
    }

    private var trialDescription: String {
        guard isDevelopmentInterface else {
            return "Zaloguj się kontem Apple, aby korzystać ze swojego profilu, mapy i czatu w okolicy."
        }
        if isAuthenticationTrial {
            return "Kontrolowana próba logowania i sesji. Potwierdź logowanie w arkuszu Apple."
        }
        if isLifecycleTrial {
            return "Kontrolowana próba sesji i usunięcia konta."
        }
        return
            "Kontrolowany test Development. Mapa i czat używają nowego adaptera; zwykła wersja aplikacji nie jest jeszcze przełączona."
    }

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if configurationFailed {
                    GatewayAuthUnavailableView(isDevelopment: isDevelopmentInterface)
                } else if let runtime {
                    if isDevelopmentInterface || isLifecycleTrial {
                        accountForm(runtime)
                    } else {
                        ordinaryEntry(runtime)
                    }
                } else {
                    GatewayStartupView()
                }
            }
            .navigationTitle(isDevelopmentInterface ? "Logowanie — Development" : "Echoes")
            .navigationDestination(for: Destination.self) { destination in
                if let runtime, !isAuthenticationTrial,
                    !isLifecycleTrial || destination == .deletion
                {
                    switch destination {
                    case .reports:
                        ReportReviewView(
                            host: runtime.reportReviews, isCurrent: { path.last == .reports },
                            beforeOpening: { runtime.prepareReportReview() })
                    case .photoReports:
                        AvatarReportReviewView(
                            host: runtime.avatarReportReviews, isCurrent: { path.last == .photoReports },
                            beforeOpening: { runtime.prepareReportReview() })
                    case .moderation:
                        AvatarReviewView(
                            host: runtime.avatarReviews, isCurrent: { path.last == .moderation },
                            beforeOpening: { runtime.prepareReportReview() })
                    case .account:
                        accountForm(runtime).navigationTitle("Konto")
                    case .deletion: GatewayAccountDeletionView(host: runtime.deletion)
                    case .community(let id):
                        if runtime.community.isCurrent(id), runtime.communityPresentationID == id,
                            let services = runtime.communityServices
                        {
                            ContentView(
                                services: services, usesNavigationStack: false,
                                openNativeAccount: {
                                    guard runtime.community.isCurrent(id) else { return }
                                    path = isDevelopmentInterface ? [.deletion] : [.account]
                                }
                            ).id(id)
                                .navigationBarBackButtonHidden(!isDevelopmentInterface)
                        } else {
                            ContentUnavailableView("Sesja została zamknięta", systemImage: "lock")
                        }
                    }
                }
            }
        }
        .preferredColorScheme(isDevelopmentInterface ? nil : .dark)
        .tint(.meddleCoral)
        .background(GatewayWindowReader(anchor: anchor).frame(width: 0, height: 0))
        .confirmationDialog(
            confirmation?.title ?? "",
            isPresented: Binding(
                get: { confirmation != nil },
                set: { if !$0 { confirmation = nil } }), titleVisibility: .visible,
            presenting: confirmation
        ) { action in
            Button(action.button, role: .destructive) {
                Task {
                    guard let host = runtime?.authentication else { return }
                    switch action {
                    case .logoutAll(let expectedAccountID):
                        guard host.accountID == expectedAccountID, host.phase == .ready else {
                            return
                        }
                        await host.signOut(allDevices: true)
                    case .reset: await host.resetSessions()
                    }
                }
            }
        } message: { action in
            Text(action.message)
        }
        .onChange(of: runtime?.authentication.canResetSessions) { _, canReset in
            if canReset != true, confirmation == .reset { confirmation = nil }
        }
        .task {
            await prepare()
            while !Task.isCancelled {
                runtime?.community.reconcileAuthorization()
                do { try await Task.sleep(for: .seconds(1)) } catch { break }
            }
        }
        .task(id: automaticCommunityRequest) {
            guard automaticCommunityRequest != nil, presentationError == nil, let runtime else { return }
            await openCommunity(runtime)
        }
        .onChange(of: runtime?.authentication.phase) { _, phase in
            if phase == .signedOut, path == [.account] { path = [] }
        }
        .onChange(of: runtime?.authentication.authenticatedIdentity) { _, _ in
            confirmation = nil
            presentationError = nil
            runtime?.reconcileCommunityOpening()
            runtime?.avatarReportReviews.invalidate()
            runtime?.deletion.authenticationChanged()
        }
        .onChange(of: runtime?.authentication.accountID) { _, accountID in
            guard isDevelopmentInterface, isLifecycleTrial, let accountID, UUID(uuidString: accountID) != nil
            else {
                return
            }
            // This non-secret test identifier binds operator cleanup to the phone's actual login.
            // Capture only this prefixed line locally; never write Apple credentials or tokens.
            FileHandle.standardOutput.write(
                Data("ECHOES_GATEWAY_AUTH_TRIAL accountID=\(accountID)\n".utf8))
        }
        .onChange(of: runtime?.community.presentation?.id) { _, id in
            if id == nil, path.contains(where: { $0.communityID != nil }) { path = [] }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active {
                runtime?.invalidateCommunityOpening()
                runtime?.avatarReportReviews.setForeground(false)
            }
            if phase == .background {
                runtime?.authentication.suspend()
                runtime?.deletion.suspend()
            } else if phase == .active {
                Task {
                    if runtime?.authentication.phase != .ready {
                        await runtime?.authentication.activate()
                    }
                }
            }
        }
        .onChange(of: path) { previous, current in
            runtime?.reconcileCommunityOpening()
            if current.last != .photoReports { runtime?.avatarReportReviews.setForeground(false) }
            let closing = previous.compactMap(\.communityID).first
            Task {
                if let closing, !current.contains(.community(closing)) {
                    await runtime?.closeCommunity(closing)
                }
                // A forced close already carries an authentication error. Restoring immediately
                // would clear that error and silently return to "Zalogowano" after a failed save.
                if isDevelopmentInterface, path.isEmpty, current.isEmpty {
                    await runtime?.authentication.refreshAfterNavigation()
                }
            }
        }
        .onDisappear {
            runtime?.invalidateCommunityOpening()
            runtime?.avatarReportReviews.setForeground(false)
            runtime?.authentication.stop()
            runtime?.deletion.stop()
        }
    }

    private var automaticCommunityRequest: GatewayCommunityAuthorization? {
        guard !isDevelopmentInterface, !isLifecycleTrial, scenePhase == .active, path.isEmpty else {
            return nil
        }
        return runtime?.authentication.communityAuthorization
    }

    private func openCommunity(_ runtime: GatewayApplicationRuntime) async {
        guard !runtime.openingCommunity, path.isEmpty, scenePhase == .active else { return }
        let authorization = runtime.authentication.communityAuthorization
        presentationError = nil
        do {
            let id = try await runtime.openCommunity(isCurrent: {
                scenePhase == .active && path.isEmpty
            })
            guard !Task.isCancelled, scenePhase == .active, path.isEmpty else {
                runtime.discardCommunity(id)
                return
            }
            path = [.community(id)]
        } catch {
            guard !Task.isCancelled, scenePhase == .active, path.isEmpty,
                runtime.authentication.communityAuthorization == authorization
            else { return }
            presentationError = error.localizedDescription
        }
    }

    @ViewBuilder private func ordinaryEntry(_ runtime: GatewayApplicationRuntime) -> some View {
        let host = runtime.authentication
        switch host.phase {
        case .suspended, .checking, .signingOut, .resettingSessions:
            GatewayStartupView()
        case .ready:
            if let presentationError {
                ContentUnavailableView {
                    Label("Nie udało się otworzyć okolicy", systemImage: "wifi.exclamationmark")
                } description: {
                    Text(presentationError).accessibilityIdentifier("gateway.auth.error")
                } actions: {
                    Button("Spróbuj ponownie") { Task { await openCommunity(runtime) } }
                        .buttonStyle(.borderedProminent).accessibilityIdentifier("gateway.auth.community")
                }
            } else {
                GatewayStartupView()
            }
        case .signedOut, .unavailable, .signingIn:
            GatewaySignInWelcomeView(
                anchor: anchor, isBusy: host.isBusy, errorMessage: host.errorMessage,
                canResetSessions: host.canResetSessions,
                resetCompleted: host.resetCompleted, logoutUnconfirmed: host.logoutUnconfirmed,
                signIn: { Task { await host.signIn() } },
                retry: { Task { await host.activate() } },
                reset: { confirmation = .reset },
                openDeletion: { path = [.deletion] })
        }
    }

    @ViewBuilder private func accountForm(_ runtime: GatewayApplicationRuntime) -> some View {
        let host = runtime.authentication
        Form {
            Section(isDevelopmentInterface ? "Logowanie Apple" : "Sesja") {
                if isDevelopmentInterface {
                    Text(trialDescription).font(.caption).foregroundStyle(.secondary)
                }
                if host.phase == .ready {
                    Label("Zalogowano", systemImage: "checkmark.circle")
                        .accessibilityIdentifier("gateway.auth.ready")
                    if isDevelopmentInterface, isLifecycleTrial, let accountID = host.accountID {
                        LabeledContent("Identyfikator testu", value: accountID)
                            .accessibilityIdentifier("gateway.auth.trialAccount")
                    }
                    Button("Wyloguj to urządzenie") { Task { await host.signOut() } }
                    Button("Wyloguj wszystkie urządzenia", role: .destructive) {
                        if let accountID = host.accountID {
                            confirmation = .logoutAll(accountID)
                        }
                    }
                } else {
                    GatewayAppleSignInControl(
                        anchor: anchor,
                        enabled: host.phase == .signedOut || host.phase == .unavailable
                    ) {
                        Task { await host.signIn() }
                    }
                    .frame(height: 50).accessibilityIdentifier("gateway.auth.signIn")
                    if host.isBusy {
                        ProgressView("Sprawdzanie konta…")
                    }
                    Button("Sprawdź ponownie") { Task { await host.activate() } }
                        .disabled(host.isBusy)
                    if host.canResetSessions {
                        Button("Wyloguj poprzednie sesje", role: .destructive) {
                            confirmation = .reset
                        }
                        .disabled(host.isBusy).accessibilityIdentifier(
                            "gateway.auth.resetSessions")
                    }
                }
            }
            if !isLifecycleTrial, isDevelopmentInterface {
                Section(isDevelopmentInterface ? "Okolica — Development" : "Okolica") {
                    Button("Otwórz mapę i czat") {
                        Task { await openCommunity(runtime) }
                    }.disabled(host.phase != .ready || runtime.openingCommunity)
                        .accessibilityIdentifier(
                            "gateway.auth.community")
                }
            }
            if !isAuthenticationTrial {
                Section("Konto") {
                    if !isLifecycleTrial, isDevelopmentInterface {
                        NavigationLink("Zgłoszenia", value: Destination.reports)
                            .disabled(host.phase != .ready || runtime.openingCommunity)
                            .accessibilityIdentifier("gateway.auth.reports")
                        if GatewayApplicationRuntime.avatarFeaturesEnabled {
                            NavigationLink("Zgłoszenia zdjęć", value: Destination.photoReports)
                                .disabled(host.phase != .ready || runtime.openingCommunity)
                                .accessibilityIdentifier("gateway.auth.photoReports")
                            NavigationLink("Ocena zdjęć", value: Destination.moderation)
                                .disabled(host.phase != .ready || runtime.openingCommunity)
                                .accessibilityIdentifier("gateway.auth.moderation")
                        }
                    }
                    NavigationLink("Usuwanie konta", value: Destination.deletion)
                        .disabled(host.isBusy).accessibilityIdentifier(
                            "gateway.auth.deletion")
                }
            }
            if let error = presentationError ?? host.errorMessage {
                Section { Text(error).accessibilityIdentifier("gateway.auth.error") }
            }
            if host.logoutUnconfirmed {
                Section {
                    Text("Wylogowano lokalnie. Serwer nie potwierdził unieważnienia sesji.")
                }
            }
            if host.resetCompleted {
                Section {
                    Text("Poprzednie sesje wylogowane. Zaloguj się ponownie.")
                        .accessibilityIdentifier("gateway.auth.resetCompleted")
                }
            }
        }
    }

    private enum SessionConfirmation: Equatable {
        case logoutAll(String)
        case reset
        var title: String {
            self == .reset ? "Wylogować poprzednie sesje Echoes?" : "Wylogować wszystkie urządzenia?"
        }
        var button: String { self == .reset ? "Potwierdź przez Apple" : "Wyloguj wszystkie" }
        var message: String {
            self == .reset
                ? "Wyloguje wszystkie sesje tego konta w Echoes. Potwierdzisz tożsamość przez Apple, a następnie zalogujesz się ponownie."
                : "Na wszystkich urządzeniach będzie potrzebne ponowne logowanie."
        }
    }

    private enum Destination: Hashable {
        case account
        case reports
        case photoReports
        case deletion
        case moderation
        case community(UUID)
        var communityID: UUID? {
            if case .community(let id) = self { return id }
            return nil
        }
    }
    private func makeRuntime() throws -> GatewayApplicationRuntime {
        #if DEBUG
            // Existing diagnostic bundles retain their bounded activation. An ordinary Debug
            // application must explicitly bundle its Development deployment instead.
            guard Bundle.main.object(forInfoDictionaryKey: "EchoesGatewayApplication") != nil else {
                return try GatewayApplicationRuntime(anchor: { [weak anchor] in anchor?.window })
            }
            let configuration = try GatewayApplicationConfiguration(
                infoDictionary: Bundle.main.infoDictionary ?? [:],
                bundleIdentifier: Bundle.main.bundleIdentifier, expectedEnvironment: .development)
            return try GatewayApplicationRuntime(
                application: configuration, anchor: { [weak anchor] in anchor?.window })
        #else
            let configuration = try GatewayApplicationConfiguration(
                infoDictionary: Bundle.main.infoDictionary ?? [:],
                bundleIdentifier: Bundle.main.bundleIdentifier)
            return try GatewayApplicationRuntime(
                application: configuration, anchor: { [weak anchor] in anchor?.window })
        #endif
    }

    private func prepare() async {
        guard runtime == nil, !configurationFailed else { return }
        do {
            let current = try makeRuntime()
            runtime = current
            if scenePhase == .active { await current.authentication.activate() }
        } catch {
            configurationFailed = true
            FileHandle.standardOutput.write(Data("ECHOES_GATEWAY_AUTH_CHECK state=unconfigured\n".utf8))
        }
    }
}

/// A single neutral transition; never renders consent or account controls speculatively.
struct GatewayStartupView: View {
    var identifier = "gateway.entry.loading"
    var body: some View {
        ZStack {
            Color.meddleNavy
            RadialGradient(
                colors: [.meddleTeal.opacity(0.2), .meddleNavy],
                center: .center, startRadius: 5, endRadius: 300)
            VStack {
                Spacer()
                Text("ECHOES").font(.system(size: 50, weight: .black, design: .monospaced))
                    .tracking(8).foregroundStyle(.white)
                    .shadow(color: .meddleCoral.opacity(0.8), radius: 15)
                    .minimumScaleFactor(0.6).lineLimit(1)
                Spacer()
                VStack(spacing: 15) {
                    EchoesLoadingBar().frame(width: 150, height: 4)
                        .accessibilityIdentifier("gateway.entry.progress")
                    Text("Otwieranie Echoes…").font(.caption2).foregroundStyle(Color.meddleTeal)
                }.padding(.bottom, 60)
            }.padding(.horizontal, 24)
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier(identifier)
    }
}

/// Indeterminate activity, not a simulated percentage or a minimum launch delay.
private struct EchoesLoadingBar: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var advanced = false
    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.1))
                Capsule().fill(Color.meddleCoral).frame(width: geometry.size.width * 0.35)
                    .offset(x: advanced ? geometry.size.width * 0.65 : 0)
            }.clipped()
        }
        .accessibilityElement(children: .ignore).accessibilityLabel("Ładowanie")
        .accessibilityValue("W toku")
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { advanced = true }
        }
    }
}

struct GatewaySignInWelcomeView: View {
    let anchor: GatewayPresentationWindow
    var isBusy = false
    var errorMessage: String? = nil
    var canResetSessions = false
    var resetCompleted = false
    var logoutUnconfirmed = false
    let signIn: @MainActor @Sendable () -> Void
    let retry: () -> Void
    let reset: () -> Void
    let openDeletion: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Spacer(minLength: 48)
                Label("ECHOES", systemImage: "waveform")
                    .font(.largeTitle.bold().monospaced()).foregroundStyle(Color.meddleTeal)
                Text("Usłysz swoją okolicę").font(.title2.bold())
                Text("Poznaj osoby w pobliżu, odkrywaj muzykę i dołącz do rozmowy.")
                    .foregroundStyle(.secondary)
                GatewayAppleSignInControl(anchor: anchor, enabled: !isBusy, action: signIn)
                    .frame(height: 52).accessibilityIdentifier("gateway.auth.signIn")
                if isBusy { ProgressView("Logowanie…") }
                if let errorMessage {
                    Text(errorMessage).foregroundStyle(Color.meddleCoral)
                        .accessibilityIdentifier("gateway.auth.error")
                    Button("Spróbuj ponownie", action: retry).disabled(isBusy)
                }
                if canResetSessions {
                    Button("Wyloguj poprzednie sesje", role: .destructive, action: reset)
                        .disabled(isBusy).accessibilityIdentifier("gateway.auth.resetSessions")
                }
                if resetCompleted {
                    Text("Poprzednie sesje wylogowane. Zaloguj się ponownie.")
                        .accessibilityIdentifier("gateway.auth.resetCompleted")
                }
                if logoutUnconfirmed {
                    Text("Wylogowano lokalnie. Serwer nie potwierdził unieważnienia sesji.")
                }
                Text("Twój profil jest domyślnie ukryty. Widoczność włączasz samodzielnie na mapie.")
                    .font(.footnote).foregroundStyle(.secondary)
                Button("Konto i usuwanie danych", action: openDeletion)
                    .font(.footnote).accessibilityIdentifier("gateway.auth.deletion")
                Spacer(minLength: 24)
            }.padding(24).frame(maxWidth: 480).frame(maxWidth: .infinity)
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.meddleNavy).preferredColorScheme(.dark).tint(.meddleCoral)
    }
}

private struct GatewayAuthUnavailableView: View {
    let isDevelopment: Bool
    var body: some View {
        ContentUnavailableView(
            "Logowanie nieaktywne", systemImage: "person.crop.circle.badge.exclamationmark",
            description: Text(
                isDevelopment
                    ? "Ten test wymaga przygotowanej konfiguracji Development. Żadne dane logowania nie są teraz wysyłane."
                    : "Logowanie jest niedostępne w tej wersji aplikacji."
            )
        )
        .accessibilityIdentifier("gateway.auth.unconfigured")
    }
}

private struct GatewayAppleSignInControl: UIViewRepresentable {
    let anchor: GatewayPresentationWindow
    let enabled: Bool
    let action: @MainActor @Sendable () -> Void
    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }
    func makeUIView(context: Context) -> WindowTrackingAppleControl {
        let view = WindowTrackingAppleControl()
        view.button.addTarget(
            context.coordinator, action: #selector(Coordinator.handleSignInPress), for: .touchUpInside)
        return view
    }
    func updateUIView(_ view: WindowTrackingAppleControl, context: Context) {
        context.coordinator.parent = self
        view.button.isEnabled = enabled
    }
    @MainActor final class Coordinator: NSObject {
        var parent: GatewayAppleSignInControl
        init(parent: GatewayAppleSignInControl) { self.parent = parent }
        @objc func handleSignInPress() { parent.action() }
    }
}

private final class WindowTrackingAppleControl: UIView {
    let button = ASAuthorizationAppleIDButton(type: .signIn, style: .black)
    init() {
        super.init(frame: .zero)
        button.translatesAutoresizingMaskIntoConstraints = false
        addSubview(button)
        NSLayoutConstraint.activate([
            button.leadingAnchor.constraint(equalTo: leadingAnchor),
            button.trailingAnchor.constraint(equalTo: trailingAnchor),
            button.topAnchor.constraint(equalTo: topAnchor),
            button.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }
    required init?(coder: NSCoder) { nil }
}

#if DEBUG
    /// Reuses ordinary entry components without constructing a runtime or opening Apple auth.
    struct GatewayEntryPreviewView: View {
        let mode: String
        @State private var anchor = GatewayPresentationWindow()
        var body: some View {
            NavigationStack {
                if mode == "loading" {
                    GatewayStartupView()
                } else if mode == "sign-in" {
                    GatewaySignInWelcomeView(
                        anchor: anchor, signIn: {}, retry: {}, reset: {}, openDeletion: {})
                } else {
                    ContentUnavailableView("Nieznany podgląd", systemImage: "exclamationmark.triangle")
                }
            }
            .background(GatewayWindowReader(anchor: anchor).frame(width: 0, height: 0))
            .safeAreaInset(edge: .bottom) {
                Text("Podgląd UI • bez logowania i backendu").font(.caption)
                    .frame(maxWidth: .infinity).padding(6).background(.yellow.opacity(0.2))
            }
        }
    }

    struct GatewayAuthCheckView: View {
        var body: some View { GatewayAccountRootView(development: true) }
    }

    #Preview("Nieaktywna konfiguracja") { GatewayAuthUnavailableView(isDevelopment: false) }
    #Preview("Przycisk Apple") {
        GatewayAppleSignInControl(anchor: GatewayPresentationWindow(), enabled: true, action: {}).frame(
            height: 50
        ).padding()
    }
#endif
