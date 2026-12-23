#!/bin/bash
# Renders the video of the permission guide into the app's resources. It takes the icon from an
# installed Roger That. For a quick draft: render.sh /tmp/draft.mp4 3
set -euo pipefail
cd "$(dirname "$0")/../.."

app="${ROGER_THAT_APP:-/Applications/Roger That.app}"
output="${1:-Sources/Fluid/Resources/protection_override_guide.mp4}"
build="$(mktemp -d)"
trap 'rm -rf "$build"' EXIT

[ -d "$app" ] || { echo "Roger That isn't at $app. Set ROGER_THAT_APP." >&2; exit 1; }
xcrun swiftc -O -parse-as-library -swift-version 5 -target "$(uname -m)-apple-macos15.0" \
    tools/permission_video/render.swift -o "$build/render"
# The writer can leave a temporary file beside the video, so only the video goes to the output.
"$build/render" "$app" "$build/guide.mp4" "${2:-30}"
mv "$build/guide.mp4" "$output"
ls -lh "$output"
