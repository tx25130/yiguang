#!/usr/bin/env bash
# AI 工作流脚手架安装脚本
# 把 docs/ai-migration/templates/ 的内容安装到一个新 HarmonyOS 工程的根目录。
#
# 用法:
#   bash install.sh <目标工程根目录>
#   bash install.sh <目标工程根目录> --force   # 目标已存在同名文件时覆盖
#
# 行为:
#   - 只新增文件，默认不覆盖已存在的文件（--force 才覆盖）
#   - 不改目标已有的 build-profile.json5；提供 build-profile.example.json5（default + sample 双 product）供复制
#   - 安装后自动跑一次 check-isolation.sh 做健康检查（会校验 default + sample 两个 product）
set -uo pipefail

SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/templates"
DST="${1:-}"
FORCE="${2:-}"

if [ -z "$DST" ]; then
  echo "用法: bash install.sh <目标工程根目录> [--force]"
  echo "  例: bash install.sh /path/to/NewHarmonyProject"
  exit 1
fi
if [ ! -d "$DST" ]; then
  echo "错误: 目标目录不存在: $DST"
  echo "  请先创建 HarmonyOS 工程，或确认路径正确。"
  exit 1
fi
DST="$(cd "$DST" && pwd)"

echo "== 安装源: $SRC"
echo "== 目标  : $DST"
echo

overwrite=0
[ "$FORCE" = "--force" ] && overwrite=1

copied=0
skipped=0
failed=0

install_file() {
  local rel="$1"
  local s="$SRC/$rel" d="$DST/$rel"
  mkdir -p "$(dirname "$d")"
  if [ -e "$d" ] && [ "$overwrite" -eq 0 ]; then
    echo "  [SKIP] $rel（已存在，用 --force 覆盖）"
    skipped=$((skipped+1))
    return 0
  fi
  if cp "$s" "$d" 2>/dev/null; then
    # .sh 文件保留可执行权限
    case "$rel" in *.sh) chmod +x "$d";; esac
    echo "  [OK]   $rel"
    copied=$((copied+1))
  else
    echo "  [FAIL] $rel"
    failed=$((failed+1))
  fi
}

echo "== 1/5 规则层、事实层与构建配置模板"
for f in AGENTS.md build-profile.example.json5; do install_file "$f"; done
for f in PROJECT_MAP.md RUNBOOK.md SCOPE.md COMPONENT_INDEX.md DOC_INDEX.md DEMO_PLAYBOOK.md DEMO_REGISTRY.md DEVICE_TESTING.md; do
  install_file "docs/ai/$f"
done

echo "== 2/5 脚本层"
for f in check-isolation.sh new-demo.sh device-test.sh; do install_file "scripts/$f"; done

echo "== 3/5 demo 隔离区"
install_file "submodules/README.md"
# 归档目录必须存在（check-isolation 断言）
mkdir -p "$DST/submodules/_archive"
echo "  [OK]   submodules/_archive/（空目录）"

echo "== 4/5 demo 模板"
while IFS= read -r rel; do
  install_file "${rel#$SRC/}"
done < <(find "$SRC/submodules/_demos/_template" -type f | sort)

echo "== 5/5 健康检查"
echo
if [ ! -f "$DST/build-profile.json5" ]; then
  echo "  [WARN] 目标缺少 build-profile.json5，跳过隔离自检"
  echo "         若是标准 HarmonyOS 工程，检查是否传对了工程根目录"
else
  if ! grep -q '"sample"' "$DST/build-profile.json5"; then
    echo "  [WARN] build-profile.json5 还没有 sample product"
    echo "         可基于 build-profile.example.json5 补上，否则隔离自检将 FAIL（见 MIGRATION_CHECKLIST §A4）"
    echo
  fi
  ( cd "$DST" && bash scripts/check-isolation.sh )
  rc=$?
  echo
  if [ $rc -ne 0 ]; then
    echo "  [WARN] 隔离自检未通过（exit=$rc）"
    echo "         通常是缺 sample product 或缺 submodules/_archive，按 MIGRATION_CHECKLIST §A5 处理"
    echo "         注意：这不影响文件安装结果，按步骤修完再重跑即可"
  fi
fi

echo
echo "== 安装结果"
echo "   新增: $copied   跳过: $skipped   失败: $failed"
echo
echo "== 后续步骤（必须做）"
echo "   1. 填占位符:  grep -rno '<<[A-Z0-9_]*>>' AGENTS.md docs/ai scripts submodules | sort -u"
echo "      替换清单见 MIGRATION_CHECKLIST.md §B3.1（77 个占位符逐个说明）"
echo "   2. 补构建配置: 无 build-profile.json5 时先 cp build-profile.example.json5 build-profile.json5 并配置签名；"
echo "      已有工程按 MIGRATION_CHECKLIST §A4 补 sample product"
echo "   3. 实测构建/安装/测试，回填 RUNBOOK §1.1 / §2.5 / §3.1（C 阶段，不可跳过）"
echo "      真机回归见 docs/ai/DEVICE_TESTING.md，填写 scripts/device-test.sh 中的包名和 Ability"
echo "   4. 跑冷启动理解测试: checklists/COLD_START_TEST.md"
echo "   5. 发布/上架前对照 checklists/RELEASE_CHECKLIST.md"
echo
echo "   完整流程: 打开迁移包的 MIGRATION_CHECKLIST.md，从阶段 A 开始"

[ $failed -eq 0 ]
