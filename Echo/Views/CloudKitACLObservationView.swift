#if DEBUG
    import EchoesCloudKit
    import SwiftUI

    struct CloudKitACLObservationView: View {
        @State private var probe = CloudKitACLObservation()
        var body: some View {
            NavigationStack {
                Form {
                    Section("Obserwacja izolacji — Development") {
                        Text("Dwa testy kontrolne i 48 operacji na własnym losowym inwentarzu.")
                        Button("Sprawdź izolację konta") { Task { await probe.run() } }
                            .disabled(!probe.canRun)
                            .accessibilityIdentifier("cloudkit.acl.run")
                        if probe.running { ProgressView("Trwa kontrola…") }
                        if let error = probe.error { Text(error) }
                    }
                    if let report = probe.report {
                        Section("Obserwacje SDK") {
                            Text("Zapisane operacje: \(report.operations.count)/48")
                            Text(
                                report.observationsCompleted
                                    ? "Obserwacje ukończone. Wymagane niezależne sprawdzenie serwera."
                                    : "Test nieukończony: \(report.failure ?? "brak wyniku")"
                            )
                            .accessibilityIdentifier("cloudkit.acl.result")
                        }
                    }
                    if probe.reportWriteFailed { Text("Nie udało się zapisać lokalnego wyniku.") }
                }
                .navigationTitle("Izolacja — Development")
                .task {
                    if ProcessInfo.processInfo.environment["ECHOES_CLOUDKIT_ACL_AUTORUN"] == "1" {
                        await probe.run()
                    }
                }
            }
        }
    }
#endif
