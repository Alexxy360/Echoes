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
    case profile(String)
    var id: String {
        switch self {
        case .chat: "chat"
        case .profile(let id): "profile-" + id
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
    @State private var camera: MapCameraPosition = .automatic
    @State private var sheet: AppSheet?
    @State private var hasCentered = false
    @State private var selectedTab: MainTab = .map
    @State private var retainedMapCamera: MapCamera?
    @State private var previewShowsLocalCamera = false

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
        _camera = State(initialValue: coordinate.map(Self.localCamera) ?? .automatic)
        _hasCentered = State(initialValue: coordinate != nil)
    }

    private static func localCamera(_ coordinate: Coordinate) -> MapCameraPosition {
        .region(
            .init(
                center: .init(latitude: coordinate.latitude, longitude: coordinate.longitude),
                latitudinalMeters: CommunityPolicy.radiusMeters * 2.2,
                longitudinalMeters: CommunityPolicy.radiusMeters * 2.2))
    }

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
                tabContent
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
        .sheet(item: $sheet) { destination in
            VStack(spacing: 0) {
                switch destination {
                case .chat:
                    ChatView(
                        session: services.session, avatars: services.avatars,
                        showsLoadingState: false,
                        isActive: communityAccessReady && scenePhase == .active)
                case .profile(let id):
                    UserProfileView(
                        userID: id, session: services.session, avatars: services.avatars,
                        reportServices: services)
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
                    .disabled(!services.hasAcceptedPrivacy || !communityAccessReady)
                    .accessibilityIdentifier("map.chat")
                    Button("Moja pozycja", systemImage: "location.fill", action: centerMap).labelStyle(
                        .iconOnly
                    ).disabled(!services.hasAcceptedPrivacy || !communityAccessReady)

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
                withTransaction(transaction) { sheet = nil }
                services.session.isChatOpen = false
                if managesStartup { Task { await services.deactivate() } }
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

    private func selectTab(_ tab: MainTab) {
        if tab == .map, selectedTab != .map, let retainedMapCamera {
            camera = .camera(retainedMapCamera)
        }
        selectedTab = tab
    }

    private var mapContent: some View {
        Map(position: $camera) {
            if services.hasAcceptedPrivacy, let coordinate = services.session.usableCoordinate {
                MapCircle(
                    center: .init(latitude: coordinate.latitude, longitude: coordinate.longitude),
                    radius: CommunityPolicy.radiusMeters
                )
                .foregroundStyle(Color.meddleTeal.opacity(0.06))
                .stroke(Color.meddleTeal.opacity(0.6), lineWidth: 1)
            }
            if communityAccessReady && services.hasAcceptedPrivacy && services.canUseNativeSensors {
                UserAnnotation()
            }
            ForEach(services.session.users) { user in
                Annotation(
                    user.name,
                    coordinate: .init(
                        latitude: user.coordinate.latitude, longitude: user.coordinate.longitude)
                ) {
                    Button {
                        sheet = .profile(user.id)
                    } label: {
                        MapProfileMarker(user: user, avatars: services.avatars)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(
                        "\(user.name). \(user.lastSong.isEmpty ? "Nie udostępnia muzyki" : user.lastSong)"
                    )
                    .accessibilityHint("Otwiera profil i opcje blokowania")
                    .accessibilityIdentifier("map.profile." + user.id)
                }
            }
        }
        .accessibilityIdentifier("community.map")
        .opacity(hasCentered ? 1 : 0)
        .background(Color.meddleNavy)
        .onMapCameraChange { context in
            retainedMapCamera = context.camera
            #if DEBUG
                startupCameraObservation?(context.region)
            #endif
            guard presentationNotice != nil, let coordinate = services.session.usableCoordinate else {
                return
            }
            let center = Coordinate(
                latitude: context.region.center.latitude, longitude: context.region.center.longitude)
            let edge = Coordinate(
                latitude: center.latitude,
                longitude: center.longitude + context.region.span.longitudeDelta / 2)
            let halfWidth = center.distance(to: edge)
            previewShowsLocalCamera =
                center.distance(to: coordinate) < 250 && (2_500...4_000).contains(halfWidth)
        }
        .mapStyle(
            .standard(
                elevation: .flat, emphasis: .muted, pointsOfInterest: .excludingAll, showsTraffic: false)
        )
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
                MapStatusView(services: services)
            }
        }
        .navigationBarTitleDisplayMode(.inline)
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
