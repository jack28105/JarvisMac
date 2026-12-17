#!/bin/bash
set -eu
cd "$(dirname "$0")"
mkdir -p build
swiftc -swift-version 5 -D TEST -module-cache-path "$PWD/.local/cache" Feather.swift Voice.swift Tasks.swift Jarvis.swift Tests.swift -o build/tests
./build/tests "$@"
