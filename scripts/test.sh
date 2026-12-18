#!/bin/bash
# Only the Command Line Tools are installed, so plain `swift test` cannot find Testing.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
F=/Library/Developer/CommandLineTools/Library/Developer/Frameworks
L=/Library/Developer/CommandLineTools/Library/Developer/usr/lib
swift test -Xswiftc -F$F -Xlinker -F$F -Xlinker -rpath -Xlinker $F -Xlinker -rpath -Xlinker $L "$@"
