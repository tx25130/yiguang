# demo <slug>

最后核对：<YYYY-MM-DD>

- 场景：<一句话描述要验证的组件/交互>
- 预期效果：<用户应看到什么>
- 依赖文档：`docs/ai/DOC_INDEX.md` 中「<主题>」行
- 已知限制：<不支持的情况>

## 运行

```bash
$HVIGORW --mode module -p product=sample -p module=demo_<slug>@default -p buildMode=debug assembleHap --no-daemon
hdc install -r submodules/_demos/<slug>/build/sample/outputs/default/demo_<slug>-default-signed.hap
hdc shell aa start -a Demo<Slug>Ability -b <<APP_BUNDLE_NAME>>
```

## 变体

| 变体 | 入口 | 说明 |
|---|---|---|
| A | `pages/<Slug>Page` | <方案 A> |
| B | （可选）| <方案 B> |
