#!/usr/bin/env bash
# Downloads the free-licensed photos the phone mockups are drawn on into
# site/assets/photos/. The deploy workflow runs this before uploading, so the
# images are served from our own domain. Credits are in the page footer.
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p assets/photos
UA="SpectaviSiteBuild/1.0 (https://spectavi.cyclebyte.dev)"
fetch() {
  local out="$1" url="$2"
  curl -fsSL --retry 4 --retry-delay 5 -A "$UA" -o "assets/photos/$out" "$url"
  echo "fetched $out ($(wc -c < "assets/photos/$out") bytes)"
}
# Cebu City skyline, DisRaptor18, CC0
fetch cebu-skyline.jpg "https://upload.wikimedia.org/wikipedia/commons/thumb/b/b5/Cebu_city_skyline_2025.jpg/1920px-Cebu_city_skyline_2025.jpg"
# Port of Cebu, P199, CC BY-SA 4.0
fetch cebu-port.jpg "https://upload.wikimedia.org/wikipedia/commons/thumb/b/b2/Port_of_Cebu_2.jpg/1920px-Port_of_Cebu_2.jpg"
