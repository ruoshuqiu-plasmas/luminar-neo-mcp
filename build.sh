#!/bin/zsh
# Build only. This does not change the installed binary, config or library.
set -eu
cd "${0:A:h}"
mkdir -p build/modules
/usr/bin/swiftc -swift-version 5 -module-cache-path "$PWD/build/modules" Sources/*.swift -o build/luminar-neo-mcp
/usr/bin/codesign --verify --strict build/luminar-neo-mcp
/usr/bin/python3 Tests/smoke.py ./build/luminar-neo-mcp
