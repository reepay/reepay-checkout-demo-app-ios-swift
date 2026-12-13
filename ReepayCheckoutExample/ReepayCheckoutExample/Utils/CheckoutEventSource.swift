import Combine
import ReepayCheckoutSheet

// Concrete SDK members take precedence over these defaults when the SDK provides per-sheet streams.
@MainActor
protocol CheckoutEventSource {}

extension CheckoutEventSource where Self: CheckoutSheet {
    var events: AnyPublisher<CheckoutEvent, Never> {
        let sessionID = AppDelegate.checkoutSessionID
        let merchantHosted = AppDelegate.presentationOwner == .merchant
        return getCheckoutEventPublisher().eventPublisher
            .filter { event in
                if merchantHosted && event.state == .close { return false }
                guard let suppliedID = event.message.data?.id else { return true }
                return suppliedID == sessionID
            }
            .eraseToAnyPublisher()
    }

    var userEvents: AnyPublisher<UserEvent, Never> {
        getUserEventPublisher().eventPublisher.eraseToAnyPublisher()
    }
}

extension CheckoutSheet: CheckoutEventSource {}
