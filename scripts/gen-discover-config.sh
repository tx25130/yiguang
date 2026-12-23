#!/usr/bin/env bash
# 生成发现页远程配置 rawfile：读取项目根 local.properties 的 BAIDU_AK（必填）与 BAIDU_CITY（可选）。
# 不向终端打印任何 Key；缺 BAIDU_AK 时非 0 退出。生成的 discover_config.json 已加入 .gitignore。
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
PROPS_FILE="${PROJECT_ROOT}/local.properties"
OUT_DIR="${PROJECT_ROOT}/entry/src/main/resources/rawfile"
OUT_FILE="${OUT_DIR}/discover_config.json"

read_prop() {
  local key="$1"
  local file="$2"
  if [ ! -f "${file}" ]; then
    return 0
  fi
  local line
  line="$(grep -E "^[[:space:]]*${key}[[:space:]]*[=:]" "${file}" | tail -n 1 || true)"
  if [ -z "${line}" ]; then
    return 0
  fi
  local value
  value="$(printf '%s\n' "${line}" | sed -E "s/^[[:space:]]*${key}[[:space:]]*[=:][[:space:]]*//" | tr -d '\r' | sed -E 's/[[:space:]]+$//')"
  case "${value}" in
    \"*\")
      value="${value#\"}"
      value="${value%\"}"
      ;;
  esac
  printf '%s' "${value}"
}

escape_json() {
  printf '%s' "$1" | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g' | tr '\t' ' ' | tr -d '\r\n'
}

if [ ! -f "${PROPS_FILE}" ]; then
  echo "未找到项目根 local.properties，无法读取 BAIDU_AK" >&2
  exit 1
fi

BAIDU_AK_VALUE="$(read_prop 'BAIDU_AK' "${PROPS_FILE}")"
if [ -z "${BAIDU_AK_VALUE}" ]; then
  echo "缺少 BAIDU_AK：请在项目根 local.properties 中配置 BAIDU_AK 后重试" >&2
  exit 1
fi

BAIDU_CITY_VALUE="$(read_prop 'BAIDU_CITY' "${PROPS_FILE}")"

umask 077
mkdir -p "${OUT_DIR}"
TMP_FILE="${OUT_FILE}.tmp.$$"
cleanup() {
  rm -f "${TMP_FILE}"
}
trap cleanup EXIT

AK_JSON="$(escape_json "${BAIDU_AK_VALUE}")"
if [ -n "${BAIDU_CITY_VALUE}" ]; then
  CITY_JSON="$(escape_json "${BAIDU_CITY_VALUE}")"
  printf '{"ak":"%s","city":"%s"}\n' "${AK_JSON}" "${CITY_JSON}" > "${TMP_FILE}"
else
  printf '{"ak":"%s"}\n' "${AK_JSON}" > "${TMP_FILE}"
fi
chmod 600 "${TMP_FILE}"
mv "${TMP_FILE}" "${OUT_FILE}"
trap - EXIT

echo "已生成 entry/src/main/resources/rawfile/discover_config.json"
