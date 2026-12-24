#!/usr/bin/env bash
# 架构隔离自检：防止 demo 被误打包进主应用、防止 entry 反向依赖 demo。
# 用法: bash scripts/check-isolation.sh
#
# 迁移说明：本脚本已去除硬编码的本机 node 路径与工程名，换工程可直接用。
# 唯一需要确认的是：主模块名（默认 entry）与 demo 根目录（默认 submodules/_demos）。
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

# ---- 可调整项 -------------------------------------------------------------
MAIN_MODULE="${MAIN_MODULE:-entry}"          # 主应用模块名
DEMO_ROOT="${DEMO_ROOT:-submodules/_demos}"  # demo 根目录
ARCHIVE_ROOT="${ARCHIVE_ROOT:-submodules/_archive}"

# ---- 找 node（不硬编码路径）----------------------------------------------
NODE_BIN="$(command -v node || true)"
if [ -z "$NODE_BIN" ] && [ -n "${NODE_HOME:-}" ] && [ -x "$NODE_HOME/node" ]; then
  NODE_BIN="$NODE_HOME/node"
fi
if [ -z "$NODE_BIN" ]; then
  echo "[FAIL] 找不到 node；请先 export NODE_HOME=<你的 node bin 目录> 并加入 PATH"
  exit 2
fi

fail=0
echo "== 隔离自检 =="

# 1) default product 只含主模块；非主模块必须只挂 sample；products 必须含 default + sample
"$NODE_BIN" - "$MAIN_MODULE" <<'JS' || fail=1
const fs = require('fs');
const main = process.argv[2];
const strip = t => t.replace(/\/\/.*$/gm, '').replace(/,(\s*[}\]])/g, '$1');
if (!fs.existsSync('build-profile.json5')) {
  console.log('[FAIL] 找不到 build-profile.json5'); process.exit(1);
}
const cfg = JSON.parse(strip(fs.readFileSync('build-profile.json5', 'utf8')));
const mods = cfg.modules || [];
let ok = true;
const products = ((cfg.app || {}).products || []).map(p => p.name);
const missingProduct = ['default', 'sample'].filter(n => !products.includes(n));
if (missingProduct.length) {
  console.log('[FAIL] app.products 缺少 ' + missingProduct.join(', ') + '（实际 ' + JSON.stringify(products) + '）');
  ok = false;
} else {
  console.log('[PASS] app.products 同时包含 default 与 sample');
}
const defaultMods = mods
  .filter(m => (m.targets || []).some(t => (t.applyToProducts || []).includes('default')))
  .map(m => m.name).sort();
const expect = [main];
if (JSON.stringify(defaultMods) !== JSON.stringify(expect)) {
  console.log('[FAIL] default product 模块集应为 ' + JSON.stringify(expect) + '，实际 ' + JSON.stringify(defaultMods));
  ok = false;
} else {
  console.log('[PASS] default product 只含 ' + main);
}
for (const m of mods) {
  const ap = (m.targets || []).flatMap(t => t.applyToProducts || []);
  if (ap.length === 0 || m.name === main) continue;
  if (!ap.includes('sample') || ap.includes('default')) {
    console.log('[FAIL] 模块 ' + m.name + ' 的 applyToProducts 应只含 sample，实际 ' + JSON.stringify(ap));
    ok = false;
  }
}
if (ok) console.log('[PASS] 所有非 ' + main + ' 模块均只挂 sample');
process.exit(ok ? 0 : 1);
JS

# 2) 主模块运行期依赖不得含 demo/submodules
PKG="$MAIN_MODULE/oh-package.json5"
if [ ! -f "$PKG" ]; then
  echo "[FAIL] 找不到 $PKG"; fail=1
elif grep -Eq '"(demo_[^"]*|submodules[^"]*)"[[:space:]]*:' "$PKG"; then
  echo "[FAIL] $PKG 出现 demo/submodules 依赖"; fail=1
else
  echo "[PASS] $MAIN_MODULE 无 demo/submodules 依赖"
fi

# 3) 主模块源码不得 import demo / _demos（只扫 .ets/.ts，排除 .md）
if grep -RInE --include='*.ets' --include='*.ts' \
     "(from[[:space:]]+['\"][^'\"]*(_demos|demo_)|import[[:space:]]+['\"][^'\"]*(_demos|demo_))" \
     "$MAIN_MODULE/src" >/dev/null 2>&1; then
  echo "[FAIL] $MAIN_MODULE/src 存在对 _demos/demo_ 的 import"; fail=1
else
  echo "[PASS] $MAIN_MODULE/src 无 demo import"
fi

# 4) demo 目录存在性
for d in "$DEMO_ROOT" "$ARCHIVE_ROOT"; do
  if [ -d "$d" ]; then echo "[PASS] $d 存在"; else echo "[FAIL] 缺少目录 $d"; fail=1; fi
done

# 5) _demos 命名规范：目录 snake_case，入口模块 demo_<slug>，srcPath 位于对应目录
"$NODE_BIN" - "$DEMO_ROOT" <<'JS' || fail=1
const fs = require('fs');
const root = process.argv[2];
const strip = t => t.replace(/\/\/.*$/gm, '').replace(/,(\s*[}\]])/g, '$1');
if (!fs.existsSync(root)) {
  console.log('[FAIL] 找不到 demo 根目录 ' + root);
  process.exit(1);
}
const slugs = fs.readdirSync(root, { withFileTypes: true })
  .filter(d => d.isDirectory())
  .map(d => d.name)
  .filter(n => n !== '_template')
  .sort();
// 没有任何 demo 不算失败：新工程初始态正常
if (slugs.length === 0) {
  console.log('[PASS] ' + root + ' 下暂无 demo（初始态，跳过命名校验）');
  process.exit(0);
}
const cfg = JSON.parse(strip(fs.readFileSync('build-profile.json5', 'utf8')));
const mods = cfg.modules || [];
let ok = true;
for (const slug of slugs) {
  if (!/^[a-z][a-z0-9_]*$/.test(slug)) {
    console.log('[FAIL] demo 目录名 "' + slug + '" 不是 snake_case（小写字母/数字/下划线）');
    ok = false;
    continue;
  }
  const name = 'demo_' + slug;
  const m = mods.find(x => x.name === name);
  if (!m) {
    console.log('[FAIL] 目录 ' + slug + ' 缺少入口模块 ' + name + '（未在 build-profile.json5 登记）');
    ok = false;
    continue;
  }
  const srcPath = (m.srcPath || '').replace(/^\.\//, '');
  const want = root + '/' + slug;
  if (!srcPath.startsWith(want + '/') && srcPath !== want) {
    console.log('[FAIL] 模块 ' + name + ' 的 srcPath 应位于 ' + want + '/，实际 ' + srcPath);
    ok = false;
  }
}
if (ok) console.log('[PASS] _demos 目录与入口模块符合命名规范');
process.exit(ok ? 0 : 1);
JS

echo "== 结果: $([ $fail -eq 0 ] && echo PASS || echo FAIL) =="
exit $fail
