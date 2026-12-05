import EchoesCloudKit
import PhotosUI
import SwiftUI

struct AvatarEditorSelectionSection: View {
    let session: GatewayAvatarEditorSession
    @Binding var photo: PhotosPickerItem?
    var previewSelection: GatewayAvatarPreparation?
    #if DEBUG
        var consentTrace: AvatarConsentTrace?
    #endif
    var body: some View {
        Section("Wybierz zdjęcie") {
            PhotosPicker(selection: $photo, matching: .images, preferredItemEncoding: .current) {
                Label("Wybierz z biblioteki", systemImage: "photo.on.rectangle")
            }.disabled(!session.canChoosePhoto).opacity(session.canChoosePhoto ? 1 : 0.45)
                .accessibilityIdentifier("avatar.editor.choose")
            #if DEBUG
                if previewSelection != nil {
                    Button("Wybierz przykładowe zdjęcie", action: preparePreview)
                        .disabled(!session.canChoosePhoto).accessibilityIdentifier("avatar.editor.sample")
                }
            #endif
            Text("JPEG, PNG lub HEIC do 8 MB. Sam wybór nie wysyła zdjęcia do Echoes.").font(.caption)
            if let image = session.preview, let selection = session.selectionID {
                Image(decorative: image, scale: 1).resizable().scaledToFill()
                    .frame(width: 120, height: 120).clipShape(RoundedRectangle(cornerRadius: 20))
                    .accessibilityLabel("Wybrane zdjęcie, jeszcze niewysłane")
                    .accessibilityIdentifier("avatar.editor.preview")
                Text(
                    "Obsługa sprawdzi zdjęcie. Udostępnisz je dopiero przyciskiem „Opublikuj”. Zgodę możesz później wycofać."
                ).font(.caption)
                Text("Zgoda dotyczy przesłania i sprawdzenia wybranego zdjęcia.")
                HStack {
                    Text("Zgoda")
                    Spacer()
                    Toggle(
                        "Zgadzam się na przesłanie i sprawdzenie zdjęcia",
                        isOn: Binding(
                            get: { session.consentAccepted }, set: { consent($0, for: selection) })
                    )
                    .labelsHidden().fixedSize()
                    .disabled(session.isBusy).accessibilityIdentifier("avatar.editor.consent")
                }
                Text(
                    "Przesyłamy przygotowaną kopię przez Cloudflare do CloudKit. Usuwamy metadane źródłowe, w tym GPS i informacje o aparacie. Oryginału nie zapisujemy w magazynie aplikacji."
                ).font(.caption)
                Button("Wyślij do sprawdzenia", action: submit)
                    .disabled(!session.canSubmit).accessibilityIdentifier("avatar.editor.submit")
                Button("Anuluj wybór", action: session.discardSelection)
                    .disabled(session.isBusy).accessibilityIdentifier("avatar.editor.cancelSelection")
            }
            if session.pendingOperation != nil {
                Text(
                    session.snapshot?.status == .expired
                        ? "Zapomnij wygasłą próbę poniżej, zanim wybierzesz nowe zdjęcie."
                        : "Przed wybraniem kolejnego zdjęcia sprawdź wynik bieżącej próby lub wycofaj ją."
                ).font(.caption)
            }
        }
    }
    private func consent(_ accepted: Bool, for selection: UUID) {
        #if DEBUG
            if previewSelection != nil, let consentTrace {
                let current = session.isCurrent
                let busy = session.isBusy
                let sameSelection = session.selectionID == selection
                session.consent(accepted, for: selection)
                consentTrace.record(
                    requested: accepted, accepted: session.consentAccepted,
                    current: current, busy: busy, sameSelection: sameSelection)
                return
            }
        #endif
        session.consent(accepted, for: selection)
    }
    private func submit() { Task { await session.perform(.submit) } }
    private func preparePreview() {
        guard let previewSelection else { return }
        Task { await session.prepare { try await previewSelection() } }
    }
}

#if DEBUG
    // Deliberately not observable: recording an input must not refresh the tested view.
    // A snapshot is exposed only when the preview's diagnostic button is pressed.
    @MainActor final class AvatarConsentTrace {
        private var count = 0
        private var events: [String] = []
        var snapshot: String { events.isEmpty ? "e0" : events.joined(separator: "|") }
        func record(requested: Bool, accepted: Bool, current: Bool, busy: Bool, sameSelection: Bool) {
            count += 1
            let event =
                "e\(count)r\(requested ? 1 : 0)a\(accepted ? 1 : 0)"
                + "c\(current ? 1 : 0)b\(busy ? 1 : 0)s\(sameSelection ? 1 : 0)"
            events = Array((events + [event]).suffix(3))
        }
    }
#endif
