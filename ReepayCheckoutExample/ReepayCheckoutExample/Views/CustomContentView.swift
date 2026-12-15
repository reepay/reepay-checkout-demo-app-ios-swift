//
//  CustomNewContentView.swift
//  ReepayCheckoutExample
//
//  Created by Johnny Ly on 21/03/2024.
//

import Combine
import ReepayCheckoutSheet
import SwiftUI

@available(iOS 16.4, *)
struct CustomContentView: View {
    @State private var isShowingSheet = false
    @State private var isShowingFullscreen = false
    @State private var isPayButtonsVisible = false
    @State private var isCreateSessionButtonVisible = true
    
    @State private var checkoutSheet: CheckoutSheet?
    @State private var eventCancellables = Set<AnyCancellable>()

    @State private var showingAlert = false
    @State private var checkoutState: CheckoutState?
    
    @StateObject private var sessionModel = SessionModel()

    func prepareCheckoutSheet(id: String) -> Bool {
        guard !isShowingSheet, !isShowingFullscreen else { return false }
        MyCheckoutConfiguration.shared.setConfiguration(id: id)
        MyCheckoutConfiguration.shared.setCheckoutStyle(mode: nil)
        MyCheckoutConfiguration.shared.setAlertStyle()
        
        if let configuration = MyCheckoutConfiguration.shared.getConfiguration() {
            removeSubscribers()
            checkoutSheet = CheckoutSheet(configuration: configuration)
            if let checkoutSheet {
                AppDelegate.install(checkoutSheet, sessionID: id, owner: .merchant)
            }
            setupSubscribers()
            return true
        } else {
            print("Error preparing checkout")
            return false
        }
    }
    
    var createSessionButton: some View {
        Button(action: {
            guard prepareCheckoutSheet(id: sessionModel.id) else { return }
            isPayButtonsVisible = true
            isCreateSessionButtonVisible = false
        }) {
            Label("Create payment", systemImage: "plus")
                .padding()
                .foregroundColor(Color(hex: "006CFF"))
                .background(.white)
                .cornerRadius(10)
        }
    }
    
    var body: some View {
        VStack {
            Spacer()
            VStack {
                if isCreateSessionButtonVisible {
                    createSessionButton
                }
                if isPayButtonsVisible {
                    HStack {
                        sheetButton
                        fullscreenButton
                    }
                }
            }
            Spacer()
        }
        .onReceive(AppDelegate.sheetChanged) { _ in
            if AppDelegate.checkoutSheet !== checkoutSheet {
                removeSubscribers()
                isShowingSheet = false
                isShowingFullscreen = false
                checkoutSheet = nil
                resetView()
            }
        }
        .onAppear {
            setupSubscribers()
        }
        .onDisappear {
            if !isShowingSheet && !isShowingFullscreen { removeSubscribers() }
        }
        .alert(isPresented: $showingAlert) {
            Alert(title: Text("Checkout state"),
                  message: Text("Event: \(self.checkoutState?.toString ?? "No CheckoutState")"),
                  dismissButton: .default(Text("OK"), action: handleCheckoutStateClick))
        }
    }
    
    func handleCheckoutStateClick() {
        showingAlert = false
    }
    
    var sheetButton: some View {
        Button(action: {
            isShowingSheet.toggle()
        }) {
            Label("Sheet Pay", systemImage: "creditcard")
                .padding()
                .foregroundColor(Color(hex: "006CFF"))
                .background(.white)
                .cornerRadius(10)
        }
        .sheet(isPresented: $isShowingSheet,
               onDismiss: didDismiss)
        {
            VStack {
                HStack {
                    Button(
                        action: {
                            checkoutState = CheckoutState.close
                            isShowingSheet.toggle()
                        }) {
                            HStack {
                                Image(systemName: "xmark.circle")
                                Text("Cancel")
                            }
                        }
                    Spacer()
                }.padding()
                if let checkoutVC = self.checkoutSheet?.getCheckoutViewController() {
                    UIViewControllerWrapper(viewController: checkoutVC)
                }
            }
            .presentationDetents([.fraction(0.8)])
        }
        .foregroundColor(.black)
        .frame(maxWidth: .infinity,
               maxHeight: .infinity)
        .presentationDetents([.medium])
        .presentationBackgroundInteraction(.automatic)
        .presentationBackground(.yellow)
        .interactiveDismissDisabled(true)
    }
    
    var fullscreenButton: some View {
        Button(action: {
            isShowingFullscreen.toggle()
        }) {
            Label("Fullscreen Pay", systemImage: "creditcard.fill")
                .padding()
                .foregroundColor(Color(hex: "006CFF"))
                .background(.white)
                .cornerRadius(10)
        }
        .fullScreenCover(isPresented: $isShowingFullscreen,
                         onDismiss: didDismiss)
        {
            Button("My dismiss button",
                   action: {
                       checkoutState = CheckoutState.close
                       isShowingFullscreen.toggle()
                   })
            if let checkoutVC = self.checkoutSheet?.getCheckoutViewController() {
                UIViewControllerWrapper(viewController: checkoutVC)
            }
        }
        .foregroundColor(.black)
        .frame(maxWidth: .infinity,
               maxHeight: .infinity)
        .ignoresSafeArea(edges: .all)
    }
    
    func didDismiss() {
        guard let sheet = checkoutSheet, AppDelegate.checkoutSheet === sheet else { return }
        AppDelegate.pendingCheckout.clear()
        AppDelegate.checkoutSheet = nil
        resetView()
        showingAlert = true
        removeSubscribers()
        checkoutSheet = nil
    }
    
    func resetView() {
        isCreateSessionButtonVisible = true
        isPayButtonsVisible = false
    }
}

@available(iOS 16.4, *)
extension CustomContentView {
    private func setupSubscribers() {
        removeSubscribers()
        guard AppDelegate.presentationOwner == .merchant, let sheet = checkoutSheet, AppDelegate.checkoutSheet === sheet else { return }
        sheet.events
            .sink { [weak sheet] event in
                guard let sheet, checkoutSheet === sheet, AppDelegate.checkoutSheet === sheet else { return }
                guard [.accept, .cancel, .close].contains(event.state) else { return }
                checkoutState = event.state
                removeSubscribers()
                isShowingSheet = false
                isShowingFullscreen = false
            }
            .store(in: &eventCancellables)
        sheet.userEvents
            .sink { [weak sheet] event in
                guard let sheet, checkoutSheet === sheet, AppDelegate.checkoutSheet === sheet else { return }
                handleUserEvent(event: event)
            }
            .store(in: &eventCancellables)
    }

    private func handleUserEvent(event: UserEvent) {
        print("Handling action: \(event.action)")

        switch event.action {
        case .cardInputChange:
            print("Checkout card fields has been edited")
            // TODO: create your own Alert to confirm dismissal of your sheet
        @unknown default:
            break
        }
    }
    
    private func removeSubscribers() {
        eventCancellables.removeAll()
    }
}
