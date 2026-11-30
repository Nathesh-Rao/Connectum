#!/usr/bin/env bash
# Run before a release build: drops pdfrx's web-only WASM module (about 4 MB raw, 2 MB
# compressed, in every APK/AAB) from the app. `--revert` puts it back.
# It edits the pdfrx package inside the pub cache (shared by every project on this machine):
# it comments out the `- assets/` line in pdfrx's own pubspec.yaml. Android and iOS never use
# the WASM file (they use the native pdfium library).
set -euo pipefail
cd "$(dirname "$0")/.."

if [[ "${1:-}" == "--revert" ]]; then
  dart run pdfrx:remove_wasm_modules --revert
  echo "Reverted. Run 'flutter clean' once so the next build bundles the WASM file again."
  exit 0
fi

flutter pub get
dart run pdfrx:remove_wasm_modules
echo "pdfrx WASM removed from this machine's pub cache. Undo: tool/release_prepare.sh --revert"
echo "(or 'dart pub cache repair')."
