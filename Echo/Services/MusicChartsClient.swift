import EchoesCloudKit
import Foundation
import MusicKit

struct MusicCharts: Decodable {
    let countryCode: String?
    let today: MusicChart?
    let thisMonth: MusicChart?
    let world: MusicChart?
}

struct MusicChart: Decodable {
    let source: String
    let url: URL
    let from: String?
    let through: String?
    let songs: [Song]

    struct Song: Decodable, Identifiable {
        let id: String
        let title: String
        let artist: String
        let url: URL
    }
}

struct MusicChartsClient {
    private let origin: URL
    private let transport: any GatewayHTTPTransport
    private let usesNativeCatalog: Bool

    init(
        origin: URL, transport: any GatewayHTTPTransport = NativeGatewayTransport.community(),
        usesNativeCatalog: Bool = false
    ) {
        self.origin = origin
        self.transport = transport
        self.usesNativeCatalog = usesNativeCatalog
    }

    func fetch() async throws -> MusicCharts {
        guard usesNativeCatalog else { return try await fetchGatewayCharts() }

        let charts = try? await fetchGatewayCharts()
        try Task.checkCancellation()
        if let charts, charts.world != nil { return charts }

        let world = try? await fetchGlobalPlaylist()
        try Task.checkCancellation()
        guard charts != nil || world != nil else { throw URLError(.badServerResponse) }
        return MusicCharts(
            countryCode: charts?.countryCode, today: charts?.today, thisMonth: charts?.thisMonth, world: world)
    }

    private func fetchGatewayCharts() async throws -> MusicCharts {
        let endpoint = origin.appending(path: "v1/music-charts")
        var request = URLRequest(url: endpoint)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let response = try await transport.send(request)
        guard response.status == 200 else { throw URLError(.badServerResponse) }
        return try JSONDecoder().decode(MusicCharts.self, from: response.body)
    }

    private func fetchGlobalPlaylist() async throws -> MusicChart {
        // The public catalog needs a developer token only. Do not access the user's library.
        let token = try await DefaultMusicTokenProvider().developerToken(options: [])
        try Task.checkCancellation()
        var request = URLRequest(url: AppleMusicGlobalPlaylist.tracksURL)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let response = try await transport.send(request)
        guard response.status == 200 else { throw URLError(.badServerResponse) }
        let tracks = try JSONDecoder().decode(AppleMusicGlobalPlaylist.self, from: response.body).data.prefix(5)
        guard tracks.count == 5, Set(tracks.map(\.id)).count == 5,
              tracks.allSatisfy({ $0.type == "songs" && $0.attributes.url.scheme == "https"
                && $0.attributes.url.host() == "music.apple.com" })
        else { throw URLError(.cannotParseResponse) }

        let songs = tracks.map {
            MusicChart.Song(id: $0.id, title: $0.attributes.name, artist: $0.attributes.artistName, url: $0.attributes.url)
        }
        return MusicChart(source: "Apple Music", url: Self.globalPlaylistURL, from: nil, through: nil, songs: songs)
    }

    static var globalPlaylistURL: URL { AppleMusicGlobalPlaylist.webURL }
}

private struct AppleMusicGlobalPlaylist: Decodable {
    private static let id = "pl.d25f5d1181894928af76c85c967f8f31"
    static let tracksURL = URL(string: "https://api.music.apple.com/v1/catalog/us/playlists/\(id)/tracks?limit=5")!
    static let webURL = URL(string: "https://music.apple.com/playlist/top-100-global/\(id)")!

    let data: [Track]

    struct Track: Decodable {
        let id: String
        let type: String
        let attributes: Attributes

        struct Attributes: Decodable {
            let name: String
            let artistName: String
            let url: URL
        }
    }
}
