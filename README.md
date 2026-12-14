# Reepay Checkout - iOS SwiftUI Example

This is an example of a "Checkout" with Reepay Checkout made with SwiftUI.

## Getting Started

Open `ReepayCheckoutExample/ReepayCheckoutExample.xcodeproj` in Xcode. Swift Package Manager resolves the official [Reepay iOS SDK](https://github.com/reepay/reepay-ios) at version `1.1.12`. Select the ReepayCheckoutExample scheme and run it on an iOS simulator or device.

## Table of Contents

- [Classes](#classes)
- [Structs](#structs)
- [Enums](#enums)
- [Customize your own sheet](#customize-your-own-sheet)
- [Deep Linking](#deep-linking)
- [Native Bridge](#native-bridge)
- [Demo](#demo)

## Classes
[Classes](https://optimize-docs.billwerk.com/docs/classes)

## Structs
[Structs](https://optimize-docs.billwerk.com/docs/structs)

## Enums
[Enums](https://optimize-docs.billwerk.com/docs/enums)

## Customize your own sheet
[Custom sheet](https://optimize-docs.billwerk.com/docs/create-custom-sheet)

## Deep Linking
[Deep Linking](https://optimize-docs.billwerk.com/docs/deep-linking-for-ios)

### Wallet return validation

The demo accepts `reepaydemoapp://?returnUrl=<percent-encoded HTTPS URL>` only for a valid checkout session prepared locally. Its production SDK configuration uses `checkout.reepay.com`; callback URLs cannot choose another environment. The pending `cs_` or `pa_` session is stored in this device's Keychain and consumed before the callback is presented. A cold launch restores that same session and reconnects event subscriptions. Accept, cancel, close, and custom-sheet dismissal clear pending state.

Supported wallet routes are `return_<mpo|mpos|swish|vipps|vipps_recurring|vipps_epayment>.001.html?id=<session>` and their documented `/#/return/<wallet>/<session>/webpage/42/s/<base64 JSON>` forms. Duplicate or encoded session IDs, other origins, malformed routes, and repeated callbacks are ignored. The standalone sample bridge accepts messages only from its own main-frame checkout document and session.

Run `scripts/verify-wallet-returns.sh` on macOS to verify valid and hostile callback fixtures, same-process warm Keychain consumption, separate-process cold restoration, replay rejection, and bridge event/session validation. The tests use synthetic IDs and make no payment requests. Simulator build and launch checks are separate from these deterministic tests; wallet app handoff and real payments still require device verification.

A return can be consumed once per locally prepared checkout. SDK 1.1.12 exposes no wallet-launch notification that the demo can trust to rearm identical callbacks; prepare a new checkout before another wallet attempt. Keep the SDK pin unchanged until the separate SDK hardening work is released and explicitly adopted.

### Checkout subscriptions

The demo subscribes when it installs a sheet and cancels subscriptions when it replaces that sheet. With SDK 1.1.12, checkout events use shared publishers. The demo checks the session ID when an event supplies one. A merchant-hosted sheet handles dismissal in its own SwiftUI `onDismiss` callback, so a delayed SDK `Close` cannot clear its wallet state. For SDK-presented sheets, legacy `Close` events carry no sheet identifier. When compiled with an SDK that provides `sheet.events` and `sheet.userEvents`, the demo subscribes directly to those per-sheet streams.

### Confirming a charge on the merchant backend

Use the native `Accept` event to update the checkout UI. On your server, look up the order and charge handle you recorded when creating the session. Fetch the charge with your server-side Frisbii credentials and match its handle, amount and currency to the expected order. For an authorization-only flow expect `authorized`; for immediate capture expect `settled`. Keep a pending payment open and reconcile it when a verified webhook arrives. Apply the order update idempotently so a repeated callback cannot fulfill it twice. [Frisbii charge integration](https://docs.frisbii.com/docs/new-web-shop) and [webhook verification](https://docs.frisbii.com/reference/intro_webhooks).

## Testing a release candidate

On macOS with Xcode, run the following command using the distribution repository and the SDK build output. The SDK’s release verification workflow uses this same command. It builds Release for device and simulator using a temporary local Swift package, then compares the embedded Mach-O UUIDs with the candidate. The checked-in demo continues to resolve its pinned release.

```sh
scripts/verify-candidate.sh ../reepay-ios ../reepay-ios-checkout-sheet/build/ReepayCheckoutSheet.xcframework
```

## Native Bridge
[Native Bridge](https://optimize-docs.billwerk.com/docs/checkout-native-bridge-communication-for-apps)

## Demo
https://github.com/reepay/reepay-checkout-demo-app-ios-swift/assets/108516218/f70a7e8a-dcd4-470e-aeb2-165f390b7057

https://github.com/reepay/reepay-checkout-demo-app-ios-swift/assets/108516218/fe1bcf59-2e0f-4f96-8cd2-8e9d18920773

https://github.com/reepay/reepay-checkout-demo-app-ios-swift/assets/108516218/53023471-fd76-4abd-abb5-bf722ebec13b

## Qualifying staged payments

Run the following command on macOS with a trusted SDK source checkout. It runs the SDK build script from the committed revision in a temporary directory. The regular demo project and its 1.1.12 pin stay unchanged.

```sh
scripts/verify-candidate.sh --prepare-staging ../reepay-ios ../reepay-ios-checkout-sheet
```

Open the temporary Xcode project printed after both binary UUID checks pass. Use the **ReepayCheckoutExample-STAGING** scheme. Selecting this scheme in the original project alone still uses the published SDK. The temporary project pairs the ReleaseStaging SDK with a demo that only accepts `staging-checkout.reepay.com` and uses separate Keychain storage. Do not distribute this build.

1. Confirm the staging checkout deployment serves the intended checkout-web revision and that the sandbox merchant and test wallet are configured for that environment. Use a test device with a single app registered for `reepaydemoapp`. Sign the temporary demo with a development team. Keep the provider app installed.
2. Create a fresh sandbox checkout on the merchant backend for each row below. Record the expected order, amount, currency and capture mode on that backend. Supply its session ID only in the temporary project's `SessionModel.swift`. Run the app and tap **Open Checkout**.
3. Observe the native event sequence and compare the final result with the independently retrieved backend charge as described above. Check the original order is updated at most once. Leave pending outcomes unqualified until reconciled.

| Scenario | What to exercise | What to verify |
| --- | --- | --- |
| Warm wallet | Switch to the test wallet and approve while the demo remains running. | The original sheet resumes once. Match the result to the backend. |
| Cold wallet | After switching to the wallet, terminate only the demo before approving. Return without relaunching it from Xcode. | The same pending session is restored and only one checkout is presented. |
| Wallet cancellation | Cancel in the wallet and return. | No false success or duplicate fulfillment. Compare the observed cancellation or retry state with the backend. |
| Challenged 3DS | Use a sandbox card that shows the issuer challenge. Complete it, then repeat with cancellation on a fresh checkout. | Confirm the challenge actually appeared. Check the returned session, native outcome and backend result separately. |
| iPad | Repeat card checkout in portrait, landscape and a resized window. Open the keyboard and change text size. | The form, primary action and dismissal control stay reachable. Confirm the handshake and final payment result. |

Keep a redacted record per run with the three source revisions, device and OS, provider, scenario, time, native event names, backend state, order/amount/currency match, fulfillment count and verdict. Use a test case alias for correlation. Keep session IDs, callback URLs, credentials, card data and raw payloads out of reports. Delete the temporary directory after testing.

`scripts/verify-wallet-returns.sh` exercises both callback environments and warm and cold Keychain consumption offline. These checks cannot establish whether a provider app switched successfully or a charge completed.
