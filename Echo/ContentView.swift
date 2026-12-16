import EchoesCloudKit
import EchoesCore
import MapKit
import SwiftUI

extension Color {
    static let meddleNavy = Color(red: 10 / 255, green: 20 / 255, blue: 40 / 255)
    static let meddleTeal = Color(red: 50 / 255, green: 140 / 255, blue: 160 / 255)
    static let meddleCoral = Color(red: 220 / 255, green: 100 / 255, blue: 80 / 255)
}

private enum AppSheet: Identifiable {
    case chat
    case information(AppInformationPage)
    case profile(String)
    #if DEBUG
        case testProfile(NearbyProfile)
    #endif
    var id: String {
        switch self {
        case .chat: "chat"
        case .information(let page): "information-" + page.rawValue
        case .profile(let id): "profile-" + id
        #if DEBUG
            case .testProfile(let profile): profile.id
        #endif
        }
    }
}

private enum MainTab: Hashable { case home, map, account }

struct ContentView: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    #if DEBUG
        @Environment(\.gatewayStartupCameraObservation) private var startupCameraObservation
    #endif
    let services: AppServices
    var usesNavigationStack = true
    var presentationNotice: String? = nil
    var openNativeAccount: (() -> Void)? = nil
    var managesStartup = true
    var communityAccessReady = true
    @State private var camera: EchoMapCamera?
    @State private var sheet: AppSheet?
    @State private var hasCentered = false
    @State private var selectedTab: MainTab = .map
    @State private var retainedMapCamera: EchoMapCamera?
    @State private var previewShowsLocalCamera = false
    @State private var showsSidePanel = false
    @State private var showsInitialAttribution = true
    @State private var mapFailed = false
    @State private var mapRetry = UUID()
    #if DEBUG
        @State private var mapTestProfiles: [NearbyProfile] = []
    #endif

    init(
        services: AppServices, usesNavigationStack: Bool = true,
        presentationNotice: String? = nil, openNativeAccount: (() -> Void)? = nil,
        managesStartup: Bool = true, communityAccessReady: Bool = true
    ) {
        self.services = services
        self.usesNavigationStack = usesNavigationStack
        self.presentationNotice = presentationNotice
        self.openNativeAccount = openNativeAccount
        self.managesStartup = managesStartup
        self.communityAccessReady = communityAccessReady
        let coordinate = services.hasAcceptedPrivacy ? services.session.usableCoordinate : nil
        _camera = State(initialValue: coordinate.map(Self.localCamera))
        _hasCentered = State(initialValue: coordinate != nil)
    }

    private static func localCamera(_ coordinate: Coordinate) -> EchoMapCamera { .local(coordinate) }

    var body: some View {
        Group {
            if usesNavigationStack {
                NavigationStack { mainContent }
            } else {
                mainContent
            }
        }.tint(.meddleCoral).preferredColorScheme(.dark)
    }

    private var mainContent: some View {
        Group {
            if !managesStartup || services.entryState == .ready {
                tabContent.accessibilityHidden(showsSidePanel)
            } else {
                Color.meddleNavy
            }
        }
        .disabled(!services.hasAcceptedPrivacy || !communityAccessReady)
        .overlay {
            if managesStartup, services.entryState == .loading {
                ProgressView("Wczytywanie profilu…").frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.meddleNavy).accessibilityIdentifier("profile.loading")
            } else if managesStartup, services.entryState == .profileUnavailable {
                ContentUnavailableView {
                    Label("Nie udało się wczytać profilu", systemImage: "wifi.exclamationmark")
                } description: {
                    Text(
                        services.privateProfile?.errorMessage ?? "Sprawdź połączenie i spróbuj ponownie."
                    )
                    .accessibilityIdentifier("profile.error")
                } actions: {
                    Button("Spróbuj ponownie") { Task { await services.prepareProfile(force: true) } }
                        .buttonStyle(.borderedProminent).accessibilityIdentifier("profile.refresh")
                }.background(Color.meddleNavy)
            } else if managesStartup, services.entryState == .needsConsent {
                WelcomeView(services: services)
            } else if managesStartup, services.session.phase == .connecting {
                ProgressView("Łączenie…").padding(24).background(.regularMaterial)
            } else if managesStartup, services.session.phase == .failed {
                ContentUnavailableView {
                    Label("Brak połączenia", systemImage: "wifi.exclamationmark")
                } description: {
                    Text("Sprawdź połączenie i spróbuj ponownie.")
                } actions: {
                    Button("Spróbuj ponownie") { Task { await services.enter(name: services.savedName) } }
                        .buttonStyle(.borderedProminent)
                }.background(Color.meddleNavy)
            }
        }
        .overlay(alignment: .leading) {
            if showsSidePanel {
                sidePanel
                    .transition(reduceMotion ? .opacity : .move(edge: .leading).combined(with: .opacity))
                    .zIndex(1)
            }
        }
        .sheet(item: $sheet) { destination in
            VStack(spacing: 0) {
                switch destination {
                case .information(let page):
                    AppInformationView(
                        page: page, supportURL: services.session.supportURL,
                        usesGateway: services.usesGateway,
                        isDevelopment: services.isGatewayDevelopment)
                case .chat:
                    ChatView(
                        session: services.session, avatars: services.avatars,
                        showsLoadingState: false,
                        isActive: communityAccessReady && scenePhase == .active)
                case .profile(let id):
                    UserProfileView(
                        userID: id, session: services.session, avatars: services.avatars,
                        reportServices: services)
                #if DEBUG
                    case .testProfile(let profile):
                        MapTestProfileView(profile: profile)
                #endif
                }
                if let presentationNotice {
                    Text("Dane syntetyczne").font(.caption).frame(maxWidth: .infinity)
                        .padding(6).background(.yellow.opacity(0.2))
                        .accessibilityLabel(presentationNotice)
                        .accessibilityIdentifier("community.preview.sheetBanner")
                }
            }
            .overlay {
                if scenePhase == .background { Color.meddleNavy.ignoresSafeArea() }
            }
        }
        .alert(
            "Nie udało się wykonać operacji",
            isPresented: Binding(
                get: { communityAccessReady && services.session.errorMessage != nil && sheet == nil },
                set: { if !$0 { services.session.errorMessage = nil } })
        ) {
            Button("OK") { services.session.errorMessage = nil }
        } message: {
            Text(services.session.errorMessage ?? "")
        }
        .toolbar {
            if !managesStartup || services.entryState == .ready {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Menu", systemImage: "line.3.horizontal") {
                        setSidePanel(!showsSidePanel)
                    }
                    .labelStyle(.iconOnly)
                    .accessibilityIdentifier("app.menu")
                    .accessibilityValue(showsSidePanel ? "Otwarte" : "Zamknięte")
                    .disabled(!services.hasAcceptedPrivacy || !communityAccessReady)
                }
            }
            if selectedTab == .map, !managesStartup || services.entryState == .ready {
                ToolbarItem(placement: .principal) {
                    Label("ECHOES", systemImage: "waveform").labelStyle(.titleAndIcon).font(
                        .headline.monospaced()
                    ).foregroundStyle(
                        Color.meddleTeal)
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button("Czat w okolicy", systemImage: "bubble.left.and.bubble.right") {
                        sheet = .chat
                    }
                    .labelStyle(.iconOnly)
                    .disabled(!services.hasAcceptedPrivacy || !communityAccessReady || showsSidePanel)
                    .accessibilityIdentifier("map.chat")
                    Button("Moja pozycja", systemImage: "location.fill", action: centerMap).labelStyle(
                        .iconOnly
                    ).disabled(!services.hasAcceptedPrivacy || !communityAccessReady || showsSidePanel)

                }
            }
        }
        .navigationTitle(selectedTab == .account ? "Konto" : selectedTab == .home ? "Dom" : "")
        .navigationBarTitleDisplayMode(.inline)
        .task { if managesStartup { await services.prepareProfile() } }
        .task(id: communityAccessReady && services.hasAcceptedPrivacy && scenePhase == .active) {
            await runForegroundSession()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background {
                // Presented profiles are above the root privacy layer. Dismiss them on background.
                var transaction = Transaction()
                transaction.disablesAnimations = true
                withTransaction(transaction) {
                    sheet = nil
                    showsSidePanel = false
                }
                services.session.isChatOpen = false
                if managesStartup { Task { await services.deactivate() } }
            }
        }
        .onChange(of: communityAccessReady) { _, ready in
            if !ready {
                var transaction = Transaction()
                transaction.disablesAnimations = true
                withTransaction(transaction) {
                    showsSidePanel = false
                    sheet = nil
                    #if DEBUG
                        mapTestProfiles = []
                    #endif
                }
            }
        }
        .onChange(of: services.session.usableCoordinate, initial: true) { _, coordinate in
            if let coordinate, !hasCentered {
                camera = Self.localCamera(coordinate)
                hasCentered = true
            }
        }
    }

    private var tabContent: some View {
        TabView(selection: Binding(get: { selectedTab }, set: selectTab)) {
            Tab(value: MainTab.home) {
                homeContent
            } label: {
                Label("Dom", systemImage: "house.fill").accessibilityIdentifier("app.tab.home")
            }
            Tab(value: MainTab.map) {
                mapContent
            } label: {
                Label("Mapa", systemImage: "map.fill").accessibilityIdentifier("app.tab.map")
            }
            Tab(value: MainTab.account) {
                AccountTabView(
                    services: services, liveReady: communityAccessReady,
                    openNativeAccount: openNativeAccount == nil
                        ? nil
                        : {
                            guard communityAccessReady, scenePhase == .active else { return }
                            openNativeAccount?()
                        })
            } label: {
                Label("Konto", systemImage: "person.crop.circle.fill")
                    .accessibilityIdentifier("app.tab.account")
            }
        }
        .background(Color.meddleNavy)
    }

    private var homeContent: some View {
        ContentUnavailableView {
            Label("Rankingi", systemImage: "chart.bar.fill")
        } description: {
            Text("Tu pojawią się rankingi piosenek z Polski i ze świata.")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.meddleNavy)
        .navigationTitle("Dom")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("home.rankings")
    }

    private func setSidePanel(_ visible: Bool) {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.22)) {
            showsSidePanel = visible
        }
    }

    private var sidePanel: some View {
        #if DEBUG
            AppSidePanel(
                close: { setSidePanel(false) }, select: openInformation,
                testProfilesVisible: services.nativeEnvironment == .production
                    ? nil
                    : Binding(
                        get: { !mapTestProfiles.isEmpty }, set: setTestProfilesVisible))
        #else
            AppSidePanel(close: { setSidePanel(false) }, select: openInformation)
        #endif
    }

    #if DEBUG
        private func setTestProfilesVisible(_ visible: Bool) {
            guard communityAccessReady, services.hasAcceptedPrivacy, scenePhase == .active else { return }
            selectTab(.map)
            if visible {
                let center = services.session.usableCoordinate ?? PreviewCommunityClient.center
                mapTestProfiles = MapTestProfiles.around(center)
                camera = Self.localCamera(center)
            } else {
                mapTestProfiles = []
            }
            setSidePanel(false)
        }
    #endif

    private var mapUsers: [NearbyProfile] {
        guard communityAccessReady else { return [] }
        #if DEBUG
            return services.session.users + mapTestProfiles
        #else
            return services.session.users
        #endif
    }

    private var mapHasVisibleCenter: Bool {
        #if DEBUG
            hasCentered || !mapTestProfiles.isEmpty
        #else
            hasCentered
        #endif
    }

    private func openInformation(_ page: AppInformationPage) {
        guard communityAccessReady, scenePhase == .active else { return }
        setSidePanel(false)
        sheet = .information(page)
    }

    private func selectTab(_ tab: MainTab) {
        if tab == .map, selectedTab != .map, let retainedMapCamera {
            camera = retainedMapCamera
        }
        selectedTab = tab
    }

    private var mapContent: some View {
        EchoesMapView(
            camera: $camera, failed: $mapFailed,
            users: mapUsers,
            coordinate: services.hasAcceptedPrivacy ? services.session.usableCoordinate : nil,
            avatars: services.avatars, observe: observeRegion,
            openProfile: { id in
                guard communityAccessReady, scenePhase == .active else { return }
                #if DEBUG
                    if let profile = mapTestProfiles.first(where: { $0.id == id }) {
                        sheet = .testProfile(profile)
                        return
                    }
                #endif
                sheet = .profile(id)
            }
        )
        .id(mapRetry)
        .opacity(mapHasVisibleCenter ? 1 : 0)
        .background(Color.meddleNavy)
        .overlay(alignment: .bottomLeading) {
            if showsInitialAttribution {
                Button {
                    openInformation(.mapSources)
                } label: {
                    Text("© OpenStreetMap contributors · © OpenMapTiles")
                        .font(.caption2).foregroundStyle(.white)
                        .padding(10).background(Color.meddleNavy.opacity(0.94), in: Capsule())
                }
                .accessibilityLabel("Źródła mapy: OpenStreetMap i OpenMapTiles")
                .accessibilityIdentifier("map.attribution")
                .padding(.leading, 8).padding(.bottom, 28)
            }
        }
        .task {
            guard showsInitialAttribution else { return }
            do { try await Task.sleep(for: .seconds(5)) } catch { return }
            showsInitialAttribution = false
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            VStack(spacing: 0) {
                if let presentationNotice {
                    Text(presentationNotice).font(.caption.bold())
                        .frame(maxWidth: .infinity).padding(6).background(.yellow.opacity(0.2))
                        .accessibilityIdentifier("community.preview.banner")
                    if previewShowsLocalCamera {
                        Text("Widok okolicy 3 km").font(.caption2)
                            .accessibilityIdentifier("map.preview.localCamera")
                    }
                }
                if mapFailed {
                    HStack {
                        Text("Nie udało się wczytać mapy.")
                        Button("Ponów") {
                            mapFailed = false
                            mapRetry = UUID()
                        }
                    }.font(.caption).padding(10).background(Color.meddleNavy)
                }
                MapStatusView(services: services)
            }
        }
        .navigationBarTitleDisplayMode(.inline)
    }

    private func observeRegion(_ region: MKCoordinateRegion) {
        retainedMapCamera = camera
        #if DEBUG
            startupCameraObservation?(region)
        #endif
        guard presentationNotice != nil, let coordinate = services.session.usableCoordinate else { return }
        let center = Coordinate(latitude: region.center.latitude, longitude: region.center.longitude)
        let edge = Coordinate(
            latitude: center.latitude, longitude: center.longitude + region.span.longitudeDelta / 2)
        previewShowsLocalCamera =
            center.distance(to: coordinate) < 250 && (2_500...4_000).contains(center.distance(to: edge))
    }

    private func runForegroundSession() async {
        guard communityAccessReady, services.hasAcceptedPrivacy, scenePhase == .active else { return }
        await services.activate()
        await services.run()
    }

    private func centerMap() {
        guard services.hasAcceptedPrivacy else { return }
        guard let coordinate = services.session.usableCoordinate else {
            services.requestLocationPermission()
            return
        }
        let position = Self.localCamera(coordinate)
        if reduceMotion { camera = position } else { withAnimation { camera = position } }
    }
}

#Preview { ContentView(services: .preview()) }
