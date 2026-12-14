import Foundation

struct WalletReturnPolicy {
    #if CHECKOUT_STAGING
    static let checkoutHost = "staging-checkout.reepay.com"
    #else
    static let checkoutHost = "checkout.reepay.com"
    #endif
    static let wallets = Set(["mpo", "mpos", "swish", "vipps", "vipps_recurring", "vipps_epayment"])

    static func validSession(_ id: String) -> Bool {
        id.range(of: "^(cs|pa)_[a-f0-9]{32}\\z", options: .regularExpression) != nil
    }

    static func trustedOrigin(_ url: URL) -> Bool {
        guard let parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return false }
        return parts.scheme == "https" && parts.host == checkoutHost && parts.port == nil
            && parts.user == nil && parts.password == nil
    }

    static func callback(_ url: URL, sessionID: String) -> URL? {
        guard validSession(sessionID),
              let outer = URLComponents(url: url, resolvingAgainstBaseURL: false),
              outer.scheme == "reepaydemoapp", outer.host == "", outer.path.isEmpty,
              outer.user == nil, outer.password == nil, outer.port == nil, outer.fragment == nil,
              let query = outer.percentEncodedQuery,
              query.hasPrefix("returnUrl="), !query.contains("&"),
              let decoded = String(query.dropFirst("returnUrl=".count)).removingPercentEncoding,
              let target = URL(string: decoded), trustedOrigin(target),
              let parts = URLComponents(url: target, resolvingAgainstBaseURL: false)
        else { return nil }

        if parts.path == "/", parts.query == nil, let fragment = parts.percentEncodedFragment {
            let fields = fragment.split(separator: "/", maxSplits: 7, omittingEmptySubsequences: false)
            guard fields.count == 7 || fields.count == 8,
                  fields[0].isEmpty, fields[1] == "return",
                  wallets.contains(String(fields[2])), fields[3] == Substring(sessionID),
                  fields[4] == "webpage", fields[5] == "42", fields[6] == "s"
            else { return nil }
            if fields.count == 8 && !fields[7].isEmpty {
                guard let data = Data(base64Encoded: String(fields[7])),
                      (try? JSONSerialization.jsonObject(with: data)) is [String: Any]
                else { return nil }
            }
            return target
        }

        guard parts.fragment == nil,
              wallets.contains(where: { parts.percentEncodedPath == "/return_\($0).001.html" }),
              let rawQuery = parts.percentEncodedQuery,
              !rawQuery.contains("?"), !rawQuery.contains("&amp;") else { return nil }
        let fields = rawQuery.split(separator: "&", omittingEmptySubsequences: false)
        let ids = fields.filter { $0.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false).first?.removingPercentEncoding == "id" }
        guard ids.count == 1, ids[0] == Substring("id=\(sessionID)") else { return nil }
        return target
    }

    static func checkoutDocument(_ url: URL, sessionID: String) -> Bool {
        guard validSession(sessionID), trustedOrigin(url),
              let parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
              parts.path == "/", parts.query == nil, let fragment = parts.percentEncodedFragment
        else { return false }
        let route = fragment.split(separator: "?", maxSplits: 1)[0]
        if ["/\(sessionID)", "/checkout/\(sessionID)", "/subscription/\(sessionID)"].contains(String(route)) {
            return true
        }
        var envelope = URLComponents()
        envelope.scheme = "reepaydemoapp"
        envelope.host = ""
        envelope.queryItems = [URLQueryItem(name: "returnUrl", value: url.absoluteString)]
        return envelope.url.flatMap { callback($0, sessionID: sessionID) } != nil
    }

    static func bridgeEvent(_ response: [String: Any], sessionID: String) -> Bool {
        guard let event = response["event"] as? String,
              ["Init", "card_input_change", "Open", "Error", "Close", "Accept", "Cancel"].contains(event)
        else { return false }
        let data = response["data"] as? [String: Any]
        if ["Open", "Accept", "Cancel"].contains(event), data?["id"] as? String != sessionID {
            return false
        }
        let identifiers = [response["id"], response["sessionId"], data?["id"], data?["sessionId"]].compactMap { $0 }
        guard identifiers.allSatisfy({ ($0 as? String) == sessionID }) else { return false }
        return true
    }
}
