#!/usr/bin/env bash
# 更新 Google Play 商店详情与图片（委托 EasyRelease play-store-listing）。
# 用法: tools/play-listing.sh --package <id> [--language zh-CN] [--play-dir <dir>]
#        [--title-file f --short-description-file f --full-description-file f]
#        [--icon f --feature-graphic f --phone-screenshots-dir d --ten-inch-screenshots-dir d
#         --tv-screenshots-dir d --tv-banner f] [--service-json <path>] [--dry-run]
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/_common.sh"
PKG=""; LANG_CODE="zh-CN"; PLAY_DIR=""; SERVICE_FILE="${EASYRELEASE_PLAY_JSON_KEY:-${GOOGLE_PLAY_SERVICE_ACCOUNT_JSON_PATH:-}}"
DRY_RUN=false
TITLE=""; TITLE_FILE=""; SHORT=""; SHORT_FILE=""; FULL=""; FULL_FILE=""
ICON=""; FEATURE=""; PHONE_DIR=""; TEN_DIR=""; TV_DIR=""; TV_BANNER=""
while [ $# -gt 0 ]; do
  case "$1" in
    --package) PKG="${2:?}"; shift 2 ;;
    --language) LANG_CODE="${2:?}"; shift 2 ;;
    --play-dir) PLAY_DIR="${2:?}"; shift 2 ;;
    --title) TITLE="${2:?}"; shift 2 ;;
    --title-file) TITLE_FILE="${2:?}"; shift 2 ;;
    --short-description) SHORT="${2:?}"; shift 2 ;;
    --short-description-file) SHORT_FILE="${2:?}"; shift 2 ;;
    --full-description) FULL="${2:?}"; shift 2 ;;
    --full-description-file) FULL_FILE="${2:?}"; shift 2 ;;
    --icon) ICON="${2:?}"; shift 2 ;;
    --feature-graphic) FEATURE="${2:?}"; shift 2 ;;
    --phone-screenshots-dir) PHONE_DIR="${2:?}"; shift 2 ;;
    --ten-inch-screenshots-dir) TEN_DIR="${2:?}"; shift 2 ;;
    --tv-screenshots-dir) TV_DIR="${2:?}"; shift 2 ;;
    --tv-banner) TV_BANNER="${2:?}"; shift 2 ;;
    --service-json) SERVICE_FILE="${2:?}"; shift 2 ;;
    --dry-run) DRY_RUN=true; shift ;;
    -h|--help) sed -n '2,5p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) die "未知参数: $1" ;;
  esac
done
[ -n "$PKG" ] || die "需要 --package <id>"
SERVICE_JSON=""
if ! $DRY_RUN; then
  [ -n "$SERVICE_FILE" ] && [ -f "$SERVICE_FILE" ] || die "需要 --service-json <json> 或 EASYRELEASE_PLAY_JSON_KEY"
  SERVICE_JSON="$(cat "$SERVICE_FILE")"
fi
ER="$(bash "$(dirname "$0")/easyrelease.sh" home)"
EASYRELEASE_PACKAGE_NAME="$PKG" \
EASYRELEASE_LANGUAGE="$LANG_CODE" \
EASYRELEASE_PLAY_DIR="$PLAY_DIR" \
EASYRELEASE_TITLE="$TITLE" \
EASYRELEASE_TITLE_FILE="$TITLE_FILE" \
EASYRELEASE_SHORT_DESCRIPTION="$SHORT" \
EASYRELEASE_SHORT_DESCRIPTION_FILE="$SHORT_FILE" \
EASYRELEASE_FULL_DESCRIPTION="$FULL" \
EASYRELEASE_FULL_DESCRIPTION_FILE="$FULL_FILE" \
EASYRELEASE_ICON="$ICON" \
EASYRELEASE_FEATURE_GRAPHIC="$FEATURE" \
EASYRELEASE_PHONE_SCREENSHOTS_DIR="$PHONE_DIR" \
EASYRELEASE_TEN_INCH_SCREENSHOTS_DIR="$TEN_DIR" \
EASYRELEASE_TV_SCREENSHOTS_DIR="$TV_DIR" \
EASYRELEASE_TV_BANNER="$TV_BANNER" \
EASYRELEASE_PLAY_SERVICE_ACCOUNT_JSON="$SERVICE_JSON" \
EASYRELEASE_DRY_RUN="$DRY_RUN" \
EASYRELEASE_OUTPUT_DIR="${EASYRELEASE_OUTPUT_DIR:-$REPO_ROOT/easyrelease}" \
  bash "$ER/play-store-listing/scripts/main.sh"
