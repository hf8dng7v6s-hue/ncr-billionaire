# NCR BILLIONAIRE for iOS

Native SwiftUI iPhone app for registration, login, membership selection, Razorpay checkout, profile editing, opt-in directory, and administrator review. It uses the same `/api/v1` contract and server-side verification as the web app. The app never contains the Razorpay secret; its public key ID and order ID come from the API.

## Configure

Set the deployed API origin in Xcode under the `NCR_API_BASE_URL` build setting, or supply it to the export script. It must be an HTTPS origin serving the existing API. The checked-in `.invalid` value deliberately prevents accidentally sending member credentials to an unconfigured host.

Add the Apple Developer Team ID when signing. Razorpay Checkout is pinned to the official `razorpay-pod` Swift Package at version 1.4.1; Xcode resolves the SDK dependency.

## Export an IPA

With Xcode and a signing team configured:

```sh
DEVELOPMENT_TEAM=ABCDE12345 \
NCR_API_BASE_URL=https://your-api.example.com \
./ios/build-ipa.sh
```

The default export is a development IPA. For TestFlight/App Store Connect, use `EXPORT_METHOD=app-store-connect`. Xcode may request Apple account authentication and provisioning access. The resulting IPA is in `ios/build/export/`.

Payment callbacks are sent to the server for Razorpay signature verification. Only the verified server payment state and a subsequent admin review can establish membership verification.
