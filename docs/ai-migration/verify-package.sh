#!/usr/bin/env bash
# 迁移包自校验：确认包内文件齐全、脚本语法正确、占位符清单与实际一致。
# 用法: 在迁移包根目录执行  bash verify-package.sh
#
# 注意：本脚本校验的是【迁移包本身是否完整】，不是新工程的隔离情况。
#       新工程的隔离自检是 scripts/check-isolation.sh（安装后才有）。
set -uo pipefail

PKG="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$PKG"

fail=0
warn=0

ok()   { echo "  [PASS] $1"; }
bad()  { echo "  [FAIL] $1"; fail=$((fail+1)); }
note() { echo "  [WARN] $1"; warn=$((warn+1)); }

echo "== 迁移包自校验 =="
echo "   包路径: $PKG"
echo

# ---------- 1. 必备文档 ----------
echo "-- 1/6 必备文档"
for f in README.md MIGRATION_CHECKLIST.md FILE_MANIFEST.md PROJECT_MAP_4A_PASTE.md \
         MANIFEST.json checklists/COLD_START_TEST.md checklists/RELEASE_CHECKLIST.md install.sh; do
  [ -f "$f" ] && ok "$f" || bad "缺少 $f"
done

# ---------- 2. 模板文件 ----------
echo "-- 2/6 模板文件"
TPL_EXPECT=(
  "templates/AGENTS.md"
  "templates/build-profile.example.json5"
  "templates/docs/ai/PROJECT_MAP.md"
  "templates/docs/ai/RUNBOOK.md"
  "templates/docs/ai/DEVICE_TESTING.md"
  "templates/docs/ai/SCOPE.md"
  "templates/docs/ai/COMPONENT_INDEX.md"
  "templates/docs/ai/DOC_INDEX.md"
  "templates/docs/ai/DEMO_PLAYBOOK.md"
  "templates/docs/ai/DEMO_REGISTRY.md"
  "templates/scripts/check-isolation.sh"
  "templates/scripts/new-demo.sh"
  "templates/scripts/device-test.sh"
  "templates/submodules/README.md"
  "templates/submodules/_demos/_template/src/main/module.json5"
  "templates/submodules/_demos/_template/oh-package.json5"
  "templates/submodules/_demos/_template/build-profile.json5"
  "templates/submodules/_demos/_template/hvigorfile.ts"
  "templates/submodules/_demos/_template/obfuscation-rules.txt"
  "templates/submodules/_demos/_template/README.md"
  "templates/submodules/_demos/_template/src/main/ets/entryability/Demo<Slug>Ability.ets"
  "templates/submodules/_demos/_template/src/main/ets/pages/<Slug>Page.ets"
  "templates/submodules/_demos/_template/src/main/resources/base/profile/main_pages.json"
  "templates/submodules/_demos/_template/src/main/resources/base/element/color.json"
  "templates/submodules/_demos/_template/src/main/resources/base/element/string.json"
  "templates/submodules/_demos/_template/src/main/resources/base/media/layered_image.json"
)
for f in "${TPL_EXPECT[@]}"; do
  [ -f "$f" ] || bad "缺少模板 $f"
done
# 三个图标二进制
for f in background foreground startIcon; do
  p="templates/submodules/_demos/_template/src/main/resources/base/media/$f.png"
  [ -s "$p" ] || bad "缺少或空文件 $p"
done
[ $fail -eq 0 ] && ok "模板文件齐全（文档 + 脚本 + demo 模板 + 图标）"

# ---------- 3. 脚本语法与权限 ----------
echo "-- 3/6 脚本"
for s in install.sh verify-package.sh templates/scripts/check-isolation.sh templates/scripts/new-demo.sh templates/scripts/device-test.sh; do
  if [ ! -f "$s" ]; then bad "缺少脚本 $s"; continue; fi
  bash -n "$s" 2>/dev/null && ok "语法 $s" || bad "语法错误 $s"
  [ -x "$s" ] && ok "可执行 $s" || note "$s 无可执行权限（chmod +x 可修）"
done

# ---------- 4. 占位符清单一致性 ----------
echo "-- 4/6 占位符清单"
if [ -f templates/AGENTS.md ] && [ -f MIGRATION_CHECKLIST.md ]; then
  used=$(grep -rho '<<[A-Z0-9_]*>>' templates/ 2>/dev/null | sort -u)
  documented=$(grep -oE '`<<[A-Z0-9_]*>>`' MIGRATION_CHECKLIST.md 2>/dev/null | tr -d '`' | sort -u)
  used_n=$(printf '%s\n' "$used" | grep -c '<<' || true)
  doc_n=$(printf '%s\n' "$documented" | grep -c '<<' || true)
  missing=$(comm -23 <(printf '%s\n' "$used") <(printf '%s\n' "$documented") | grep '<<' || true)
  if [ "$used_n" != 77 ] || [ "$doc_n" != 77 ]; then
    bad "占位符数量不符（模板 $used_n，清单 $doc_n，预期 77）"
  elif [ -n "$missing" ]; then
    bad "以下占位符未在 MIGRATION_CHECKLIST 中说明："
    printf '         %s\n' $missing
  else
    ok "占位符全部有说明（模板使用 $used_n 个，清单覆盖 $doc_n 个）"
  fi
fi

# ---------- 5. 文档交叉引用 ----------
echo "-- 5/6 交叉引用"
# README 里指向的文件应真实存在
if [ -f README.md ]; then
  refs=$(grep -oE '\]\([A-Za-z0-9_./-]+\.(md|sh)\)' README.md | sed 's/](//; s/)$//' | sort -u)
  broken=0
  for r in $refs; do
    [ -f "$r" ] || { bad "README 引用了不存在的文件: $r"; broken=1; }
  done
  [ $broken -eq 0 ] && ok "README 内部链接有效"
fi

# ---------- 5.5 两份文档口径一致 ----------
echo "-- 5.5/6 口径一致性（FILE_MANIFEST ↔ MIGRATION_CHECKLIST）"
actual_tpl=$(find templates/submodules/_demos/_template -type f 2>/dev/null | wc -l | tr -d ' ')
claim_bad=0
# 只匹配「明确指向 demo 模板」的声称值。
# 注意：表格里 | 是分隔符，不能写成 [^|]*，否则 `| **直拷** | **15 个文件**` 会漏检。
# 做法：先按「模板语境」筛行，再抽该行所有「N 个文件」中的数字，排除 29（安装总数另验）。
for f in FILE_MANIFEST.md MIGRATION_CHECKLIST.md README.md; do
  [ -f "$f" ] || continue
  while read -r n; do
    [ -z "$n" ] && continue
    [ "$n" = "29" ] && continue
    [ "$n" -ge 10 ] 2>/dev/null || continue
    [ "$n" -le 30 ] 2>/dev/null || continue
    if [ "$n" != "$actual_tpl" ]; then
      bad "$f 声称 demo 模板 $n 个文件，实际 $actual_tpl 个"
      claim_bad=1
    fi
  done < <(grep -E '_template|模板|直拷' "$f" 2>/dev/null \
             | grep -oE '[0-9]+ ?个?文件' | grep -oE '[0-9]+' | sort -u)
done
[ $claim_bad -eq 0 ] && ok "文档声称的 demo 模板文件数与实际一致（$actual_tpl）"

# 安装总数（29）也校验一次：应与源模板文件数一致
actual_total=$(find templates -type f 2>/dev/null | wc -l | tr -d ' ')
if grep -qE '新增: 29|29 个文件|应为 29' MIGRATION_CHECKLIST.md 2>/dev/null; then
  if [ "$actual_total" != "29" ]; then
    bad "清单声称安装 29 个文件，但 templates/ 实际有 $actual_total 个"
  else
    ok "安装总数 29 与实际模板数一致"
  fi
fi

# 术语对应：两文件对同一文件的方式判断不应矛盾
for name in check-isolation.sh new-demo.sh device-test.sh; do
  if [ -f FILE_MANIFEST.md ] && [ -f MIGRATION_CHECKLIST.md ]; then
    fm=$(grep -c "$name.*已改造" FILE_MANIFEST.md || true)
    pm=$(grep -c "$name.*已改造" MIGRATION_CHECKLIST.md || true)
    if [ "${fm:-0}" -eq 0 ] || [ "${pm:-0}" -eq 0 ]; then
      note "$name 的「已改造」标记未在两份文档中对齐（FILE_MANIFEST:${fm:-0}, CHECKLIST:${pm:-0}）"
    fi
  fi
done

# ---------- 6. 包版本 ----------
echo "-- 6/6 包标识"
if [ -f MANIFEST.json ]; then
  if command -v node >/dev/null 2>&1 || [ -n "${NODE_HOME:-}" ]; then
    NODE_BIN="$(command -v node || echo "$NODE_HOME/node")"
    "$NODE_BIN" -e "JSON.parse(require('fs').readFileSync('MANIFEST.json','utf8'))" 2>/dev/null \
      && ok "MANIFEST.json 合法" || bad "MANIFEST.json 不是合法 JSON"
    v="$("$NODE_BIN" -e "console.log(require('./MANIFEST.json').version)" 2>/dev/null)"
    if [ -n "$v" ] && grep -Fq "**版本 $v**" README.md; then
      ok "版本 $v"
    else
      bad "README 与 MANIFEST 版本不一致"
    fi
    declared=$("$NODE_BIN" -p "require('./MANIFEST.json').templates.fileCount" 2>/dev/null)
    [ "$declared" = "$actual_total" ] || bad "MANIFEST 模板数 $declared，实际 $actual_total"
  else
    note "无 node，跳过 MANIFEST.json JSON 合法性校验"
  fi
else
  bad "缺少 MANIFEST.json"
fi

echo
echo "== 结果: $([ $fail -eq 0 ] && echo PASS || echo FAIL) =="
[ $warn -gt 0 ] && echo "   （有 $warn 条警告，不影响结论）"
exit $fail
