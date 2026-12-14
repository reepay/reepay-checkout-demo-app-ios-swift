#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
verification_dir=$(mktemp -d)
trap 'rm -rf "$verification_dir"' EXIT
for environment in CHECKOUT_PRODUCTION CHECKOUT_STAGING; do
    swiftc -D "$environment" ReepayCheckoutExample/ReepayCheckoutExample/Utils/WalletReturnPolicy.swift \
        ReepayCheckoutExample/ReepayCheckoutExample/Utils/PendingCheckoutStore.swift \
        scripts/verify-wallet-returns.swift -o "$verification_dir/verify"
    "$verification_dir/verify"
    cold_service="com.reepay.demo.cold-verification.$(uuidgen)"
    "$verification_dir/verify" --seed "$cold_service"
    "$verification_dir/verify" --restore "$cold_service"
done
