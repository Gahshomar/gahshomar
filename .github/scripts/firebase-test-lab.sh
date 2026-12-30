#!/usr/bin/env bash
# Runs the Android flow tests on real phones and a tablet in Firebase Test Lab and downloads each
# device's video, test report and log. Usage: firebase-test-lab.sh <out dir>   (run from the repository root, after
# gcloud is signed in with the Test Lab service account and the debug APKs are in android/).
# Free plan: 5 physical runs a day, so 5 devices: the newest Android each of Samsung, Xiaomi,
# Google and Motorola phones, and one tablet.
set -euo pipefail
out=$1
mkdir -p "$out"

gcloud firebase test android models list --filter=form=PHYSICAL --format=json > "$out/models.json"
devices=$(python3 - "$out/models.json" <<'EOF'
import json, sys
models = json.load(open(sys.argv[1]))
def newest(ms):
    ms = [m for m in ms if m.get("supportedVersionIds")]
    if not ms:
        return None
    m = max(ms, key=lambda m: max(int(v) for v in m["supportedVersionIds"]))
    return f"model={m['id']},version={max(int(v) for v in m['supportedVersionIds'])}"
picks = []
for brand in ["samsung", "xiaomi", "google", "motorola"]:
    p = newest([m for m in models if m.get("manufacturer", "").lower() == brand and m.get("formFactor") == "PHONE"])
    if p: picks.append(p)
p = newest([m for m in models if m.get("formFactor") == "TABLET"])
if p: picks.append(p)
print(" ".join(f"--device {p}" for p in picks))
EOF
)
echo "Devices: $devices"
dir="gahshomar-${GITHUB_RUN_ID:-local}"
# One language a run keeps within the free quota (5 device runs a day); LANGS="fa en" for both.
for lang in ${LANGS:-fa}; do
  # shellcheck disable=SC2086
  gcloud firebase test android run --type instrumentation \
    --app android/app/build/outputs/apk/play/debug/app-play-debug.apk \
    --test android/app/build/outputs/apk/androidTest/play/debug/app-play-debug-androidTest.apk \
    --test-targets "class org.gahshomar.app.FlowsTest" \
    --environment-variables "lang=$lang" \
    $devices --record-video --timeout 15m --results-dir "$dir/$lang" --format=json \
    > "$out/results-$lang.json" 2> "$out/run-$lang.log" || status=$?
  cat "$out/run-$lang.log" >&2
  # The default results bucket lives in a Google-owned project, so it is not listed under ours:
  # take its name from the "Raw results will be stored in your GCS bucket at [...]" line.
  bucket=$(grep -oE 'storage/browser/test-lab-[a-z0-9-]+' "$out/run-$lang.log" | head -1 | sed 's#storage/browser/#gs://#')
  if [ -n "$bucket" ]; then
    bucket="$bucket/"
    for v in $(gcloud storage ls "${bucket}$dir/$lang/**" 2> /dev/null); do
      name=$(echo "$v" | sed -E "s#.*/$lang/([^/]+)/.*#\1#")
      case "$v" in
        */video.mp4) gcloud storage cp -q "$v" "$out/$name-$lang.mp4" ;;
        */test_result*.xml) gcloud storage cp -q "$v" "$out/$name-$lang-$(basename "$v")" ;;
        */logcat) gcloud storage cp -q "$v" "$out/$name-$lang-logcat.txt" ;;
      esac
    done
  fi
done
cat "$out"/results-*.json
exit ${status:-0}
