import Foundation

@main
struct VerifyWalletReturns {
    static func main() {
        let session = "cs_" + String(repeating: "a", count: 32)
        let other = "cs_" + String(repeating: "b", count: 32)
        func wrap(_ target: String) -> URL {
            var parts = URLComponents()
            parts.scheme = "reepaydemoapp"
            parts.host = ""
            parts.queryItems = [URLQueryItem(name: "returnUrl", value: target)]
            return parts.url!
        }
        func accepts(_ value: String) -> Bool {
            WalletReturnPolicy.callback(wrap(value), sessionID: session) != nil
        }
        let command = CommandLine.arguments
        if command.count == 3 {
            let store = PendingCheckoutStore(service: command[2])
            if command[1] == "--seed" {
                assert(store.save(session))
            } else {
                let callback = wrap("https://checkout.reepay.com/return_swish.001.html?id=\(session)&swishId=test")
                assert(store.consumeCallback(callback)?.sessionID == session)
                assert(store.consumeCallback(callback) == nil)
                assert(store.load() == nil)
                print("PASS: separate-process cold callback consumed and replay rejected")
            }
            return
        }
        for wallet in WalletReturnPolicy.wallets {
            assert(accepts("https://checkout.reepay.com/return_\(wallet).001.html?id=\(session)&redirect=true&type=window&status=authorized"))
            assert(accepts("https://checkout.reepay.com/#/return/\(wallet)/\(session)/webpage/42/s/eyJ3ZWJ2aWV3Ijp0cnVlLCJwb2xsaW5nSWQiOiJ0ZXN0In0="))
            assert(accepts("https://checkout.reepay.com/#/return/\(wallet)/\(session)/webpage/42/s/"))
        }
        let base = "https://checkout.reepay.com/return_mpo.001.html?id=\(session)"
        for invalid in [
            base + "&id=\(session)", base + "?extra=value", base + "&amp;id=\(other)", base + "&%69d=\(session)",
            base.replacingOccurrences(of: session, with: other),
            base.replacingOccurrences(of: "https:", with: "http:"),
            base.replacingOccurrences(of: "checkout.reepay.com", with: "checkout.reepay.com.evil.example"),
            base.replacingOccurrences(of: "checkout.reepay.com", with: "user@checkout.reepay.com"),
            base.replacingOccurrences(of: "checkout.reepay.com", with: "checkout.reepay.com:443"),
            base.replacingOccurrences(of: "id=cs_", with: "id=%63s_"),
            base.replacingOccurrences(of: "return_mpo", with: "return_card"),
            "https://checkout.reepay.com/#/return/mpo/\(other)/webpage/42/s",
            "https://checkout.reepay.com/#/return/mpo/\(session)/iframe/42/s",
            base.addingPercentEncoding(withAllowedCharacters: .alphanumerics)!
        ] { assert(!accepts(invalid), invalid) }
        for value in [
            "other://?returnUrl=test", "reepaydemoapp://evil?returnUrl=test",
            "reepaydemoapp:///?returnUrl=test", "reepaydemoapp://?returnUrl=test&returnUrl=test",
            wrap(base).absoluteString + "#fragment", wrap(base).absoluteString + "&extra=true"
        ] { assert(WalletReturnPolicy.callback(URL(string: value)!, sessionID: session) == nil) }
        assert(!WalletReturnPolicy.validSession(session + "\n"))
        assert(!WalletReturnPolicy.validSession("mock_anything"))
        assert(WalletReturnPolicy.bridgeEvent(["event": "Init"], sessionID: session))
        assert(WalletReturnPolicy.bridgeEvent(["event": "Accept", "data": ["id": session]], sessionID: session))
        assert(!WalletReturnPolicy.bridgeEvent(["event": "Accept"], sessionID: session))
        assert(!WalletReturnPolicy.bridgeEvent(["event": "Accept", "data": ["id": other]], sessionID: session))
        assert(!WalletReturnPolicy.bridgeEvent(["event": "Accept", "id": NSNull()], sessionID: session))
        assert(!WalletReturnPolicy.bridgeEvent(["event": 42], sessionID: session))
        assert(WalletReturnPolicy.checkoutDocument(URL(string: "https://checkout.reepay.com/#/\(session)?hideHeader=true")!, sessionID: session))
        assert(!WalletReturnPolicy.checkoutDocument(URL(string: "https://checkout.reepay.com/#/\(other)")!, sessionID: session))
        let customProps = Data("{\"pollingId\":\"ÿÿÿ\"}".utf8).base64EncodedString()
        assert(customProps.contains("/"))
        assert(accepts("https://checkout.reepay.com/#/return/vipps/\(session)/webpage/42/s/\(customProps)"))
        assert(!accepts("https://checkout.reepay.com/#/return/vipps/\(session)/webpage/42/s/not-base64"))
        for path in ["checkout", "subscription"] {
            assert(WalletReturnPolicy.checkoutDocument(URL(string: "https://checkout.reepay.com/#/\(path)/\(session)")!, sessionID: session))
            assert(!WalletReturnPolicy.checkoutDocument(URL(string: "https://checkout.reepay.com/#/\(path)/\(other)")!, sessionID: session))
        }
        let service = "com.reepay.demo.wallet-verification.\(UUID().uuidString)"
        let warm = PendingCheckoutStore(service: service)
        defer { warm.clear() }
        assert(warm.save(session))
        assert(warm.load() == session)
        assert(warm.consumeCallback(wrap(base.replacingOccurrences(of: session, with: other))) == nil)
        assert(warm.load() == session)
        assert(WalletReturnPolicy.callback(wrap(base), sessionID: warm.load()!) != nil)
        let cold = PendingCheckoutStore(service: service)
        assert(cold.load() == session)
        assert(WalletReturnPolicy.callback(wrap(base), sessionID: cold.load()!) != nil)
        assert(cold.consumeCallback(wrap(base))?.sessionID == session)
        assert(cold.consumeCallback(wrap(base)) == nil)
        assert(warm.save(session))
        assert(warm.consumeCallback(wrap(base))?.sessionID == session)
        assert(warm.consumeCallback(wrap(base)) == nil)
        assert(cold.clear())
        assert(warm.load() == nil && cold.load() == nil)
        assert(!cold.save("<placeholder>"))
        print("PASS: six wallet site/fragment routes, malformed and hostile callbacks, bridge event/session checks, warm and cold Keychain restoration, replay and terminal clearing")
    }
}
