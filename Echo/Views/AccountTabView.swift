import EchoesCore
import SwiftUI
import UIKit

/// The account tab reuses the full settings form without presenting another navigation stack.
struct AccountTabView: View {
    let services: AppServices
    var liveReady = true
    var openNativeAccount: (() -> Void)? = nil

    var body: some View {
        SettingsView(
            services: services, openNativeAccount: openNativeAccount,
            usesNavigationStack: false, showDismissButton: false, showsGhostMode: true,
            communityAccessReady: liveReady)
    }
}

struct GhostModeSection: View {
    @Environment(\.openURL) private var openURL
    let services: AppServices
    var communityAccessReady = true

    var body: some View {
        Section {
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                VStack(alignment: .leading, spacing: 10) {
                    Toggle(
                        "Tryb duszka",
                        isOn: Binding(get: { !services.session.isSharing }, set: changeGhostMode)
                    )
                    .accessibilityIdentifier("account.ghost")
                    .disabled(!services.session.isSharing && !canPublish)

                    if services.session.isChangingVisibility {
                        Button("Ukryj profil") { changeGhostMode(true) }
                            .accessibilityIdentifier("account.ghostMode.hide")
                    } else if !services.session.isSharing, communityAccessReady {
                        if services.session.usableCoordinate == nil {
                            Text("Aby pokazać profil, udostępnij aktualną lokalizację.").font(.caption)
                            locationAction
                        } else if services.session.sharingCooldownSeconds > 0 {
                            Text("Widoczność będzie dostępna za \(services.session.sharingCooldownSeconds) s.")
                                .font(.caption).accessibilityIdentifier("account.sharingCooldown")
                        }
                    }
                }
            }
        } header: {
            Text("Widoczność")
        } footer: {
            Text(
                "Włączony tryb duszka zatrzymuje publikowanie Twojego profilu. Nadal możesz przeglądać okolicę i korzystać z czatu. Jeśli serwer nie potwierdzi ukrycia, ostatni profil może pozostać widoczny do 10 minut."
            )
        }
    }

    private var canPublish: Bool {
        communityAccessReady && services.hasAcceptedPrivacy && services.session.phase == .ready
            && services.session.isForeground && !services.session.isChangingVisibility
            && services.session.usableCoordinate != nil && services.session.sharingCooldownSeconds == 0
            && (!services.canUseNativeSensors || services.location.hasAuthorization)
    }

    @ViewBuilder private var locationAction: some View {
        if services.canUseNativeSensors {
            if services.location.status == .denied || services.location.status == .inaccurate {
                Button("Otwórz ustawienia lokalizacji") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
            } else {
                Button("Udostępnij lokalizację podczas używania") { services.requestLocationPermission() }
            }
        }
    }

    private func changeGhostMode(_ hidden: Bool) {
        if hidden {
            // Hiding remains available during cooldown, loss of GPS, or an unfinished publication.
            Task { await services.session.setSharing(false) }
        } else {
            guard canPublish else { return }
            Task {
                guard canPublish else { return }
                await services.session.setSharing(true)
            }
        }
    }
}
