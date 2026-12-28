# RUNBOOK

> **模板说明**：本文件的价值在于**纪律**，不在于项目内容。
> 铁律：**只写实测过的命令**。没实测的命令要么删掉，要么明确标注「未验证」。
> 一条未验证的命令会让 AI 在报错时反复试错，比不写更糟。
>
> 迁移后必须重新实测 §1 / §2 / §3，把真实结果替换掉所有 `<<VERIFIED_...>>` 占位。

最后核对：<<DATE>>（初始化：从迁移包建立，**命令尚未在新工程实测**）

---

分阶段真机回归见 [DEVICE_TESTING.md](DEVICE_TESTING.md)。先核对本工程的构建参数、设备和测试注册，再使用 `scripts/device-test.sh`。

## 0. 环境前置（每次开新 shell 都要设）

```bash
export NODE_HOME=<<NODE_HOME>>
export DEVECO_SDK_HOME=<<DEVECO_SDK_HOME>>
export HVIGORW=<<HVIGORW>>
```

**为什么必须显式设**（这些是真实踩过的坑，不是理论）：

- 本机默认 `NODE_HOME` 可能指向不存在的目录，不覆盖会直接失败。
- PATH 里的 `hvigorw` 往往是软链接，脚本按软链接所在目录找 `hvigorw.js`，
  会报 `Couldn't find hvigorw.js`。**始终用绝对路径 `$HVIGORW`，不要用裸 `hvigorw`。**
- `DEVECO_SDK_HOME` 必须指向工具链自带的 SDK 目录。

### 0.1 自检（换机器、换 shell、怀疑环境时先跑）

```bash
[ -x "$NODE_HOME/node" ] && echo "node ok" || echo "NODE_HOME 失效"
[ -d "$DEVECO_SDK_HOME/default" ] && echo "sdk ok" || echo "SDK 失效"
[ -x "$HVIGORW" ] && echo "hvigorw ok" || echo "hvigorw 失效"
```

签名材料是否还在（只判断存在，**不输出内容**）：

```bash
for p in $(grep -oE '"(certpath|profile|storeFile)": *"[^"]+"' build-profile.json5 | grep -oE '/[^"]+'); do
  [ -f "$p" ] && echo "ok   $(basename "$p")" || echo "缺失 $p"
done
```

### 0.2 架构隔离自检

```bash
bash scripts/check-isolation.sh   # 期望最后一行：== 结果: PASS ==
```

断言：`default` product 只含 `entry`；非 entry 模块只挂 `sample`；`entry` 无 demo 依赖、无 demo import。

---

## 1. 构建

在项目根目录执行：

```bash
cd <<PROJECT_ROOT>>
$HVIGORW --mode module -p product=default -p module=entry@default \
  -p buildMode=debug assembleHap --no-daemon; echo "exit=$?"
```

成功判据：输出 `BUILD SUCCESSFUL`、`exit=0`，且以下文件**时间戳更新**：

```text
entry/build/default/outputs/default/entry-default-signed.hap
entry/build/default/outputs/default/entry-default-unsigned.hap
```

> **只看「文件存在」不算成功，必须看 `exit=0` 与时间戳。**
> 这条纪律是本工作流可信度的基础：`entry/build/` 里的旧产物不能证明当前源码可重建。

若增量构建退出码为零但沿用旧产物，先用 `"$HVIGORW" --help` 核对工具链支持的选项，再在同一构建命令末尾加 `--no-incremental`，重新检查签名与未签名 HAP 的时间戳。设备脚本的构建阶段使用此选项。

### 1.1 首次实测记录（迁移后填写）

```text
实测时间：<<VERIFIED_TIME>>
结果：<<VERIFIED_RESULT>>
耗时：<<VERIFIED_DURATION>>
```

### 1.2 构建发布 App Pack（`.app`，用于上架/分发）

`.app` 是工程级任务，必须用 `--mode project`（用 `--mode module` 会报 `assembleApp was not found`）：

```bash
$HVIGORW --mode project -p product=default -p buildMode=release assembleApp --no-daemon; echo "exit=$?"
```

成功判据：`BUILD SUCCESSFUL`、`exit=0`，且以下产物时间戳更新：

```text
build/outputs/default/<工程名>-default-signed.app
build/outputs/default/<工程名>-default-unsigned.app
```

- **签名区分**：`buildMode=release` 不等于自动使用发布证书。上架 AGC 前必须确认 `build-profile.json5` 当前签名指向发布证书/发布 Profile；仍用调试签名时只能本地验证，不可上传 AGC。
- 若平时配置的是调试签名，构建 `.app` 前临时切到发布签名，构建完成**立刻恢复**原 `build-profile.json5`；不要把签名材料或改后的配置提交仓库。
- 产物 `pack.info` 可核对 `bundleName` / `versionName` / `versionCode`。
- 该命令首次在真实新工程执行后，在下方追加实测记录（时间/结果/耗时/签名类型）。

```text
实测时间：<<VERIFIED_TIME>>
结果：<<VERIFIED_RESULT>>
签名：发布证书 + 发布 Profile（或注明调试签名仅本地验证）
耗时：<<VERIFIED_DURATION>>
```

---

### 1.3 归档与推送前核对

1. 从 `AppScope/app.json5` 读取 versionName 和 versionCode，核对本次签名产物的 `pack.info`。先定位上一份实际归档包，记录版本、字节数与 SHA-256。
2. 目标为 `upload/<应用代号>-release-signed-v<versionName>.app`。保留历史版本。同名时先核对摘要，相同则复用，内容不同则保留原件并确认归档方式。
3. 复制后核对源与目标文件的字节数和 SHA-256。每次新增或更新包，在 `upload/UPDATE_NOTES.md` 顶部添加记录。首包注明基线，后续比较实际前一包，包括同版本重构建。仅记录相对路径与脱敏结果。

```text
## v<versionName>（versionCode <值>，相对 <上一包版本或首包>）
文件与构建时间 | 上一包与本包字节数 | 增减字节 | SHA-256
新增 / 修改 / 修复
权限与能力变化
```

涉及界面或版本时，推送前同步 `preview_image/` 与 `README.md`。按目标设备核对版本、页面、横竖屏、文件尺寸与引用路径。记录各设备实际验证范围。

## 2. 安装、启动、验证

### 2.1 选设备

```bash
hdc list targets                      # 列出所有已连接设备的序列号
devecocli device list                 # 带型号信息
```

> **多设备时每条 hdc 命令都必须带 `-t <serial>`**，否则可能装错设备。
> 这是真实踩过的坑（本机同时连着手机与 2in1 设备）。

```bash
export SERIAL='<<DEVICE_SERIAL>>'              # 按 hdc list targets 实际输出替换
```

### 2.2 安装并启动

```bash
devecocli run --skip-build --module entry --ability <<ABILITY_NAME>> --device "$SERIAL"
```

等价的纯 hdc 写法：

```bash
hdc -t "$SERIAL" install -r entry/build/default/outputs/default/entry-default-signed.hap
hdc -t "$SERIAL" shell aa start -a <<ABILITY_NAME>> -b <<APP_BUNDLE_NAME>>
```

### 2.3 核对前台（必做）

```bash
hdc -t "$SERIAL" shell aa dump -l | grep -A6 '<<APP_BUNDLE_NAME>>:entry'
```

成功判据：`App installed successfully`、`start ability successfully`，
且 `aa dump -l` 中该 Ability 显示 **`state #FOREGROUND`**。

### 2.4 截图取证（可选）

```bash
hdc -t "$SERIAL" shell snapshot_display -f /data/local/tmp/dev.jpeg
hdc -t "$SERIAL" file recv /data/local/tmp/dev.jpeg /tmp/dev.jpeg
```

### 2.5 首次实测记录（迁移后填写）

```text
实测时间：<<VERIFIED_TIME>>
设备：<<DEVICE_MODEL>>  serial=<<DEVICE_SERIAL>>
结果：<<VERIFIED_RESULT>>
```

### 2.6 签名切换、数据备份与发布包限制（实测踩坑）

- 更换签名证书/Profile 后，对设备上旧签名应用执行 `install -r` 可能报
  `9568332 install sign info inconsistent`；`bm uninstall -k`（保留数据卸载）通常仍装不上新签名包。
- 需要保留应用数据时：先把设备上的应用数据 `tar` 全量备份出来（preferences 与 `files/` 等沙箱文件，具体路径按设备与
  应用实际目录确认）→ 完整卸载旧包 → 安装新签名 HAP → 启动一次 → `force-stop` 确认进程退出后再恢复 preferences、
  恢复应用文件 → 重启核对数据完整。
- 发布证书签名的 `.app`/HAP **不能直接** `hdc install` 到真机，会报 `9568322 not trusted app source`；
  真机调试使用含目标设备 UDID 的调试 Profile（调试证书）签名的包，发布包上传 AGC 后走测试/分发。
- 设备重新连接若 `hdc list targets` 为空，可先 `hdc tconn <设备地址>` 再重试安装/启动。

---

## 3. 测试（ohosTest 三步流程）

本工程测试源码在 `entry/src/ohosTest`，**不在** `entry/src/test`。因此：

- `$HVIGORW test` 跑的是本地单元测试，会去找 `entry/src/test/List.test`；
  本工程没有该目录，必报 `Could not resolve "../../../src/test/List.test"`。
  **不要用这条命令判断测试是否通过。**
- 正确流程是三步：构建测试 HAP → 安装 → `aa test`。

```bash
# 1. 构建测试 HAP
$HVIGORW --mode module -p product=default -p module=entry@ohosTest \
  -p buildMode=debug assembleHap
# 产物：entry/build/default/outputs/ohosTest/entry-ohosTest-signed.hap

# 2. 安装测试 HAP（要求主包已安装）
hdc -t "$SERIAL" install -r entry/build/default/outputs/ohosTest/entry-ohosTest-signed.hap

# 3. 运行用例
hdc -t "$SERIAL" shell aa test -b <<APP_BUNDLE_NAME>> -m entry_test \
  -s unittest OpenHarmonyTestRunner -s class <<TEST_SUITE>> -w 60
```

成功判据：`Tests run: N, Failure: 0, Error: 0, Pass: N`，N 大于 0，且 `TestFinished-ResultCode: 0`。

> `-s class` 对应 `describe('<<TEST_SUITE>>')` 的套件名。
> **新增套件时必须同步在 `entry/src/ohosTest/ets/test/List.test.ets` 注册**，并在此处追加命令。

### 3.1 首次实测记录（迁移后填写）

```text
实测时间：<<VERIFIED_TIME>>
套件：<<TEST_SUITE>>
结果：Tests run: <<N>>, Failure: 0, Error: 0, Pass: <<N>>
```

---

### 3.2 功能回归（按目标工程能力选用）

- 启动与导航覆盖首次、再次、前台接收和二级页返回。核对实际选中态和正文。
- 数据导入覆盖重复来源、旧索引、部分恢复及失败回滚。先保存测试基线，恢复后核对文件和设置。
- 日期相关功能覆盖本地零点、全天、跨日和已经结束的记录。核对列表、缓存与桌面卡片。
- 交互覆盖滚动后命中、切换多选、长文光标、键盘收起和弹窗样式。记录触发前后截图和控件树。

## 4. 报错对照表

> **只登记真实遇到过的报错**。每条必须包含：现象 → 原因 → 处理。
> 泛泛而谈的「检查配置」没有价值；要写具体到能照做的处理动作。

| 现象 | 原因 | 处理 |
|---|---|---|
| `00303028 Unsupported modelVersion <<BLOCKED_SDK_VERSION>>` | 工具链版本表最高为 <<SDK_VERSION>> | 项目统一用 <<SDK_VERSION>>；**不要反过来改工具链文件** |
| `00303312 Cannot find the corresponding SDK version` | 指向了 SDK 里没有的版本目录 | 用 <<SDK_VERSION>> 的 SDK，或安装对应工具链的 DevEco |
| `EACCES: permission denied, scandir '/'`（CompileArkTS） | `strictMode.caseSensitiveCheck=true` 会扫描文件系统根目录，本环境无权读取 | 项目设为 `false`；如要改回 `true`，必须先在可读根目录的环境验证 |
| `NODE_HOME is set to an invalid directory` | 环境变量指向不存在的目录 | 按 §0 覆盖 |
| `Couldn't find hvigorw.js` | 用了 PATH 里的软链接 `hvigorw` | 用绝对路径 `$HVIGORW` |
| `modelVersion ... is X, and ... oh-package.json5 is Y` | 两处版本必须一致 | 同时改 `hvigor/hvigor-config.json5` 与 `oh-package.json5` |
| `Could not resolve "../../../src/test/List.test"`（UnitTestArkTS） | 用 `$HVIGORW test` 跑了本地单元测试，工程只有 ohosTest | 按 §3 三步流程跑 ohosTest |
| `hdc install` / `aa start` 行为异常、装错设备 | 本机连着多台设备，hdc 未指定目标 | 所有 hdc 命令加 `-t <serial>` |
| `aa start` / `aa test` 报 `10106102` 且提示 screen is locked | 设备处于锁屏密码界面，开发者模式无法自动解锁 | 先 `power-shell wakeup` + 上滑；仍在密码界面则**请用户手动解锁**，不要猜密码或重启设备 |
| `11211116 Invalid resource name 'xxx'` | 资源目录内文件名含非 ASCII 字符，restool 只允许 `[a-zA-Z0-9_]` | 移到 `rawfile/`（会打包进 HAP，注意体积）或改 ASCII 名 |
| 终端打印 `Ensure the project source is trusted before proceeding.` | devecocli 首次信任提示，**不是错误** | 可忽略 |
| `00306054 Task ['assembleApp'] was not found` | 用 `--mode module`（或模块任务）调用了工程级的 `assembleApp` | 改用 `--mode project` 执行（见 §1.2） |
| `9568332 install sign info inconsistent` | 更换签名证书/Profile 后，新包与设备上已装旧应用的签名信息不一致；`bm uninstall -k` 通常无效 | 按 §2.6 备份应用数据 → 完整卸载 → 安装新包 → 恢复数据；或改回与设备上应用一致的签名 |
| `9568322 not trusted app source` | 发布证书签名的 `.app`/HAP 不能通过 `hdc install` 直接装到真机 | 真机调试改用调试证书 + 含目标设备 UDID 的调试 Profile；发布包上传 AGC 走测试/分发 |
| 华为账号登录报 `1001502003` | 签名/AGC 配置不一致：Profile `app-identifier` 与 AGC APP ID 不同、`metadata.client_id` 填错（应为 AGC 应用 Client ID，不是 APP ID/项目 Client ID），或证书公钥指纹未在 AGC 配置/生效 | 逐项核对 `module.json5` 的 `client_id`、`build-profile.json5` 当前 Profile 与 AGC 应用 APP ID/公钥指纹；用 hilog 关键字 `CheckIdentityAppId`、`check certFinger`、`appIdtf` vs `auth:appId` 定位；改完签名/指纹后重装复测；不要用错误 `client_id` 探针反复试 |
| <<YOUR_ERROR>> | <<CAUSE>> | <<FIX>> |

---

## 5. 设备信息

| 项 | 值 |
|---|---|
| 主调试目标 | <<DEVICE_MODEL>> |
| 序列号（会变，每次重新查） | <<DEVICE_SERIAL>> |
| 系统版本 | <<OS_VERSION>> |
| 包名 | <<APP_BUNDLE_NAME>> |

> 序列号若是局域网地址，**每次会话都可能变化**，务必用 `hdc list targets` 重新取，不要硬编码旧值。

---

## 6. 更早的核对记录

> 最新条目在最上面。格式与 PROJECT_MAP §7 一致。
> 只追加，不删除——历史条目是「为什么现在是这样」的唯一证据。

<<PASTE_RECORDS_HERE>>
