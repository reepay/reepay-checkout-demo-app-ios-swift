//
//  MyWebView.swift
//  ReepayCheckoutExample
//
//  Created by Johnny Ly on 07/01/2025.
//

import SwiftUI
import WebKit

struct MyWebView: UIViewRepresentable {
    @Binding var show: Bool

    let url: URL

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandlerWithReply {
        weak var webView: WKWebView?
        var parent: MyWebView
        private var completed = false
        
        init(_ parent: MyWebView) {
            self.parent = parent
        }

        func updateParent(_ parent: MyWebView) {
            if self.parent.url != parent.url { completed = false }
            self.parent = parent
        }

        private func validatedResponse(_ message: WKScriptMessage) -> [String: Any]? {
            guard !completed, message.name == Constants.ReepayCheckoutChannel,
                  message.frameInfo.isMainFrame,
                  message.webView === webView,
                  message.frameInfo.securityOrigin.protocol == "https",
                  message.frameInfo.securityOrigin.host == WalletReturnPolicy.checkoutHost,
                  [0, 443].contains(message.frameInfo.securityOrigin.port),
                  let components = URLComponents(url: parent.url, resolvingAgainstBaseURL: false),
                  let fragment = components.fragment,
                  let sessionID = fragment.split(separator: "?").first.map(String.init)?.dropFirst().description,
                  let currentURL = webView?.url,
                  WalletReturnPolicy.checkoutDocument(parent.url, sessionID: sessionID),
                  WalletReturnPolicy.checkoutDocument(currentURL, sessionID: sessionID),
                  let frameURL = message.frameInfo.request.url,
                  WalletReturnPolicy.trustedOrigin(frameURL),
                  let response = message.body as? [String: Any],
                  WalletReturnPolicy.bridgeEvent(response, sessionID: sessionID)
            else { return nil }
            return response
        }

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage, replyHandler: @escaping @MainActor @Sendable (Any?, String?) -> Void) {
            guard let response = validatedResponse(message) else {
                replyHandler(nil, "Unsupported checkout message")
                return
            }
            if let reply = getEventReply(response: response) {
                replyHandler(reply, nil)
            } else {
                publishEvent(response: response)
                replyHandler(nil, nil)
            }
        }

        private func getEventReply(response: [String: Any]) -> [String: Any]? {
            switch response["event"] as? String {
            case "Init":
                return ["isWebView": true, "userAgent": "Unknown", "scaleFactor": 1]
            case "card_input_change":
                return ["isWebViewChanged": true]
            default:
                return nil
            }
        }

        func publishEvent(response: [String: Any]) {
            let eventName = response["event"] as? String

            switch eventName {
            case "Open":
                print("ReepayCheckout opened")
            case "Error":
                print("ReepayCheckout error")
            case "Close":
                completed = true
                parent.show = false
            case "Accept":
                completed = true
                parent.show = false
            case "Cancel":
                completed = true
                parent.show = false
            default:
                print("Unhandled event: \(String(describing: eventName))")
            }
        }
    }

    func makeCoordinator() -> Coordinator {
        let coordinator = Coordinator(self)
        return coordinator
    }

    func makeUIView(context: Context) -> WKWebView {
        let prefs = WKWebpagePreferences()
        prefs.allowsContentJavaScript = true

        let configuration = WKWebViewConfiguration()
        configuration.defaultWebpagePreferences = prefs

        let webView = WKWebView(frame: .zero, configuration: configuration)
        context.coordinator.webView = webView

        let contentController = webView.configuration.userContentController

        contentController.addScriptMessageHandler(context.coordinator, contentWorld: .page, name: Constants.ReepayCheckoutChannel)

        webView.navigationDelegate = context.coordinator
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {
        let sessionChanged = context.coordinator.parent.url != url
        context.coordinator.updateParent(self)
        if uiView.url == nil || sessionChanged { uiView.load(URLRequest(url: url)) }
    }

    static func dismantleUIView(_ uiView: WKWebView, coordinator: Coordinator) {
        uiView.configuration.userContentController.removeScriptMessageHandler(forName: Constants.ReepayCheckoutChannel, contentWorld: .page)
        uiView.navigationDelegate = nil
    }
}
