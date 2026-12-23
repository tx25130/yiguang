# 驿光

HarmonyOS Stage 应用示例：`entry` 主模块（product `default` 只含它）+ ArkTS + ArkUI，SDK 与 modelVersion 均为 **26.0.0**。
入口链 `EntryAbility -> pages/Index`：HdsTabs 沉浸悬浮底栏（首页 / 发现 / 时光）。
首页 = 「时间/地点/主题」旅行影像库（3 页 `TitlePageTabs` 与单行横向滚动页签；相册导入复制沙箱、EXIF 地点、
季节/主题分组、SHA-256 去重、多选删除、系统分享、原图预览）；发现页两栏「附近/本城市热门」
（选中图片卡 + 两列推荐网格，有 rawfile 配置时经 `common/DiscoverRemote.ets` 请求百度 Place API 2.0，无配置/失败回退 `common/DiscoverPlaces.ets` 本地数据；详情浮层）；时光页 = 信箱 / 信纸 / 日历 / 收藏
（本机写信、封存与到期阅读，顶栏玻璃胶囊=主题三态循环 + 设置入口）。设置拆两级
`pages/SettingsPage` → `pages/MaterialSettingsPage`，设置首页七个入口：底栏 HDS 4 档、胶囊沉浸样式 5 档、
照片加载动画 2 档、默认打开标题栏 3 档、图片切换动画 5 档、信箱布局 5 档、只读「说明」页。三个页签共用
`components/BlurredTitlePage.ets`（HdsNavigation 渐变模糊顶栏）；首页与时光页用 `components/GlassCapsule.ets`
（原生玻璃胶囊）；发现与时光列表共用 `components/RefreshableList.ets`（Refresh 自定义刷新头，支持异步刷新协议）；
首页与发现页共用 `components/TitlePageTabs.ets`（标题页正文切换）。
（2026-12-21 审查修复后核对，详见 [docs/ai/REVIEW_FIXES_2026-12-21.md](docs/ai/REVIEW_FIXES_2026-12-21.md)）

## 快速开始

```bash
export NODE_HOME=/storage/Users/currentUser/usr/local/node/24.19.0/bin
export DEVECO_SDK_HOME=/storage/Users/currentUser/usr/local/commandline-tools/26.0.0.201/sdk
export HVIGORW=/storage/Users/currentUser/usr/local/commandline-tools/26.0.0.201/hvigor/bin/hvigorw

# 构建
$HVIGORW --mode module -p product=default -p module=entry@default \
  -p buildMode=debug assembleHap --no-daemon

# 安装并启动（先用 devecocli device list 取目标机序列号；多设备时 hdc 命令必须带 -t）
SERIAL=192.168.1.8:37031          # 例：HUAWEI Pura X View，按实际替换
devecocli run --skip-build --module entry --ability EntryAbility --device "$SERIAL"
# 等价的纯 hdc 写法：
# hdc -t "$SERIAL" install -r entry/build/default/outputs/default/entry-default-signed.hap
# hdc -t "$SERIAL" shell aa start -a EntryAbility -b com.tx.yiguang
```

成功判据、测试流程、报错对照表都在 [docs/ai/RUNBOOK.md](docs/ai/RUNBOOK.md)，**以它为准**；本节只是最短路径。
安装启动后的前台核验：`hdc -t "$SERIAL" shell aa dump -l | grep -A6 'com.tx.yiguang:entry'`，应看到 `state #FOREGROUND`。

## 文档入口

| 文件 | 给谁看 | 内容 |
|---|---|---|
| [AGENTS.md](AGENTS.md) | AI / 协作者 | 阅读顺序、改动前门槛、版本锁定、修改规则 |
| [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) | 初学者 / 新人 | 目录与文件用途、组件关系、启动流程（含 Mermaid + Unicode 双图） |
| [四款未来信件应用交互与设计实测](docs/竞品分析/future-letter/FUTURE_LETTER_APPS.md) | 产品 / 设计 / 开发 | Mate 80 Pro 真机体验、动效对比与 16 张截图 |
| [docs/ai/PROJECT_MAP.md](docs/ai/PROJECT_MAP.md) | AI / 新人 | 事实源、入口链、技术栈版本、既有约定、版本决策记录 |
| [docs/ai/RUNBOOK.md](docs/ai/RUNBOOK.md) | 所有人 | 已验证的构建/运行/测试命令、环境自检、报错对照 |
| [docs/ai/SCOPE.md](docs/ai/SCOPE.md) | 产品 / AI | 阶段目标、非目标、硬边界、验收标准 |
| [docs/ai/kickoff-check.md](docs/ai/kickoff-check.md) | 维护者 | 冷启动理解测试的提示词与历史结论 |
| [docs/ai/COMPONENT_INDEX.md](docs/ai/COMPONENT_INDEX.md) | AI / 开发 | 本地示例/组件索引（写码前先查） |
| [docs/ai/DOC_INDEX.md](docs/ai/DOC_INDEX.md) | AI / 开发 | 官方文档索引（版本+生效范围） |
| [docs/ai/DEMO_PLAYBOOK.md](docs/ai/DEMO_PLAYBOOK.md) | AI / 开发 | demo 生成/选择/接入流程 |
| [docs/ai/DEMO_REGISTRY.md](docs/ai/DEMO_REGISTRY.md) | 开发 | demo 台账与状态机 |
| [docs/ai/REVIEW_FIXES_2026-12-21.md](docs/ai/REVIEW_FIXES_2026-12-21.md) | 产品 / 开发 | 本轮审查修复清单、备份路径、验证结果与未决项 |
| [submodules/README.md](submodules/README.md) | AI / 开发 | demo/示例区职责、隔离规则、命名规范 |

## 非产品代码（2026-12-19 核对）

- `submodules/` 下是**参考示例与候选 demo**（只挂 product `sample`，不进 `default` 主包），职责与命名见 [submodules/README.md](submodules/README.md)。
- `submodules/_archive/entry_backup_2026-12-18_03-54-02/` 是 `entry` 的**无 build 备份**（不含 `build/`），不参与构建。
- `submodules/_archive/entry_backup_review_20261221_084525/` 是 2026-12-21 审查修复前的 `entry` 备份（不含 `build/`/`oh_modules/`/.preview），不参与构建与打包。
- `reusable_components/` 是**只读复制的参考快照**（禁止 import、不参与编译），见其 `OVERVIEW.md` / `INDEX.md`。
- `_evidence/` 是评测/协作过程证据归档（非产品代码，不参与构建）；`.atomcode/` 是本机 AI 工具记忆。
- `_collab_eval/` 是**多智能体协作评测沙箱**（`SPEC.md` + `acceptance.py` + `evidence/` + `readonly/_selfcheck` 的 `FormatDuration` 副本），不属于产品代码，不参与构建与打包；其产出 `entry/src/main/ets/common/FormatDuration.ets` 目前**没有被任何源码 import**。不要把它当作主工程功能。

## 三条最容易踩的坑

1. **不要用裸 `hvigorw`**：PATH 里的是软链接，会报 `Couldn't find hvigorw.js`；用上面的 `$HVIGORW` 绝对路径。
2. **不要用 `hvigorw test` 判断测试结果**：它跑本地单元测试，本工程测试在 `entry/src/ohosTest/`，走 RUNBOOK §3 的三步流程。
3. **不要为“修构建”改 SDK / modelVersion / 签名**：26.0.1 在本机工具链不可构建，原因与背景见 PROJECT_MAP §5。

环境变量是本机路径，换机器先跑 RUNBOOK §0.1 自检。仓库当前**未初始化 Git**。
