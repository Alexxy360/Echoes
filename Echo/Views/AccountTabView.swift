import EchoesCore
import SwiftUI
import UIKit

enum AccountCategory: String, CaseIterable, Identifiable {
    case profile, visibility, music, privacy, blocked
    var id: String { rawValue }
    var title: String {
        switch self {
        case .profile: "Twój profil"
        case .visibility: "Widoczność"
        case .music: "Muzyka"
        case .privacy: "Dane i konto"
        case .blocked: "Zablokowani użytkownicy"
        }
    }
    var symbol: String {
        switch self {
        case .profile: "person.crop.circle"
        case .visibility: "eye.slash"
        case .music: "music.note"
        case .privacy: "lock.shield"
        case .blocked: "person.slash"
        }
    }
    var subtitle: String {
        switch self {
        case .profile: "Pseudonim i informacje o Tobie"
        case .visibility: "Tryb duszka i obecność na mapie"
        case .music: "Udostępnianie słuchanego utworu"
        case .privacy: "Twoje dane i zarządzanie kontem"
        case .blocked: "Zarządzaj listą blokad"
        }
    }
}

struct AccountTabView: View {
    @Environment(\.scenePhase) private var scenePhase
    let services: AppServices
    var liveReady = true
    var openNativeAccount: (() -> Void)? = nil
    @State private var category: AccountCategory?
    @State private var requestedNativeAccount = false
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                HStack(spacing: 16) {
                    Text(String(services.session.name.prefix(1)).uppercased())
                        .font(.largeTitle.bold()).foregroundStyle(Color.meddleCoral)
                        .frame(width: 66, height: 66)
                        .background(Color.meddleTeal.opacity(0.18), in: Circle())
                    VStack(alignment: .leading, spacing: 5) {
                        Text(services.session.name).font(.title2.bold())
                        Text("Twoje Echoes").font(.subheadline).foregroundStyle(.secondary)
                    }
                }.padding(.vertical, 16)
                if services.hasPresenceSettings { presenceSettings }
                VStack(spacing: 12) {
                    ForEach(AccountCategory.allCases) { item in
                        Button {
                            category = item
                        } label: {
                            HStack(spacing: 14) {
                                Image(systemName: item.symbol).font(.title3)
                                    .foregroundStyle(Color.meddleCoral).frame(width: 32)
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(item.title).font(.headline).foregroundStyle(.white)
                                    Text(item.subtitle).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer(minLength: 4)
                                Image(systemName: "chevron.right").font(.caption.bold())
                                    .foregroundStyle(Color.meddleTeal)
                            }.padding(18).frame(maxWidth: .infinity, alignment: .leading)
                                .background(
                                    Color.meddleTeal.opacity(0.09), in: RoundedRectangle(cornerRadius: 20)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 20).stroke(Color.meddleTeal.opacity(0.22)))
                        }.buttonStyle(.plain).accessibilityIdentifier("account.category." + item.rawValue)
                            .disabled(!liveReady)
                    }
                }
            }.padding(.horizontal, 20).padding(.bottom, 20)
        }.background(Color.meddleNavy).accessibilityIdentifier("account.home")
            .sheet(
                item: $category,
                onDismiss: {
                    if requestedNativeAccount && liveReady && scenePhase == .active {
                        requestedNativeAccount = false
                        openNativeAccount?()
                    }
                }
            ) { destination in
                SettingsView(
                    services: services,
                    openNativeAccount: openNativeAccount == nil ? nil : { requestedNativeAccount = true },
                    showsGhostMode: true, communityAccessReady: liveReady, category: destination
                )
                .tint(Color.meddleCoral).preferredColorScheme(.dark)
                .presentationBackground(Color.meddleNavy)
                .overlay { if scenePhase == .background { Color.meddleNavy.ignoresSafeArea() } }
            }
            .onChange(of: scenePhase) { _, phase in if phase == .background { closeCategory() } }
            .onChange(of: liveReady) { _, ready in if !ready { closeCategory() } }
    }
    private var presenceSettings: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Odświeżanie utworu i położenia", systemImage: "arrow.clockwise")
                .font(.headline)
            Picker(
                "Odświeżanie utworu i położenia",
                selection: Binding(get: { services.presenceRefreshInterval }, set: services.setPresenceRefreshInterval)
            ) {
                ForEach(PresenceRefreshInterval.allCases, id: \.self) { interval in
                    Text("\(interval.rawValue / 60) min").tag(interval)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("account.presence.interval")

            Divider().padding(.vertical, 2)

            Label("Przybliżenie położenia na mapie", systemImage: "location.circle")
                .font(.headline)
            Picker(
                "Przybliżenie położenia na mapie",
                selection: Binding(get: { services.locationPrecision }, set: services.setLocationPrecision)
            ) {
                ForEach(PresenceLocationPrecision.allCases, id: \.self) { precision in
                    Text("\(precision.rawValue) km").tag(precision)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("account.presence.precision")
            Text("Im większa wartość, tym mniej dokładny jest Twój punkt na mapie.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .padding(18)
        .background(Color.meddleTeal.opacity(0.09), in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Color.meddleTeal.opacity(0.22)))
        .disabled(!liveReady || !services.canChangePresenceSettings)
    }

    private func closeCategory() {
        requestedNativeAccount = false
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { category = nil }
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
                            Text(
                                "Widoczność będzie dostępna za \(services.session.sharingCooldownSeconds) s."
                            )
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
