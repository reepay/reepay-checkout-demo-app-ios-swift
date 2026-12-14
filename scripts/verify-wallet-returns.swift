import Foundation

@main
struct VerifyWalletReturns {
    static func main() {
        #if CHECKOUT_STAGING
        let host = "staging-checkout.reepay.com"
        let otherHost = "checkout.reepay.com"
        #else
        let host = "checkout.reepay.com"
        let otherHost = "staging-checkout.reepay.com"
        #endif
        assert(WalletReturnPolicy.checkoutHost == host)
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
                let callback = wrap("https://\(host)/return_swish.001.html?id=\(session)&swishId=test")
                assert(store.consumeCallback(callback)?.sessionID == session)
                assert(store.consumeCallback(callback) == nil)
                assert(store.load() == nil)
                print("PASS: separate-process cold callback consumed and replay rejected")
            }
            return
        }
        for wallet in WalletReturnPolicy.wallets {
            assert(accepts("https://\(host)/return_\(wallet).001.html?id=\(session)&redirect=true&type=window&status=authorized"))
            assert(accepts("https://\(host)/#/return/\(wallet)/\(session)/webpage/42/s/eyJ3ZWJ2aWV3Ijp0cnVlLCJwb2xsaW5nSWQiOiJ0ZXN0In0="))
            assert(accepts("https://\(host)/#/return/\(wallet)/\(session)/webpage/42/s/"))
        }
        let base = "https://\(host)/return_mpo.001.html?id=\(session)"
        for invalid in [
            base.replacingOccurrences(of: host, with: otherHost),
            base + "&id=\(session)", base + "?extra=value", base + "&amp;id=\(other)", base + "&%69d=\(session)",
            base.replacingOccurrences(of: session, with: other),
            base.replacingOccurrences(of: "https:", with: "http:"),
            base.replacingOccurrences(of: host, with: "\(host).evil.example"),
            base.replacingOccurrences(of: host, with: "user@\(host)"),
            base.replacingOccurrences(of: host, with: "\(host):443"),
            base.replacingOccurrences(of: "id=cs_", with: "id=%63s_"),
            base.replacingOccurrences(of: "return_mpo", with: "return_card"),
            "https://\(host)/#/return/mpo/\(other)/webpage/42/s",
            "https://\(host)/#/return/mpo/\(session)/iframe/42/s",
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
        assert(WalletReturnPolicy.checkoutDocument(URL(string: "https://\(host)/#/\(session)?hideHeader=true")!, sessionID: session))
        assert(!WalletReturnPolicy.checkoutDocument(URL(string: "https://\(host)/#/\(other)")!, sessionID: session))
        let customProps = Data("{\"pollingId\":\"ÿÿÿ\"}".utf8).base64EncodedString()
        assert(customProps.contains("/"))
        assert(accepts("https://\(host)/#/return/vipps/\(session)/webpage/42/s/\(customProps)"))
        assert(!accepts("https://\(host)/#/return/vipps/\(session)/webpage/42/s/not-base64"))
        for path in ["checkout", "subscription"] {
            assert(WalletReturnPolicy.checkoutDocument(URL(string: "https://\(host)/#/\(path)/\(session)")!, sessionID: session))
            assert(!WalletReturnPolicy.checkoutDocument(URL(string: "https://\(host)/#/\(path)/\(other)")!, sessionID: session))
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
