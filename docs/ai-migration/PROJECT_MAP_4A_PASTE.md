# §4A 片段：跨项目通用约定（可直接粘贴）

> 2026-12-28 核对，共 52 条，含末尾两条历史记录。§4A.15–17 为 v1.2.0 新增。
> `pages/`、`common/`、`components/`、`entryability/` 和 `entryformability/` 路径相对源工程 `entry/src/main/ets/`，测试文件相对 `entry/src/ohosTest/ets/test/`。
> 源工程工作区为 1.3.4，最新归档为 1.3.4（相对 1.3.3）。表中“源码”表示静态核对，“历史实测”指源工程已有记录。
>
> 请按需选入新工程 `docs/ai/PROJECT_MAP.md` §4A。逐条替换为新工程真实证据，注明验证设备与结果。尚未落地的做法记入 §4B 或标注待验证。避免批量替换工程中已有的证据路径。

---

## 4A.6 ArkUI 触摸与手势（源工程实机验证）

> 这一组是本项目踩过最多次的坑，**新工程几乎必然重遇**。

| 约定 | 源工程证据 | 验证程度 |
|---|---|---|
| `List` 内建滚动会抢消费触摸流：在 `List` 上绑 `priorityGesture(PanGesture)` **完全不触发**（`onTouch` 流可达但 Pan 识别不到）。滑动类交互必须用 `List.onTouch` 事件流自实现：Down 记起点 → Move 超阈值锁方向 → Up 未达阈值视为点按 | `pages/HomePage.ets` `slideStartX/slideStartY` + `SLIDE_SELECT_THRESHOLD` 逻辑 | 实机诊断确认 |
| `bindContentCover` 覆盖层内的 `Swiper` 内建横滑收不到触摸（`onChange` 零触发，与 List 抢触摸流同因）；滑动切图要用顶层 `onTouch` 实现 | `components/PhotoPreview.ets` 预览滑动逻辑 | 实机确认 |
| 子组件自身有 `onClick` 会拦截触摸，导致父级 `List.onTouch` 收不到；需要时对该子组件 `hitTestBehavior(HitTestMode.None)` 全让出命中 | `components/PhotoCard.ets`、`pages/HomePage.ets` | 实机确认 |
| 滚动或插入分组后，旧布局坐标可能失效。按分组生成控件 ID，命中时用 `getRectangleById` 取当前窗口矩形，统一单位后排除间隔与越界位置。回归覆盖滚动后边角、间距和新增分组 | `pages/HomePage.ets` 的 `gridDomId`、`hitPhotoAt` | 源码与历史实测 |
| `uitest` 注入手势（`swipe`/`doubleClick`）本机会间歇性失效，连已验证有效的操作也可能无响应；验证时多试几次或重启应用，**勿据此误判功能缺陷** | RUNBOOK 多处记录 | 实机反复遇到 |

---

## 4A.7 状态与 `@Builder`

| 约定 | 源工程证据 | 验证程度 |
|---|---|---|
| 源工程预览子组件内部对 `this.isShow` 使用 `$$` 曾触发 `ReferenceError`。将 `bindContentCover` / `bindSheet` 放在状态持有方，由调用页面绑定显示状态 | `pages/HomePage.ets`、`pages/MinePage.ets` | 实机 jscrash 归因 |
| `@Builder` 实参**按值传递**，把状态当参数传入后，状态变化不会刷新该 Builder。交给 `@Builder` 的只放静态参数（如 `kind`/`width`），图标与文案在构建函数内按当前状态**现取** | `pages/MinePage.ets` | 实机确认 |

---

## 4A.8 沉浸材质（ImmersiveMaterial）

| 约定 | 源工程证据 | 验证程度 |
|---|---|---|
| 原生沉浸材质（`uiMaterial.ImmersiveMaterial` + `.systemMaterial`）**挂在普通 `Button` 上不渲染**（实机显示透明）。必须放在 `Navigation` title 作用域内才生效；需要胶囊材质时用专门的胶囊组件承载，勿直接给 `Button` 挂 `systemMaterial` | `components/GlassCapsule.ets`（`.systemMaterial(this.capsuleMaterial())`，位于 Navigation title 作用域） | 实机确认 |
| 横滚行内的胶囊应预留明确宽度，防止标题栈被压到零宽。当前 `autoWidth` 使用调用方估算的 `autoCapsuleWidth`，容器与按钮共享 `capsuleWidthValue()`。换字号后复核边距 | `components/GlassCapsule.ets` | 源码与历史实测 |
| 频繁刷新的胶囊和面板按档位缓存材质，档位改变时重建。共享工厂给可点击胶囊开启交互，面板传 `interactive=false`，减少整块面板跟随触摸形变 | `common/ImmersiveMaterial.ets`、`components/GlassCapsule.ets`、`pages/MinePage.ets` 的 `sheetMaterial` | 源码，抖动现象有历史实测 |
| 内容宽度上限用 `constraintSize({ maxWidth: … })`。胶囊固定宽度走 `width()`，分别检查竖屏和宽窗口下的对齐 | `pages/HomePage.ets`、`components/GlassCapsule.ets` | 源码 |

---

## 4A.9 资源与构建

| 约定 | 源工程证据 | 验证程度 |
|---|---|---|
| `strictMode.caseSensitiveCheck: true` 会扫描文件系统根目录，受限环境报 `EACCES: permission denied, scandir '/'`（CompileArkTS 阶段） | `build-profile.json5`（设为 `false`） | 实机遇到 |
| `modelVersion` 必须在 `hvigor/hvigor-config.json5` 与 `oh-package.json5`（根）**两处一致**，否则构建报版本冲突 | 两文件第 2 行 | 实测 |
| PATH 里的 `hvigorw` 常是软链接，脚本按软链接目录找 `hvigorw.js` 会报 `Couldn't find hvigorw.js`；**必须用绝对路径** | RUNBOOK §0 | 实测 |
| 资源目录（`base/media` 等）内文件名只允许 `[a-zA-Z0-9_]`，非 ASCII 报 `11211116 Invalid resource name`；且 `base/media` 下**每个文件都会被登记**，未被 `$media` 引用也不例外 | RUNBOOK §4 报错对照表 | 实测（2026-12-22） |
| `rawfile/` 不做资源名校验，但内容会**打包进 HAP**（注意体积） | RUNBOOK §4 | 实测 |
| `hvigorw test` 跑的是 `entry/src/test`；若工程只有 `ohosTest`，会报 `Could not resolve ".../src/test/List.test"`。测试要用「构建测试 HAP → 安装 → `aa test`」三步 | RUNBOOK §3 | 实测 |

---

## 4A.10 设备与调试

| 约定 | 源工程证据 | 验证程度 |
|---|---|---|
| 设备锁屏时 `aa start` / `aa test` 报 `10106102`（screen is locked）；开发者模式无法自动解锁。先 `power-shell wakeup` + 上滑，仍停在密码界面则**请用户手动解锁**，不要猜密码或重启设备 | RUNBOOK §3、§4 | 实测 |
| 改写设备 `preferences` 前必须 `aa force-stop <bundle>`（注意不带 `-b`）并确认进程退出，否则旧进程内存缓存继续生效、新文件不加载；恢复时同样先停进程再 `file send` | 源工程 RUNBOOK 数据恢复记录 | 实测 |
| 多设备连接时每条 `hdc` 命令都要 `-t <serial>`，否则可能装错设备 | RUNBOOK §2 | 实测 |
| 设备序列号若是局域网地址，**每次连接都可能变化**，必须用 `hdc list targets` 现取，不要硬编码旧值 | RUNBOOK §5 | 实测 |
| 更换签名证书/Profile 后 `install -r` 报 `9568332 install sign info inconsistent`；`bm uninstall -k` 保留数据仍装不上；先 tar 备份应用数据 → 完整卸载 → 重装 → `force-stop` 后恢复 preferences 与沙箱文件 | RUNBOOK §2.6、§4 | 实机验证（2026-12-23） |
| 发布证书签名的 `.app`/HAP 不能用 `hdc install` 直接装真机（`9568322 not trusted app source`）；真机调试须用调试证书 + 含设备 UDID 的调试 Profile，发布包走 AGC 测试/分发 | RUNBOOK §2.6、§4 | 实测 |

---

## 4A.11 动效、转场与交互基线

| 约定 | 源工程证据 | 验证程度 |
|---|---|---|
| **不要给全部页面/底栏统一叠加自定义 opacity 淡入淡出转场**：整页 `pageTransition` + 底栏自定义淡入淡出后实机性能明显变差，已整体回退恢复系统默认转场；动效只做在需要的局部组件上 | 源工程 `ec6d723` 回退记录、`pages/Index.ets`、`pages/HomePage.ets` | 历史实测 |
| 全屏/详情覆盖层默认使用系统模态转场（`ModalTransition.DEFAULT`），不要随意设为 `ModalTransition.NONE`；关闭走 `onWillDismiss`/系统返回手势 | `pages/MinePage.ets` 的 `letterScreen` | 实机验证 |
| 全屏图片预览等淡入淡出转场：按物理屏幕对角线设最短时长 `<8.5"` 200ms / `8.5–12"` 250ms / `>=12"` 300ms；要保证时长用可计时的 `Curve.EaseOut`，弹簧曲线会忽略 `duration`、无法保证最短时长 | `common/TransitionTiming.ets`、`pages/HomePage.ets`、`pages/MinePage.ets` | 代码保证 + 实机安装 |
| 源工程顶部胶囊按每个按钮 **40×40vp** 计算，单、双、三按钮分别为 40、80、120vp 宽。复核最右侧图标中心与触摸区域。双击间隔控制在 **70–400ms**（源工程实机采用 350ms；450ms 超出规范） | `pages/Index.ets`、`pages/HomePage.ets`、`pages/MinePage.ets`、`pages/MineTabPage.ets` | 源码和上传记录 |
| 列表/横向滚动区边界回弹统一显式 `.edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })`（纵向主列表、面板 Scroll、横向胶囊/页签均可配置） | `components/RefreshableList.ets`、`pages/HomePage.ets`、`pages/MinePage.ets` | 实机 + 代码 |
| 透明底、0 内边距的 `TextInput`/`TextArea` 仍受默认圆角裁切首行文字，需要显式 `.borderRadius(0)` | `pages/MinePage.ets` 的写信页标题/正文输入 | 实机复现修复 |
| 图片预览首尾边界可做跟手阻尼位移（约 48vp 上限）+ 松手弹簧回位；中间切图/轻点关闭/双指缩放逻辑保持不变 | `components/PhotoPreview.ets` | 实机安装，手感由用户测试 |

---

## 4A.12 UI Design Kit 实测注意

| 约定 | 源工程证据 | 验证程度 |
|---|---|---|
| `HdsListItemCard` 的 `cardPrefixMargin`/`cardSuffixMargin` 控制卡片距屏幕左右边缘的边距，**不是**卡片内文字缩进；卡片内容自带约 16vp 左右内边距，与自定义 Row 卡片对齐前先 `dumpLayout` 量测，勿盲目改 | `pages/MineTabPage.ets`、`pages/SettingsPage.ets` | 实机 dumpLayout |

---

## 4A.13 华为账号登录（Account Kit，源工程实机验证）

| 约定 | 源工程证据 | 验证程度 |
|---|---|---|
| 登录报 `1001502003` 多由签名/AGC 配置不一致导致，不是登录代码必错：① 当前签名 Profile 的 `app-identifier` 必须等于 AGC 应用 APP ID；② `entry/src/main/module.json5` 的 `metadata.client_id` 填 **AGC 应用 Client ID**（不是 APP ID/项目 Client ID，相同可省略）；③ 该证书公钥指纹必须在 AGC 配置并已生效；用 hilog 关键字 `CheckIdentityAppId` / `check certFinger` / `appIdtf` vs `auth:appId` 定位 | 源工程 RUNBOOK 记录（2026-12-23） | 实机登录/退出/重启保持全部通过 |
| 调试登录用手动调试签名（debug 类型证书 + 含目标设备 UDID 的调试 Profile + 对应 `.p12`）；release Profile 无设备、不能用于真机调试；登录数据只保存本地 UnionID/OpenID/昵称/头像与登录标记，不保存 authCode/idToken | `entry/src/main/ets/common/UserAccount.ets`、源工程 RUNBOOK 记录 | 实机验证 |

---

## 4A.14 应用图标、上架素材与发布（源工程实机/规范验证）

| 约定 | 源工程证据 | 验证程度 |
|---|---|---|
| 分层图标前景/背景统一 **1024×1024**：背景 RGB 无透明像素、前景 RGBA 透明；`AppScope/resources/base/media/` 与 `entry/src/main/resources/base/media/` 两处逐字节一致；`startIcon.png` 用品牌图替换模板默认图，不再用四格占位 | `AppScope/resources/base/media/`、`entry/src/main/resources/base/media/` | 实机安装 + 规范检查 |
| AGC 应用信息上传图标单独产出 **216×216 RGBA PNG**（或 1024×1024，PNG≤3MB），与包内分层图标一致；`upload/icon.png` 不参与打包 | `upload/icon.png` | AGC 规范 + 尺寸校验 |
| 推送界面或版本变化前更新分设备预览与 README 引用。源工程手机 1080×1920，平板与 PC 为 1920×1080。保留完整顶部页签和底部导航 | `preview_image/`、`README.md`、`AGENTS.md` | 工程规则与资源 |
| 发布 `.app` 为工程级任务，必须 `--mode project` 执行 `assembleApp`；`buildMode=release` 不自动等于发布签名，上架前确认签名指向发布证书/Profile 且构建后恢复 `build-profile.json5` | `build-profile.example.json5`、源工程 RUNBOOK §1.2 | 实测 |
| 公开仓库卫生：`build-profile.json5`、签名材料（`.p12/.p7b/.cer/.csr`）、`docs/ai/`、`upload/*.app\|*.hap` 不入库；提供 `build-profile.example.json5`；二进制文件在 `.gitattributes` 标记 `binary` | 源工程 `.gitignore`、`.gitattributes`、`README.md` | 提交/推送实测 |

---

## 4A.15 启动、导入与选择

| 约定 | 源工程证据 | 验证程度 |
|---|---|---|
| 首次引导与再次启动分别核对 `loadContent` 分支。外部分享与卡片跳转同时检查 `onCreate` 和 `onNewWant`，从二级页进入时还要核对返回栈和目标页签 | `entryability/EntryAbility.ets`、`pages/Index.ets` | 源码与历史实测 |
| 外部分享可能早于页面就绪。先入队，页面出现或收到变更信号时取出。导入忙时重新入队，页面离开时取消重试计时器 | `common/ShareImport.ets`、`pages/HomePage.ets` 的 `consumeSharedImportUris` | 源码 |
| 重复导入先按已知来源 URI 跳过，再用内容摘要处理异 URI 同图和旧数据。只回填了来源也要保存。回归覆盖重复、混选和重启后的预选 | `common/TravelLibrary.ets`、`TravelLibrary.test.ets` | 源码与历史实测 |
| 图片单元使用稳定 ID，勾选状态单独传入。只在数据集重载时更新分组版本，检查进入多选、批量移除、重新点选时的闪烁和勾选刷新 | `pages/HomePage.ets` 的 `refreshAllDataSources`、`components/PhotoCard.ets` | 源码与历史实测 |

## 4A.16 输入、设置与本地恢复

| 约定 | 源工程证据 | 验证程度 |
|---|---|---|
| 长文输入时计算键盘与列表实际重叠高度，计入 `contentEndOffset`。布局更新后按光标行滚动，输入和选择变更共用定位逻辑。复核末行、收键盘与只读视图 | `pages/MinePage.ets` 的 `revealCaret`、`editorKeyboardInset` | 源码与历史实测 |
| 胶囊和弹窗可共享档位列表，分别保存选择。启动加载、菜单、半模态和系统弹窗都要读取所属设置。返回设置页核对副标题实时刷新，并检查备份白名单 | `common/SheetMaterial.ets`、`pages/SettingsPage.ets`、`entryability/EntryAbility.ets`、`common/LocalBackup.ets` | 1.3.4 工作区源码 |
| 设置入口移到功能页后复用原存储键。重置仅处理当前范围内的设置。源工程首页菜单管理默认页签与预览背景，时光菜单管理邮箱名称，设置页只重置三项材质与发现页可见性 | `pages/HomePage.ets`、`pages/MinePage.ets`、`pages/SettingsPage.ets` 的 `resetSettingsDefaults` | 1.3.4 工作区源码 |
| 部分备份用 `included` 明确范围，旧版缺字段按原全量语义读取。先校验路径、文件数量和类别依赖，再按范围替换。失败时回滚文件与偏好快照。复查未选类别和旧包 | `common/LocalBackup.ets`、`LocalBackup.test.ets` | 源码，部分恢复与旧包有历史实测 |

## 4A.17 日历与桌面卡片

| 约定 | 源工程证据 | 验证程度 |
|---|---|---|
| 全天事件归一到本地自然日，按左闭右开区间判断重叠。列表和卡片同时验证单日、跨日、结束于零点及已结束事件 | `common/SystemCalendar.ets`、`ScheduleOptions.test.ets`、`HomeCard.test.ets` | 源码和测试用例 |
| 新建页接收当前选中日期。保存成功后回传实际日期，返回页读取并清除一次性标记、重新选日与刷新。系统编辑页关闭后重新读取日程，并让行键反映可见字段变化 | `pages/ScheduleEditPage.ets`、`pages/MinePage.ets` 的 `KEY_SCHEDULE_CREATED_DAY` 和 `systemEventRowKey` | 源码与上传记录 |
| 提醒提前量与重复规则分别映射到系统字段。区分无提醒和准时提醒，验证不重复以及日、周、月、年选项 | `common/ScheduleStore.ets` 的 `reminderMinutesBefore`、`recurrenceRuleFor`，`ScheduleOptions.test.ets` | 源码和测试用例 |
| 卡片按 formId 维护实例及宽度。新增、尺寸变化、数据变更、定时更新和删除都要覆盖。普通与玻璃变体共用数据，分别复核背景、换行与点击跳转 | `entryformability/YiguangFormAbility.ets`、`common/HomeCard.ets`、`entry/src/main/resources/base/profile/form_config.json` | 源码与历史实测 |

---

## 4A.18 历史结论（无当前代码证据，谨慎采用）

> 以下结论来自源工程历史记录，**当前代码中已找不到对应实现或已不再适用**。
> 保留是因为「知道曾经踩过」仍有价值，但采用前**必须在新工程重新验证**。

| 结论 | 来源 | 注意 |
|---|---|---|
| `bindContentCover` 的 `enableSafeArea` 语义为 `true` = 裁切在安全区内（默认 `false` 才是原全屏样式），勿误加 | 源工程 RUNBOOK 历史记录 | 当前源码中已无该参数使用，需按新 SDK 文档确认 |
| `bindContentCover` 的系统容器 `ModalPage` 被裁切在安全区，子节点 `expandSafeArea` 无法突破；全屏覆盖层必须用 `bindContentCover`（窗口级），不得用页内 Stack 覆盖层（会被悬浮底栏压住） | 源工程 Z-test 实测结论 | 有实机结论但无独立代码证据文件，属架构级结论 |

---

## 粘贴后自检

- 对照目标工程逐条打开证据路径，核对函数、调用方、SDK 和适用场景。
- 记录目标工程实际测试命令与设备。冷启动理解测试第 4 项只计入可在目标工程定位的现有约定。
- 按能力选用条目。缺少日历、服务卡片或账号功能的工程可跳过对应章节。
