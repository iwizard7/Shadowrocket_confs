#!/bin/zsh
# Runs the test suite on this CLT-only toolchain.
# - scratch path lives outside the repo: a file-sync agent stamps FinderInfo
#   xattrs onto build products inside the project, which breaks codesign.
# - TestingMacros isn't auto-loaded by SPM on plain CommandLineTools, so we
#   point the compiler at the toolchain's copy explicitly.
set -e
cd "$(dirname "$0")/.."
SCRATCH="${SCRATCH:-/private/var/folders/zq/d9jdy1794ws7zl4dznc4zwwh0000gn/T/opencode/app-build}"
TESTING_MACROS="/Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing/libTestingMacros.dylib##TestingMacros"
swift test --scratch-path "$SCRATCH" \
  -Xswiftc -Xfrontend -Xswiftc -load-resolved-plugin \
  -Xswiftc -Xfrontend -Xswiftc "$TESTING_MACROS" "$@"
