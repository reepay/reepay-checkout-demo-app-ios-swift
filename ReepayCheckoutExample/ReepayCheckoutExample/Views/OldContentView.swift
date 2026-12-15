//
//  OldContentView.swift
//  ReepayCheckoutExample
//
//  Created by Johnny Ly on 18/03/2024.
//

import Combine
import Foundation
import ReepayCheckoutSheet
import SwiftUI

/// ContentView for below iOS 15
struct OldContentView: View {
    @State private var checkoutSheet: CheckoutSheet?

    @State private var eventCancellables = Set<AnyCancellable>()

    @State private var showingAlert = false
    @State private var checkoutState: CheckoutState?

    @StateObject private var sessionModel = SessionModel()

    @discardableResult
    func prepareCheckoutSheet() -> Bool {
        MyCheckoutConfiguration.shared.setConfiguration(id: sessionModel.id)
        MyCheckoutConfiguration.shared.setOldCheckoutStyle()

        if let configuration = MyCheckoutConfiguration.shared.getConfiguration() {
            removeSubscribers()
            checkoutSheet = CheckoutSheet(configuration: configuration)
            if let checkoutSheet {
                AppDelegate.install(checkoutSheet, sessionID: sessionModel.id, owner: .legacy)
            }
            setupSubscribers()
            return true
        } else {
            print("Error preparing checkout")
            return false
        }
    }

    var body: some View {
        VStack {
            Spacer()
            HStack {
                Button(action: {
                    guard prepareCheckoutSheet() else { return }
                    self.checkoutSheet?.present()
                }) {
                    Label("Pay", systemImage: "creditcard.fill")
                        .padding()
                        .foregroundColor(.green)
                        .background(.black)
                        .cornerRadius(10)
                }
            }
            Spacer()
        }
        .alert(isPresented: $showingAlert) {
            Alert(title: Text("Checkout state"),
                  message: Text("Event: \(self.checkoutState!.toString)"),
                  dismissButton: .default(Text("OK"), action: handleCheckoutStateClick))
        }
        .onAppear {
            prepareCheckoutSheet()
        }
        .onReceive(AppDelegate.sheetChanged) { _ in
            if AppDelegate.checkoutSheet !== checkoutSheet {
                removeSubscribers()
                checkoutSheet = nil
            }
        }
        .onDisappear {
            removeSubscribers()
        }
    }

    func handleCheckoutStateClick() {
        showingAlert = false
    }
}

extension OldContentView {
    private func setupSubscribers() {
        removeSubscribers()
        guard let sheet = checkoutSheet else { return }
        sheet.events
            .sink { [weak sheet] event in
                guard let sheet, checkoutSheet === sheet, AppDelegate.checkoutSheet === sheet else { return }
                handleEvent(event: event, sheet: sheet)
            }
            .store(in: &eventCancellables)
    }

    private func removeSubscribers() {
        eventCancellables.removeAll()
    }

    private func handleEvent(event: CheckoutEvent, sheet: CheckoutSheet) {
        print("Handling event: \(event.state)")
        checkoutState = event.state

        switch event.state {
        case CheckoutState.`init`:
            showingAlert = false
            print("Checkout has initiated")
        case .open:
            print("Checkout has opened")
            showingAlert = false
        case CheckoutState.accept:
            sheet.dismiss()
            showingAlert = true
        case CheckoutState.cancel:
            sheet.dismiss()
            showingAlert = true
        case CheckoutState.close:
            showingAlert = true
        case CheckoutState.error:
            showingAlert = true
        @unknown default:
            break
        }
        if [.accept, .cancel, .close].contains(event.state) {
            removeSubscribers()
            if AppDelegate.checkoutSheet === sheet {
                AppDelegate.pendingCheckout.clear()
                AppDelegate.checkoutSheet = nil
            }
            checkoutSheet = nil
        }
    }
}
