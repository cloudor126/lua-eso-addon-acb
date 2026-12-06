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

P1–P4 已全部关单（见 `docs/design.md` 的分期状态）：核心、衬底、编辑窗（自建取色器 + RGB/不透明度）、极简面板都在游戏内确认。
当前在 **P5 发布准备**：清单在 `docs/design.md` 的 P5 条目，i18n/changelog/合规检查已闭环
（`scenarios/p5_release.lua`）。剩余：owner 在 esoui.com 建页并填 `ext.addonId`，起草 esoui 描述
（含 AI 使用声明），发布前最后一轮游戏内检查（干净 SV 冷启动、面板中文）。

## 工作方式

- 逻辑项由代码 + 类型检查器（命令在 AGENTS.md，基线 0）+ 模拟器闭环，不要把它们写成"请你验证"交给我；
  观感项攒到每期期末一次性批量给我。
- 每期清单清零才算结束；我说"赶快进下一期"而清单未清零时，直接指出。
- 需要我提供而你没有的输入（游戏内 dump、截图、源码）时，第一条回复就把 `/script` 给我并等待，
  不要用猜测填空；结论标注 MEASURED / DOCUMENTED / INFERRED，只有前两者能进 changelog。
- 不要 `pcall`/`xpcall`；用户可见字符串一律 `t("English text")` 并同时补 zh。
