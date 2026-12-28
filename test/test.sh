#!/bin/sh
# Checks the promises in the README against the built app. Run ./build.sh first.
cd "$(dirname "$0")/.."; app="build/Without Asking.app"; bin="$app/Contents/MacOS/WithoutAsking"; bad=0
ok() { if [ "$2" = 0 ]; then echo "ok    $1"; else echo "FAIL  $1"; bad=1; fi; }
[ -x "$bin" ] || { echo "Build it first: ./build.sh"; exit 1; }

! grep -nE 'URLSession|URLRequest|NWConnection|NWListener|CFSocket|CFStream|import Network|socket\(|connect\(' Sources/*.swift; ok "no network code in the source" $?
! nm -u "$bin" | grep -E '_socket$|_connect$|_getaddrinfo|NSURLSession|CFNetwork|_nw_'; ok "no network calls in the built app" $?
! grep -nE 'contentsOfFile|contentsOf:|FileHandle|InputStream|fopen\(|[^a-zA-Z.]open\(|pasteboardItems|string\(forType|Process\(\)' Sources/*.swift; ok "no code that reads a file, the clipboard's contents, or runs a command" $?
! grep -q UsageDescription Info.plist; ok "asks macOS for no permission" $?
! codesign -d --entitlements - "$app" 2>/dev/null | grep -q '<key>'; ok "no special rights in the signature" $?
! grep -nE 'requestAccess|requestAuthorization|CGRequest|IOHIDRequestAccess|AXIsProcessTrustedWithOptions' Sources/*.swift; ok "never triggers a permission prompt" $?

! grep -nE 'fullName[^.]|serial[^ .]|computerName|installedApps[^.]|openApps[^.]' Sources/Report.swift; ok "a problem report holds no names, apps or serial number" $?

r=$(mktemp); open -n -W "$app" --args --report "$r"
grep -q '^permissions this app has:$' "$r"; ok "runs with no permissions" $?
[ "$(grep -c '^yes' "$r")" -ge 18 ]; ok "still reads at least 18 of 26 things" $?
sed 's/^/      /' "$r"; rm -f "$r"

"$bin" --no-intro >/dev/null 2>&1 & pid=$!
sleep 6
! lsof -nP -a -p $pid -i 2>/dev/null | grep -q .; ok "no connections while running" $?
echo "      processor use after 6 seconds: $(ps -o %cpu= -p $pid)%"
kill $pid; exit $bad
