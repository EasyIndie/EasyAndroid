#!/usr/bin/env bash
# 上传 AAB 到 Google Play 测试/发布轨道（委托 EasyRelease play-publish）。
# 用法: tools/play-publish.sh <aab> --package <id> [--track internal] [--status completed]
#        [--notes <text>] [--notes-file <path>] [--language zh-CN] [--service-json <path>]
#        [--validate-only] [--dry-run]
# 凭据也可用环境变量 EASYRELEASE_PLAY_JSON_KEY / GOOGLE_PLAY_SERVICE_ACCOUNT_JSON_PATH。
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/_common.sh"
AAB=""; PKG=""; TRACK="internal"; STATUS="completed"; NOTES=""; NOTES_FILE=""; LANG_CODE="en-US"
SERVICE_FILE="${EASYRELEASE_PLAY_JSON_KEY:-${GOOGLE_PLAY_SERVICE_ACCOUNT_JSON_PATH:-}}"
VALIDATE_ONLY=false; DRY_RUN=false
while [ $# -gt 0 ]; do
  case "$1" in
    --package) PKG="${2:?}"; shift 2 ;;
    --track) TRACK="${2:?}"; shift 2 ;;
    --status) STATUS="${2:?}"; shift 2 ;;
    --notes) NOTES="${2:?}"; shift 2 ;;
    --notes-file) NOTES_FILE="${2:?}"; shift 2 ;;
    --language) LANG_CODE="${2:?}"; shift 2 ;;
    --service-json) SERVICE_FILE="${2:?}"; shift 2 ;;
    --validate-only) VALIDATE_ONLY=true; shift ;;
    --dry-run) DRY_RUN=true; shift ;;
    -h|--help) sed -n '2,7p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    -*) die "未知参数: $1" ;;
    *) [ -z "$AAB" ] && AAB="$1" || die "多余参数: $1"; shift ;;
  esac
done
[ -n "$AAB" ] && [ -n "$PKG" ] || die "需要 <aab> 和 --package <id>"
[ -n "$NOTES" ] || [ -z "$NOTES_FILE" ] || NOTES="$(cat "$NOTES_FILE")"
SERVICE_JSON=""
if ! $DRY_RUN; then
  [ -n "$SERVICE_FILE" ] && [ -f "$SERVICE_FILE" ] || die "需要 --service-json <json> 或 EASYRELEASE_PLAY_JSON_KEY"
  SERVICE_JSON="$(cat "$SERVICE_FILE")"
fi
ER="$(bash "$(dirname "$0")/easyrelease.sh" home)"
EASYRELEASE_PACKAGE_NAME="$PKG" \
EASYRELEASE_AAB="$AAB" \
EASYRELEASE_TRACK="$TRACK" \
EASYRELEASE_RELEASE_STATUS="$STATUS" \
EASYRELEASE_RELEASE_NOTES="$NOTES" \
EASYRELEASE_RELEASE_NOTES_LANGUAGE="$LANG_CODE" \
EASYRELEASE_PLAY_SERVICE_ACCOUNT_JSON="$SERVICE_JSON" \
EASYRELEASE_VALIDATE_ONLY="$VALIDATE_ONLY" \
EASYRELEASE_DRY_RUN="$DRY_RUN" \
EASYRELEASE_OUTPUT_DIR="${EASYRELEASE_OUTPUT_DIR:-$REPO_ROOT/easyrelease}" \
  bash "$ER/play-publish/scripts/main.sh"
