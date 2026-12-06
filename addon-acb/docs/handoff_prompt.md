# ACB 动工交接（新会话必读）

本文件是正式开发会话的交接说明：背景、起点、工作方式都在这里。读完 `AGENTS.md` 后读本文，再读 `docs/design.md`。

我们要开始正式开发 ESO 插件 **Add Custom Backdrops（ACB）**。请先完整阅读本目录的
`AGENTS.md` 和 `docs/design.md`，再开始工作。用中文和我交流。

## 背景（已在前一个会话完成）

- 脚手架已就位并提交（`7c9d3a5`，历史为迁 git 根重写前的 `ba2c589`）：`AddCustomBackdrops/`（清单、`ACB.lua` 单文件骨架、
  i18n 基础包 en + zh + 6 个空桩）、与 ADR 同款的 `build.gradle`（esoui ID 占位 0）、
  `.luarc.json`、模拟器 `test/UISim`（冒烟场景 2/2 通过，LuaLS 0 警告，`gradle installToLive` 可用）。
- 需求已全部拍板，写在 `docs/design.md` 的"已拍板的需求"1–8 条，不要再问我这些；与文档冲突时以文档为准，
  文档没覆盖的设计点先问再定。
- 本插件是 ADR 的姐妹项目：ADR 仓库在 `C:/git/github.com/lua-eso-addon-adr/addon-adr`，
  其 `AGENTS.md` 里的"ESO UI Interop Lessons"（绘制顺序、scale 语义、状态所有权契约）同样适用；
  ADR `Layout.lua` 的拖拽衬底（`createHandle` / `onHandleEnter` …）就是本插件衬底窗口的原型。

## 今天从哪里开始

按 `docs/design.md` 的分期，先做 **P1 spikes（S1–S5）**。第一步：把 S1、S2、S3 的 `/script`
命令一次性整理好发给我（每条附"期望看到什么"），我去游戏里跑并把输出贴回来；你把结果记回
`docs/design.md` 的对应条目。等待期间做不依赖 spike 结果的事：在模拟器里补齐场景/光标/对话框的
mock，以及 P2 的模型与锚点换算逻辑（纯 Lua，可先写场景）。

S1 若推翻"GuiRoot 首子插入"方案，先改设计再动工。

## 工作方式

- 逻辑项由代码 + 类型检查器（命令在 AGENTS.md，基线 0）+ 模拟器闭环，不要把它们写成"请你验证"交给我；
  观感项攒到每期期末一次性批量给我。
- 每期清单清零才算结束；我说"赶快进下一期"而清单未清零时，直接指出。
- 需要我提供而你没有的输入（游戏内 dump、截图、源码）时，第一条回复就把 `/script` 给我并等待，
  不要用猜测填空；结论标注 MEASURED / DOCUMENTED / INFERRED，只有前两者能进 changelog。
- 不要 `pcall`/`xpcall`；用户可见字符串一律 `t("English text")` 并同时补 zh。
