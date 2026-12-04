#!/bin/sh
# Called by the WireGuardGoBridge external-build target in Xcode.
# Compiles wireguard-go from the WireGuardKit package checkout into libwg-go.a.
set -e

export PATH="/opt/homebrew/bin:/usr/local/bin:/usr/local/go/bin:$PATH"

if ! command -v go >/dev/null 2>&1; then
  echo "error: Go is not installed. Install it with: brew install go" >&2
  exit 1
fi

# BUILD_DIR looks like .../DerivedData/Cloak-xxxx/Build/Products
CHECKOUTS="${BUILD_DIR%/Build/*}/SourcePackages/checkouts"
GO_DIR="$CHECKOUTS/wireguard-apple/Sources/WireGuardKitGo"

if [ ! -d "$GO_DIR" ]; then
  echo "error: WireGuardKit checkout not found at $GO_DIR. Resolve Swift packages first (File > Packages > Resolve Package Versions)." >&2
  exit 1
fi

cd "$GO_DIR"
exec /usr/bin/make "${1:-build}"
