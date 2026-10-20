#!/bin/bash
set -uo pipefail
cd "$(dirname "$0")/.."

SKIP_BUILD="${SKIP_BUILD:-0}"
for arg in "$@"; do
    case "$arg" in
        --skip-build) SKIP_BUILD=1 ;;
        *) echo "Unknown argument: $arg" >&2; exit 2 ;;
    esac
done

export VERSION="${VERSION:-1.0.0}"
APP="build/Tock.app"
BIN="$APP/Contents/MacOS/Tock"
LAUNCH_WAIT="${LAUNCH_WAIT:-4}"

FAILURES=0
PIDS=()
TMP_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/tock-smoke.XXXXXX")"

cleanup() {
    for pid in ${PIDS[@]+"${PIDS[@]}"}; do
        kill -KILL "$pid" 2>/dev/null || true
    done
    rm -rf "$TMP_ROOT"
}
trap cleanup EXIT
trap 'exit 130' INT TERM

pass() { echo "PASS  $1"; }
fail() { echo "FAIL  $1"; FAILURES=$((FAILURES + 1)); }

check() {
    local label="$1"
    shift
    if "$@" >/dev/null 2>&1; then pass "$label"; else fail "$label"; fi
}

wait_for() {
    local timeout="$1"
    shift
    local i
    for ((i = 0; i < timeout * 10; i++)); do
        if "$@" >/dev/null 2>&1; then return 0; fi
        sleep 0.1
    done
    return 1
}

json_has_general() {
    python3 -I -c '
import json, sys
data = json.load(open(sys.argv[1]))
sys.exit(0 if any(p.get("name") == "General" for p in data.get("projects", [])) else 1)
' "$1"
}

json_field() {
    python3 -I -c '
import json, sys
print(json.load(open(sys.argv[1])).get(sys.argv[2]))
' "$1" "$2"
}

store_has_general() { [ -f "$1" ] && json_has_general "$1"; }
alive() { kill -0 "$1" 2>/dev/null; }
dead() { ! kill -0 "$1" 2>/dev/null; }

launch() {
    local home="$1"
    shift
    mkdir -p "$home"
    CFFIXED_USER_HOME="$home" "$BIN" "$@" >"$home/app.log" 2>&1 &
    LAUNCHED_PID=$!
    PIDS+=("$LAUNCHED_PID")
}

terminate() {
    local pid="$1"
    kill -TERM "$pid" 2>/dev/null || true
    wait_for 5 dead "$pid" || kill -KILL "$pid" 2>/dev/null || true
    wait "$pid" 2>/dev/null || true
}

if [ "$SKIP_BUILD" != "1" ]; then
    echo "Building $APP (VERSION=$VERSION)"
    ./scripts/build_app.sh || { fail "build_app.sh succeeds"; exit 1; }
fi

if [ ! -x "$BIN" ]; then
    fail "$BIN exists"
    exit 1
fi

REAL_STORE="$HOME/Library/Application Support/Tock/store.json"
REAL_MTIME_BEFORE="$(stat -f %m "$REAL_STORE" 2>/dev/null || echo none)"

echo "Checking bundle"
ARCHS="$(lipo -archs "$BIN" 2>/dev/null)"
check "binary has arm64 (archs: $ARCHS)" grep -qw arm64 <<<"$ARCHS"
check "binary has x86_64 (archs: $ARCHS)" grep -qw x86_64 <<<"$ARCHS"
PLIST="$APP/Contents/Info.plist"
check "Info.plist LSUIElement is true" test "$(plutil -extract LSUIElement raw -o - "$PLIST" 2>/dev/null)" = "true"
check "CFBundleShortVersionString is $VERSION" test "$(plutil -extract CFBundleShortVersionString raw -o - "$PLIST" 2>/dev/null)" = "$VERSION"
check "CFBundleVersion is $VERSION" test "$(plutil -extract CFBundleVersion raw -o - "$PLIST" 2>/dev/null)" = "$VERSION"
check "Resources/logo.png exists" test -s "$APP/Contents/Resources/logo.png"
check "Resources/Fonts has .ttf files" compgen -G "$APP/Contents/Resources/Fonts/*.ttf"
check "codesign --verify passes" codesign --verify --strict "$APP"

echo "Case A: first launch with no store"
HOME_A="$TMP_ROOT/home-a"
STORE_A="$HOME_A/Library/Application Support/Tock/store.json"
launch "$HOME_A"
PID_A=$LAUNCHED_PID
sleep "$LAUNCH_WAIT"
check "A: app is still running after ${LAUNCH_WAIT}s" alive "$PID_A"
check "A: store.json created under the temp home" test -f "$STORE_A"
check "A: store.json has a General project" store_has_general "$STORE_A"
terminate "$PID_A"
check "A: app exited after SIGTERM" dead "$PID_A"

echo "Case B: relaunch mid-session"
HOME_B="$TMP_ROOT/home-b"
STORE_B="$HOME_B/Library/Application Support/Tock/store.json"
mkdir -p "$(dirname "$STORE_B")"
TASK_ID="$(uuidgen)"
PROJECT_ID="$(uuidgen)"
RUNNING_START="$(date -u -v-1H +%Y-%m-%dT%H:%M:%SZ)"
CREATED_AT="$(date -u -v-2H +%Y-%m-%dT%H:%M:%SZ)"
cat >"$STORE_B" <<JSON
{
  "projects": [{"id": "$PROJECT_ID", "name": "Client work", "hourlyRate": 85}],
  "tasks": [{"id": "$TASK_ID", "name": "Write report", "projectID": "$PROJECT_ID", "sessions": [], "createdAt": "$CREATED_AT"}],
  "runningTaskID": "$TASK_ID",
  "runningStart": "$RUNNING_START",
  "currencySymbol": "€"
}
JSON
launch "$HOME_B"
PID_B=$LAUNCHED_PID
sleep "$LAUNCH_WAIT"
check "B: app is still running after ${LAUNCH_WAIT}s" alive "$PID_B"
check "B: runningTaskID unchanged on disk" test "$(json_field "$STORE_B" runningTaskID 2>/dev/null)" = "$TASK_ID"
check "B: runningStart unchanged on disk" test "$(json_field "$STORE_B" runningStart 2>/dev/null)" = "$RUNNING_START"
check "B: Client work project still present" grep -q "Client work" "$STORE_B"
check "B: task still present" grep -q "Write report" "$STORE_B"
terminate "$PID_B"
check "B: app exited after SIGTERM" dead "$PID_B"

echo "Case C: unreadable store on a Buddhist-calendar locale"
HOME_C="$TMP_ROOT/home-c"
SUPPORT_C="$HOME_C/Library/Application Support/Tock"
STORE_C="$SUPPORT_C/store.json"
mkdir -p "$SUPPORT_C"
BAD_BYTES='{"projects": [oops this is not json'
printf '%s' "$BAD_BYTES" >"$STORE_C"
launch "$HOME_C" -AppleLocale th_TH
PID_C=$LAUNCHED_PID
backup_present() { compgen -G "$SUPPORT_C/store.unreadable-*.json"; }
fresh_store_ready() { store_has_general "$STORE_C"; }
wait_for 10 backup_present
check "C: store.unreadable-*.json appeared" backup_present
BACKUP_C="$(compgen -G "$SUPPORT_C/store.unreadable-*.json" | head -n 1)"
check "C: backup name is Gregorian ($(basename "$BACKUP_C"))" grep -Eq '/store\.unreadable-20[0-9]{6}-[0-9]{6}\.json$' <<<"$BACKUP_C"
check "C: backup holds the original bytes" test "$(cat "$BACKUP_C" 2>/dev/null)" = "$BAD_BYTES"
wait_for 10 fresh_store_ready
check "C: fresh store.json has a General project" fresh_store_ready
terminate "$PID_C"
check "C: app exited after SIGTERM" dead "$PID_C"

REAL_MTIME_AFTER="$(stat -f %m "$REAL_STORE" 2>/dev/null || echo none)"
check "real store.json mtime unchanged ($REAL_MTIME_BEFORE)" test "$REAL_MTIME_BEFORE" = "$REAL_MTIME_AFTER"

if [ "$FAILURES" -ne 0 ]; then
    echo "$FAILURES assertion(s) failed"
    exit 1
fi
echo "All assertions passed"
