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
    case chat, settings
    case profile(String)
    var id: String {
        switch self {
        case .chat: "chat"
        case .settings: "settings"
        case .profile(let id): "profile-" + id
        }
    }
}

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
    @State private var requestedNativeAccount = false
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
                NavigationStack { mapContent }
            } else {
                mapContent
            }
        }.tint(.meddleCoral).preferredColorScheme(.dark)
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
        .opacity(hasCentered ? 1 : 0)
        .background(Color.meddleNavy)
        .onMapCameraChange { context in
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
                if services.isGatewayDevelopment {
                    Text("CloudKit Development — test kontrolowany").font(.caption)
                        .frame(maxWidth: .infinity).padding(6).background(.regularMaterial)
                        .accessibilityIdentifier("community.development.banner")
                }
                MapStatusView(services: services)
            }
        }
        .safeAreaInset(edge: .bottom) {
            MapControls(session: services.session, openChat: { sheet = .chat })
                .disabled(!communityAccessReady)
        }
        .toolbar {
            ToolbarItem(placement: .principal) {
                Label("ECHOES", systemImage: "waveform").labelStyle(.titleAndIcon).font(
                    .headline.monospaced()
                ).foregroundStyle(
                    Color.meddleTeal)
            }
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button("Moja pozycja", systemImage: "location.fill", action: centerMap).labelStyle(
                    .iconOnly
                ).disabled(!services.hasAcceptedPrivacy || !communityAccessReady)
                Button("Ustawienia", systemImage: "gearshape") { sheet = .settings }.labelStyle(.iconOnly)
                    .disabled(!services.hasAcceptedPrivacy || !communityAccessReady)
            }
        }
        .overlay(alignment: .topLeading) {
            if !communityAccessReady && scenePhase == .active {
                ProgressView("Odświeżanie…").font(.caption)
                    .padding(10).background(.regularMaterial, in: Capsule())
                    .padding(12).accessibilityIdentifier("community.resume.refreshing")
            }
        }
        .overlay {
            if managesStartup, services.entryState == .loading {
                ProgressView("Wczytywanie profilu…").frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.meddleNavy).accessibilityIdentifier("profile.loading")
            } else if managesStartup, services.entryState == .profileUnavailable {
                ContentUnavailableView {
                    Label("Nie udało się wczytać profilu", systemImage: "wifi.exclamationmark")
                } description: {
                    Text(services.privateProfile?.errorMessage ?? "Sprawdź połączenie i spróbuj ponownie.")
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
            } else if !hasCentered {
                ContentUnavailableView(
                    "Czekamy na lokalizację", systemImage: "location",
                    description: Text("Mapa pokaże Twoją okolicę po uzyskaniu aktualnej pozycji.")
                )
                .allowsHitTesting(false)
            }
        }
        .sheet(
            item: $sheet,
            onDismiss: {
                if requestedNativeAccount, communityAccessReady, scenePhase == .active {
                    requestedNativeAccount = false
                    openNativeAccount?()
                }
            }
        ) { destination in
            VStack(spacing: 0) {
                Group {
                    switch destination {
                    case .chat: ChatView(session: services.session, avatars: services.avatars)
                    case .settings:
                        SettingsView(
                            services: services,
                            openNativeAccount: openNativeAccount == nil
                                ? nil
                                : {
                                    requestedNativeAccount = true
                                })
                    case .profile(let id):
                        UserProfileView(
                            userID: id, session: services.session, avatars: services.avatars,
                            reportServices: services)
                    }
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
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
        .navigationBarTitleDisplayMode(.inline)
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
        .task { if managesStartup { await services.prepareProfile() } }
        .task(id: communityAccessReady && services.hasAcceptedPrivacy && scenePhase == .active) {
            await runForegroundSession()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background {
                // Presented sheets are above the root privacy layer. Cover them while dismissing
                // and clear navigation requests first, so onDismiss cannot open an old account.
                requestedNativeAccount = false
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
