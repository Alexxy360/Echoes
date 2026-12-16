import SwiftUI

struct MusicChartsView: View {
    let client: MusicChartsClient?
    let isActive: Bool
    @State private var charts: MusicCharts?
    @State private var isLoading = false
    @State private var loadFailed = false
    @State private var latestRequest = UUID()

    private static let globalPlaylist = URL(
        string: "https://music.apple.com/playlist/top-100-global/pl.d25f5d1181894928af76c85c967f8f31")!

    private var country: String? {
        charts?.countryCode.flatMap { Locale(identifier: "pl_PL").localizedString(forRegionCode: $0) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Rankingi utworów")
                    .font(.largeTitle.bold())
                    .accessibilityAddTraits(.isHeader)

                if loadFailed {
                    HStack {
                        Text("Nie udało się odświeżyć rankingów.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Ponów") { Task { await reload() } }
                            .font(.footnote.weight(.semibold))
                    }
                }

                let region = country ?? "Twój kraj"
                section("\(region) · Dzisiaj", chart: charts?.today)
                section("\(region) · W tym miesiącu", chart: charts?.thisMonth,
                        unavailable: "Brak danych za ten miesiąc.")
                section("Świat · Top 5", chart: charts?.world, fallbackLink: Self.globalPlaylist)
            }
            .padding(20)
            .frame(maxWidth: 620)
            .frame(maxWidth: .infinity)
        }
        .background(Color.meddleNavy.ignoresSafeArea())
        .navigationTitle("Dom")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("home.rankings")
        .refreshable { await reload() }
        .task(id: isActive) {
            if isActive { await reload() }
        }
    }

    private func section(
        _ title: String, chart: MusicChart?, unavailable: String = "Lista jest chwilowo niedostępna.",
        fallbackLink: URL? = nil
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.headline)
                .accessibilityAddTraits(.isHeader)

            if let chart {
                ForEach(Array(chart.songs.enumerated()), id: \.element.id) { index, song in
                    Link(destination: song.url) {
                        HStack(spacing: 12) {
                            Text("\(index + 1)")
                                .font(.subheadline.monospacedDigit().weight(.semibold))
                                .foregroundStyle(Color.meddleCoral)
                                .frame(minWidth: 24)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(song.title).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                                Text(song.artist).font(.footnote).foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 0)
                        }
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                }

                Link(chart.source, destination: chart.url)
                    .font(.footnote.weight(.medium))
                if let from = chart.from, let through = chart.through {
                    Text("Dane od \(from) do \(through)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } else {
                if let fallbackLink, !isLoading {
                    Link("Otwórz globalną listę w Apple Music", destination: fallbackLink)
                        .font(.footnote.weight(.medium))
                } else {
                    Text(isLoading ? "Pobieranie listy…" : unavailable)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Color.meddleTeal.opacity(0.13), in: RoundedRectangle(cornerRadius: 20))
    }

    private func reload() async {
        guard let client else { return }
        let request = UUID()
        latestRequest = request
        isLoading = true
        loadFailed = false
        defer { if latestRequest == request { isLoading = false } }
        do {
            let updated = try await client.fetch()
            guard !Task.isCancelled, latestRequest == request else { return }
            charts = updated
        } catch {
            guard !Task.isCancelled, latestRequest == request else { return }
            loadFailed = true
        }
    }
}
