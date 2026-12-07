import SwiftUI
import UIKit

@MainActor final class GatewayPresentationWindow {
    weak var view: UIView?
    var window: UIWindow? { view?.window }
}
/// Tracks the feature's window even after the sign-in button disappears or navigation changes.
struct GatewayWindowReader: UIViewRepresentable {
    let anchor: GatewayPresentationWindow
    func makeUIView(context: Context) -> GatewayWindowTrackingView {
        let view = GatewayWindowTrackingView()
        view.isUserInteractionEnabled = false
        anchor.view = view
        return view
    }
    func updateUIView(_ view: GatewayWindowTrackingView, context: Context) { anchor.view = view }
    static func dismantleUIView(_ view: GatewayWindowTrackingView, coordinator: ()) { view.detach() }
}

private final class GatewayBackgroundObservers: @unchecked Sendable {
    let tokens: [any NSObjectProtocol]
    init(_ tokens: [any NSObjectProtocol]) { self.tokens = tokens }
    deinit { tokens.forEach { NotificationCenter.default.removeObserver($0) } }
}

/// Protect the app-switcher snapshot synchronously, without covering brief inactive interruptions
/// such as Control Center, notifications, or Apple's own authentication sheet.
final class GatewayWindowTrackingView: UIView {
    private var observers: GatewayBackgroundObservers?
    private var backgroundCover: UIView?
    override func didMoveToWindow() {
        super.didMoveToWindow()
        detach()
        guard let scene = window?.windowScene else { return }
        let center = NotificationCenter.default
        let background = center.addObserver(
            forName: UIScene.didEnterBackgroundNotification, object: scene, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.coverBackground() }
        }
        let foreground = center.addObserver(
            forName: UIScene.willEnterForegroundNotification, object: scene, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.uncover() }
        }
        observers = GatewayBackgroundObservers([background, foreground])
        if scene.activationState == .background { coverBackground() }
    }
    func detach() {
        observers = nil
        uncover()
    }
    private func coverBackground() {
        guard backgroundCover == nil, let window else { return }
        let cover = UIView(frame: window.bounds)
        cover.backgroundColor = .systemBackground
        cover.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        cover.accessibilityIdentifier = "gateway.privacy.background"
        window.addSubview(cover)
        backgroundCover = cover
    }
    private func uncover() {
        backgroundCover?.removeFromSuperview()
        backgroundCover = nil
    }
}
