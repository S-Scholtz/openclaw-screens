#!/bin/bash
# run.sh start, then run.sh <part> <test>…: runs OpenClaw's own tests on the simulator and keeps the pictures in quick/<part>
set -uo pipefail
if [ "$1" = start ]; then
  sudo xcode-select -s /Applications/Xcode.app/Contents/Developer
  mkdir -p products && zstd -q -d -c built/products.tar.zst | tar -xf - -C products
  xcrun simctl list devices available --json | python3 -c 'import json,sys
d=[x for l in json.load(sys.stdin)["devices"].values() for x in l if x["isAvailable"] and x["name"].startswith("iPhone")]
want=["iPhone 17 Pro","iPhone 18 Pro","iPhone 17"]
d.sort(key=lambda x: want.index(x["name"]) if x["name"] in want else 9)
print(d[0]["udid"]); print(d[0]["name"], file=sys.stderr)' > udid
  udid="$(cat udid)"; xcrun simctl boot "$udid"; xcrun simctl bootstatus "$udid" -b
  exit 0
fi
part="$1"; shift; out="quick/$part"; mkdir -p "$out"; udid="$(cat udid)"; run="$(ls products/*.xctestrun | head -1)"
only=(); for t in "$@"; do only+=("-only-testing:OpenClawUITests/OpenClawSnapshotUITests/$t"); done
xcodebuild test-without-building -xctestrun "$run" -destination "id=$udid" -parallel-testing-enabled NO \
  -test-timeouts-enabled YES -maximum-test-execution-time-allowance 180 -resultBundlePath "$part.xcresult" "${only[@]}" > "$out/test.log" 2>&1
echo "ended with $?"; grep -E "Test Case.*(passed|failed)" "$out/test.log"
xcrun xcresulttool export attachments --path "$part.xcresult" --output-path "shots-$part"
PART="$part" python3 - <<'PY'
import json, os, re, subprocess
part = os.environ["PART"]; src = f"shots-{part}"; seen = {}
for t in json.load(open(f"{src}/manifest.json")):
    for a in t["attachments"]:
        f = f'{src}/{a["exportedFileName"]}'
        if not f.lower().endswith((".png", ".jpg", ".jpeg", ".heic")): continue
        n = re.sub(r"_\d+_[0-9A-F-]{36}", "", a.get("suggestedHumanReadableName", a["exportedFileName"]))
        n = re.sub(r"[^\w.-]+", "-", os.path.splitext(n)[0]); test = re.sub(r"\W+", "", t["testIdentifier"].split("/")[-1])
        k = f"{test}--{n}"; seen[k] = seen.get(k, 0) + 1
        out = f"quick/{part}/{k}{'' if seen[k] == 1 else '-' + str(seen[k])}.jpg"
        subprocess.run(["sips", "-s", "format", "jpeg", "-s", "formatOptions", "72", "-Z", "1500", f, "--out", out], capture_output=True)
print(len([f for f in os.listdir(f"quick/{part}") if f.endswith(".jpg")]), "pictures")
PY
exit 0
