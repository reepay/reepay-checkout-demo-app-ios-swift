//
//  ContentView.swift
//  ReepayCheckoutExample
//
//  Created by Johnny Ly on 18/03/2024.
//

import Combine
import ReepayCheckoutSheet
import SwiftUI

@available(iOS 15, *)
struct NewContentView: View {
    @State private var subscriptionGeneration = UUID()
    @State private var subscribedSheet: CheckoutSheet?
    @State private var eventCancellables = Set<AnyCancellable>()

    @State private var showingAlert = false
    @State private var checkoutState: CheckoutState?

    @State private var isListVisible = true
    @State private var selectedDismissButtonVerticalPosition: VerticalPosition = .above
    @State private var selectedDismissButtonHorizontalPosition: HorizontalPosition = .right
    @State private var selectedDismissButtonType: ButtonType = .iconText
    @State private var selectedDismissButtonIconHorizontalPosition: HorizontalPosition = .right
    @State private var selectedSheetMode: Mode = .largeSheet

    @StateObject private var sessionModel = SessionModel()

    func prepareCheckoutSheet(id: String) -> Bool {
        MyCheckoutConfiguration.shared.setConfiguration(id: id)
        MyCheckoutConfiguration.shared.setCheckoutStyle(mode: selectedSheetMode)
        MyCheckoutConfiguration.shared.setAlertStyle()
        MyCheckoutConfiguration.shared.setIconTextButtonStyle(type: selectedDismissButtonType, buttonHorizontalPosition: selectedDismissButtonHorizontalPosition, buttonVerticalPosition: selectedDismissButtonVerticalPosition, iconHorizontalPosition: selectedDismissButtonIconHorizontalPosition)

        if let configuration = MyCheckoutConfiguration.shared.getConfiguration() {
            AppDelegate.install(CheckoutSheet(configuration: configuration), sessionID: id, owner: .sdk)
            setupSubscribers()
            return true
        } else {
            print("Error preparing checkout")
            return false
        }
    }

    var configuration: some View {
        List {
            Section {
                VStack {
                    Text("Dismiss Button Type")
                    Picker("Dismiss button type", selection: $selectedDismissButtonType) {
                        Text("Icon").tag(ButtonType.icon)
                        Text("IconText").tag(ButtonType.iconText)
                        Text("Text").tag(ButtonType.text)
                    }
                    .pickerStyle(SegmentedPickerStyle())
                }
                VStack {
                    Text("Dismiss Button Vertical Position")
                    Picker("Dismiss button vertical position", selection: $selectedDismissButtonVerticalPosition) {
                        Text("Above").tag(VerticalPosition.above)
                        Text("Overlap").tag(VerticalPosition.overlap)
                    }
                    .pickerStyle(SegmentedPickerStyle())
                }
                VStack {
                    Text("Dismiss Button Horizontal Position")
                    Picker("Dismiss button horizontal position", selection: $selectedDismissButtonHorizontalPosition) {
                        Text("Left").tag(HorizontalPosition.left)
                        Text("Center").tag(HorizontalPosition.center)
                        Text("Right").tag(HorizontalPosition.right)
                    }
                    .pickerStyle(SegmentedPickerStyle())
                }
                VStack {
                    Text("Dismiss Button Icon Position")
                    Picker("Dismiss button icon position", selection: $selectedDismissButtonIconHorizontalPosition) {
                        Text("Left").tag(HorizontalPosition.left)
                        Text("Center").tag(HorizontalPosition.center)
                        Text("Right").tag(HorizontalPosition.right)
                    }
                    .pickerStyle(SegmentedPickerStyle())
                }
                VStack {
                    Text("Sheet Mode")
                    Picker("Sheet mode", selection: $selectedSheetMode) {
                        Text("Medium").tag(Mode.mediumSheet)
                        Text("M & L").tag(Mode.mediumAndLargeSheet)
                        Text("Large").tag(Mode.largeSheet)
                        Text("Fullscreen").tag(Mode.fullScreenCover)
                    }
                    .pickerStyle(SegmentedPickerStyle())
                }
            }
        }
        .listStyle(.plain)
        .padding(EdgeInsets(top: 50, leading: 25, bottom: 0, trailing: 25))
        .transition(.opacity)
    }

    var body: some View {
        VStack {
            if isListVisible {
                configuration
            }
            Button(action: {
                guard prepareCheckoutSheet(id: sessionModel.id) else { return }
                AppDelegate.checkoutSheet?.present()

                withAnimation {
                    isListVisible = false
                }
            }) {
                Label("Open Checkout", systemImage: "creditcard.fill")
                    .padding()
                    .foregroundColor(Color(hex: "0476ba"))
                    .background(.white)
                    .cornerRadius(10)
            }
            .padding(EdgeInsets(top: 0, leading: 0, bottom: 50, trailing: 0))
        }
        .onReceive(AppDelegate.sheetChanged) { _ in
            removeSubscribers()
            if AppDelegate.checkoutSheet != nil { setupSubscribers() }
        }
        .onAppear {
            if AppDelegate.checkoutSheet != nil { setupSubscribers() }
        }
        .onDisappear {
            if AppDelegate.checkoutSheet !== subscribedSheet {
                removeSubscribers()
            }
        }
        .alert(isPresented: $showingAlert) {
            Alert(title: Text("Checkout state"),
                  message: Text("Event: \(self.checkoutState!.toString)"),
                  dismissButton: .default(Text("OK"), action: handleCheckoutStateClick))
        }
    }

    func handleCheckoutStateClick() {
        showingAlert = false
    }
}

extension NewContentView {
    private func setupSubscribers() {
        guard AppDelegate.presentationOwner == .sdk, let sheet = AppDelegate.checkoutSheet, subscribedSheet !== sheet else { return }
        removeSubscribers()
        subscriptionGeneration = UUID()
        subscribedSheet = sheet
        sheet.events
            .sink { [weak sheet] event in
                guard let sheet, subscribedSheet === sheet, AppDelegate.checkoutSheet === sheet else { return }
                handleEvent(event: event, sheet: sheet)
            }
            .store(in: &eventCancellables)
        sheet.userEvents
            .sink { [weak sheet] event in
                guard let sheet, subscribedSheet === sheet, AppDelegate.checkoutSheet === sheet else { return }
                handleUserEvent(event: event)
            }
            .store(in: &eventCancellables)
    }

    private func removeSubscribers() {
        eventCancellables.removeAll()
        subscribedSheet = nil
    }

    private func handleEvent(event: CheckoutEvent, sheet: CheckoutSheet) {
        print("[NewContentView] [handleEvent]: \(event.state)")
        let generation = subscriptionGeneration
        checkoutState = event.state

        switch event.state {
        case CheckoutState.`init`:
            showingAlert = false
            print("Checkout has initiated")
        case CheckoutState.open:
            showingAlert = false
            print("Checkout has opened")
        case CheckoutState.accept:
            sheet.dismiss(animated: true, completion: {
                guard subscriptionGeneration == generation, AppDelegate.checkoutSheet == nil else { return }
                showingAlert = true
            })
        case CheckoutState.cancel:
            sheet.dismiss(animated: true, completion: {
                guard subscriptionGeneration == generation, AppDelegate.checkoutSheet == nil else { return }
                showingAlert = true
            })
        case CheckoutState.close:
            showingAlert = false
        case CheckoutState.error:
            showingAlert = false
        @unknown default:
            break
        }

        /// Remove the references when events are final states
        if ![CheckoutState.`init`, CheckoutState.open, CheckoutState.error].contains(event.state) {
            removeSubscribers()
            AppDelegate.pendingCheckout.clear()
            AppDelegate.checkoutSheet = nil
            print("🏁 - Final state: CheckoutState.\(event.state)")

            withAnimation {
                isListVisible = true
            }
        }
    }

    private func handleUserEvent(event: UserEvent) {
        print("Handling action: \(event.action)")

        switch event.action {
        case .cardInputChange:
            print("Checkout card fields has been edited")
        @unknown default:
            break
        }
    }

}
