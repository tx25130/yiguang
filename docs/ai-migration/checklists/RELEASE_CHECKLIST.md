# 发布 / 上架前检查清单（Release Checklist）

> **用途**：新工程在打包上架 AppGallery Connect（或公开 GitHub Release）前逐项核对。
> 本清单来自源工程 `MyApplication20261215` 2026-12-23/24 的实测与上架准备经验。
> **本清单是迁移包文档，不会由 `install.sh` 安装进新工程**；可按需把适用条目摘进新工程的 `SCOPE.md` / `RUNBOOK.md`。

---

## 1. 版本与仓库状态

- [ ] `AppScope/app.json5` 的 `bundleName`、`versionName`、`versionCode` 已确认；**未要求升版本时不要擅自修改**
- [ ] 版本号在 `pack.info` / 构建产物中一致
- [ ] 工作树干净；重新执行构建（`exit=0`、产物时间戳更新），不只依赖旧产物
- [ ] `bash scripts/check-isolation.sh` 输出 `== 结果: PASS ==`
- [ ] 已跑 `docs/ai/RUNBOOK.md` 的构建/安装/测试验证（或有明确未验证说明）

## 2. 公开仓库卫生（强制）

公开 GitHub 仓库时，以下内容不得提交：

- `build-profile.json5`（含本机签名配置/路径）
- 签名材料：`*.p12`、`*.p7b`、`*.cer`、`*.csr`
- `local.properties`（SDK/本机路径/API Key）
- `docs/ai/`、`docs/assets/`、备份/证据/评测目录（按团队选择留在本地）
- `oh_modules/`、`**/build/`、`.hvigor/`、IDE 配置
- `upload/*.app`、`upload/*.hap` 等大包（**保留** `upload/icon.png` 等小素材可单独提交）

推荐 `.gitignore` 关键片段：

```gitignore
/build
**/build
/oh_modules
**/oh_modules
/.hvigor
local.properties
/build-profile.json5
/docs/ai
/docs/assets
/upload/*.app
/upload/*.hap
*.p12
*.p7b
*.cer
*.csr
```

推荐 `.gitattributes` 把二进制文件标记为 `binary`，避免行尾转换：

```gitattributes
*.png binary
*.jpg binary
*.jpeg binary
*.webp binary
*.gif binary
*.zip binary
*.app binary
*.hap binary
*.p12 binary
*.p7b binary
*.cer binary
```

- [ ] 提供 `build-profile.example.json5`（不含签名段）供克隆后 `cp build-profile.example.json5 build-profile.json5` 再在 DevEco 配置签名
- [ ] `git status --ignored` / `git ls-files` 确认没有误提交签名材料或本机配置

## 3. 构建发布 App Pack（`.app`）

环境变量按本机实际路径设置（见新工程 `docs/ai/RUNBOOK.md` §0）。

```bash
# 工程级任务，必须 --mode project（--mode module 会报 assembleApp was not found）
$HVIGORW --mode project -p product=default -p buildMode=release assembleApp --no-daemon; echo "exit=$?"
```

- [ ] 输出 `BUILD SUCCESSFUL`、`exit=0`
- [ ] `build/outputs/default/<工程名>-default-signed.app` 时间戳更新
- [ ] 签名配置确认：
  - 临时把 `build-profile.json5` 的签名材料切到**发布证书 + 发布 Profile**（构建前备份原文件）
  - `buildMode=release` 不会自动改用发布签名；仍用调试签名时只能本地验证，不可上传 AGC
  - 核对 `pack.info` 的包名、版本、设备类型
- [ ] 构建完成后**恢复** `build-profile.json5` 为原调试配置；不要把临时配置/签名材料提交仓库
- [ ] 将发布 `.app` 复制到本地 `upload/`（已被 gitignore）并记录大小、时间、SHA-256 以便上传/复核

## 4. 真机调试包 vs 发布包

- [ ] 真机调试使用**调试证书 + 含目标设备 UDID 的调试 Profile** 签名的 debug HAP
- [ ] 发布证书签名的 `.app`/HAP **不能**直接 `hdc install`（会报 `9568322 not trusted app source`）；发布包通过 AGC 测试/分发
- [ ] 更换签名证书后若 `install -r` 报 `9568332 install sign info inconsistent`：先备份应用数据（`tar`），完整卸载再安装新包，`force-stop` 后恢复 preferences 与沙箱文件（详见 `docs/ai/RUNBOOK.md` §2.6）
- [ ] 若用华为账号登录：当前签名 Profile 的 `app-identifier` = AGC 应用 APP ID；`module.json5` 的 `metadata.client_id` = AGC 应用 Client ID；证书公钥指纹已在 AGC 配置并生效（否则报 `1001502003`）

## 5. 上架素材规格（AGC）

### 5.1 应用图标

- [ ] 分层图标前景/背景统一 **1024×1024**：
  - 背景 PNG 为不透明 RGB（无透明像素）
  - 前景 PNG 为 RGBA 透明（四角透明）
  - `AppScope/resources/base/media/` 与 `entry/src/main/resources/base/media/` 两处逐字节一致
  - `layered_image.json` 引用 `background` / `foreground`，软件包图标保持 `$media:layered_image`
- [ ] `startIcon.png`（启动页图标）替换为当前品牌图，不再使用模板默认四格占位图
- [ ] AGC 应用信息上传图标单独产出 **216×216 RGBA PNG**（或 1024×1024；PNG ≤3MB），与包内图标风格一致，不参与打包

### 5.2 应用预览截图

- [ ] 最低尺寸 **1080×1920px**（**宽高比 9:16**，竖屏）
- [ ] 格式：PNG / JPG / JPEG（每张 ≤5MB）或 WEBP（每张 ≤200KB）
- [ ] 处理时等比缩放 + 用截图边缘背景色补齐左右，**不要裁掉顶部页签和底部导航**
- [ ] 文件名保持稳定，避免 README/AGC 页面引用失效
- [ ] 截图内容为最终版本页面，避免旧版残留

## 6. 隐私政策与合规（发布前必填）

- [ ] 隐私政策正文与实际权限一致（核对 `module.json5` `requestPermissions`，例如相册媒体位置、定位、握持手势、网络等）
- [ ] 第三方服务清单与实际接入一致（例如华为账号服务 Account Kit、可选地点/地图服务），并注明各自隐私政策
- [ ] 替换全部占位符：`[开发者/运营主体名称]`、`[联系邮箱]`、`[联系地址]`、`[更新日期]`、`[生效日期]`
- [ ] 由运营主体/法务确认后发布到可公开访问的 HTTPS 页面，并填写到 AGC
- [ ] 本清单不构成法律意见，仅为工程侧核对项

## 7. 发布记录（追加到新工程 `docs/ai/RUNBOOK.md` / `PROJECT_MAP.md`）

```text
最后核对：<YYYY-MM-DD>（**发布 <versionName>/<versionCode>**：发布签名 .app 构建 exit=0，
artifact=<路径> size=<bytes> sha256=<...>；AGC 图标 <路径>；预览截图 <数量> 张；
已验证项=<...>；未验证项=<...>。）
```
