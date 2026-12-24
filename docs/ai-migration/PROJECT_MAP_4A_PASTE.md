# §4A 片段：跨项目通用约定（可直接粘贴）

> **用法**：把下面 §4A.6 起的表格块整段复制到新工程 `docs/ai/PROJECT_MAP.md` 的 §4A 末尾。
> 本次新增 `4A.11`–`4A.14`（2026-12-23/24 实证）；历史结论顺延为 `4A.15`。
>
> **证据路径注意事项（重要）**：
> 下表「证据」列的路径指向**源工程**（`MyApplication20261215`）的文件，仅作为**结论的来源出处**，
> 在新工程里这些路径大概率不存在。
>
> 因此粘贴后**必须做二选一处理**：
>
> | 情况 | 处理方式 |
> |---|---|
> | 新工程已实现同类逻辑 | 把「证据」列改为**新工程的实际文件路径** |
> | 新工程尚未实现 | 把「证据」列改为 `源工程验证（待本工程实现后补路径）`，并在新工程实现后回填 |
>
> ❌ **绝对不要**把源工程路径原样留在新工程里——AI 会尝试读取、读取失败、然后凭印象编造。
> 这条与 `AGENTS.md`「示例与文档优先」直接相关。
>
> **一键清理命令（已实测）**：粘贴后在新工程根目录执行，可把表格里的源工程路径统一替换为待补标注：
>
> ```bash
> perl -pi -e '
>   s/`(?:entry\/src\/main\/ets\/)?(?:pages|components)\/[A-Za-z_]+\.ets(?::[\d,]+)?`/`源工程验证（待补路径）`/g;
>   s/`build-profile\.json5:[\d,]+`/`源工程验证（待补路径）`/g;
>   s/MyApplication20261215/源工程/g;
> ' docs/ai/PROJECT_MAP.md
> ```
>
> 执行后跑文末『粘贴后自检』确认。**注意**：该命令不会处理你正文里主动写的技术描述文字，
> 若你在结论描述中引用了源工程文件名，需手工改为新工程语境。

---

## 4A.6 ArkUI 触摸与手势（源工程实机验证）

> 这一组是本项目踩过最多次的坑，**新工程几乎必然重遇**。

| 约定 | 源工程证据 | 验证程度 |
|---|---|---|
| `List` 内建滚动会抢消费触摸流：在 `List` 上绑 `priorityGesture(PanGesture)` **完全不触发**（`onTouch` 流可达但 Pan 识别不到）。滑动类交互必须用 `List.onTouch` 事件流自实现：Down 记起点 → Move 超阈值锁方向 → Up 未达阈值视为点按 | `pages/HomePage.ets` `slideStartX/slideStartY` + `SLIDE_SELECT_THRESHOLD` 逻辑 | 实机诊断确认 |
| `bindContentCover` 覆盖层内的 `Swiper` 内建横滑收不到触摸（`onChange` 零触发，与 List 抢触摸流同因）；滑动切图要用顶层 `onTouch` 实现 | `pages/HomePage.ets` 预览滑动逻辑 | 实机确认 |
| 子组件自身有 `onClick` 会拦截触摸，导致父级 `List.onTouch` 收不到；需要时对该子组件 `hitTestBehavior(HitTestMode.None)` 全让出命中 | `components/PhotoCard.ets:164,175`、`pages/HomePage.ets:693` | 实机确认 |
| `onAreaChange` **每个网格独立触发**，几何字段若共用一组变量会互相覆盖；必须按 key（如「维度:分组名」）存 `Map` | `pages/HomePage.ets:86,379`（注释已说明） | 实机确认 |
| `uitest` 注入手势（`swipe`/`doubleClick`）本机会间歇性失效，连已验证有效的操作也可能无响应；验证时多试几次或重启应用，**勿据此误判功能缺陷** | RUNBOOK 多处记录 | 实机反复遇到 |

---

## 4A.7 状态与 `@Builder`

| 约定 | 源工程证据 | 验证程度 |
|---|---|---|
| `$$this.x` **只能**用于「调用方把父状态传给子组件的 `@Link`」。子组件在自己 `build` 内对 `this.xxx` 使用 `$$` 会触发 `ReferenceError`（jscrash）。所以 `bindContentCover` / `bindSheet` 必须挂在**状态持有方**组件上 | `pages/HomePage.ets:963`（注释已记录归因）、`pages/MinePage.ets:2397` | 实机 jscrash 归因 |
| `@Builder` 实参**按值传递**，把状态当参数传入后，状态变化不会刷新该 Builder。交给 `@Builder` 的只放静态参数（如 `kind`/`width`），图标与文案在构建函数内按当前状态**现取** | `pages/MinePage.ets:2006`（注释已说明） | 实机确认 |

---

## 4A.8 沉浸材质（ImmersiveMaterial）

| 约定 | 源工程证据 | 验证程度 |
|---|---|---|
| 原生沉浸材质（`uiMaterial.ImmersiveMaterial` + `.systemMaterial`）**挂在普通 `Button` 上不渲染**（实机显示透明）。必须放在 `Navigation` title 作用域内才生效；需要胶囊材质时用专门的胶囊组件承载，勿直接给 `Button` 挂 `systemMaterial` | `components/GlassCapsule.ets`（`.systemMaterial(this.capsuleMaterial())`，位于 Navigation title 作用域） | 实机确认 |
| 材质胶囊 `autoWidth` 两难：① 容器/标题栈不设宽会被横滚 Row 压成 0 宽（胶囊只剩一个），容器必须显式给宽；② 但给材质按钮设「估算总宽 + 内容居中」会因字体度量残差导致各胶囊左右留白参差不齐。**正解**：容器保留显式估算宽（仅占位），材质按钮自身不设宽（`constraintSize` 空约束）+ 真实 `padding` + 内容 fit-content | `components/GlassCapsule.ets` | 实机（用户发现留白不齐） |
| 材质对象**必须缓存复用**：若每次 `build` 都 `new ImmersiveMaterial(...)`，父组件任意状态刷新都会重新下发材质并重算材质层，造成抖动。半模态面板的材质还应传 `interactive: false` 去掉交互形变与光感 | `components/GlassCapsule.ets:60`（注释已说明）、`immersiveCapsuleMaterial(styleKey, style, interactive)` 第三参 | 实机 |
| `ConstraintSizeOptions` 只有 `min/max` 四字段、**没有 `width`**，要用 `maxWidth`；联合类型字面量不能直接传，须用显式类型变量 | `components/GlassCapsule.ets` | 编译期 |

---

## 4A.9 资源与构建

| 约定 | 源工程证据 | 验证程度 |
|---|---|---|
| `strictMode.caseSensitiveCheck: true` 会扫描文件系统根目录，受限环境报 `EACCES: permission denied, scandir '/'`（CompileArkTS 阶段） | `build-profile.json5:27,40`（设为 `false`） | 实机遇到 |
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
| 改写设备 `preferences` 前必须 `aa force-stop <bundle>`（注意不带 `-b`）并确认进程退出，否则旧进程内存缓存继续生效、新文件不加载；恢复时同样先停进程再 `file send` | RUNBOOK §6 记录 | 实测 |
| 多设备连接时每条 `hdc` 命令都要 `-t <serial>`，否则可能装错设备 | RUNBOOK §2 | 实测 |
| 设备序列号若是局域网地址，**每次连接都可能变化**，必须用 `hdc list targets` 现取，不要硬编码旧值 | RUNBOOK §5 | 实测 |
| 更换签名证书/Profile 后 `install -r` 报 `9568332 install sign info inconsistent`；`bm uninstall -k` 保留数据仍装不上；先 tar 备份应用数据 → 完整卸载 → 重装 → `force-stop` 后恢复 preferences 与沙箱文件 | RUNBOOK §2.6、§4 | 实机验证（2026-12-23） |
| 发布证书签名的 `.app`/HAP 不能用 `hdc install` 直接装真机（`9568322 not trusted app source`）；真机调试须用调试证书 + 含设备 UDID 的调试 Profile，发布包走 AGC 测试/分发 | RUNBOOK §2.6、§4 | 实测 |

---

## 4A.11 动效、转场与交互基线（2026-12-23/24 源工程实机验证）

| 约定 | 源工程证据 | 验证程度 |
|---|---|---|
| **不要给全部页面/底栏统一叠加自定义 opacity 淡入淡出转场**：整页 `pageTransition` + 底栏自定义淡入淡出后实机性能明显变差，已整体回退恢复系统默认转场；动效只做在需要的局部组件上 | 源工程 `ec6d723` 回退记录、`pages/Index.ets`、`pages/HomePage.ets` | 实机性能回退后回退 |
| 全屏/详情覆盖层默认使用系统模态转场（`ModalTransition.DEFAULT`），不要随意设为 `ModalTransition.NONE`；关闭走 `onWillDismiss`/系统返回手势 | `pages/MinePage.ets` 的 `letterScreen` | 实机验证 |
| 全屏图片预览等淡入淡出转场：按物理屏幕对角线设最短时长 `<8.5"` 200ms / `8.5–12"` 250ms / `>=12"` 300ms；要保证时长用可计时的 `Curve.EaseOut`，弹簧曲线会忽略 `duration`、无法保证最短时长 | `common/TransitionTiming.ets`、`pages/HomePage.ets`、`pages/MinePage.ets` | 代码保证 + 实机安装 |
| 点击热区不小于 **40×40vp**；双击间隔控制在 **70–400ms**（源工程实机采用 350ms；450ms 超出规范） | `pages/Index.ets`、`pages/MinePage.ets`、`components/GlassCapsule.ets`、`pages/MineTabPage.ets` | 按 UX 规范修复 |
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
| 应用预览截图最低 **1080×1920（9:16）**：JPG/PNG/JPEG ≤5MB 或 WEBP ≤200KB；等比缩放保留完整顶部页签/底部导航，不裁切界面；文件名稳定避免 README 链接失效 | `preview_image/`、`README.md` | 批量尺寸/格式/大小校验 |
| 发布 `.app` 为工程级任务，必须 `--mode project` 执行 `assembleApp`；`buildMode=release` 不自动等于发布签名，上架前确认签名指向发布证书/Profile 且构建后恢复 `build-profile.json5` | `build-profile.example.json5`、源工程 RUNBOOK §1.2 | 实测 |
| 公开仓库卫生：`build-profile.json5`、签名材料（`.p12/.p7b/.cer/.csr`）、`docs/ai/`、`upload/*.app\|*.hap` 不入库；提供 `build-profile.example.json5`；二进制文件在 `.gitattributes` 标记 `binary` | 源工程 `.gitignore`、`.gitattributes`、`README.md` | 提交/推送实测 |

---

## 4A.15 历史结论（无当前代码证据，谨慎采用）

> 以下结论来自源工程历史记录，**当前代码中已找不到对应实现或已不再适用**。
> 保留是因为「知道曾经踩过」仍有价值，但采用前**必须在新工程重新验证**。

| 结论 | 来源 | 注意 |
|---|---|---|
| `bindContentCover` 的 `enableSafeArea` 语义为 `true` = 裁切在安全区内（默认 `false` 才是原全屏样式），勿误加 | 源工程 RUNBOOK 历史记录 | 当前源码中已无该参数使用，需按新 SDK 文档确认 |
| `bindContentCover` 的系统容器 `ModalPage` 被裁切在安全区，子节点 `expandSafeArea` 无法突破；全屏覆盖层必须用 `bindContentCover`（窗口级），不得用页内 Stack 覆盖层（会被悬浮底栏压住） | 源工程 Z-test 实测结论 | 有实机结论但无独立代码证据文件，属架构级结论 |

---

## 粘贴后自检

```bash
# 1) 确认没有残留源工程路径
grep -n 'MyApplication20261215\|entry/src/main/ets/pages/HomePage\|entry/src/main/ets/pages/MinePage' docs/ai/PROJECT_MAP.md \
  && echo "⚠️ 有源工程路径残留，请按本文件开头说明改为新工程路径或标注" \
  || echo "✓ 无源工程路径残留"

# 2) 确认证据列不含未处理的原工程引用
grep -n '源工程证据' docs/ai/PROJECT_MAP.md > /dev/null && echo "✓ 片段已就位"
```

---

## 迁移建议（按新工程实际情况取舍）

| 新工程特征 | 建议保留 | 建议删除 |
|---|---|---|
| 纯新起的空白工程 | 全部（作为「提前避坑」参考） | §4A.15 历史结论 |
| 已有一些页面/组件 | §4A.6 / §4A.7 / §4A.9 / §4A.11 | §4A.8（若无沉浸材质需求） |
| 不做 demo 隔离机制 | §4A.6 / §4A.7 / §4A.9 / §4A.10 / §4A.11 / §4A.12 / §4A.13 / §4A.14 | — （与 demo 无关，均保留） |

> **重要**：粘贴后表内所有结论都还是「别人的经验」。**新工程一旦亲自验证过某条，
> 就把「证据」列换成自己的文件路径**——那时它才真正成为本工程的事实源。
