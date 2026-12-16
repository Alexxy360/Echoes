#if DEBUG
    import EchoesCloudKit
    import EchoesCore
    import MapKit
    import SwiftUI

    enum MapTestProfiles {
        static func around(_ center: Coordinate) -> [NearbyProfile] {
            let origin = MKMapPoint(.init(latitude: center.latitude, longitude: center.longitude))
            let scale = MKMapPointsPerMeterAtLatitude(max(-85, min(85, center.latitude)))
            let worldWidth = MKMapRect.world.size.width
            let samples: [(id: String, name: String, song: String, east: Double, north: Double)] = [
                ("maja", "Maja", "Echoes — Pink Floyd", -930, 960),
                ("olek", "Olek", "Midnight City — M83", 970, 770),
                ("iga", "Iga", "", -800, -790),
                ("kuba", "Kuba", "Around the World — Daft Punk", 880, -1000),
            ]
            let expiresAt = Date().addingTimeInterval(600).timeIntervalSince1970 * 1000
            return samples.map { sample in
                let point = MKMapPoint(
                    x: (origin.x + scale * sample.east + worldWidth).truncatingRemainder(
                        dividingBy: worldWidth),
                    y: max(0, min(worldWidth, origin.y - scale * sample.north))
                ).coordinate
                return NearbyProfile(
                    id: "local-test-" + sample.id, name: sample.name + " · test",
                    coordinate: .init(latitude: point.latitude, longitude: point.longitude),
                    lastSong: sample.song, appleMusicID: "", expiresAt: expiresAt
                )
            }
        }
    }

    struct MapTestProfileView: View {
        @Environment(\.dismiss) private var dismiss
        let profile: NearbyProfile

        var body: some View {
            NavigationStack {
                ScrollView {
                    VStack(spacing: 16) {
                        CommunityAvatarView(
                            avatars: nil, reference: nil, surface: .profile, name: profile.name,
                            size: 96, color: profile.lastSong.isEmpty ? .gray : .meddleCoral)
                        Text(profile.name).font(.title2.bold())
                        Text(profile.lastSong.isEmpty ? "Brak udostępnionego utworu" : profile.lastSong)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity).padding(24)
                }
                .background(Color.meddleNavy)
                .navigationTitle("Profil testowy").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Zamknij") { dismiss() }
                            .accessibilityIdentifier("map.testProfile.close")
                    }
                }
            }
            .presentationDetents([.medium, .large])
        }
    }
#endif
