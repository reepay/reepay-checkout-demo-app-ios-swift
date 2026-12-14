//
//  MyWebView.swift
//  ReepayCheckoutExample
//
//  Created by Johnny Ly on 07/01/2025.
//

import SwiftUI
@preconcurrency import WebKit

struct MyWebView: UIViewRepresentable {
    @Binding var show: Bool

    let url: URL

    class Coordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler, WKScriptMessageHandlerWithReply {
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

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage, replyHandler: @escaping (Any?, String?) -> Void) {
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

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            guard let response = validatedResponse(message) else { return }
            if let reply = getEventReply(response: response) {
                replyWithResolveMessage(message: reply)
            } else {
                publishEvent(response: response)
            }
        }

        // Inject JavaScript as a response (iOS <17)
        func replyWithResolveMessage(message: String) {
            let responseScript = "window.webkit.messageHandlers.ReepayCheckout.resolveMessage(\(message))"
            webView?.evaluateJavaScript(responseScript, completionHandler: nil)
        }

        func getEventReply(response: [String: Any]) -> String? {
            let eventName = response["event"] as? String
            var reply: [String: Any]

            switch eventName {
            case "Init":
                /// Let ReepayCheckout know a webview is being used and should send webview events to my app:
                reply = [
                    "isWebView": true,
                    "userAgent": "Unknown",
                ]
            case "card_input_change":
                /// Let ReepayCheckout know webview has changed/touched by user and stop sending further "card_input_change" events:
                reply = [
                    "isWebViewChanged": true,
                ]
            default:
                return nil
            }

            do {
                let jsonData = try JSONSerialization.data(withJSONObject: reply, options: [])
                if let jsonString = String(data: jsonData, encoding: .utf8) {

                    return jsonString
                }
            } catch {
                return nil
            }
            return nil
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

        if #available(iOS 17.0, *) {
            contentController.addScriptMessageHandler(context.coordinator, contentWorld: .page, name: Constants.ReepayCheckoutChannel)
        } else {
            contentController.add(context.coordinator, name: Constants.ReepayCheckoutChannel)
        }

        webView.navigationDelegate = context.coordinator
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {
        let sessionChanged = context.coordinator.parent.url != url
        context.coordinator.updateParent(self)
        if uiView.url == nil || sessionChanged { uiView.load(URLRequest(url: url)) }
    }

    static func dismantleUIView(_ uiView: WKWebView, coordinator: Coordinator) {
        if #available(iOS 17, *) {
            uiView.configuration.userContentController.removeScriptMessageHandler(forName: Constants.ReepayCheckoutChannel, contentWorld: .page)
        } else {
            uiView.configuration.userContentController.removeScriptMessageHandler(forName: Constants.ReepayCheckoutChannel)
        }
        uiView.navigationDelegate = nil
    }
}
