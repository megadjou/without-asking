#!/bin/sh
# Builds "build/Without Asking.app" for Apple and Intel Macs.
# Needs only the free Command Line Tools: xcode-select --install
set -e
cd "$(dirname "$0")"
app="build/Without Asking.app"
rm -rf "$app"; mkdir -p "$app/Contents/MacOS"
for arch in arm64 x86_64; do
  swiftc -O -swift-version 5 -target $arch-apple-macosx13.0 Sources/*.swift -o build/wa-$arch
done
lipo -create build/wa-arm64 build/wa-x86_64 -output "$app/Contents/MacOS/WithoutAsking"
rm build/wa-arm64 build/wa-x86_64
cp Info.plist "$app/Contents/Info.plist"
codesign --force --sign - "$app"
echo "Built $app"
