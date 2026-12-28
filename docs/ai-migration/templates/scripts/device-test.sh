#!/usr/bin/env bash
# 实机流程见 docs/ai/DEVICE_TESTING.md。测试机和工具链由当前 shell 指定。
set -euo pipefail
cd "$(dirname "$0")/.."

bundle='<<APP_BUNDLE_NAME>>'
ability='<<ABILITY_NAME>>'
main_hap=entry/build/default/outputs/default/entry-default-signed.hap
test_hap=entry/build/default/outputs/ohosTest/entry-ohosTest-signed.hap
stage="${1:-help}"

fail() { echo "FAIL: $*" >&2; exit 1; }

check_tools() {
  [[ -x "${NODE_HOME:-}/node" && -d "${DEVECO_SDK_HOME:-}/default" ]] || fail "按 RUNBOOK §0 配置 Node 和 SDK"
  [[ "${HVIGORW:-}" == /* && -x "$HVIGORW" ]] || fail "需要可执行的 HVIGORW 绝对路径"
}

select_device() {
  [[ -n "${SERIAL:-}" ]] || fail "请从 hdc list targets 选择目标并导出 SERIAL"
  hdc list targets | tr -d '\r' | grep -Fx -- "$SERIAL" >/dev/null || fail "目标设备离线"
  [[ "$bundle" != *'<<'* && "$ability" != *'<<'* ]] || fail "按迁移清单填写包名与 Ability"
}

build_hap() {
  local target="$1" output="$2" marker
  check_tools
  marker=$(mktemp)
  if ! "$HVIGORW" --mode module -p product=default -p "module=entry@$target" \
      -p buildMode=debug assembleHap --no-daemon --no-incremental; then
    rm -f "$marker"
    fail "构建失败 entry@$target"
  fi
  if [[ ! -s "$output" || ! "$output" -nt "$marker" ]]; then
    rm -f "$marker"
    fail "签名产物缺失或时间戳未更新 $output"
  fi
  rm -f "$marker"
}

install_hap() {
  [[ -s "$1" ]] || fail "缺少 $1"
  local result
  result=$(hdc -t "$SERIAL" install -r "$1" 2>&1) || { echo "$result"; fail "安装失败"; }
  echo "$result"
  grep -i 'successfully' <<<"$result" >/dev/null || fail "安装失败"
}

launch_app() {
  hdc -t "$SERIAL" shell aa start -b "$bundle" -a "$ability" | grep -i 'successfully' || fail "启动失败"
  local attempt
  for attempt in 1 2 3 4 5; do
    if hdc -t "$SERIAL" shell aa dump -l | grep -F -A6 "$bundle:entry" | grep 'FOREGROUND'; then
      return 0
    fi
    sleep 1
  done
  fail "前台核对失败"
}

run_tests() {
  local suite result
  build_hap ohosTest "$test_hap"
  install_hap "$test_hap"
  for suite in "$@"; do
    echo "ohosTest $suite"
    result=$(hdc -t "$SERIAL" shell aa test -b "$bundle" -m entry_test \
      -s unittest OpenHarmonyTestRunner -s class "$suite" -w 90 2>&1) || { echo "$result"; fail "$suite"; }
    echo "$result"
    grep -Eq 'TestFinished-ResultCode: 0[[:space:]]*$' <<<"$result" || fail "$suite 返回码异常"
    if [[ ! "$result" =~ Tests\ run:\ ([1-9][0-9]*),\ Failure:\ 0,\ Error:\ 0,\ Pass:\ ([0-9]+) ]] ||
        [[ "${BASH_REMATCH[1]}" != "${BASH_REMATCH[2]}" ]]; then
      fail "$suite 缺少有效的全通过记录"
    fi
  done
}

capture_ui() {
  local dir prefix
  dir=$(mktemp -d)
  prefix="/data/local/tmp/${dir##*/}"
  hdc -t "$SERIAL" shell uitest screenCap -p "$prefix.png"
  hdc -t "$SERIAL" shell uitest dumpLayout -p "$prefix.json"
  hdc -t "$SERIAL" file recv "$prefix.png" "$dir/screen.png"
  hdc -t "$SERIAL" file recv "$prefix.json" "$dir/layout.json"
  [[ -s "$dir/screen.png" && -s "$dir/layout.json" ]] || fail "取证文件缺失"
  echo "取证目录 $dir"
}

case "$stage" in
  help|-h|--help)
    echo "bash scripts/device-test.sh doctor|build|install|ohosTest|uitest|all|smoke|wukong|explore"
    echo "ohosTest 和 all 后面填写一个或多个 describe 套件名。详见 docs/ai/DEVICE_TESTING.md"
    exit 0 ;;
  build) build_hap default "$main_hap"; exit 0 ;;
  all|ohosTest) [[ $# -gt 1 ]] || fail "请指定测试套件名" ;;
  doctor|install|uitest|smoke|wukong|explore) ;;
  *) fail "未知阶段 $stage" ;;
esac

shift
select_device
case "$stage" in
  doctor) check_tools; echo "工具链与目标连接检查通过" ;;
  install) install_hap "$main_hap"; launch_app ;;
  ohosTest) run_tests "$@" ;;
  uitest) capture_ui ;;
  all)
    build_hap default "$main_hap"
    install_hap "$main_hap"
    run_tests "$@"
    launch_app
    capture_ui ;;
  wukong) hdc -t "$SERIAL" shell wukong exec -b "$bundle" -s 10 -c "${WUKONG_COUNT:-20}" -i 800 ;;
  explore) haptest -i "$bundle" -t "$SERIAL" -o "${HAPTEST_OUT:-$(mktemp -d)}" ;;
  smoke)
    "${VPY:-python3}" - "$SERIAL" "$bundle" "$(mktemp -d)" <<'PYTHON'
import sys
import time
from hmdriver2.driver import Driver

serial, bundle, output = sys.argv[1:]
driver = Driver(serial)
driver.start_app(bundle)
time.sleep(3)
driver.screenshot(output + '/smoke.png')
print(output + '/smoke.png')
PYTHON
    ;;
esac
