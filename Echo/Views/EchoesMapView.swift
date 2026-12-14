import EchoesCloudKit
import EchoesCore
import MapKit
import MapLibre
import SwiftUI

struct EchoMapCamera: Equatable {
    var latitude: Double
    var longitude: Double
    var zoom: Double
    var bearing: Double = 0
    var pitch: Double = 0
    static func local(_ point: Coordinate) -> Self {
        let width = max(320, UIScreen.main.bounds.width)
        let zoom = log2(
            78271.51696 * cos(point.latitude * .pi / 180) * width / (CommunityPolicy.radiusMeters * 2.2))
        return .init(latitude: point.latitude, longitude: point.longitude, zoom: max(0, min(20, zoom)))
    }
}

/// The map renders authorized presentation data only. Location acquisition stays in AppServices.
struct EchoesMapView: UIViewRepresentable {
    @Binding var camera: EchoMapCamera?
    @Binding var failed: Bool
    let users: [NearbyProfile]
    let coordinate: Coordinate?
    let avatars: GatewayCommunityAvatarBinding?
    let observe: (MKCoordinateRegion) -> Void
    let openProfile: (String) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeUIView(context: Context) -> MLNMapView {
        let map = MLNMapView(
            frame: .zero, styleURL: Bundle.main.url(forResource: "EchoesMapStyle", withExtension: "json"))
        map.backgroundColor = UIColor(Color.meddleNavy)
        map.accessibilityIdentifier = "community.map"
        map.delegate = context.coordinator
        map.showsUserLocation = false
        map.showsLogoView = false
        map.minimumZoomLevel = 2
        map.maximumZoomLevel = 19
        context.coordinator.update(map, parent: self)
        return map
    }
    func updateUIView(_ map: MLNMapView, context: Context) { context.coordinator.update(map, parent: self) }
    static func dismantleUIView(_ map: MLNMapView, coordinator: Coordinator) {
        map.delegate = nil
        if let annotations = map.annotations { map.removeAnnotations(annotations) }
    }

    final class Person: MLNPointAnnotation {
        var user: NearbyProfile?
        var key: String { user?.id ?? "echoes-own-position" }
    }
    final class MarkerView: MLNAnnotationView {
        var hosting: UIHostingController<MapProfileMarker>?
        var activate: (() -> Void)?
        override var accessibilityFrame: CGRect {
            get { UIAccessibility.convertToScreenCoordinates(bounds, in: self) }
            set {}
        }
        @objc func tapped() { activate?() }
        override func accessibilityActivate() -> Bool {
            activate?()
            return true
        }
    }
    final class Coordinator: NSObject, MLNMapViewDelegate {
        var parent: EchoesMapView
        var applied: EchoMapCamera?
        var pins: [String: Person] = [:]
        var renderedUsers: [NearbyProfile] = []
        var renderedCoordinate: Coordinate?
        init(_ parent: EchoesMapView) { self.parent = parent }
        func update(_ map: MLNMapView, parent: EchoesMapView) {
            self.parent = parent
            if let camera = parent.camera, camera != applied {
                applied = camera
                map.setCenter(
                    .init(latitude: camera.latitude, longitude: camera.longitude), zoomLevel: camera.zoom,
                    direction: camera.bearing, animated: false)
                if map.camera.pitch != camera.pitch {
                    let value = map.camera
                    value.pitch = camera.pitch
                    map.setCamera(value, animated: false)
                }
            }
            if parent.users != renderedUsers || parent.coordinate != renderedCoordinate {
                renderedUsers = parent.users
                renderedCoordinate = parent.coordinate
                reconcile(map)
                updateRadius(map)
            }
        }
        func reconcile(_ map: MLNMapView) {
            let keys = Set(parent.users.map(\.id)).union(
                parent.coordinate == nil ? [] : ["echoes-own-position"])
            for key in Array(pins.keys) where !keys.contains(key) {
                if let pin = pins.removeValue(forKey: key) { map.removeAnnotation(pin) }
            }
            for user in parent.users {
                let pin = pins[user.id] ?? Person()
                let changed = pin.user != user
                pin.user = user
                pin.title = user.name
                pin.coordinate = .init(
                    latitude: user.coordinate.latitude, longitude: user.coordinate.longitude)
                if pins[user.id] == nil {
                    pins[user.id] = pin
                    map.addAnnotation(pin)
                } else if changed, let view = map.view(for: pin) as? MarkerView {
                    view.hosting?.rootView = MapProfileMarker(user: user, avatars: parent.avatars)
                    view.accessibilityLabel = user.name + (user.lastSong.isEmpty ? "" : ". " + user.lastSong)
                }
            }
            if let coordinate = parent.coordinate {
                let pin = pins["echoes-own-position"] ?? Person()
                pin.coordinate = .init(latitude: coordinate.latitude, longitude: coordinate.longitude)
                pin.title = "Twoja pozycja"
                if pins[pin.key] == nil {
                    pins[pin.key] = pin
                    map.addAnnotation(pin)
                }
            }
        }
        func mapView(_ mapView: MLNMapView, viewFor annotation: MLNAnnotation) -> MLNAnnotationView? {
            guard let pin = annotation as? Person else { return nil }
            let view = MarkerView(reuseIdentifier: nil)
            if let user = pin.user {
                let host = UIHostingController(
                    rootView: MapProfileMarker(user: user, avatars: parent.avatars))
                view.frame = .init(x: 0, y: 0, width: 150, height: 112)
                host.view.frame = view.bounds
                host.view.backgroundColor = .clear
                host.view.isUserInteractionEnabled = false
                view.hosting = host
                view.addSubview(host.view)
                view.isAccessibilityElement = true
                view.accessibilityTraits = .button
                view.accessibilityIdentifier = "map.profile." + user.id
                view.accessibilityLabel = user.name + (user.lastSong.isEmpty ? "" : ". " + user.lastSong)
                view.activate = { [weak self] in self?.parent.openProfile(user.id) }
                let tap = UITapGestureRecognizer(target: view, action: #selector(MarkerView.tapped))
                tap.cancelsTouchesInView = false
                view.addGestureRecognizer(tap)
            } else {
                view.frame = .init(x: 0, y: 0, width: 18, height: 18)
                view.backgroundColor = UIColor(Color.meddleTeal)
                view.layer.cornerRadius = 9
                view.layer.borderWidth = 3
                view.layer.borderColor = UIColor.white.cgColor
                view.isAccessibilityElement = true
                view.accessibilityLabel = "Twoja pozycja"
            }
            return view
        }
        func mapView(_ mapView: MLNMapView, didSelect annotation: MLNAnnotation) {
            if let user = (annotation as? Person)?.user { parent.openProfile(user.id) }
            mapView.deselectAnnotation(annotation, animated: false)
        }
        func mapView(_ mapView: MLNMapView, regionDidChangeAnimated animated: Bool) {
            let value = EchoMapCamera(
                latitude: mapView.centerCoordinate.latitude, longitude: mapView.centerCoordinate.longitude,
                zoom: mapView.zoomLevel, bearing: mapView.direction, pitch: mapView.camera.pitch)
            applied = value
            // UIKit may report during a SwiftUI update; publish after this layout transaction.
            DispatchQueue.main.async { [weak self] in
                guard let self, self.applied == value else { return }
                self.parent.camera = value
                let b = mapView.visibleCoordinateBounds
                let lat = abs(b.ne.latitude - b.sw.latitude)
                let lon = (b.ne.longitude - b.sw.longitude + 360).truncatingRemainder(dividingBy: 360)
                self.parent.observe(
                    .init(
                        center: mapView.centerCoordinate, span: .init(latitudeDelta: lat, longitudeDelta: lon)
                    ))
            }
        }
        func mapView(_ mapView: MLNMapView, didFinishLoading style: MLNStyle) {
            DispatchQueue.main.async { [weak self] in self?.parent.failed = false }
            updateRadius(mapView)
        }
        func mapViewDidFailLoadingMap(_ mapView: MLNMapView, withError error: Error) {
            DispatchQueue.main.async { [weak self] in self?.parent.failed = true }
        }
        func updateRadius(_ map: MLNMapView) {
            guard let style = map.style else { return }
            let source: MLNShapeSource
            if let existing = style.source(withIdentifier: "echoes-query-area") as? MLNShapeSource {
                source = existing
            } else {
                source = MLNShapeSource(identifier: "echoes-query-area", shape: nil, options: nil)
                style.addSource(source)
                let fill = MLNFillStyleLayer(identifier: "echoes-query-fill", source: source)
                fill.fillColor = NSExpression(forConstantValue: UIColor(Color.meddleTeal))
                fill.fillOpacity = NSExpression(forConstantValue: 0.045)
                style.addLayer(fill)
                let line = MLNLineStyleLayer(identifier: "echoes-query-border", source: source)
                line.lineColor = NSExpression(
                    forConstantValue: UIColor(Color.meddleTeal).withAlphaComponent(0.65))
                line.lineWidth = NSExpression(forConstantValue: 1.2)
                style.addLayer(line)
            }
            guard let point = parent.coordinate else {
                source.shape = nil
                return
            }
            let lat = point.latitude * .pi / 180
            let lon = point.longitude * .pi / 180
            let distance = CommunityPolicy.radiusMeters / 6_371_000
            var points = (0...96).map { i -> CLLocationCoordinate2D in
                let bearing = Double(i) * 2 * .pi / 96
                let phi = asin(sin(lat) * cos(distance) + cos(lat) * sin(distance) * cos(bearing))
                let lambda =
                    lon + atan2(sin(bearing) * sin(distance) * cos(lat), cos(distance) - sin(lat) * sin(phi))
                return .init(latitude: phi * 180 / .pi, longitude: lambda * 180 / .pi)
            }
            source.shape = MLNPolygonFeature(coordinates: &points, count: UInt(points.count))
        }
    }
}
