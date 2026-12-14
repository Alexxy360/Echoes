import AuthenticationServices
import EchoesCloudKit
import EchoesCore
import SwiftUI
import UIKit

/// Owns the entire entry lifetime. Startup is a single layer above navigation, never a map overlay.
struct GatewayAccountRootView: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var runtime: GatewayApplicationRuntime?
    @State private var path: [Destination] = []
    @State private var anchor = GatewayPresentationWindow()
    @State private var startupWork = GatewayStartupWork()
    @State private var authenticationActivationEpoch = UUID()
    @State private var preparedCommunityID: UUID?
    @State private var readyCommunityID: UUID?
    @State private var configurationFailed = false
    @State private var confirmation: SessionConfirmation?
    @State private var presentationError: String?
    private let isDevelopmentInterface: Bool
    private let makeRuntimeOverride: (@MainActor () async throws -> GatewayApplicationRuntime)?

    init() {
        isDevelopmentInterface = false
        makeRuntimeOverride = nil
    }
    #if DEBUG
        fileprivate init(development: Bool) {
            isDevelopmentInterface = development
            makeRuntimeOverride = nil
        }
        init(makeRuntime: @escaping @MainActor () async throws -> GatewayApplicationRuntime) {
            isDevelopmentInterface = false
            makeRuntimeOverride = makeRuntime
        }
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
    private var isOrdinary: Bool { !isDevelopmentInterface && !isLifecycleTrial }
    private var trialDescription: String {
        if isAuthenticationTrial {
            return "Kontrolowana próba logowania i sesji. Potwierdź logowanie w arkuszu Apple."
        }
        if isLifecycleTrial { return "Kontrolowana próba sesji i usunięcia konta." }
        return "Narzędzia diagnostyczne CloudKit Development."
    }

    private var preparedServices: AppServices? {
        guard let runtime, let id = preparedCommunityID,
            runtime.communityPresentationID == id, runtime.community.isCurrent(id)
        else { return nil }
        return runtime.communityServices
    }
    private var mapIsReady: Bool {
        guard let id = preparedCommunityID, readyCommunityID == id, let services = preparedServices else {
            return false
        }
        return services.hasAcceptedPrivacy && services.session.phase == .ready
    }
    private var showsStartup: Bool {
        guard isOrdinary, path.isEmpty, !configurationFailed else { return false }
        guard let runtime else { return true }
        switch runtime.authentication.phase {
        case .suspended, .checking, .signingIn, .signingOut, .resettingSessions: return true
        case .ready:
            if presentationError != nil { return false }
            guard let services = preparedServices else { return true }
            switch services.entryState {
            case .loading: return true
            case .profileUnavailable, .needsConsent: return false
            case .ready: return !mapIsReady && services.session.phase != .failed
            }
        case .signedOut, .unavailable: return false
        }
    }

    var body: some View {
        identityObservedPresentation
        .onChange(of: scenePhase) { _, phase in sceneChanged(phase) }
        .onChange(of: path) { previous, current in pathChanged(previous: previous, current: current) }
        .onDisappear {
            authenticationActivationEpoch = UUID()
            startupWork.invalidate()
            runtime?.invalidateCommunityOpening()
            runtime?.avatarReportReviews.setForeground(false)
            runtime?.authentication.stop()
            runtime?.deletion.stop()
        }
    }

    private var navigationPresentation: some View {
        ZStack {
            Color.meddleNavy.ignoresSafeArea()
            NavigationStack(path: $path) {
                Group {
                    if configurationFailed {
                        GatewayAuthUnavailableView(isDevelopment: isDevelopmentInterface)
                    } else if let runtime {
                        if isOrdinary { ordinaryEntry(runtime) } else { accountForm(runtime) }
                    } else {
                        Color.meddleNavy
                    }
                }
                .navigationTitle(isDevelopmentInterface ? "Logowanie — Development" : "")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar(isOrdinary && !mapIsReady ? .hidden : .visible, for: .navigationBar)
                .navigationDestination(for: Destination.self) { destination in
                    destinationView(destination).toolbar(.visible, for: .navigationBar)
                }
            }
            .accessibilityHidden(showsStartup)
            .allowsHitTesting(!showsStartup)
            if showsStartup {
                GatewayStartupView().ignoresSafeArea().zIndex(1)
            }
            if scenePhase == .background {
                Color.meddleNavy.ignoresSafeArea().zIndex(2).accessibilityHidden(true)
            }
        }
    }

    private var confirmationPresentation: some View {
        navigationPresentation
        .preferredColorScheme(isDevelopmentInterface ? nil : .dark).tint(.meddleCoral)
        .background(GatewayWindowReader(anchor: anchor).frame(width: 0, height: 0))
        .confirmationDialog(
            confirmation?.title ?? "",
            isPresented: Binding(
                get: { confirmation != nil }, set: { if !$0 { confirmation = nil } }),
            titleVisibility: .visible, presenting: confirmation
        ) { action in
            Button(action.button, role: .destructive) {
                Task {
                    guard let host = runtime?.authentication else { return }
                    switch action {
                    case .logoutAll(let account):
                        guard host.accountID == account, host.phase == .ready else { return }
                        await host.signOut(allDevices: true)
                    case .reset: await host.resetSessions()
                    }
                }
            }
        } message: {
            Text($0.message)
        }
        .onChange(of: runtime?.authentication.canResetSessions) { _, canReset in
            if canReset != true, confirmation == .reset { confirmation = nil }
        }
    }

    private var startupObservedPresentation: some View {
        confirmationPresentation
        .task {
            await prepare()
            while !Task.isCancelled {
                runtime?.community.reconcileAuthorization()
                do { try await Task.sleep(for: .seconds(1)) } catch { break }
            }
        }
        .task(id: automaticCommunityRequest) {
            guard automaticCommunityRequest != nil, let runtime else { return }
            await openCommunity(runtime)
        }
        .onChange(of: authenticationActivationTarget, initial: true) { _, target in
            let activation = UUID()
            authenticationActivationEpoch = activation
            guard target != nil, let host = runtime?.authentication,
                host.phase != .ready || host.isCommunityAccessPaused
            else { return }
            // Observe runtime availability AND the current scene together. The async factory may
            // finish after the active transition; its captured View must not decide activation.
            // Keep this caller independent of inactive transitions caused by native Apple sheets.
            Task {
                // A background transition can precede this queued task's first instruction.
                // Read the persistent epoch, not the View's earlier scenePhase snapshot.
                guard authenticationActivationEpoch == activation else { return }
                if host.isCommunityAccessPaused { await host.resumeCommunityAccess() }
                else { await host.activate() }
            }
        }
    }

    private var identityObservedPresentation: some View {
        startupObservedPresentation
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
            else { return }
            FileHandle.standardOutput.write(Data("ECHOES_GATEWAY_AUTH_TRIAL accountID=\(accountID)\n".utf8))
        }
        .onChange(of: runtime?.community.presentation?.id) { _, id in
            if id == nil {
                preparedCommunityID = nil
                readyCommunityID = nil
                if path.contains(where: { $0.communityID != nil }) { path = [] }
            }
        }
    }

    @ViewBuilder private func destinationView(_ destination: Destination) -> some View {
        if let runtime, !isAuthenticationTrial, !isLifecycleTrial || destination == .deletion {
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
            case .account: accountForm(runtime).navigationTitle("Konto")
            case .deletion: GatewayAccountDeletionView(host: runtime.deletion)
            case .community(let id):
                if runtime.community.isCurrent(id), runtime.communityPresentationID == id,
                    let services = runtime.communityServices
                {
                    ContentView(
                        services: services, usesNavigationStack: false,
                        openNativeAccount: { path = [.deletion] }
                    ).id(id)
                } else {
                    ContentUnavailableView("Sesja została zamknięta", systemImage: "lock")
                }
            }
        }
    }

    @ViewBuilder private func ordinaryEntry(_ runtime: GatewayApplicationRuntime) -> some View {
        let host = runtime.authentication
        // One structural branch owns the map across ready -> warm pause -> revalidation.
        // Its @State camera is never replaced by a second copy in another authentication branch.
        if mapIsReady, let services = preparedServices, let id = preparedCommunityID {
            ContentView(
                services: services, usesNavigationStack: false,
                openNativeAccount: {
                    guard runtime.community.isCurrent(id),
                        runtime.authentication.communityAuthorization != nil
                    else { return }
                    path = [.account]
                }, managesStartup: false,
                communityAccessReady: host.communityAuthorization != nil && !host.isCommunityAccessPaused
            ).id(id)
        } else {
            ordinaryColdEntry(runtime)
        }
    }

    @ViewBuilder private func ordinaryColdEntry(_ runtime: GatewayApplicationRuntime) -> some View {
        let host = runtime.authentication
        switch host.phase {
        case .suspended, .checking, .signingOut, .resettingSessions: Color.meddleNavy
        case .ready:
            if let error = presentationError {
                startupFailure(
                    "Nie udało się otworzyć okolicy", error: error, identifier: "gateway.auth.community")
            } else if let services = preparedServices, let id = preparedCommunityID {
                switch services.entryState {
                case .loading: Color.meddleNavy
                case .profileUnavailable:
                    startupFailure(
                        "Nie udało się wczytać profilu", error: services.privateProfile?.errorMessage,
                        identifier: "profile.refresh")
                case .needsConsent:
                    WelcomeView(
                        services: services,
                        enterAction: { name in await finishConsent(name, services: services, id: id) })
                case .ready:
                    if services.session.phase == .failed {
                        startupFailure(
                            "Nie udało się połączyć z okolicą", error: services.session.errorMessage,
                            identifier: "gateway.entry.retryConnection")
                    } else {
                        Color.meddleNavy
                    }
                }
            } else {
                Color.meddleNavy
            }
        case .signedOut, .unavailable, .signingIn:
            GatewaySignInWelcomeView(
                anchor: anchor, isBusy: host.isBusy, errorMessage: host.errorMessage,
                canResetSessions: host.canResetSessions, resetCompleted: host.resetCompleted,
                logoutUnconfirmed: host.logoutUnconfirmed,
                signIn: { Task { await host.signIn() } }, retry: { Task { await host.activate() } },
                reset: { confirmation = .reset }, openDeletion: { path = [.deletion] })
        }
    }

    private func startupFailure(_ title: String, error: String?, identifier: String) -> some View {
        ContentUnavailableView {
            Label(title, systemImage: "wifi.exclamationmark")
        } description: {
            Text(error ?? "Sprawdź połączenie i spróbuj ponownie.")
                .accessibilityIdentifier(
                    identifier == "profile.refresh" ? "profile.error" : "gateway.entry.connectionError")
        } actions: {
            Button("Spróbuj ponownie", action: retryStartup).buttonStyle(.borderedProminent)
                .accessibilityIdentifier(identifier)
        }.background(Color.meddleNavy)
    }

    private var automaticCommunityRequest: GatewayCommunityAuthorization? {
        guard isOrdinary, scenePhase == .active, path.isEmpty,
            preparedCommunityID == nil, presentationError == nil
        else { return nil }
        return runtime?.authentication.communityAuthorization
    }

    private var authenticationActivationTarget: ObjectIdentifier? {
        guard scenePhase == .active, let runtime else { return nil }
        return ObjectIdentifier(runtime)
    }

    private func openCommunity(_ runtime: GatewayApplicationRuntime) async {
        guard path.isEmpty, scenePhase == .active,
            let authorization = runtime.authentication.communityAuthorization
        else { return }
        let current: @MainActor () -> Bool = {
            scenePhase == .active && path.isEmpty
                && runtime.authentication.communityAuthorization == authorization
        }
        presentationError = nil
        do {
            let id = try await startupWork.run(isCurrent: current) {
                let id = try await runtime.openCommunity(
                    supportsBackgroundPresence: isOrdinary, isCurrent: current)
                if isOrdinary { await runtime.prepareCommunity(id: id) }
                return id
            }
            guard current(), runtime.community.isCurrent(id) else { return }
            if isOrdinary {
                preparedCommunityID = id
                if runtime.communityServices?.hasAcceptedPrivacy == true,
                    runtime.communityServices?.session.phase == .ready
                {
                    readyCommunityID = id
                }
            } else {
                path = [.community(id)]
            }
        } catch is CancellationError {
            // A replacement waits for this provider to drain before constructing a new domain.
        } catch {
            guard current(), !Task.isCancelled else { return }
            presentationError = error.localizedDescription
        }
    }

    private func finishConsent(_ name: String, services: AppServices, id: UUID) async {
        guard let runtime, let authorization = runtime.authentication.communityAuthorization else { return }
        let current: @MainActor () -> Bool = {
            scenePhase == .active && path.isEmpty && preparedCommunityID == id
                && runtime.community.isCurrent(id)
                && runtime.authentication.communityAuthorization == authorization
        }
        do {
            let connected = try await startupWork.run(isCurrent: current) {
                guard await services.acceptRulesAndSaveName(name: name) else { return false }
                await services.prepareConnectionForPresentation()
                return services.session.phase == .ready
            }
            if connected, current() { readyCommunityID = id }
        } catch is CancellationError {} catch {
            if current() { presentationError = error.localizedDescription }
        }
    }

    private func retryStartup() {
        startupWork.invalidate()
        if let id = runtime?.communityPresentationID { runtime?.discardCommunity(id) }
        preparedCommunityID = nil
        readyCommunityID = nil
        presentationError = nil
    }

    private func sceneChanged(_ phase: ScenePhase) {
        if phase == .active { runtime?.communityServices?.endBackgroundActivity() }
        if phase != .active {
            authenticationActivationEpoch = UUID()
            if startupWork.isRunning {
                startupWork.invalidate()
                preparedCommunityID = nil
                readyCommunityID = nil
            }
            runtime?.invalidateCommunityOpening()
            runtime?.avatarReportReviews.setForeground(false)
        }
        if phase == .background {
            confirmation = nil
            let warm = isOrdinary && path.isEmpty && mapIsReady
                && preparedCommunityID.map { runtime?.pauseReadyCommunity($0) == true } == true
            if !warm {
                preparedCommunityID = nil
                readyCommunityID = nil
                runtime?.authentication.suspend()
            }
            runtime?.deletion.suspend()
        }
    }

    private func pathChanged(previous: [Destination], current: [Destination]) {
        runtime?.reconcileCommunityOpening()
        if current.last != .photoReports { runtime?.avatarReportReviews.setForeground(false) }
        var closing = previous.compactMap(\.communityID).first
        if isOrdinary, previous.isEmpty, !current.isEmpty {
            closing = preparedCommunityID ?? runtime?.communityPresentationID
            preparedCommunityID = nil
            readyCommunityID = nil
            startupWork.invalidate()
        }
        Task {
            if let closing, !current.contains(.community(closing)) { await runtime?.closeCommunity(closing) }
            if isDevelopmentInterface, path.isEmpty, current.isEmpty {
                await runtime?.authentication.refreshAfterNavigation()
            }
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
            let current: GatewayApplicationRuntime
            if let makeRuntimeOverride {
                current = try await makeRuntimeOverride()
            } else {
                current = try makeRuntime()
            }
            runtime = current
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
