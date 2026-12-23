#!/bin/bash
set -eu
cd "$(dirname "$0")/../../.."
bin=$(mktemp -d)
core=IMCore/.build/debug
compression=IMCompression/.build/debug
swiftc -swift-version 6 -target "$(uname -m)-apple-macosx15.0" -I "$core" -I "$compression" -I IMCompression/Sources/CZlib \
  "$core"/*.o "$compression"/IMCompression.o IMClientKit/Sources/IMClientKit/{RealtimeProtocol,ProtobufFrameCodec}.swift \
  compose-im/im-protocol/tools/main.swift -o "$bin/check"
"$bin/check" "$@"
