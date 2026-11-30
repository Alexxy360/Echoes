import EchoesCloudKit
import SwiftUI

enum AvatarReportConfirmation {
    case submit(GatewayAvatarReportPresentation, reason: String)
    case cancel
}
struct AvatarReportConfirmationView: View {
    let session: GatewayAvatarReportSession
    let choice: AvatarReportConfirmation
    let confirm: @MainActor () -> Void
    let back: @MainActor () -> Void
    var body: some View {
        GeometryReader { geometry in
            Form {
                switch choice {
                case .submit(let handle, let reason):
                    Section("Zgłosić to zdjęcie?") {
                        AvatarReportPhotoView(
                            host: session.host, presentation: handle, viewport: geometry.frame(in: .global)
                        ).id(handle)
                        if session.host.presentation != handle {
                            Text("Podgląd wygasł. Wróć i ponownie sprawdź aktualne zdjęcie.")
                                .accessibilityIdentifier("avatar.report.confirmation.expired")
                        }
                        Text("Zgłoszenie trafi do obsługi. Nie blokuje konta ani nie ukrywa zdjęcia.")
                    }
                    Section("Twój powód") {
                        Text(reason).privacySensitive().accessibilityIdentifier(
                            "avatar.report.confirmation.reason")
                    }
                case .cancel:
                    Section("Anulować zapisaną próbę?") {
                        Text(
                            "Zamkniemy tę próbę zgłoszenia. Nie cofnie to działań, które obsługa mogła już podjąć."
                        )
                    }
                }
            }.accessibilityIdentifier("avatar.report.confirmationContent")
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 12) {
                switch choice {
                case .submit(let handle, _):
                    Button(action: confirm) {
                        Text("Potwierdź wysłanie zgłoszenia").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(
                        !session.isCurrent || !session.host.canSubmit || session.host.presentation != handle
                    )
                    .accessibilityIdentifier("avatar.report.confirm")
                case .cancel:
                    Button(role: .destructive, action: confirm) {
                        Text("Potwierdź anulowanie próby").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(!session.isCurrent || !session.host.canCancelPending)
                    .accessibilityIdentifier("avatar.report.confirmCancel")
                }
                Button(action: back) { Text("Wróć").frame(maxWidth: .infinity) }
                    .buttonStyle(.bordered).accessibilityIdentifier("avatar.report.back")
            }
            .buttonBorderShape(.roundedRectangle).controlSize(.large)
            .frame(maxWidth: .infinity).padding().background(.regularMaterial)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("avatar.report.fixedActions")
        }
    }
}
