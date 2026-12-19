#!/usr/bin/env bash
# Builds ColorStill, stages and signs a proper .app bundle, installs it into /Applications,
# and launches it from there as a foreground Mac app.
#
# Usage:
#   script/build_and_run.sh            build (release), stage, launch
#   script/build_and_run.sh --verify   same, then confirm the app process is running
#   script/build_and_run.sh --no-launch  build, stage and install, but don't launch
#   script/build_and_run.sh --no-install run from build/ instead of installing into /Applications
#   CONFIG=debug script/build_and_run.sh  build the debug configuration instead
#   SIGN_IDENTITY="Apple Development: …" script/build_and_run.sh  choose a signing certificate

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_NAME="ColorStill"
EXECUTABLE="ColorStill"
BUNDLE_ID="com.macloving.colorstill"
CONFIG="${CONFIG:-release}"
APP_DIR="$ROOT/build/$APP_NAME.app"
LOG_DIR="$ROOT/build/logs"

VERIFY=0
LAUNCH=1
INSTALL=1
INSTALL_DIR="/Applications/$APP_NAME.app"
for arg in "$@"; do
  case "$arg" in
    --verify) VERIFY=1 ;;
    --no-launch) LAUNCH=0 ;;
    --no-install) INSTALL=0 ;;
    -h|--help) sed -n '2,11p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "error: unknown option '$arg' (try --help)" >&2; exit 64 ;;
  esac
done

step() { printf '\033[1m==>\033[0m %s\n' "$1"; }
fail() { printf '\033[31merror:\033[0m %s\n' "$1" >&2; exit 1; }

mkdir -p "$LOG_DIR"

# 1. Stop a running instance gracefully, then forcefully if it does not quit.
if pgrep -x "$EXECUTABLE" >/dev/null 2>&1; then
  step "Quitting running $APP_NAME"
  osascript -e "tell application id \"$BUNDLE_ID\" to quit" >/dev/null 2>&1 || true
  for _ in $(seq 1 30); do
    pgrep -x "$EXECUTABLE" >/dev/null 2>&1 || break
    sleep 0.2
  done
  if pgrep -x "$EXECUTABLE" >/dev/null 2>&1; then
    pkill -x "$EXECUTABLE" || true
    sleep 0.5
  fi
fi

# 2. Build.
step "Building $EXECUTABLE ($CONFIG)"
if ! (cd "$ROOT" && swift build -c "$CONFIG" --product "$EXECUTABLE") >"$LOG_DIR/build.log" 2>&1; then
  grep -E "error:|warning:" "$LOG_DIR/build.log" | head -30 >&2 || tail -30 "$LOG_DIR/build.log" >&2
  fail "build failed (full log: $LOG_DIR/build.log)"
fi
if grep -q "warning:" "$LOG_DIR/build.log"; then
  echo "warnings:" >&2
  grep "warning:" "$LOG_DIR/build.log" | sort -u >&2
fi
BIN_DIR="$(cd "$ROOT" && swift build -c "$CONFIG" --show-bin-path)"
[[ -x "$BIN_DIR/$EXECUTABLE" ]] || fail "built executable not found at $BIN_DIR/$EXECUTABLE"

# 3. Stage the bundle.
step "Staging $APP_DIR"
rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"
cp "$BIN_DIR/$EXECUTABLE" "$APP_DIR/Contents/MacOS/$EXECUTABLE"
cp "$ROOT/Resources/Info.plist" "$APP_DIR/Contents/Info.plist"

# Versions: the marketing version comes from VERSION; the build number is the Git commit count
# (+1 for uncommitted changes), so it rises automatically on every machine.
MARKETING_VERSION="$(tr -d '[:space:]' < "$ROOT/VERSION")"
if BUILD_NUMBER="$(git -C "$ROOT" rev-list --count HEAD 2>/dev/null)"; then
  [[ -n "$(git -C "$ROOT" status --porcelain 2>/dev/null)" ]] && BUILD_NUMBER=$((BUILD_NUMBER + 1))
else
  BUILD_NUMBER="$(date +%Y%m%d%H%M)"
fi
plutil -replace CFBundleShortVersionString -string "$MARKETING_VERSION" "$APP_DIR/Contents/Info.plist"
plutil -replace CFBundleVersion -string "$BUILD_NUMBER" "$APP_DIR/Contents/Info.plist"
printf 'APPL????' > "$APP_DIR/Contents/PkgInfo"

if ! xcrun actool "$ROOT/Resources/AppIcon.icon" \
    --compile "$APP_DIR/Contents/Resources" \
    --platform macosx --minimum-deployment-target 15.0 \
    --app-icon AppIcon \
    --output-partial-info-plist "$LOG_DIR/icon-partial.plist" >"$LOG_DIR/actool.log" 2>&1; then
  cat "$LOG_DIR/actool.log" >&2
  fail "icon compilation failed"
fi

plutil -lint "$APP_DIR/Contents/Info.plist" >/dev/null || fail "Info.plist is invalid"
# Sign with a stable identity so macOS keeps permissions (and Keychain/TCC trust) across rebuilds.
# Uses $SIGN_IDENTITY if set, else the first "Apple Development" certificate, else ad-hoc.
SIGN_IDENTITY="${SIGN_IDENTITY:-$(security find-identity -v -p codesigning 2>/dev/null | sed -n 's/.*"\(Apple Development: [^"]*\)".*/\1/p' | head -1)}"
if [[ -n "$SIGN_IDENTITY" ]]; then
  codesign --force --sign "$SIGN_IDENTITY" --options runtime --timestamp=none "$APP_DIR" >"$LOG_DIR/codesign.log" 2>&1 \
    || { cat "$LOG_DIR/codesign.log" >&2; fail "signing with \"$SIGN_IDENTITY\" failed"; }
  codesign --verify --strict "$APP_DIR" >>"$LOG_DIR/codesign.log" 2>&1 || { cat "$LOG_DIR/codesign.log" >&2; fail "signature did not verify"; }
  step "Signed with $SIGN_IDENTITY"
else
  echo "warning: no Apple Development certificate found; signing ad-hoc (macOS may re-ask for permissions after each build)" >&2
  codesign --force --sign - --timestamp=none "$APP_DIR" >"$LOG_DIR/codesign.log" 2>&1 || { cat "$LOG_DIR/codesign.log" >&2; fail "ad-hoc signing failed"; }
fi
# 4. Install into /Applications (replacing the previous copy) so the Dock, Spotlight and Login Items
#    always use one stable, signed app. The staged copy in build/ is unregistered to avoid duplicates.
LSREGISTER=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
if [[ "$INSTALL" == 1 ]]; then
  step "Installing $INSTALL_DIR"
  rm -rf "$INSTALL_DIR.new"
  ditto "$APP_DIR" "$INSTALL_DIR.new" || fail "could not copy the app to $INSTALL_DIR"
  rm -rf "$INSTALL_DIR"
  mv "$INSTALL_DIR.new" "$INSTALL_DIR" || fail "could not install $INSTALL_DIR"
  codesign --verify --strict "$INSTALL_DIR" >/dev/null 2>&1 || fail "installed app signature did not verify"
  "$LSREGISTER" -u "$APP_DIR" >/dev/null 2>&1 || true
  "$LSREGISTER" -f "$INSTALL_DIR" >/dev/null 2>&1 || true
  RUN_APP="$INSTALL_DIR"
else
  "$LSREGISTER" -f "$APP_DIR" >/dev/null 2>&1 || true
  RUN_APP="$APP_DIR"
fi

if [[ "$LAUNCH" == 0 ]]; then
  echo "Built $RUN_APP (version $MARKETING_VERSION, build $BUILD_NUMBER)"
  exit 0
fi

# 5. Launch as a foreground app.
step "Launching $APP_NAME"
open "$RUN_APP" || fail "could not open $RUN_APP"

# 6. Optionally verify the process is running.
if [[ "$VERIFY" == 1 ]]; then
  for _ in $(seq 1 50); do
    if PID="$(pgrep -x "$EXECUTABLE")"; then
      RUNNING_PATH="$(ps -o comm= -p "$PID" 2>/dev/null || true)"
      echo "Verified: $APP_NAME $MARKETING_VERSION ($BUILD_NUMBER) is running (pid $PID) from ${RUNNING_PATH:-$APP_DIR}"
      exit 0
    fi
    sleep 0.2
  done
  fail "$APP_NAME did not start within 10 seconds"
fi

echo "Launched $RUN_APP (version $MARKETING_VERSION, build $BUILD_NUMBER)"
