import EchoesCloudKit
import EchoesCore
import SwiftUI

struct MapProfileMarker: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hasAppeared = false
    let user: NearbyProfile
    var avatars: GatewayCommunityAvatarBinding? = nil
    var body: some View {
        VStack(spacing: 4) {
            if !user.lastSong.isEmpty {
                Text(user.lastSong).font(.caption).lineLimit(1).frame(maxWidth: 140)
                    .padding(6).background(Color.meddleNavy, in: RoundedRectangle(cornerRadius: 8))
            }
            CommunityAvatarView(
                avatars: avatars, reference: user.avatarReference, surface: .map,
                name: user.name, size: 44, color: user.lastSong.isEmpty ? .gray : .meddleCoral)
            Text(user.name).font(.caption.weight(.semibold)).foregroundStyle(.white)
                .lineLimit(1).padding(.horizontal, 6).padding(.vertical, 2)
                .background(Color.meddleNavy.opacity(0.8), in: Capsule())
        }
        .opacity(reduceMotion || hasAppeared ? 1 : 0)
        .scaleEffect(reduceMotion || hasAppeared ? 1 : 0.94)
        .onAppear {
            guard !hasAppeared else { return }
            if reduceMotion {
                hasAppeared = true
            } else {
                withAnimation(.easeOut(duration: 0.25)) { hasAppeared = true }
            }
        }
    }
}

struct MapControls: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let session: CommunitySession
    let openChat: () -> Void
    var showsSharingControl = true
    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(spacing: 12) {
                    OpenChatButton(session: session, action: openChat)
                    if showsSharingControl { SharingToggle(session: session) }
                }
            } else {
                HStack(spacing: 16) {
                    OpenChatButton(session: session, action: openChat)
                    if showsSharingControl { SharingToggle(session: session) }
                }
            }
        }
        .padding().background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20)).padding()
        .accessibilityElement(children: .contain).accessibilityIdentifier("map.controls")
    }
}

private struct OpenChatButton: View {
    let session: CommunitySession
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Label("Czat", systemImage: "bubble.left.and.bubble.right.fill")
                .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent).disabled(session.phase != .ready)
        .accessibilityLabel("Czat w okolicy")
    }
}

private struct SharingToggle: View {
    let session: CommunitySession
    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            VStack(alignment: .leading, spacing: 4) {
                Toggle(
                    "Profil widoczny",
                    isOn: Binding(
                        get: { session.isSharing },
                        set: { value in Task { await session.setSharing(value) } })
                )
                .fixedSize(horizontal: false, vertical: true)
                .disabled(
                    session.phase != .ready || session.isChangingVisibility
                        || (!session.isSharing
                            && (session.usableCoordinate == nil || session.sharingCooldownSeconds > 0))
                )
                .accessibilityLabel("Widoczność na mapie")
                if !session.isSharing, session.sharingCooldownSeconds > 0 {
                    Text("Możesz włączyć widoczność za \(session.sharingCooldownSeconds) s.")
                        .font(.caption).accessibilityIdentifier("map.sharingCooldown")
                }
            }
        }
    }
}

struct MapStatusView: View {
    @Environment(\.openURL) private var openURL
    let services: AppServices
    var body: some View {
        if needsLocationAction || sharingWarning != nil {
            VStack(spacing: 6) {
                if needsLocationAction {
                    Text(locationExplanation).font(.subheadline)
                    if services.location.status == .denied || services.location.status == .inaccurate {
                        Button("Otwórz ustawienia") {
                            if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                        }
                    } else {
                        Button(
                            services.location.hasAuthorization
                                ? "Odśwież lokalizację" : "Udostępnij lokalizację podczas używania"
                        ) {
                            services.requestLocationPermission()
                        }
                    }
                }
                if let message = sharingWarning {
                    Text(message).font(.caption)
                    Button("Zamknij komunikat") { services.session.statusMessage = nil }.font(.caption)
                }
            }
            .frame(maxWidth: .infinity).padding(10).background(.regularMaterial)
        }
    }

    private var needsLocationAction: Bool {
        guard services.canUseNativeSensors, services.session.phase == .ready,
            services.session.usableCoordinate == nil
        else { return false }
        switch services.location.status {
        case .denied, .inaccurate, .failed: return true
        case .idle: return !services.location.hasAuthorization
        case .waiting, .ready: return false
        }
    }

    private var sharingWarning: String? {
        guard let message = services.session.statusMessage,
            message.hasPrefix("Zatrzymano publikowanie na tym urządzeniu.")
                || message.hasPrefix("Nie udało się odnowić obecności.")
        else { return nil }
        return message
    }

    private var locationExplanation: String {
        switch services.location.status {
        case .denied: "Dostęp do lokalizacji jest wyłączony."
        case .inaccurate:
            "Pozycja jest zbyt przybliżona. Włącz Dokładną lokalizację w ustawieniach iOS."
        case .failed: "Nie udało się ustalić lokalizacji."
        default: "Potrzebujemy aktualnej pozycji, aby pokazać Twoją okolicę."
        }
    }
}
