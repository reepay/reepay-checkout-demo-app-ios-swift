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

    static var presentationOwner: PresentationOwner = .sdk
    static var checkoutSheet: CheckoutSheet? {
        didSet {
            returnPresentation?.cancel()
            lifecycleSubscription = checkoutSheet?.getCheckoutEventPublisher().eventPublisher.sink { event in
                if [.accept, .cancel, .close].contains(event.state) {
                    returnPresentation?.cancel()
                    pendingCheckout.clear()
                }
            }
            sheetChanged.send()
        }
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
            Self.presentationOwner = .sdk
            Self.checkoutSheet = CheckoutSheet(configuration: configuration)
        }
        guard let intendedSheet = Self.checkoutSheet else { return false }
        Self.returnPresentation = Task { @MainActor in
            // A cold-start URL can arrive before SwiftUI attaches its root controller.
            while !Task.isCancelled && Self.checkoutSheet === intendedSheet {
                if UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene })
                    .filter({ $0.activationState == .foregroundActive })
                    .flatMap(\.windows).contains(where: { $0.isKeyWindow && $0.rootViewController?.viewIfLoaded?.window != nil }) {
                    if let controller = intendedSheet.getCheckoutViewController(), controller.presentingViewController != nil {
                        controller.setReturnUrl(url: returnURL.absoluteString)
                    } else {
                        intendedSheet.present(url: returnURL.absoluteString)
                    }
                    return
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
