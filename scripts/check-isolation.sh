#!/usr/bin/env bash
# 架构隔离自检：防止 demo 被误打包进主应用、防止 entry 反向依赖 demo。
# 用法: bash scripts/check-isolation.sh
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

NODE_BIN="$(command -v node || true)"
if [ -z "$NODE_BIN" ] && [ -n "${NODE_HOME:-}" ] && [ -x "$NODE_HOME/node" ]; then
  NODE_BIN="$NODE_HOME/node"
fi
if [ -z "$NODE_BIN" ]; then
  echo "[FAIL] 找不到 node；请先 export NODE_HOME=/storage/Users/currentUser/usr/local/node/24.19.0/bin"
  exit 2
fi

fail=0
echo "== 隔离自检 =="

# 1) default product 只含 entry；非 entry 模块必须只挂 sample
"$NODE_BIN" - <<'JS' || fail=1
const fs = require('fs');
const strip = t => t.replace(/\/\/.*$/gm, '').replace(/,(\s*[}\]])/g, '$1');
const cfg = JSON.parse(strip(fs.readFileSync('build-profile.json5', 'utf8')));
const mods = cfg.modules || [];
const defaultMods = mods
  .filter(m => (m.targets || []).some(t => (t.applyToProducts || []).includes('default')))
  .map(m => m.name).sort();
const expect = ['entry'];
let ok = true;
if (JSON.stringify(defaultMods) !== JSON.stringify(expect)) {
  console.log('[FAIL] default product 模块集应为 ' + JSON.stringify(expect) + '，实际 ' + JSON.stringify(defaultMods));
  ok = false;
} else {
  console.log('[PASS] default product 只含 entry');
}
for (const m of mods) {
  const ap = (m.targets || []).flatMap(t => t.applyToProducts || []);
  if (ap.length === 0 || m.name === 'entry') continue;
  if (!ap.includes('sample') || ap.includes('default')) {
    console.log('[FAIL] 模块 ' + m.name + ' 的 applyToProducts 应只含 sample，实际 ' + JSON.stringify(ap));
    ok = false;
  }
}
if (ok) console.log('[PASS] 所有非 entry 模块均只挂 sample');
process.exit(ok ? 0 : 1);
JS

# 2) entry 运行期依赖不得含 demo/submodules
if grep -Eq '"(demo_[^"]*|submodules[^"]*)"[[:space:]]*:' entry/oh-package.json5; then
  echo "[FAIL] entry/oh-package.json5 出现 demo/submodules 依赖"; fail=1
else
  echo "[PASS] entry 无 demo/submodules 依赖"
fi

# 3) entry 源码不得 import demo / _demos（只扫 .ets/.ts 源码，排除 .md 说明）
if grep -RInE --include='*.ets' --include='*.ts' "(from[[:space:]]+['\"][^'\"]*(_demos|demo_)|import[[:space:]]+['\"][^'\"]*(_demos|demo_))" entry/src >/dev/null 2>&1; then
  echo "[FAIL] entry/src 存在对 _demos/demo_ 的 import"; fail=1
else
  echo "[PASS] entry/src 无 demo import"
fi

# 4) demo 目录存在性
for d in submodules/_demos submodules/_archive; do
  if [ -d "$d" ]; then echo "[PASS] $d 存在"; else echo "[FAIL] 缺少目录 $d"; fail=1; fi
done

# 5) _demos 命名规范（基准示例 top_tab_motion）：目录 snake_case，入口模块 demo_<slug>
"$NODE_BIN" - <<'JS' || fail=1
const fs = require('fs');
const strip = t => t.replace(/\/\/.*$/gm, '').replace(/,(\s*[}\]])/g, '$1');
const root = 'submodules/_demos';
const slugs = fs.readdirSync(root, { withFileTypes: true })
  .filter(d => d.isDirectory())
  .map(d => d.name)
  .filter(n => n !== '_template')
  .sort();
if (slugs.length === 0) {
  console.log('[FAIL] ' + root + ' 下没有任何 demo');
  process.exit(1);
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
  if (!srcPath.startsWith(root + '/' + slug + '/') && srcPath !== root + '/' + slug) {
    console.log('[FAIL] 模块 ' + name + ' 的 srcPath 应位于 ' + root + '/' + slug + '/，实际 ' + srcPath);
    ok = false;
  }
}
if (ok) console.log('[PASS] _demos 目录与入口模块符合 top_tab_motion 命名规范');
process.exit(ok ? 0 : 1);
JS

echo "== 结果: $([ $fail -eq 0 ] && echo PASS || echo FAIL) =="
exit $fail
