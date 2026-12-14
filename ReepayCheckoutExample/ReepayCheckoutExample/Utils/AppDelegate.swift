import Combine
import Foundation
import ReepayCheckoutSheet
import UIKit

@MainActor
class AppDelegate: NSObject, UIApplicationDelegate {
    static let sheetChanged = PassthroughSubject<Void, Never>()
    static let pendingCheckout = PendingCheckoutStore()
    private static var returnPresentation: Task<Void, Never>?
    private static var lifecycleSubscription: AnyCancellable?
    enum PresentationOwner {
        case sdk, merchant, legacy
    }

    static private(set) var checkoutSessionID: String?
    static var presentationOwner: PresentationOwner = .sdk
    static var checkoutSheet: CheckoutSheet? {
        didSet {
            returnPresentation?.cancel()
            lifecycleSubscription?.cancel()
            lifecycleSubscription = nil
            guard let sheet = checkoutSheet else {
                checkoutSessionID = nil
                sheetChanged.send()
                return
            }
            lifecycleSubscription = sheet.events.sink { [weak sheet] event in
                guard let sheet, checkoutSheet === sheet else { return }
                if [.accept, .cancel, .close].contains(event.state) {
                    returnPresentation?.cancel()
                    pendingCheckout.clear()
                }
            }
            sheetChanged.send()
        }
    }

    static func install(_ sheet: CheckoutSheet, sessionID: String, owner: PresentationOwner) {
        checkoutSessionID = sessionID
        presentationOwner = owner
        checkoutSheet = sheet
    }

    func application(_ application: UIApplication, open url: URL, options: [UIApplication.OpenURLOptionsKey: Any] = [:]) -> Bool {
        handleIncomingURL(url)
    }

    @discardableResult
    func handleIncomingURL(_ url: URL) -> Bool {
        guard let pending = Self.pendingCheckout.consumeCallback(url),
              let configuration = CheckoutConfiguration(sessionId: pending.sessionID),
              configuration.sessionId == pending.sessionID else { return false }
        let returnURL = pending.returnURL

        if Self.checkoutSheet == nil {
            Self.install(CheckoutSheet(configuration: configuration), sessionID: pending.sessionID, owner: .sdk)
        }
        guard let intendedSheet = Self.checkoutSheet, Self.checkoutSessionID == pending.sessionID else { return false }
        Self.returnPresentation = Task { @MainActor in
            // A cold-start URL can arrive before SwiftUI attaches its root controller.
            while !Task.isCancelled && Self.checkoutSheet === intendedSheet {
                if let root = UIApplication.shared.rootViewController(),
                   let window = root.viewIfLoaded?.window,
                   window.isKeyWindow, window.windowScene?.activationState == .foregroundActive {
                    if let controller = intendedSheet.getCheckoutViewController(), controller.viewIfLoaded?.window != nil {
                        controller.setReturnUrl(url: returnURL.absoluteString)
                        return
                    }
                    if root.presentedViewController == nil, !root.isBeingDismissed {
                        intendedSheet.present(url: returnURL.absoluteString, viewController: root)
                        return
                    }
                }
                if #available(iOS 16, *) {
                    try? await Task.sleep(for: .milliseconds(200))
                } else {
                    try? await Task.sleep(nanoseconds: 200_000_000)
                }
            }
        }
        return true
    }
}
