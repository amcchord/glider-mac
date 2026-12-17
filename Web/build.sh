#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
SDK_BASE=DerivedData/WebSDK
SWIFTC="${SWIFTC:-$SDK_BASE/swift/swift-6.4.4-RELEASE-osx-package.pkg/Payload/usr/bin/swiftc}"
WASI="${WASI:-$SDK_BASE/swift-6.4.4-RELEASE_wasm.artifactbundle/swift-6.4.4-RELEASE_wasm/wasm32-unknown-wasip1}"
sources=()
for file in GliderApp/Sources/Engine/*.swift; do
  case "$file" in
    */PixelMap.swift|*/SpriteStore.swift) continue ;;
  esac
  sources+=("$file")
done
sources+=(GliderApp/Sources/{Shared/Glider4Bundle,Editor/EditorModel}.swift Web/Bridge/*.swift)
mkdir -p DerivedData/Web
opts=(-parse-as-library -module-name Glider -swift-version 5 -target wasm32-unknown-wasip1
  -sdk "$PWD/$WASI/WASI.sdk" -resource-dir "$PWD/$WASI/swift.xctoolchain/usr/lib/swift_static"
  -static-stdlib -module-alias Foundation=FoundationEssentials -enable-experimental-feature Extern)
if [[ "${1:-}" == check ]]; then
  exec "$SWIFTC" "${opts[@]}" -typecheck "${sources[@]}"
fi
"$SWIFTC" "${opts[@]}" -Osize -whole-module-optimization -Xclang-linker -mexec-model=reactor \
  -Xclang-linker "-resource-dir=$PWD/$WASI/swift.xctoolchain/usr/lib/clang" \
  -Xlinker --export=reserve -Xlinker --export=perform -Xlinker --export=step \
  -Xlinker --strip-all "${sources[@]}" -o DerivedData/Web/glider.wasm
node Web/pack.mjs
