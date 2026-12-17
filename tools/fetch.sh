#!/usr/bin/env bash
# Fetch Adobe Flash artifacts listed in shockpkg/packages (sha256 verified).
set -euo pipefail
out="${1:-work}"; mkdir -p "$out"; cd "$out"
get(){ f="$1"; url="$2"; sum="$3"
  [ -f "$f" ] || curl -fsSL --retry 3 -o "$f" "$url"
  echo "$sum  $f" | shasum -a 256 -c -; }
get sa.zip "https://archive.org/download/flash-player-35.0.0.60-20241223/20285d18b9822e0618cf18748ec7ab96a403d20996c45510a26c403894674cf0/Flash%20Player.zip" 20285d18b9822e0618cf18748ec7ab96a403d20996c45510a26c403894674cf0
get ppapi.dmg "https://archive.org/download/flash-player-32.0.0.465-20241223/849b0c86e194830b3fd24d96855ebbc864907a936ef6870c2be9afacd5dc9581/install_flash_player_osx_ppapi.dmg" 849b0c86e194830b3fd24d96855ebbc864907a936ef6870c2be9afacd5dc9581
[ -d sa ] || { mkdir sa; (cd sa && unzip -q ../sa.zip); }
