#!/bin/sh
# Makes build/Without-Asking.zip for a release. Run ./build.sh first.
set -e
cd "$(dirname "$0")/build"
rm -f Without-Asking.zip
ditto -c -k --keepParent "Without Asking.app" Without-Asking.zip
shasum -a 256 Without-Asking.zip
