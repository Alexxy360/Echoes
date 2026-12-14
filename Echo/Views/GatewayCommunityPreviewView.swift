#if DEBUG
    import EchoesCloudKit
    import SwiftUI

    /// Explicit UI fixture using the native adapter/domain/host, with synthetic API and identity.
    struct GatewayCommunityPreviewView: View {
        let mode: String
        @Environment(\.scenePhase) private var scenePhase
        @State private var fixture: CommunityPreviewFixture?
        @State private var failed = false
        @State private var path: [Destination] = []
        private enum Destination: Hashable { case account }
        var body: some View {
            NavigationStack(path: $path) {
                Group {
                    if let fixture, let presentation = fixture.host.presentation,
                        fixture.host.isCurrent(presentation.id), let services = fixture.services
                    {
                        ContentView(
                            services: services, usesNavigationStack: false,
                            presentationNotice: "Podgląd UI • dane syntetyczne • bez logowania i backendu",
                            openNativeAccount: {
                                guard fixture.host.isCurrent(presentation.id) else { return }
                                path = [.account]
                                Task { await fixture.close(presentation.id) }
                            }
                        ).id(presentation.id)
                    } else if let fixture {
                        ContentUnavailableView {
                            Label("Sesja testowa zamknięta", systemImage: "lock")
                        } actions: {
                            Button("Otwórz nową sesję testową") { Task { await fixture.open() } }
                        }.accessibilityIdentifier("community.preview.closed")
                    } else if failed {
                        ContentUnavailableView("Podgląd niedostępny", systemImage: "exclamationmark.triangle")
                    } else {
                        ProgressView("Przygotowanie podglądu…")
                    }
                }
                .navigationDestination(for: Destination.self) { _ in
                    if let fixture { GatewayAccountDeletionView(host: fixture.deletion, isPreview: true) }
                }
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Menu("Test", systemImage: "testtube.2") {
                            if fixture?.hasReports == true {
                                // Keep exact fixture cleanup reachable at the largest text size.
                                Button("Usuń test zgłoszeń") { fixture?.cleanupReports() }
                                    .accessibilityIdentifier("avatar.report.preview.cleanup")
                            }
                            Button("Zmień konto testowe") { Task { await fixture?.changeAccount() } }
                            Button("Zamknij sesję testową") { fixture?.invalidate() }
                            Button("Zakończ wysyłanie testowe") {
                                Task { await fixture?.releaseMessageSend() }
                            }
                            Button("Zakończ opóźniony odczyt") { fixture?.releaseProfileRead() }
                            Button("Zwolnij wysyłkę zdjęcia") { Task { await fixture?.releaseOwnerUpload() } }
                            if fixture?.hasReports == true {
                                Text("Wysyłki: \(fixture?.reportSubmits ?? 0)").accessibilityIdentifier(
                                    "avatar.report.preview.submits")
                                Text("Anulowania: \(fixture?.reportCancels ?? 0)").accessibilityIdentifier(
                                    "avatar.report.preview.cancels")
                                if fixture?.reportCleaned == true {
                                    Text("Stan testu usunięty").accessibilityIdentifier(
                                        "avatar.report.preview.cleaned")
                                }
                            }
                            if fixture?.hasAvatars == true {
                                Button("Ukryj zdjęcie testowe") { Task { await fixture?.clearAvatar() } }
                                Button("Przywróć zdjęcie testowe") { Task { await fixture?.restoreAvatar() } }
                                Button("Zwolnij odczyty zdjęć") {
                                    Task { await fixture?.releaseAvatarRead() }
                                }
                                Button("Popraw plik testowy") { Task { await fixture?.repairAvatar() } }
                            }
                        }.accessibilityIdentifier("community.preview.actions")
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                if let fixture, fixture.hasReports {
                    HStack {
                        Text("Wysyłki: \(fixture.reportSubmits)").accessibilityIdentifier(
                            "avatar.report.preview.submits")
                        Text("Anulowania: \(fixture.reportCancels)").accessibilityIdentifier(
                            "avatar.report.preview.cancels")
                        if fixture.reportCleaned {
                            Text("Stan testu usunięty").accessibilityIdentifier(
                                "avatar.report.preview.cleaned")
                        }
                    }.font(.caption).padding(6)
                }
            }
            .overlay(alignment: .bottomLeading) {
                if let fixture, fixture.host.presentation != nil,
                    fixture.services?.hasAcceptedPrivacy == true
                {
                    Button("Zamknij podgląd", systemImage: "xmark.circle") { fixture.invalidate() }
                        .accessibilityIdentifier("community.preview.close")
                        .font(.caption2).buttonStyle(.bordered).controlSize(.small)
                        .padding(.leading, 12).padding(.bottom, 90)
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if let fixture, fixture.host.presentation != nil,
                    fixture.services?.hasAcceptedPrivacy == true
                {
                    Button("Zmień tożsamość podglądu", systemImage: "person.2") {
                        Task { await fixture.changeAccount() }
                    }
                    .accessibilityIdentifier("community.preview.changeAccount")
                    .font(.caption2).buttonStyle(.bordered).controlSize(.small)
                    .padding(.trailing, 12).padding(.bottom, 90)
                }
            }
            .task {
                guard fixture == nil, !failed else { return }
                do {
                    let current = try CommunityPreviewFixture(mode: mode)
                    fixture = current
                    await current.open()
                } catch { failed = true }
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .background {
                    fixture?.invalidate()
                    path = []
                }
            }
        }
    }

#endif
