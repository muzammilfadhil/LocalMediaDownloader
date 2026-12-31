#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

cargo build --locked --release --manifest-path core/Cargo.toml
checks=$(mktemp -d)
trap 'rm -rf "$checks"' EXIT
xcrun swiftc -import-objc-header ios/Bridge/MudloCore.h \
  ios/App/Models.swift ios/App/Provider.swift ios/App/MetadataImport.swift tests/MetadataChecks.swift \
  -L core/target/release -lmudlocodownloader_core -o "$checks/metadata-checks"
"$checks/metadata-checks"
