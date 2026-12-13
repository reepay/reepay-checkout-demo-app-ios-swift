#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
verification_dir=$(mktemp -d)
trap 'rm -rf "$verification_dir"' EXIT
cat > "$verification_dir/verify.swift" <<'SWIFT'
import Combine

struct CheckoutEvent {
    enum State { case open, close }
    var state = State.open
    struct Message {
        struct Data { var id: String? }
        var data: Data?
    }
    var message = Message()
}
@MainActor
enum AppDelegate {
    enum Owner { case sdk, merchant }
    static let checkoutSessionID: String? = "current"
    static var presentationOwner = Owner.merchant
}
struct UserEvent {}
@MainActor
class CheckoutSheet {
    enum CheckoutPublisher {
        static let eventPublisher = PassthroughSubject<CheckoutEvent, Never>()
    }
    enum UserPublisher {
        static let eventPublisher = PassthroughSubject<UserEvent, Never>()
    }
    func getCheckoutEventPublisher() -> CheckoutPublisher.Type { CheckoutPublisher.self }
    func getUserEventPublisher() -> UserPublisher.Type { UserPublisher.self }
#if CANDIDATE
    let checkoutSource = PassthroughSubject<CheckoutEvent, Never>()
    let userSource = PassthroughSubject<UserEvent, Never>()
    var events: AnyPublisher<CheckoutEvent, Never> { checkoutSource.eraseToAnyPublisher() }
    var userEvents: AnyPublisher<UserEvent, Never> { userSource.eraseToAnyPublisher() }
#endif
}
SWIFT
sed '/^import /d' ReepayCheckoutExample/ReepayCheckoutExample/Utils/CheckoutEventSource.swift >> "$verification_dir/verify.swift"
cat >> "$verification_dir/verify.swift" <<'SWIFT'
@main
struct VerifyEventSource {
    @MainActor
    static func main() {
        let first = CheckoutSheet()
        let second = CheckoutSheet()
        var checkoutCount = 0
        var userCount = 0
        let checkout = first.events.sink { _ in checkoutCount += 1 }
        let user = first.userEvents.sink { _ in userCount += 1 }
        var mismatched = CheckoutEvent()
        mismatched.message.data = .init(id: "retired")
        CheckoutSheet.CheckoutPublisher.eventPublisher.send(mismatched)
        assert(checkoutCount == 0)
        CheckoutSheet.CheckoutPublisher.eventPublisher.send(CheckoutEvent(state: .close))
        assert(checkoutCount == 0)
        var matching = CheckoutEvent()
        matching.message.data = .init(id: "current")
        CheckoutSheet.CheckoutPublisher.eventPublisher.send(matching)
#if CANDIDATE
        assert(checkoutCount == 0)
#else
        assert(checkoutCount == 1)
#endif
        checkoutCount = 0
        CheckoutSheet.CheckoutPublisher.eventPublisher.send(CheckoutEvent())
        CheckoutSheet.UserPublisher.eventPublisher.send(UserEvent())
#if CANDIDATE
        assert(checkoutCount == 0 && userCount == 0)
        second.checkoutSource.send(CheckoutEvent())
        second.userSource.send(UserEvent())
        assert(checkoutCount == 0 && userCount == 0)
        first.checkoutSource.send(CheckoutEvent())
        first.userSource.send(UserEvent())
#endif
        assert(checkoutCount == 1 && userCount == 1)
        checkout.cancel()
        user.cancel()
        print("PASS: concrete SDK publisher selection and cancellable teardown")
        _ = second
    }
}
SWIFT
swiftc -parse-as-library "$verification_dir/verify.swift" -o "$verification_dir/legacy"
"$verification_dir/legacy"
swiftc -parse-as-library -D CANDIDATE "$verification_dir/verify.swift" -o "$verification_dir/candidate"
"$verification_dir/candidate"
