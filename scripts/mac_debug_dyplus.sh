#!/bin/zsh
# Local Apple Silicon Mac build, injection, re-signing, and LLDB debug workflow for DYPlus.
set -euo pipefail

SCRIPT_DIR="${0:A:h}"
REPO_ROOT="${SCRIPT_DIR:h}"
INSERT_DYLIB_PY="$SCRIPT_DIR/macho_insert_dylib.py"

DEFAULT_WORKDIR="${DYPLUS_MAC_DEBUG_DIR:-$HOME/Library/Caches/DYPlusMacDebug}"
DEFAULT_BUNDLE_ID="${DYPLUS_MAC_BUNDLE_ID:-com.xiaolegun.dyplus.macdebug}"

log_info() {
  printf '[dyplus-mac] %s\n' "$*"
}

log_err() {
  printf '[dyplus-mac] ERROR: %s\n' "$*" >&2
}

usage() {
  cat <<'EOF'
Usage:
  scripts/mac_debug_dyplus.sh <command> [options]

Commands:
  build   [--flex] [--workdir DIR]
          Build .theos/obj/DYPlus.dylib locally using Xcode + .theos.

  profile [--bundle-id ID] [--team TEAM] [--workdir DIR]
          Find or generate a Development Provisioning Profile for this Mac's UDID
          with get-task-allow=true (required for LLDB attach on Apple Silicon).

  prepare <decrypted.ipa> [--bundle-id ID] [--profile PATH] [--identity ID] [--flex] [--workdir DIR]
          Verify cryptid=0, inject @rpath/DYPlus.dylib into the main executable,
          repackage into an Apple Silicon Mac WrappedBundle, and sign once.

  reload  [--flex] [--launch | --lldb] [--workdir DIR]
          Incremental rebuild of DYPlus.dylib (~2s), replace only Frameworks/DYPlus.dylib,
          re-sign only DYPlus.dylib and Wrapper/<App>.app (skips 1GB AwemeCore.framework),
          and optionally relaunch or attach LLDB.

  launch  [--workdir DIR]
          Launch the prepared Mac wrapper app.

  lldb    [--workdir DIR]
          Attach LLDB to the running app, or launch under LLDB if not running.

  logs    [--follow] [--workdir DIR]
          Locate the app container and inspect DYPlus UIAuto.log / CrashLogs / unified logs.

  status  [--workdir DIR]
          Print current Mac debug environment, identity, UDID, and prepared app state.

Environment:
  DYPLUS_MAC_DEBUG_DIR    Override default workdir (~/Library/Caches/DYPlusMacDebug)
  DYPLUS_MAC_BUNDLE_ID    Override default bundle identifier
EOF
}

require_tool() {
  local tool="$1"
  if ! command -v "$tool" >/dev/null 2>&1; then
    log_err "Required tool not found: $tool"
    exit 1
  fi
}

get_mac_udid() {
  system_profiler SPHardwareDataType 2>/dev/null | awk -F': ' '/Provisioning UDID/ {print $2; exit}' | tr -d '[:space:]'
}

detect_default_identity() {
  security find-identity -v -p codesigning 2>/dev/null \
    | awk '/"Apple Development:/ {print $2; exit}'
}

extract_team_from_identity() {
  local identity="$1"
  local team
  team="$(printf '%s' "$identity" | sed -n 's/.*(\([A-Z0-9]\{10\}\))$/\1/p')"
  if [[ -z "$team" ]]; then
    team="$(security find-identity -v -p codesigning 2>/dev/null \
      | awk -v id="$identity" 'index($0, id) {print; exit}' \
      | sed -n 's/.*(\([A-Z0-9]\{10\}\))".*/\1/p')"
  fi
  printf '%s' "$team"
}

find_matching_profile() {
  local udid="$1"
  local desired_bundle_id="$2"
  local workdir="$3"
  python3 - "$udid" "$desired_bundle_id" "$workdir" <<'PY'
import datetime
import plistlib
import subprocess
import sys
from pathlib import Path

udid, desired_bundle, workdir = sys.argv[1], sys.argv[2], sys.argv[3]
candidates = []
for base in [
    Path(workdir) / "embedded.mobileprovision",
    *sorted((Path.home() / "Library/Developer/Xcode/UserData/Provisioning Profiles").glob("*.mobileprovision"), key=lambda p: p.stat().st_mtime, reverse=True),
    *sorted((Path.home() / "Library/MobileDevice/Provisioning Profiles").glob("*.mobileprovision"), key=lambda p: p.stat().st_mtime, reverse=True),
]:
    if base.is_file():
        candidates.append(base)

now = datetime.datetime.now(datetime.timezone.utc)
exact_match = None
wildcard_match = None
any_udid_match = None

for prof in candidates:
    try:
        res = subprocess.run(["security", "cms", "-D", "-i", str(prof)], capture_output=True, check=True)
        pl = plistlib.loads(res.stdout)
    except Exception:
        continue
    exp = pl.get("ExpirationDate")
    if isinstance(exp, datetime.datetime):
        if exp.tzinfo is None:
            exp = exp.replace(tzinfo=datetime.timezone.utc)
        if exp <= now:
            continue
    ent = pl.get("Entitlements", {})
    if not ent.get("get-task-allow"):
        continue
    devices = set(pl.get("ProvisionedDevices", []))
    provisions_all = bool(pl.get("ProvisionsAllDevices"))
    if udid and not provisions_all and udid not in devices:
        continue
    app_id = str(ent.get("application-identifier", ""))
    team_id = str(ent.get("com.apple.developer.team-identifier", ""))
    suffix = app_id[len(team_id) + 1 :] if team_id and app_id.startswith(team_id + ".") else app_id
    if suffix == desired_bundle:
        exact_match = prof
        break
    if suffix == "*" and wildcard_match is None:
        wildcard_match = prof
    if any_udid_match is None:
        any_udid_match = prof

chosen = exact_match or wildcard_match or any_udid_match
if chosen:
    print(str(chosen))
PY
}

ensure_theos() {
  if [[ ! -f "$REPO_ROOT/.theos/makefiles/common.mk" ]]; then
    log_err "Theos not found at $REPO_ROOT/.theos. Clone it with: git clone --recursive --depth 1 https://github.com/theos/theos.git .theos"
    exit 1
  fi
}

cmd_build() {
  local release_val=1
  local workdir="$DEFAULT_WORKDIR"
  while (( $# > 0 )); do
    case "$1" in
      --flex) release_val=0; shift ;;
      --workdir) workdir="$2"; shift 2 ;;
      *) log_err "Unknown build option: $1"; exit 1 ;;
    esac
  done

  ensure_theos
  mkdir -p "$REPO_ROOT/.module-cache" "$workdir"
  local mode_marker="$REPO_ROOT/.theos/.dyplus_build_mode"
  local prev_mode=""
  [[ -f "$mode_marker" ]] && prev_mode="$(cat "$mode_marker")"

  export THEOS="$REPO_ROOT/.theos"
  export PATH="$THEOS/bin:$PATH"
  export CLANG_MODULE_CACHE_PATH="$REPO_ROOT/.module-cache"

  pushd "$REPO_ROOT" >/dev/null
  if [[ -n "$prev_mode" && "$prev_mode" != "$release_val" ]]; then
    log_info "Switching DYPLUS_RELEASE ($prev_mode -> $release_val), running make clean..."
    make clean >/dev/null
  fi

  local jobs
  jobs="$(sysctl -n hw.ncpu 2>/dev/null || echo 4)"
  log_info "Building DYPlus.dylib (DYPLUS_RELEASE=$release_val, -j$jobs)..."
  make DYPLUS_RELEASE="$release_val" -j"$jobs"
  printf '%s' "$release_val" > "$mode_marker"

  local dylib="$REPO_ROOT/.theos/obj/DYPlus.dylib"
  if [[ ! -f "$dylib" ]]; then
    log_err "Expected build output missing: $dylib"
    popd >/dev/null
    exit 1
  fi
  install_name_tool -id "@rpath/DYPlus.dylib" "$dylib"
  popd >/dev/null
  log_info "Built $dylib ($(wc -c < "$dylib" | tr -d ' ') bytes)"
}

cmd_profile() {
  local bundle_id="$DEFAULT_BUNDLE_ID"
  local workdir="$DEFAULT_WORKDIR"
  local identity=""
  local team_id=""

  while (( $# > 0 )); do
    case "$1" in
      --bundle-id) bundle_id="$2"; shift 2 ;;
      --team) team_id="$2"; shift 2 ;;
      --identity) identity="$2"; shift 2 ;;
      --workdir) workdir="$2"; shift 2 ;;
      *) log_err "Unknown profile option: $1"; exit 1 ;;
    esac
  done

  mkdir -p "$workdir"
  local udid
  udid="$(get_mac_udid)"
  if [[ -z "$udid" ]]; then
    log_err "Could not determine Mac Provisioning UDID"
    exit 1
  fi

  local existing
  existing="$(find_matching_profile "$udid" "$bundle_id" "$workdir")"
  if [[ -n "$existing" ]]; then
    cp "$existing" "$workdir/embedded.mobileprovision"
    log_info "Using existing matching Development profile: $existing"
    log_info "Cached at $workdir/embedded.mobileprovision"
    return 0
  fi

  [[ -z "$identity" ]] && identity="$(detect_default_identity)"
  if [[ -z "$team_id" && -n "$identity" ]]; then
    team_id="$(extract_team_from_identity "$identity")"
  fi
  if [[ -z "$team_id" ]]; then
    log_err "Could not determine Apple Development Team ID. Pass --team <TEAM_ID> or sign in to Xcode."
    exit 1
  fi

  require_tool xcodegen
  require_tool xcodebuild

  local gen_dir="$workdir/ProfileGen"
  rm -rf "$gen_dir"
  mkdir -p "$gen_dir/Sources"

  cat <<'EOF' > "$gen_dir/Sources/main.m"
#import <UIKit/UIKit.h>

@interface DYPlusProfileAppDelegate : UIResponder <UIApplicationDelegate>
@property (nonatomic, strong) UIWindow *window;
@end

@implementation DYPlusProfileAppDelegate
- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)launchOptions {
    return YES;
}
@end

int main(int argc, char *argv[]) {
    @autoreleasepool {
        return UIApplicationMain(argc, argv, nil, NSStringFromClass([DYPlusProfileAppDelegate class]));
    }
}
EOF

  cat <<EOF > "$gen_dir/project.yml"
name: DYPlusProfileGen
options:
  bundleIdPrefix: com.xiaolegun
targets:
  DYPlusProfileGen:
    type: application
    platform: iOS
    deploymentTarget: "15.0"
    sources:
      - path: Sources
    settings:
      base:
        PRODUCT_BUNDLE_IDENTIFIER: "$bundle_id"
        DEVELOPMENT_TEAM: "$team_id"
        CODE_SIGN_STYLE: Automatic
        SUPPORTS_MAC_DESIGNED_FOR_IPHONE_IPAD: YES
        TARGETED_DEVICE_FAMILY: "1,2"
        GENERATE_INFOPLIST_FILE: YES
EOF

  log_info "Generating Xcode project to request Mac Development Provisioning Profile for $bundle_id (Team $team_id, UDID $udid)..."
  pushd "$gen_dir" >/dev/null
  xcodegen generate >/dev/null
  set +e
  xcodebuild \
    -project "$gen_dir/DYPlusProfileGen.xcodeproj" \
    -scheme DYPlusProfileGen \
    -destination 'platform=macOS,variant=Designed for iPad' \
    -allowProvisioningUpdates \
    CONFIGURATION_BUILD_DIR="$gen_dir/out" \
    build > "$gen_dir/xcodebuild.log" 2>&1
  local xb_rc=$?
  set -e
  popd >/dev/null

  local built_prof=""
  for p in \
    "$gen_dir/out/DYPlusProfileGen.app/Wrapper/DYPlusProfileGen.app/embedded.mobileprovision" \
    "$gen_dir/out/DYPlusProfileGen.app/embedded.mobileprovision"
  do
    if [[ -f "$p" ]]; then
      built_prof="$p"
      break
    fi
  done

  if [[ $xb_rc -eq 0 && -n "$built_prof" ]]; then
    cp "$built_prof" "$workdir/embedded.mobileprovision"
    log_info "Provisioned and cached Development profile: $workdir/embedded.mobileprovision"
    return 0
  fi

  local post_existing
  post_existing="$(find_matching_profile "$udid" "$bundle_id" "$workdir")"
  if [[ -n "$post_existing" ]]; then
    cp "$post_existing" "$workdir/embedded.mobileprovision"
    log_info "Cached Development profile: $workdir/embedded.mobileprovision"
    return 0
  fi

  log_err "Automatic provisioning did not obtain a Mac Development profile (xcodebuild rc=$xb_rc)."
  tail -n 30 "$gen_dir/xcodebuild.log" >&2 || true
  cat >&2 <<EOF

One-time Xcode setup required (Apple account auth needed for portal device/profile sync):
  1. Open Xcode -> Settings -> Accounts and verify Apple ID for Team $team_id is signed in.
  2. Open: $gen_dir/DYPlusProfileGen.xcodeproj
  3. Select run destination "My Mac (Designed for iPad)" and press Cmd+R once (or Signing & Capabilities -> Register Device).
  4. Re-run: scripts/mac_debug_dyplus.sh profile --bundle-id "$bundle_id" --workdir "$workdir"
EOF
  return 1
}

build_entitlements_from_profile() {
  local profile_path="$1"
  local bundle_id="$2"
  local out_entitlements="$3"
  python3 - "$profile_path" "$bundle_id" "$out_entitlements" <<'PY'
import plistlib
import subprocess
import sys

prof_path, bundle_id, out_path = sys.argv[1], sys.argv[2], sys.argv[3]
raw = subprocess.run(["security", "cms", "-D", "-i", prof_path], capture_output=True, check=True).stdout
prof = plistlib.loads(raw)
src_ent = prof.get("Entitlements", {})
team_id = str(src_ent.get("com.apple.developer.team-identifier", ""))
app_id = str(src_ent.get("application-identifier", ""))

if app_id.endswith(".*"):
    concrete_app_id = f"{team_id}.{bundle_id}" if team_id else bundle_id
else:
    concrete_app_id = app_id

out_ent = {
    "application-identifier": concrete_app_id,
    "get-task-allow": bool(src_ent.get("get-task-allow", True)),
}
if team_id:
    out_ent["com.apple.developer.team-identifier"] = team_id

kag = src_ent.get("keychain-access-groups")
if isinstance(kag, list) and kag:
    fixed_kag = []
    for item in kag:
        s = str(item)
        if s.endswith(".*") and team_id:
            fixed_kag.append(f"{team_id}.{bundle_id}")
        else:
            fixed_kag.append(s)
    out_ent["keychain-access-groups"] = fixed_kag
elif concrete_app_id:
    out_ent["keychain-access-groups"] = [concrete_app_id]

with open(out_path, "wb") as f:
    plistlib.dump(out_ent, f)
PY
}

profile_resolved_bundle_id() {
  local profile_path="$1"
  local desired_bundle_id="$2"
  python3 - "$profile_path" "$desired_bundle_id" <<'PY'
import plistlib
import subprocess
import sys

prof_path, desired = sys.argv[1], sys.argv[2]
raw = subprocess.run(["security", "cms", "-D", "-i", prof_path], capture_output=True, check=True).stdout
ent = plistlib.loads(raw).get("Entitlements", {})
team_id = str(ent.get("com.apple.developer.team-identifier", ""))
app_id = str(ent.get("application-identifier", ""))
suffix = app_id[len(team_id) + 1 :] if team_id and app_id.startswith(team_id + ".") else app_id
if not suffix or suffix == "*":
    print(desired)
else:
    print(suffix)
PY
}

save_state_env() {
  local state_file="$1"
  local workdir="$2"
  local wrapper_app="$3"
  local inner_app="$4"
  local exec_name="$5"
  local bundle_id="$6"
  local identity="$7"
  local entitlements_plist="$8"
  local flex_flag="$9"
  python3 - "$state_file" "$workdir" "$wrapper_app" "$inner_app" "$exec_name" "$bundle_id" "$identity" "$entitlements_plist" "$flex_flag" <<'PY'
import shlex
import sys

keys = [
    "DYPLUS_WORKDIR",
    "DYPLUS_WRAPPER_APP",
    "DYPLUS_INNER_APP",
    "DYPLUS_EXEC_NAME",
    "DYPLUS_BUNDLE_ID",
    "DYPLUS_IDENTITY",
    "DYPLUS_ENTITLEMENTS",
    "DYPLUS_FLEX",
]
state_path = sys.argv[1]
vals = sys.argv[2:]
with open(state_path, "w") as f:
    for k, v in zip(keys, vals):
        f.write(f"{k}={shlex.quote(v)}\n")
PY
}

cmd_prepare() {
  if (( $# < 1 )); then
    log_err "prepare requires <decrypted.ipa>"
    exit 1
  fi
  local ipa_path="$1"
  shift

  local bundle_id="$DEFAULT_BUNDLE_ID"
  local profile_path=""
  local identity=""
  local flex_flag=0
  local workdir="$DEFAULT_WORKDIR"

  while (( $# > 0 )); do
    case "$1" in
      --bundle-id) bundle_id="$2"; shift 2 ;;
      --profile) profile_path="$2"; shift 2 ;;
      --identity) identity="$2"; shift 2 ;;
      --flex) flex_flag=1; shift ;;
      --workdir) workdir="$2"; shift 2 ;;
      *) log_err "Unknown prepare option: $1"; exit 1 ;;
    esac
  done

  if [[ ! -f "$ipa_path" ]]; then
    log_err "IPA file not found: $ipa_path"
    exit 1
  fi

  [[ -z "$identity" ]] && identity="$(detect_default_identity)"
  if [[ -z "$identity" ]]; then
    log_err "No valid 'Apple Development:' codesigning identity found in keychain."
    exit 1
  fi

  mkdir -p "$workdir"
  local udid
  udid="$(get_mac_udid)"

  if [[ -z "$profile_path" ]]; then
    profile_path="$(find_matching_profile "$udid" "$bundle_id" "$workdir")"
    if [[ -z "$profile_path" ]]; then
      log_info "No matching cached profile found; attempting automatic profile acquisition..."
      cmd_profile --bundle-id "$bundle_id" --identity "$identity" --workdir "$workdir"
      profile_path="$workdir/embedded.mobileprovision"
    fi
  fi

  if [[ ! -f "$profile_path" ]]; then
    log_err "Provisioning profile not found: $profile_path"
    exit 1
  fi

  local effective_bundle_id
  effective_bundle_id="$(profile_resolved_bundle_id "$profile_path" "$bundle_id")"

  if (( flex_flag == 1 )); then
    cmd_build --flex --workdir "$workdir"
  else
    cmd_build --workdir "$workdir"
  fi

  local dylib_src="$REPO_ROOT/.theos/obj/DYPlus.dylib"
  local extract_dir="$workdir/extract"
  rm -rf "$extract_dir"
  mkdir -p "$extract_dir"

  log_info "Extracting IPA into $extract_dir..."
  unzip -q "$ipa_path" -d "$extract_dir"

  local payload_app=""
  for app_candidate in "$extract_dir"/Payload/*.app(N); do
    payload_app="$app_candidate"
    break
  done
  if [[ -z "$payload_app" || ! -d "$payload_app" ]]; then
    log_err "No Payload/*.app found in $ipa_path"
    exit 1
  fi

  local info_plist="$payload_app/Info.plist"
  local exec_name
  exec_name="$(/usr/libexec/PlistBuddy -c "Print :CFBundleExecutable" "$info_plist")"
  local main_exec="$payload_app/$exec_name"

  log_info "Checking Mach-O encryption status (cryptid=0 required)..."
  python3 "$INSERT_DYLIB_PY" --check "$main_exec"
  if [[ -f "$payload_app/Frameworks/AwemeCore.framework/AwemeCore" ]]; then
    python3 "$INSERT_DYLIB_PY" --check "$payload_app/Frameworks/AwemeCore.framework/AwemeCore"
  fi

  # Strip app extensions / watch apps so their extension bundle IDs don't block codesign.
  rm -rf "$payload_app/PlugIns" "$payload_app/Watch" "$payload_app/Extensions"

  # Normalize Info.plist for Apple Silicon "Designed for iPad" execution.
  python3 - "$info_plist" "$effective_bundle_id" <<'PY'
import plistlib
import sys

plist_path, bundle_id = sys.argv[1], sys.argv[2]
with open(plist_path, "rb") as f:
    pl = plistlib.load(f)

pl["CFBundleIdentifier"] = bundle_id
families = pl.get("UIDeviceFamily")
if not isinstance(families, list):
    families = [1, 2]
elif 2 not in families:
    families.append(2)
pl["UIDeviceFamily"] = families
pl["UIFileSharingEnabled"] = True
pl.pop("UISupportedDevices", None)

with open(plist_path, "wb") as f:
    plistlib.dump(pl, f)
PY

  mkdir -p "$payload_app/Frameworks"
  cp "$dylib_src" "$payload_app/Frameworks/DYPlus.dylib"
  python3 "$INSERT_DYLIB_PY" "$main_exec" "@rpath/DYPlus.dylib"

  build_mac_compat_shim "$workdir"
  cp "$workdir/DYPlusMacCompat.dylib" "$payload_app/Frameworks/DYPlusMacCompat.dylib"
  python3 "$INSERT_DYLIB_PY" "$main_exec" "@rpath/DYPlusMacCompat.dylib"

  local app_basename="${payload_app:t}"
  local wrapper_app="$workdir/AwemeMac.app"
  local inner_app="$wrapper_app/Wrapper/$app_basename"

  rm -rf "$wrapper_app"
  mkdir -p "$wrapper_app/Wrapper"
  mv "$payload_app" "$inner_app"
  ln -s "Wrapper/$app_basename" "$wrapper_app/WrappedBundle"
  rm -rf "$extract_dir"

  cp "$profile_path" "$inner_app/embedded.mobileprovision"
  local entitlements_plist="$workdir/entitlements.plist"
  build_entitlements_from_profile "$profile_path" "$effective_bundle_id" "$entitlements_plist"

  log_info "Signing nested frameworks and dylibs (one-time)..."
  local item
  if [[ -d "$inner_app/Frameworks" ]]; then
    for item in "$inner_app/Frameworks"/*.dylib(N) "$inner_app/Frameworks"/*.framework(N); do
      codesign --force --sign "$identity" --timestamp=none "$item" >/dev/null
    done
  fi

  log_info "Signing $inner_app with entitlements ($effective_bundle_id)..."
  codesign --force --sign "$identity" --entitlements "$entitlements_plist" --timestamp=none "$inner_app"

  save_state_env \
    "$workdir/state.env" \
    "$workdir" \
    "$wrapper_app" \
    "$inner_app" \
    "$exec_name" \
    "$effective_bundle_id" \
    "$identity" \
    "$entitlements_plist" \
    "$flex_flag"

  log_info "Prepared Mac debug wrapper successfully:"
  log_info "  Wrapper App : $wrapper_app"
  log_info "  Bundle ID   : $effective_bundle_id"
  log_info "  Executable  : $inner_app/$exec_name"
  log_info "  Next        : scripts/mac_debug_dyplus.sh launch --workdir $workdir"
  log_info "  Reload loop : scripts/mac_debug_dyplus.sh reload --launch --workdir $workdir"
}

build_mac_compat_shim() {
  local workdir="$1"
  local shim_src="$SCRIPT_DIR/mac_compat_shim.m"
  local shim_out="$workdir/DYPlusMacCompat.dylib"
  if [[ ! -f "$shim_src" ]]; then
    log_err "Mac compat shim source missing: $shim_src"
    exit 1
  fi
  local sdk
  sdk="$(xcrun --sdk iphoneos --show-sdk-path)"
  log_info "Building Mac network/debug compat shim ($shim_out)..."
  xcrun --sdk iphoneos clang -target arm64-apple-ios15.0 -isysroot "$sdk" \
    -dynamiclib -fobjc-arc -Wall -Werror -Wno-deprecated-declarations \
    -framework Foundation -framework UIKit -framework CoreGraphics -framework CoreTelephony \
    -install_name "@rpath/DYPlusMacCompat.dylib" \
    "$shim_src" -o "$shim_out"
}

load_state_env() {
  local workdir="$1"
  local state_file="$workdir/state.env"
  if [[ ! -f "$state_file" ]]; then
    log_err "No prepared state found at $state_file. Run 'prepare <decrypted.ipa>' first."
    exit 1
  fi
  source "$state_file"
}

kill_running_target() {
  local inner_app="$1"
  local exec_name="$2"
  local target_bin="$inner_app/$exec_name"
  local app_basename="${inner_app:t}"
  pkill -f "$target_bin" >/dev/null 2>&1 || true
  pkill -f "Wrapper/${app_basename}/${exec_name}" >/dev/null 2>&1 || true
}

cmd_reload() {
  local workdir="$DEFAULT_WORKDIR"
  local do_launch=0
  local do_lldb=0
  local override_flex=""

  while (( $# > 0 )); do
    case "$1" in
      --flex) override_flex=1; shift ;;
      --no-flex) override_flex=0; shift ;;
      --launch) do_launch=1; shift ;;
      --lldb) do_lldb=1; shift ;;
      --workdir) workdir="$2"; shift 2 ;;
      *) log_err "Unknown reload option: $1"; exit 1 ;;
    esac
  done

  load_state_env "$workdir"
  local flex_mode="${override_flex:-${DYPLUS_FLEX:-0}}"
  if (( flex_mode == 1 )); then
    cmd_build --flex --workdir "$workdir"
  else
    cmd_build --workdir "$workdir"
  fi

  kill_running_target "$DYPLUS_INNER_APP" "$DYPLUS_EXEC_NAME"
  sleep 0.3

  local run_root="$workdir/runs"
  local new_run="$run_root/run-$(date +%Y%m%d%H%M%S)-$$"
  local new_wrapper="$new_run/AwemeMac.app"
  local app_basename="${DYPLUS_INNER_APP:t}"
  mkdir -p "$new_run"
  mv "$DYPLUS_WRAPPER_APP" "$new_wrapper"
  local old_run
  for old_run in "$run_root"/run-*(N); do
    if [[ "$old_run" != "$new_run" ]]; then
      rm -rf "$old_run"
    fi
  done
  DYPLUS_WRAPPER_APP="$new_wrapper"
  DYPLUS_INNER_APP="$new_wrapper/Wrapper/$app_basename"
  save_state_env \
    "$workdir/state.env" \
    "$workdir" \
    "$DYPLUS_WRAPPER_APP" \
    "$DYPLUS_INNER_APP" \
    "$DYPLUS_EXEC_NAME" \
    "$DYPLUS_BUNDLE_ID" \
    "$DYPLUS_IDENTITY" \
    "$DYPLUS_ENTITLEMENTS" \
    "$flex_mode"

  local dylib_src="$REPO_ROOT/.theos/obj/DYPlus.dylib"
  local dylib_dst="$DYPLUS_INNER_APP/Frameworks/DYPlus.dylib"
  local compat_dst="$DYPLUS_INNER_APP/Frameworks/DYPlusMacCompat.dylib"
  mkdir -p "$DYPLUS_INNER_APP/Frameworks"
  rm -f "$dylib_dst" "$compat_dst"
  cp "$dylib_src" "$dylib_dst"

  build_mac_compat_shim "$workdir"
  cp "$workdir/DYPlusMacCompat.dylib" "$compat_dst"
  python3 "$INSERT_DYLIB_PY" "$DYPLUS_INNER_APP/$DYPLUS_EXEC_NAME" "@rpath/DYPlusMacCompat.dylib"

  log_info "Incremental re-signing only DYPlus.dylib, DYPlusMacCompat.dylib, and wrapper bundle (skipping AwemeCore.framework)..."
  codesign --force --sign "$DYPLUS_IDENTITY" --timestamp=none "$dylib_dst" >/dev/null
  codesign --force --sign "$DYPLUS_IDENTITY" --timestamp=none "$compat_dst" >/dev/null
  codesign --force --sign "$DYPLUS_IDENTITY" --entitlements "$DYPLUS_ENTITLEMENTS" --timestamp=none "$DYPLUS_INNER_APP"

  if (( do_lldb == 1 )); then
    cmd_lldb --workdir "$workdir"
  elif (( do_launch == 1 )); then
    cmd_launch --workdir "$workdir"
  fi
}

cmd_launch() {
  local workdir="$DEFAULT_WORKDIR"
  while (( $# > 0 )); do
    case "$1" in
      --workdir) workdir="$2"; shift 2 ;;
      *) log_err "Unknown launch option: $1"; exit 1 ;;
    esac
  done
  load_state_env "$workdir"
  log_info "Launching $DYPLUS_WRAPPER_APP..."
  open -n "$DYPLUS_WRAPPER_APP"
}

cmd_lldb() {
  local workdir="$DEFAULT_WORKDIR"
  while (( $# > 0 )); do
    case "$1" in
      --workdir) workdir="$2"; shift 2 ;;
      *) log_err "Unknown lldb option: $1"; exit 1 ;;
    esac
  done
  load_state_env "$workdir"
  local bin_path="$DYPLUS_INNER_APP/$DYPLUS_EXEC_NAME"
  local app_basename="${DYPLUS_INNER_APP:t}"
  local pid
  pid="$(pgrep -f "Wrapper/${app_basename}/${DYPLUS_EXEC_NAME}" | head -n 1 || true)"
  [[ -z "$pid" ]] && pid="$(pgrep -f "$bin_path" | head -n 1 || true)"
  if [[ -n "$pid" ]]; then
    log_info "Attaching LLDB to PID $pid ($DYPLUS_EXEC_NAME)..."
    exec lldb -p "$pid"
  else
    log_info "Launching $bin_path under LLDB..."
    exec lldb -- "$bin_path"
  fi
}

find_container_for_bundle() {
  local bundle_id="$1"
  python3 - "$bundle_id" <<'PY'
import plistlib
import sys
from pathlib import Path

target_id = sys.argv[1]
containers = Path.home() / "Library/Containers"
matches = []
if containers.is_dir():
    for plist_path in containers.glob("*/.com.apple.containermanagerd.metadata.plist"):
        try:
            with open(plist_path, "rb") as f:
                pl = plistlib.load(f)
            if pl.get("MCMMetadataIdentifier") == target_id:
                matches.append(plist_path.parent)
        except Exception:
            continue
matches.sort(key=lambda p: p.stat().st_mtime, reverse=True)
if matches:
    print(str(matches[0]))
PY
}

cmd_logs() {
  local workdir="$DEFAULT_WORKDIR"
  local follow=0
  while (( $# > 0 )); do
    case "$1" in
      --follow) follow=1; shift ;;
      --workdir) workdir="$2"; shift 2 ;;
      *) log_err "Unknown logs option: $1"; exit 1 ;;
    esac
  done
  load_state_env "$workdir"
  local container
  container="$(find_container_for_bundle "$DYPLUS_BUNDLE_ID")"
  if [[ -n "$container" ]]; then
    local docs="$container/Data/Documents"
    log_info "Container   : $container"
    log_info "MacCompat   : $docs/DYPlus/Logs/MacCompat.log"
    log_info "UIAuto.log  : $docs/DYPlus/Logs/UIAuto.log"
    log_info "CrashLogs   : $docs/DYPlus/CrashLogs"
    if [[ -d "$docs/DYPlus/CrashLogs" ]]; then
      ls -lt "$docs/DYPlus/CrashLogs" | head -n 10 || true
    fi
    if [[ -f "$docs/DYPlus/Logs/MacCompat.log" ]]; then
      if (( follow == 1 )); then
        tail -f "$docs/DYPlus/Logs/MacCompat.log"
        return 0
      fi
      printf '=== MacCompat.log ===\n'
      tail -n 60 "$docs/DYPlus/Logs/MacCompat.log"
    fi
    if [[ -f "$docs/DYPlus/Logs/UIAuto.log" ]]; then
      if (( follow == 1 )); then
        tail -f "$docs/DYPlus/Logs/UIAuto.log"
      else
        printf '=== UIAuto.log (non-empty) ===\n'
        tr -d '\0' < "$docs/DYPlus/Logs/UIAuto.log" | grep -v '^ *$' | tail -n 30
      fi
      return 0
    fi
  else
    log_info "App container not created yet for $DYPLUS_BUNDLE_ID (launch once first)."
  fi

  if (( follow == 1 )); then
    log stream --style compact --predicate "process == \"$DYPLUS_EXEC_NAME\""
  else
    log show --last 5m --style compact --predicate "process == \"$DYPLUS_EXEC_NAME\"" | tail -n 60 || true
  fi
}

cmd_status() {
  local workdir="$DEFAULT_WORKDIR"
  while (( $# > 0 )); do
    case "$1" in
      --workdir) workdir="$2"; shift 2 ;;
      *) log_err "Unknown status option: $1"; exit 1 ;;
    esac
  done

  local udid identity prof
  udid="$(get_mac_udid)"
  identity="$(detect_default_identity)"
  prof="$(find_matching_profile "$udid" "$DEFAULT_BUNDLE_ID" "$workdir")"

  printf 'Mac UDID        : %s\n' "${udid:-<unknown>}"
  printf 'Signing Identity: %s\n' "${identity:-<none>}"
  printf 'Theos           : %s\n' "$([[ -f "$REPO_ROOT/.theos/makefiles/common.mk" ]] && echo "ready ($REPO_ROOT/.theos)" || echo "missing")"
  printf 'Dev Profile     : %s\n' "${prof:-<none cached/matched>}"
  printf 'Workdir         : %s\n' "$workdir"
  if [[ -f "$workdir/state.env" ]]; then
    source "$workdir/state.env"
    printf 'Prepared App    : %s (%s)\n' "$DYPLUS_WRAPPER_APP" "$DYPLUS_BUNDLE_ID"
    printf 'Executable      : %s/%s\n' "$DYPLUS_INNER_APP" "$DYPLUS_EXEC_NAME"
  else
    printf 'Prepared App    : <none>\n'
  fi
}

if (( $# == 0 )); then
  usage
  exit 1
fi

subcmd="$1"
shift
case "$subcmd" in
  build) cmd_build "$@" ;;
  profile) cmd_profile "$@" ;;
  prepare) cmd_prepare "$@" ;;
  reload) cmd_reload "$@" ;;
  launch) cmd_launch "$@" ;;
  lldb) cmd_lldb "$@" ;;
  logs) cmd_logs "$@" ;;
  status) cmd_status "$@" ;;
  -h|--help|help) usage ;;
  *) log_err "Unknown command: $subcmd"; usage; exit 1 ;;
esac
