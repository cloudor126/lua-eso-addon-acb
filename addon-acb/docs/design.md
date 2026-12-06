# Add Custom Backdrops (ACB) - 设计与计划

## 目标

玩家反馈："有很多 UI 太淡缺少纯色背景"。ACB 让玩家用命令或设置菜单在屏幕上加纯色"色块"，
色块始终绘制在最底层，作为其他 UI 的衬底；每个色块可拖拽、改色、改透明度、删除，改动自动保存。

## 已拍板的需求（2025-12-05 与 owner 确定）

1. **无编辑模式。** 色块外围有一个"衬底窗口"：默认透明但可命中鼠标，鼠标靠近即显示、离开即隐藏，
   与 ADR 动作条的拖拽衬底同一机制（ADR `Layout.lua` 的 `createHandle` / `onHandleEnter` /
   `onHandleExit` / `onHandleDown` / `onHandleUp`；ADR 实测：alpha 0 仍可命中，hidden 不行）。
   色块本体 `SetMouseEnabled(false)`，永远不挡点击。
2. **缩放不加拖点。** 衬底窗口的四个边和四个角像窗口边缘一样直接拖拽缩放：按鼠标相对衬底的
   位置判定命中区（例如边缘 6 px、角 12 px），光标用 `MOUSE_CURSOR_RESIZE_EW / NS / NESW / NWSE`
   （常量存在，DOCUMENTED）。最小尺寸 10 px。
3. **工具按钮。** 衬底显示时，编辑按钮以工具图标形式出现在衬底窗口右上角，最右为删除，其余
   （颜色、透明度）顺序不限。点击弹出对应编辑控件，所见即所得实时生效：颜色用 LAM 颜色编辑器
   （可选取颜色，也希望可输入色值 - 见 S3），透明度用 LAM slider。
4. **保存。** 账号共享（`ACBSV`，`ZO_SavedVars:NewAccountWide`）。每个色块保存：宽高 + 水平/垂直
   各按离哪条边/角最近选参考点（LEFT/RIGHT/CENTER，TOP/BOTTOM/CENTER）+ 偏移，单位 UI 像素
   （随 UI 缩放，与原生窗口的锚定方式一致，改分辨率后与原生 UI 一起走）。拖动/缩放结束、编辑
   回调时保存，不按帧写。
5. **显示场景。** 只在普通游戏状态显示；加载画面、地图、背包等所有 UI 场景都不显示（机制见 S2）。
6. **新色块默认。** 屏幕中央 300×200，深灰 (0.12, 0.12, 0.12)，不透明度 80%。
7. **i18n。** ADR 模式：英文原文即 key，`i18n/en.lua` 是基础包，`i18n/$(language).lua` 覆盖；
   zh 必须有；其余 6 种客户端语言为空桩（空 = 英文）。
8. **目录。** `C:/git/github.com/lua-eso-addon-acb/addon-acb`，远端 `lua-eso-addon-acb/addon-acb`；
   esoui 插件 ID 建页后填入 `build.gradle` 的 `ext.addonId`。

命令：`/acb`（帮助）、`/acb add`、`/acb list`、`/acb delete <n>`；
LAM 面板 "Add Custom Backdrops"：色块列表（颜色 / 透明度 / 删除）+ 新建。

## 层级：唯一的技术风险

"始终在最底层" 不等于一句 `SetDrawLayer(DL_BACKGROUND)`。绘制顺序是 layer -> tier -> level ->
树序（depth-first + 创建顺序）；原生窗口的背景纹理也在 DL_BACKGROUND(0)。我们的容器若在 GuiRoot
子序里靠后，同层同级时按树序盖在原生背景/边框之上。

候选方案（S1 验证）：`GuiRoot:InsertChildBefore(container, GuiRoot:GetChild(0))` 把容器插成
GuiRoot 的第一个子节点，再设 DL_BACKGROUND / tier 0 / level 0。`Control:InsertChildBefore`
在 ADR 已在游戏内使用（`Layout.lua` 把衬底插到 `KeybindBG` 之前）。

色块与衬底都是容器的子节点。命中顺序与绘制顺序独立：衬底只在"上方没有其他可鼠标控件"的位置
才会被命中 - 这正是"色块被其他 UI 盖住只露出细边时"仍能抓取的原理，也是不做编辑模式不冲突的原因。

## 开工前验证（spike，游戏内，每条一次 /script；结果记回本文件）

**S1 GuiRoot 首子插入 + 最底层**
```
/script local c=WINDOW_MANAGER:CreateTopLevelWindow("ACBProbe") c:SetDimensions(600,300) c:SetAnchor(BOTTOMLEFT,GuiRoot,BOTTOMLEFT,0,0) local t=WINDOW_MANAGER:CreateControl(nil,c,CT_TEXTURE) t:SetAllPoints(c) t:SetColor(1,0,0,1) c:SetDrawLayer(DL_BACKGROUND) c:SetDrawTier(0) c:SetDrawLevel(0) GuiRoot:InsertChildBefore(c,GuiRoot:GetChild(0)) d("first="..GuiRoot:GetChild(0):GetName().." children="..GuiRoot:GetNumChildren())
```
期望：聊天栏打印 `first=ACBProbe ...`；屏幕左下角红块在聊天窗口**之下**（聊天文字/背景盖在红块上）。
清理：`/script ACBProbe:SetHidden(true)`。若红块盖住了聊天背景，方案作废，改试 `SetDrawTier` 更低值
或把容器挂到 GuiRoot 之外的其他宿主（记录实测结果）。

**S2 场景机制**
```
/script d("current="..SCENE_MANAGER.currentScene:GetName())
```
分别在：普通游戏状态、打开地图、打开背包、与 NPC 对话、按住 Alt 自由鼠标 时各跑一次，记下场景名。
再列出全部场景名（字段名 `scenes` 若报错，在 `esoui/common/zo_scenes/` 的 scenemanager 源码里找真实字段）：
```
/script local n={} for k in pairs(SCENE_MANAGER.scenes) do n[#n+1]=k end table.sort(n) d(table.concat(n," "))
```
实现时优先用场景片段（`hudScene:AddFragment(fragment)`，fragment 的 Show/Hide 控制容器显隐），
而不是 RegisterForEvent。

**S3 取色器能否输入色值**
本地 esoui 源码 `esoui/common/zo_colorpicker/keyboard/zo_colorpicker_keyboard.xml` 只见滑条
（Value 竖滑条、Alpha 横滑条），未见 EditBox。游戏内打开看一眼：
```
/script COLOR_PICKER:Show(function(r,g,b,a) d(string.format("%.2f %.2f %.2f %.2f",r,g,b,a)) end,0.5,0.2,0.1,0.8)
```
若不能输入，自建一个小的 EditBox（十六进制 #RRGGBB）挂在弹窗里；LAM 的 `colorpicker` 控件就是
调用 `COLOR_PICKER:Show(cb, r, g, b, a)`（本地 LAM 源码 controls/colorpicker.lua:85-87，DOCUMENTED）。

**S4 LAM 独立控件**：`LAMCreateControl[type](parent, widgetData)`（本地 LAM 源码 LibAddonMenu-2.0.lua:744/901，
DOCUMENTED 存在）。弹窗里的颜色/透明度控件用它创建；widgetData 需要哪些字段（name/getFunc/setFunc/
updateValue...）读 LAM 源码确认，并在模拟器里跑通。

**S5 衬底命中**：S1 通过后，把红块换成 alpha 0 + `SetMouseEnabled(true)` + `OnMouseEnter` 打印，
鼠标移到被聊天窗口盖住的区域与露出的边缘，确认"只有露出处触发"。ADR 已实测 alpha 0 可命中；
此处验证的是与原生 UI 的上下关系。

## 分期

- **P1 spikes**：S1-S5，结果写回本文件；任何一条推翻假设就先改设计。
- **P2 核心**：容器 + 模型（锚点选择、序列化）+ 持久化 + 命令 + 场景门控；模拟器场景：
  add/delete/持久化、锚点选择（离哪边近选哪边）、改分辨率后的位置换算、场景切换显隐。
- **P3 衬底**：靠近显示/离开隐藏、拖拽、窗口式边角缩放（含最小尺寸）、工具按钮布局；
  模拟器场景：命中区判定、拖拽后的锚点重选、缩放四方向各自固定对边、保存时机。
- **P4 编辑器 + 面板**：颜色/透明度弹窗（LAM 独立控件）、LAM 面板列表；模拟器场景：改色/改透明度
  实时写入、面板与命令的一致性。
- **P5 打磨**：i18n（zh 全量）、游戏内观感一次性批量验证、changelog、esoui 描述（AI 使用声明）、发布。

## 验证纪律

逻辑项由代码 + 类型检查器 + 模拟器闭环，不交给 owner "请验证"；观感项攒到每期末尾一次性批量
给 owner。每个阶段清单清零才算结束。
