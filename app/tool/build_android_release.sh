#!/usr/bin/env bash
set -euo pipefail

if (( $# < 2 || $# > 3 )); then
  printf 'Usage: bash app/tool/build_android_release.sh MANIFEST_URL RELEASE_PAGE_URL [PREVIOUS_MANIFEST]\n' >&2
  exit 2
fi

manifest_url=$1
release_page=$2
previous_manifest=${3:-}
if [[ -n "$previous_manifest" ]]; then
  previous_manifest="$(cd "$(dirname "$previous_manifest")" && pwd)/$(basename "$previous_manifest")"
fi
channel=${CASHEW_UPDATE_CHANNEL:-stable}
app_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
cd "$app_dir"

: "${ANDROID_BUILD_TOOLS:?Set ANDROID_BUILD_TOOLS to an installed Android SDK build-tools directory}"
if [[ ! -f android/key.properties ]]; then
  printf 'Configure app/android/key.properties with the release signing key.\n' >&2
  exit 1
fi
if [[ ! -x "$ANDROID_BUILD_TOOLS/aapt" || ! -x "$ANDROID_BUILD_TOOLS/apksigner" ]]; then
  printf 'Android SDK build-tools must provide aapt and apksigner.\n' >&2
  exit 1
fi

flutter build apk --release \
  --dart-define="CASHEW_UPDATE_MANIFEST_URL=$manifest_url" \
  --dart-define="CASHEW_UPDATE_CHANNEL=$channel"

apk=build/app/outputs/flutter-apk/app-release.apk
"$ANDROID_BUILD_TOOLS/apksigner" verify --print-certs "$apk"
badging=$("$ANDROID_BUILD_TOOLS/aapt" dump badging "$apk")

output=build/cashew-release
mkdir -p "$output"
python3 - "$manifest_url" "$release_page" "$channel" "$previous_manifest" "$badging" "$output" <<'PY'
import json
import re
import sys
from pathlib import Path
from urllib.parse import urlsplit

manifest_url, release_url, channel, previous, badging, output = sys.argv[1:]
for url in (manifest_url, release_url):
    parsed = urlsplit(url)
    if parsed.scheme != "https" or not parsed.hostname or parsed.username is not None:
        sys.exit("Manifest and release page URLs must use HTTPS without credentials.")

match = re.search(r"^package: .*versionCode='([0-9]+)' versionName='([0-9]+\.[0-9]+\.[0-9]+)'", badging, re.M)
if not match or int(match[1]) <= 0:
    sys.exit("Expected a positive APK versionCode and a major.minor.patch versionName.")
build_number, version = int(match[1]), match[2]
manifest = json.loads(Path(previous).read_text()) if previous else {"channels": {}}
releases = manifest["channels"].setdefault(channel, {})
old_release = releases.get("android")
if old_release is not None and build_number <= old_release["build_number"]:
    sys.exit("Android build number must increase from the previous release in this channel.")
releases["android"] = {"version": version, "build_number": build_number, "release_url": release_url}
path = Path(output) / "updates.json"
path.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n")
PY
cp "$apk" "$output/cashew-android.apk"
printf 'Release artifacts written to %s/%s\n' "$app_dir" "$output"
