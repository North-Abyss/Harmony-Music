#!/usr/bin/env bash

# ==============================================================================
# Harmony Music — simple local runner
# Usage: ./run.sh [options]
# ==============================================================================

set -e

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$PROJECT_ROOT/src"

MODE="test"
TARGET=""
DEVICE=""
QUIET=false
VERBOSE=false

GREEN='\033[0;32m'
RED='\033[0;31m'
BOLD='\033[1m'
NC='\033[0m'

show_help() {
  echo -e "${BOLD}Harmony Music Runner${NC}"
  echo ""
  echo "Usage: ./run.sh [options]"
  echo ""
  echo "Options:"
  echo "  --test                Run all tests (default)"
  echo "  --run                 Start the app (flutter run)"
  echo "  -                     Shortcut for --run with the default device"
  echo "  --devices             List connected Flutter devices"
  echo "  -d, --device <d>      Alias (android|linux|chrome|windows|macos), device id/name;"
  echo "                        omit with --run to pick interactively"
  echo "  --only <file>         Run only test/<file> (or a path under test/)"
  echo "  -q, --quiet           Compact test output (default)"
  echo "  --verbose             Expanded test output (one line per test)"
  echo "  --analyze             Run flutter analyze"
  echo "  --pub-get             Run flutter pub get in src/"
  echo "  --build [target]      Build release (linux by default; apk|linux|windows|web|macos)"
  echo "  --clean               Remove Flutter build artifacts (flutter clean)"
  echo "  -h, --help            Show this help"
  echo ""
  echo "Examples:"
  echo "  ./run.sh                       # run all tests"
  echo "  ./run.sh -                     # run app on the default desktop device"
  echo "  ./run.sh --devices             # list device names/ids"
  echo "  ./run.sh --run -d android      # run on the connected Android device"
  echo "  ./run.sh --run                 # choose a device interactively"
  echo "  ./run.sh --test --only export_service_test.dart"
  echo "  ./run.sh --analyze"
  echo "  ./run.sh --build apk"
  exit 0
}

# Maps a friendly alias to the id of a connected device (Flutter needs the id).
resolve_device() {
  local requested="$1"
  local devices
  devices="$(flutter devices 2>/dev/null || true)"
  [[ -z "$devices" ]] && { echo "$requested"; return; }

  local pattern=""
  case "$requested" in
    android|mobile) pattern='android-arm|android-x64|Android' ;;
    linux|desktop) pattern='linux-x64' ;;
    chrome|web) pattern='web-javascript' ;;
    windows) pattern='windows-x64' ;;
    macos|darwin) pattern='darwin|macos' ;;
  esac
  if [[ -n "$pattern" ]]; then
    local line
    line="$(printf '%s\n' "$devices" | grep -iE "$pattern" | head -n 1 || true)"
    if [[ -n "$line" ]]; then
      local id
      id="$(printf '%s' "$line" | awk -F'•' '{gsub(/^ +| +$/, "", $2); print $2}')"
      if [[ -n "$id" ]]; then echo "$id"; return; fi
    fi
  fi
  echo "$requested"
}

while [[ "$#" -gt 0 ]]; do
  case "$1" in
    --test) MODE="test"; shift ;;
    -|--run) MODE="run"; shift ;;
    -d|--device)
      if [[ -n "${2:-}" && ! "$2" =~ ^- ]]; then DEVICE="$2"; shift 2
      else
        echo -e "${RED}Error: -d/--device requires a device id.${NC}"; exit 1
      fi
      ;;
    --only)
      if [[ -n "${2:-}" && ! "$2" =~ ^- ]]; then
        TARGET="$2"; shift 2
      else
        echo -e "${RED}Error: --only requires a test file.${NC}"; exit 1
      fi
      ;;
    -q|--quiet) QUIET=true; shift ;;
    --verbose) VERBOSE=true; shift ;;
    --analyze) MODE="analyze"; shift ;;
    --pub-get|pub-get) MODE="pub-get"; shift ;;
    --devices) MODE="devices"; shift ;;
    --build)
      MODE="build"
      if [[ -n "${2:-}" && ! "$2" =~ ^- ]]; then TARGET="$2"; shift 2; else TARGET="linux"; shift; fi
      ;;
    --clean) MODE="clean"; shift ;;
    -h|--help) show_help ;;
    *) echo -e "${RED}Unknown option: $1${NC}"; show_help ;;
  esac
done

case "$MODE" in
  analyze)
    echo -e "${GREEN}Running flutter analyze${NC}"
    flutter analyze
    ;;
  pub-get)
    echo -e "${GREEN}Running flutter pub get in src/${NC}"
    flutter pub get
    ;;
  build)
    echo -e "${GREEN}Building release target: ${TARGET}${NC}"
    flutter build "$TARGET" --release
    ;;
  clean)
    echo -e "${GREEN}Cleaning Flutter build artifacts${NC}"
    flutter clean
    ;;
  devices)
    echo -e "${GREEN}Connected devices:${NC}"
    flutter devices
    ;;
  run)
    default_device=""
    case "$(uname -s)" in
      Linux) default_device="linux" ;;
      Darwin) default_device="macos" ;;
      MINGW*|MSYS*|CYGWIN*) default_device="windows" ;;
      *) default_device="chrome" ;;
    esac
    if [[ -z "$DEVICE" ]]; then
      if [[ -t 0 ]]; then
        echo -e "${GREEN}Connected devices:${NC}"
        dev_ids=()
        dev_index=0
        while IFS= read -r line; do
          if [[ "$line" == *"•"* ]]; then
            dev_name="$(printf '%s' "$line" | awk -F'•' '{gsub(/^ +| +$/, "", $1); print $1}')"
            dev_id="$(printf '%s' "$line" | awk -F'•' '{gsub(/^ +| +$/, "", $2); print $2}')"
            dev_ids+=("$dev_id")
            echo "  [$dev_index] $dev_name ($dev_id)"
            dev_index=$((dev_index + 1))
          fi
        done < <(flutter devices 2>/dev/null || true)
        if (( dev_index > 0 )); then
          read -r -p "Select [0..$((dev_index - 1))] or device id (Enter for $default_device): " choice
        else
          echo "  (no devices detected)"
          choice=""
        fi
        if [[ "$choice" =~ ^[0-9]+$ ]] && (( choice >= 0 && choice < dev_index )); then
          DEVICE="${dev_ids[$choice]}"
        elif [[ -n "$choice" ]]; then
          DEVICE="$choice"
        else
          DEVICE="$default_device"
        fi
      else
        DEVICE="$default_device"
      fi
    fi
    RESOLVED="$(resolve_device "$DEVICE")"
    if [[ "$RESOLVED" != "$DEVICE" ]]; then
      echo -e "${GREEN}Resolved '$DEVICE' -> '$RESOLVED'${NC}"
    fi
    echo -e "${GREEN}Running app on device: ${RESOLVED}${NC}"
    flutter run -d "$RESOLVED"
    ;;
  test)
    if [[ -n "$TARGET" ]]; then
      TEST_PATH="$TARGET"
      if [[ "$TEST_PATH" != test/* && "$TEST_PATH" != */* ]]; then
        TEST_PATH="test/$TEST_PATH"
      fi
      [[ "$TEST_PATH" == *_test.dart ]] || TEST_PATH="${TEST_PATH}_test.dart"
      echo -e "${GREEN}Running ${TEST_PATH}${NC}"
      flutter test "$TEST_PATH" --reporter "$([[ "$VERBOSE" == true ]] && echo expanded || echo compact)"
    else
      echo -e "${GREEN}Running full test suite${NC}"
      flutter test --reporter "$([[ "$VERBOSE" == true ]] && echo expanded || echo compact)"
    fi
    ;;
esac
