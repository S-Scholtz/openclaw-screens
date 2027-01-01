#!/bin/bash
# Opens the official app on each screen of scenes.txt with its own launch options, takes a picture, and keeps the pictures on the branch "pictures".
set -uo pipefail
part="$1"; of="$2"; look="${3:-light}"
sudo mdutil -a -i off >/dev/null 2>&1; sudo xcode-select -s /Applications/Xcode.app/Contents/Developer
mkdir -p products pictures && zstd -q -d -c built/products.tar.zst | tar -xf - -C products; rm built/products.tar.zst
app="$(find products -maxdepth 3 -name 'OpenClaw.app' | head -1)"; id="$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$app/Info.plist")"; echo "$app $id"
udid="$(xcrun simctl list devices available --json | python3 -c 'import json,sys
d=[x for l in json.load(sys.stdin)["devices"].values() for x in l if x["isAvailable"] and x["name"].startswith("iPhone")]
print([x["name"] for x in d], file=sys.stderr)
want=["iPhone 17 Pro","iPhone 18 Pro","iPhone 17"]
d.sort(key=lambda x: want.index(x["name"]) if x["name"] in want else 9)
print(d[0]["udid"])')"
xcrun simctl boot "$udid"; xcrun simctl bootstatus "$udid" -b | tail -1
xcrun simctl status_bar "$udid" override --time 09:41 --dataNetwork wifi --wifiBars 3 --cellularBars 4 --batteryState charged --batteryLevel 100
xcrun simctl install "$udid" "$app"; date
git config user.name "screens"; git config user.email "screens@users.noreply.github.com"
keep() {
  rm -rf out && git clone -q --depth 1 --branch pictures "https://x-access-token:$GITHUB_TOKEN@github.com/$GITHUB_REPOSITORY" out 2>/dev/null || { mkdir out; git -C out init -q -b pictures; git -C out remote add origin "https://x-access-token:$GITHUB_TOKEN@github.com/$GITHUB_REPOSITORY"; }
  mkdir -p "out/$look"; cp pictures/* "out/$look/"; git -C out add -A; git -C out -c user.name=screens -c user.email=screens@users.noreply.github.com commit -qm "Pictures, $look, part $part"; git -C out push -q origin pictures || { sleep $((RANDOM % 9 + 2)); return 1; }
}
n=0; k=0; have="$(git ls-remote -q --exit-code origin pictures >/dev/null 2>&1 && git fetch -q --depth 1 origin pictures && git ls-tree --name-only FETCH_HEAD "$look/")"
while IFS='|' read -r name dest menu args <&3; do
  name="$(echo $name)"; [[ -z "$name" || "$name" == \#* ]] && continue
  grep -q "^$look/$name.jpg$" <<< "$have" && continue # there already
  n=$((n + 1)); [ $((n % of)) -eq "$part" ] || continue
  side=hidden; [ -n "$(echo $menu)" ] && side=visible
  # shellcheck disable=SC2086
  perl -e 'alarm 90; exec @ARGV' xcrun simctl launch --terminate-running-process "$udid" "$id" --openclaw-initial-tab chat --openclaw-initial-destination $dest \
    --openclaw-sidebar-visibility $side --openclaw-screenshot-mode --openclaw-appearance "$look" $args < /dev/null
  sleep "${WAIT:-14}"; perl -e 'alarm 60; exec @ARGV' xcrun simctl io "$udid" screenshot "pictures/$name.png" > /dev/null 2>&1
  sips -s format jpeg -s formatOptions 74 -Z 1400 "pictures/$name.png" --out "pictures/$name.jpg" > /dev/null; rm -f "pictures/$name.png"; echo "$(date +%T) $name"
  k=$((k + 1)); [ $((k % 6)) -eq 1 ] && { keep || keep; }
done 3< scenes.txt
keep || keep || keep; exit 0
