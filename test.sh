#!/bin/zsh
set -euo pipefail

cd "${0:A:h}"
mkdir -p ./.tmp/tests/temp ./.tmp/tests/modules
export TMPDIR="$PWD/.tmp/tests/temp"
export CLANG_MODULE_CACHE_PATH="$PWD/.tmp/tests/modules"
export SWIFTPM_MODULECACHE_OVERRIDE="$PWD/.tmp/tests/modules"

swift test --scratch-path ./.tmp/tests/build --cache-path ./.tmp/tests/cache \
    --config-path ./.tmp/tests/config --security-path ./.tmp/tests/security --manifest-cache none "$@"
