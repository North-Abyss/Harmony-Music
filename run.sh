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
  echo "  -d, --device <d>      Device for --run (linux, android, chrome, windows, macos)"
  echo "  --only <file>         Run only test/<file> (or a path under test/)"
  echo "  -q, --quiet           Compact test output (default)"
  echo "  --verbose             Expanded test output (one line per test)"
  echo "  --analyze             Run flutter analyze"
  echo "  --build [target]      Build release (linux by default; apk|linux|windows|web|macos)"
  echo "  --clean               Remove Flutter build artifacts (flutter clean)"
  echo "  -h, --help            Show this help"
  echo ""
  echo "Examples:"
  echo "  ./run.sh                       # run all tests"
  echo "  ./run.sh -                     # run app on the default desktop device"
  echo "  ./run.sh --run -d android      # run on a connected Android device"
  echo "  ./run.sh --test --only export_service_test.dart"
  echo "  ./run.sh --analyze"
  echo "  ./run.sh --build apk"
  exit 0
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
  build)
    echo -e "${GREEN}Building release target: ${TARGET}${NC}"
    flutter build "$TARGET" --release
    ;;
  clean)
    echo -e "${GREEN}Cleaning Flutter build artifacts${NC}"
    flutter clean
    ;;
  run)
    if [[ -z "$DEVICE" ]]; then
      case "$(uname -s)" in
        Linux) DEVICE="linux" ;;
        Darwin) DEVICE="macos" ;;
        MINGW*|MSYS*|CYGWIN*) DEVICE="windows" ;;
        *) DEVICE="chrome" ;;
      esac
    fi
    echo -e "${GREEN}Running app on device: ${DEVICE}${NC}"
    flutter run -d "$DEVICE"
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
