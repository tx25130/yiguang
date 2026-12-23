#!/usr/bin/env bash
# 从 submodules/_demos/_template 生成一个隔离 demo。
# 仅在【用户明确要求生成 demo】时使用；本脚本不会自动被触发。
# 用法: bash scripts/new-demo.sh <slug> [base_dir]
#   slug     : 小写字母/数字/下划线
#   base_dir : demo 输出根目录（默认 submodules/_demos；可为相对项目根或绝对路径）
#
# 迁移说明：已去除硬编码 node 路径；DEMO_ROOT 可用环境变量覆盖以匹配新工程目录。
set -euo pipefail

DEMO_ROOT="${DEMO_ROOT:-submodules/_demos}"

slug="${1:-}"
base="${2:-$DEMO_ROOT}"
if [ -z "$slug" ]; then
  echo "用法: bash scripts/new-demo.sh <slug> [base_dir]"
  echo "  <slug>     小写字母/数字/下划线，例如 floating_tab"
  echo "  [base_dir] demo 输出根目录，默认 $DEMO_ROOT"
  exit 1
fi
case "$slug" in
  *[!a-z0-9_]*) echo "错误: slug 只能用小写字母/数字/下划线: $slug"; exit 1;;
esac
case "$slug" in
  _*) echo "错误: slug 不能以下划线开头（会与 _template/_archive 冲突）: $slug"; exit 1;;
esac

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

NODE_BIN="$(command -v node || true)"
if [ -z "$NODE_BIN" ] && [ -n "${NODE_HOME:-}" ] && [ -x "$NODE_HOME/node" ]; then
  NODE_BIN="$NODE_HOME/node"
fi
if [ -z "$NODE_BIN" ]; then
  echo "错误: 找不到 node。请先 export NODE_HOME=<你的 node bin 目录> 并加入 PATH"
  exit 2
fi

SRC="$DEMO_ROOT/_template"
DST="$base/$slug"
if [ ! -d "$SRC" ]; then echo "错误: 模板不存在 $SRC（请先确认 submodules/_demos/_template 已迁移）"; exit 1; fi
if [ -e "$DST" ]; then echo "错误: demo 已存在 $DST"; exit 1; fi

# Slug: 首字母大写，用于类名/Ability 名
Slug="$(printf '%s' "$slug" | awk '{print toupper(substr($0,1,1)) substr($0,2)}')"

mkdir -p "$base"
cp -R "$SRC" "$DST"

# 1) 替换文件内容占位符
find "$DST" -type f \( -name '*.ets' -o -name '*.json5' -o -name '*.json' -o -name '*.md' \) -print0 \
  | xargs -0 sed -i.bak -e "s/<Slug>/$Slug/g" -e "s/<slug>/$slug/g"
find "$DST" -name '*.bak' -delete

# 2) 重命名含占位符的文件名
find "$DST" -depth -name '*<Slug>*' | while IFS= read -r f; do
  nf="$(dirname "$f")/$(basename "$f" | sed "s/<Slug>/$Slug/g")"
  mv "$f" "$nf"
done

# 3) 只对项目内 demo 根目录的 demo 登记到根 build-profile（外部目录不登记）
if [ "$base" = "$DEMO_ROOT" ]; then
  "$NODE_BIN" - "$slug" "$DEMO_ROOT" <<'JS'
const fs = require('fs');
const slug = process.argv[2];
const demoRoot = process.argv[3];
const f = 'build-profile.json5';
let s = fs.readFileSync(f, 'utf8');
if (s.includes('"name": "demo_' + slug + '"')) { console.log('已存在登记，跳过'); process.exit(0); }
const block = [
  '    {', '      "name": "demo_' + slug + '",',
  '      "srcPath": "./' + demoRoot + '/' + slug + '",',
  '      "targets": [', '        {', '          "name": "default",',
  '          "applyToProducts": [', '            "sample"', '          ]', '        }', '      ]', '    }'
].join('\n');
// 找 modules 数组结尾：最后一个 "]" 后跟可选的空白与 "}"
const m = s.match(/\n  \]\n\}\s*$/);
if (!m) throw new Error('未找到 modules 数组结尾（build-profile.json5 结构可能不同，请手动登记）');
const idx = s.lastIndexOf('\n  ]\n}');
s = s.slice(0, idx) + ',\n' + block + s.slice(idx);
fs.writeFileSync(f, s);
console.log('已登记 demo_' + slug + ' 到 modules（applyToProducts: sample）');
JS
else
  echo "注意：输出目录 '$base' 不是 $DEMO_ROOT，未登记到根 build-profile（外部 demo 请自行按独立工程构建）。"
fi

echo "已生成: $DST"
echo "下一步:"
echo "  1) 编辑 $DST/src/main/ets/pages/${Slug}Page.ets 实现方案"
echo "  2) 构建: \$HVIGORW --mode module -p product=sample -p module=demo_${slug}@default -p buildMode=debug assembleHap --no-daemon"
echo "  3) 自检: bash scripts/check-isolation.sh"
echo "  4) 登记: docs/ai/DEMO_REGISTRY.md"
