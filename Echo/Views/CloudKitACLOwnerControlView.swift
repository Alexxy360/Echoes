#if DEBUG
    import EchoesCloudKit
    import SwiftUI

    struct CloudKitACLOwnerControlView: View {
        @State private var probe = CloudKitACLOwnerControlProbe()
        var body: some View {
            NavigationStack {
                Form {
                    Section("Kontrolny odczyt administratora") {
                        Text(
                            "Tylko aktywny zestaw Development: odczyt 12 własnych syntetycznych rekordów zapisanych przez serwer."
                        )
                        Button("Sprawdź odczyt administratora") { Task { await probe.run() } }
                            .disabled(!probe.canRun)
                            .accessibilityIdentifier("cloudkit.acl.owner.run")
                        if probe.running { ProgressView("Trwa kontrola…") }
                        if let error = probe.error { Text(error) }
                    }
                    if let report = probe.report {
                        Section("Wynik") {
                            Text(
                                report.ownerMatched
                                    ? "Konto administratora potwierdzone"
                                    : "Konto administratora niepotwierdzone")
                            Text("Zgodne rekordy: \(report.records.count)/12")
                            Text(
                                report.completed
                                    ? "Zestaw jest dostępny dla administratora"
                                    : "Kontrola nieukończona: \(report.failure ?? "brak wyniku")"
                            )
                            .accessibilityIdentifier("cloudkit.acl.owner.result")
                        }
                    }
                    Section {
                        Text("Ta kontrola sprawdza adresowanie danych. Nie zalicza izolacji zwykłych kont.")
                    }
                    if probe.reportWriteFailed { Text("Nie udało się zapisać lokalnego wyniku.") }
                }
                .navigationTitle("Odczyt — Development")
                .task {
                    if ProcessInfo.processInfo.environment["ECHOES_CLOUDKIT_ACL_OWNER_AUTORUN"] == "1" {
                        await probe.run()
                    }
                }
            }
        }
    }
#endif
