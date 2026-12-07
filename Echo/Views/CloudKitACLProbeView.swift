#if DEBUG
    import EchoesCloudKit
    import SwiftUI

    struct CloudKitACLProbeView: View {
        var body: some View {
            if Bundle.main.object(forInfoDictionaryKey: "EchoesCloudKitACLObservation") as? Bool == true {
                CloudKitACLObservationView()
            } else if Bundle.main.object(forInfoDictionaryKey: "EchoesCloudKitACLOwnerControl") as? Bool
                == true
            {
                CloudKitACLOwnerControlView()
            } else {
                CloudKitOrdinaryACLProbeView()
            }
        }
    }

    private struct CloudKitOrdinaryACLProbeView: View {
        @State private var probe = CloudKitACLProbe()
        var body: some View {
            NavigationStack {
                Form {
                    Section("Kontrolowana próba uprawnień") {
                        Text(
                            "Tylko aktywny inwentarz Development: prywatny test kontrolny i 48 prób odmowy na losowych rekordach publicznych."
                        )
                        Button("Sprawdź izolację konta") { Task { await probe.run() } }
                            .disabled(!probe.canRun)
                            .accessibilityIdentifier("cloudkit.acl.run")
                        if probe.running { ProgressView("Trwa kontrola…") }
                        if let error = probe.error { Text(error) }
                    }
                    if let report = probe.report {
                        Section("Wynik") {
                            Text(
                                report.positiveControlPassed
                                    ? "Kontrola prywatna: poprawna" : "Kontrola prywatna: niezaliczona")
                            Text(
                                "Potwierdzone odmowy: \(report.operations.filter(\.permissionDenied).count)/48"
                            )
                            Text(
                                report.completed
                                    ? "Izolacja SDK potwierdzona dla tego inwentarza"
                                    : "Test niezaliczony: \(report.failure ?? "nieukończony")"
                            )
                            .accessibilityIdentifier("cloudkit.acl.result")
                        }
                    }
                    if probe.reportWriteFailed { Text("Nie udało się zapisać lokalnego wyniku.") }
                }
                .navigationTitle("Uprawnienia — Development")
                .task {
                    if ProcessInfo.processInfo.environment["ECHOES_CLOUDKIT_ACL_AUTORUN"] == "1" {
                        await probe.run()
                    }
                }
            }
        }
    }
#endif
