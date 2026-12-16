import EchoesCloudKit
import Foundation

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

    init(origin: URL, transport: any GatewayHTTPTransport = NativeGatewayTransport.community()) {
        self.origin = origin
        self.transport = transport
    }

    func fetch() async throws -> MusicCharts {
        let endpoint = origin.appending(path: "v1/music-charts")
        var request = URLRequest(url: endpoint)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let response = try await transport.send(request)
        guard response.status == 200 else { throw URLError(.badServerResponse) }
        return try JSONDecoder().decode(MusicCharts.self, from: response.body)
    }
}
