import SwiftUI
import UIKit

final class PhoneAppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _: UIApplication,
        configurationForConnecting session: UISceneSession,
        options _: UIScene.ConnectionOptions
    ) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(name: nil, sessionRole: session.role)
        configuration.delegateClass = PhoneSceneDelegate.self
        return configuration
    }
}

/// Puts `LockView` into a window of its own above the app. An overlay inside
/// the app's view tree would leave sheets, menus and alerts uncovered, and
/// SwiftUI's `scenePhase` arrives too late for the app switcher's picture.
final class PhoneSceneDelegate: UIResponder, UIWindowSceneDelegate {
    private var cover: UIWindow?
    private let model = PhoneModel.shared

    func scene(_ scene: UIScene, willConnectTo _: UISceneSession, options _: UIScene.ConnectionOptions) {
        guard let scene = scene as? UIWindowScene else { return }
        let window = UIWindow(windowScene: scene)
        window.windowLevel = .alert + 1
        window.rootViewController = UIHostingController(rootView: LockView().environment(model.lock))
        window.accessibilityViewIsModal = true
        cover = window
        followLock()
    }

    func sceneWillResignActive(_: UIScene) {
        model.lock.willResignActive()
        updateCover()
    }

    /// The system takes the app switcher's picture after this returns.
    func sceneDidEnterBackground(_ scene: UIScene) {
        model.lock.didEnterBackground()
        model.store.hide()
        for window in (scene as? UIWindowScene)?.windows ?? [] {
            window.endEditing(true)
        }
        updateCover()
    }

    func sceneWillEnterForeground(_: UIScene) {
        model.lock.willEnterForeground()
        updateCover()
    }

    func sceneDidBecomeActive(_: UIScene) {
        Task { await model.lock.didBecomeActive() }
    }

    /// Observation reports one change per call, so every report starts the next.
    private func followLock() {
        withObservationTracking {
            _ = model.lock.coversContent
        } onChange: { [weak self] in
            Task { @MainActor in self?.followLock() }
        }
        updateCover()
    }

    /// The scene events call this directly: the observation reports too late
    /// for the app switcher's picture.
    private func updateCover() {
        let covers = model.lock.coversContent
        cover?.isHidden = !covers
        if covers {
            cover?.layoutIfNeeded()
        }
    }
}
