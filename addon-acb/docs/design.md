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
   （颜色、透明度）顺序不限。点击弹出对应编辑控件，所见即所得：颜色用 LAM 颜色编辑器 / `COLOR_PICKER:Show`，
   **关闭取色器时生效**（确认应用、取消回滚；S3 实测拖动不回调，owner 决定不需要实时）；透明度用 LAM slider
   （滑条是否即时回调待 P4 确认）。
4. **保存。** 账号共享（`AddCustomBackdrops_SV`，1.0.2 前叫 `ACBSV`，esoui 审核要求全名；跨服共享是有意的；`ZO_SavedVars:NewAccountWide`）。每个色块保存：宽高 + 水平/垂直
   各按离哪条边/角最近选参考点（LEFT/RIGHT/CENTER，TOP/BOTTOM/CENTER）+ 偏移，单位 UI 像素
   （随 UI 缩放，与原生窗口的锚定方式一致，改分辨率后与原生 UI 一起走）。拖动/缩放结束、编辑
   回调时保存，不按帧写。
5. **显示场景。** 只在普通游戏状态显示；加载画面、地图、背包等所有 UI 场景都不显示（机制见 S2）。
6. **新色块默认。** 屏幕上半部分的正中（owner 修订，2026-12-06，原“屏幕中央”），300×200，深灰 (0.12, 0.12, 0.12)，不透明度 80%；
   若该位置已有完全重合的色块，像克隆一样沿右下级推找空位，放不下则不添加（聊天提示）。
7. **i18n。** ADR 模式：英文原文即 key，`i18n/en.lua` 是基础包，`i18n/$(language).lua` 覆盖；
   zh 必须有；其余 6 种客户端语言为空桩（空 = 英文）。
8. **目录。** git 根 `C:/git/github.com/lua-eso-addon-acb`，项目根 `addon-acb/`（文件不动）；远端
   `cloudor126/lua-eso-addon-acb`（与 ADR 同模式）；
   esoui 插件 ID 建页后填入 `build.gradle` 的 `ext.addonId`。

命令：`/acb`（帮助）、`/acb add`、`/acb list`、`/acb delete <n>`；
LAM 面板 "Add Custom Backdrops"：色块列表（颜色 / 透明度 / 删除）+ 新建。

## 层级：唯一的技术风险

"始终在最底层" 不等于一句 `SetDrawLayer(DL_BACKGROUND)`。绘制顺序是 layer -> tier -> level ->
树序（depth-first + 创建顺序）；原生窗口的背景纹理也在 DL_BACKGROUND(0)。我们的容器若在 GuiRoot
子序里靠后，同层同级时按树序盖在原生背景/边框之上。

方案（S1 已通过，MEASURED 2026-12-06）：`GuiRoot:InsertChildBefore(container, GuiRoot:GetChild(1))` 把容器插成
GuiRoot 的第一个子节点，再设 DL_BACKGROUND / tier 0 / level 0。`Control:InsertChildBefore`
在 ADR 已在游戏内使用（`Layout.lua` 把衬底插到 `KeybindBG` 之前）。

色块与衬底都是容器的子节点。命中顺序与绘制顺序独立：衬底只在"上方没有其他可鼠标控件"的位置
才会被命中 - 这正是"色块被其他 UI 盖住只露出细边时"仍能抓取的原理，也是不做编辑模式不冲突的原因。

## 开工前验证（spike，游戏内，每条一次 /script；结果记回本文件）

**S1 GuiRoot 首子插入 + 最底层**（四条，按顺序；重跑前 `/reloadui`；每条 ≤ 230 字符——聊天框上限是
引擎默认值，源码查不到，实测 228 可过；子控件命名用 ZOS 惯例 `$(parent)Backdrop`，不按索引找）
```
/script local c=WINDOW_MANAGER:CreateTopLevelWindow("ACBProbe") c:SetDimensions(600,300) c:SetAnchor(BOTTOMLEFT,GuiRoot,BOTTOMLEFT,0,0)
/script local b=ACBProbe:CreateControl("$(parent)Backdrop",CT_BACKDROP) b:SetAnchor(TOPLEFT) b:SetAnchor(BOTTOMRIGHT)
/script ACBProbeBackdrop:SetCenterColor(1,0,0,1) ACBProbeBackdrop:SetEdgeColor(1,0,0,1)
/script local c=ACBProbe c:SetDrawLayer(DL_BACKGROUND) c:SetDrawTier(DT_LOW) c:SetDrawLevel(0) GuiRoot:InsertChildBefore(c,GuiRoot:GetChild(1)) d("first="..GuiRoot:GetChild(1):GetName().." second="..GuiRoot:GetChild(2):GetName())
```
期望：第 1–2 条后左下角出现白块、盖在聊天窗口**之上**（它是 GuiRoot 末子，基线）；第 3 条后变纯红；
第 4 条后打印 `first=ACBProbe second=<原第一子>`，红块改到聊天窗口**之下**（聊天文字/背景盖在红块上）。
不用 `CT_TEXTURE+SetColor`（无贴图是否绘制未验证）和 `SetAllPoints`（defs 与 esoui 均无此方法，用两次
`SetAnchor`）；DrawTier 常量是 `DT_LOW=0`（DOCUMENTED）。清理：`/script ACBProbe:SetHidden(true)`。
若红块盖住了聊天背景，方案作废，改试 `SetDrawTier` 更低值或把容器挂到 GuiRoot 之外的其他宿主。

S1 进展（2026-12-06，owner 实测）：第 1 条后出现白色方块（MEASURED：`CT_BACKDROP` 新建默认白色不透明，无贴图实心可画）。
但 `ACBProbe:GetChild(1)` 为 nil；把子控件命名 `c:CreateControl('_bd',CT_BACKDROP)` 后 `GetChild(1)` 即为它、上色成功
（MEASURED）。结论：`GetChild` 1 起始（单子控件在索引 1）；nil 名字建的子控件 `GetNumChildren()` 计入（=1）但 `GetChild`
取不到（机制未查，不再追；ADR 用 `parent:CreateControl(nil,…)` 建的控件游戏内可见，但 ADR 从不按索引找它们）。
规则：需要查找的子控件一律命名，或直接保留 Lua 引用、不按索引找。命名用 `$(parent)Backdrop` 惯例（owner 指出，
ZOS 同法）；裸名 `_bd` 实测即全局（`d(_bd)` 有输出，MEASURED），属全局泄漏，插件里不用。GuiRoot 的原生子控件都是
XML 命名的，第 4 条的 `GuiRoot:GetChild(1)` 仍可用。
第 4 条（09:21，owner 实测）：打印 `first=ACBProbe  second=ZO_ItemPreview_KeyboardTopLevel`；原话"本来被色块遮挡的
控件都显示出来了，色块成立它们的背景，这非常符合预期"。**S1 通过**：GuiRoot 首子 + DL_BACKGROUND/DT_LOW/level 0 →
绘制在原生 HUD 之下（MEASURED）。原第一子是 ZOS 的 `ZO_ItemPreview_KeyboardTopLevel`。P2 注意：容器初始化时插入一次，
不按帧重排；游戏内验证地图开/关后 `GuiRoot:GetChild(1)` 仍是容器。

**S2 场景机制**（同一条，五种状态各跑一次）
```
/script d("cur="..tostring(SCENE_MANAGER:GetCurrentSceneName()).." hud="..tostring(SCENE_MANAGER:IsShowing("hud")).." hudui="..tostring(SCENE_MANAGER:IsShowing("hudui")))
```
状态：① 世界里什么都不开　② 打开地图　③ 打开背包　④ 与 NPC 对话　⑤ Esc 系统菜单。（按住 Alt 时无法打字，去掉。）
字段/访问器均 DOCUMENTED（`libraries/zo_scene/zo_scenemanager_base.lua`）：`scenes` 表、`currentScene`、
`GetCurrentSceneName()`、`IsShowing(name)`；HUD 场景名 `"hud"`，UI 场景的 base scene 是 `"hudui"`
（`ingame/scenes/hudscene.lua:258`）。全部场景名从 `esoui/ingame/scenes/*.lua` 离线取，不必游戏内 dump。
实现时用场景片段：`SCENE_MANAGER:GetScene("hud"):AddFragment(ZO_SimpleSceneFragment:New(container))`
（`zo_scenefragmenttemplates.lua`，DOCUMENTED），不用 RegisterForEvent。

S2 结果（2026-12-06 09:27–09:30，owner 实测，MEASURED）：①"默认"（打字时）`cur=hudui hud=false hudui=true`；
②地图 `cur=worldMap`；③背包 `cur=inventory`；④NPC 对话 `cur=interact`；⑤Esc `cur=gameMenuInGame`；②–⑤ 均 `hud=false hudui=false`。
① 是聊天聚焦态：`SharedChatSystem` → `SCENE_MANAGER:OnChatInputStart()` → `SetInUIMode(true)` → `SetBaseScene("hudui")` +
`ShowBaseScene()`（`ingamescenemanager.lua:66-71,148-150`，DOCUMENTED）——打字时场景就是 hudui。纯站立态待用延迟打印重测：
```
/script zo_callLater(function() d("cur="..SCENE_MANAGER:GetCurrentSceneName().." hud="..tostring(SCENE_MANAGER:IsShowing("hud")).." hudui="..tostring(SCENE_MANAGER:IsShowing("hudui"))) end,3000)
```
（期望 `cur=hud hud=true hudui=false`；同一条在 3 秒内按住 Alt 再测一次。）
重测（09:41，MEASURED）：聊天区输完不动 `cur=hudui hud=false hudui=true`；人物走路 `cur=hud hud=true hudui=false`。
**决定（owner）：仅当 cur ∈ {hud, hudui} 显示，其余场景（含 interact）隐藏。** 实现：同一个 `ZO_SimpleSceneFragment`
加到 hud 与 hudui 两场景（两场景共有的 fragment 在 hud↔hudui 切换时不隐不显，模拟器场景验证）。

**S3 取色器能否输入色值**
本地 esoui 源码（DOCUMENTED）：键盘版取色器有 Red/Green/Blue/Alpha 四个 `ZO_EditSpinner` 数值框
（`zo_colorpicker_keyboard.xml:84-93`，无十六进制输入）；回调**只在 `Confirm()` 触发一次**，取消时用
初始色回调（`zo_colorpicker_shared.lua:103-115`），拖滑条过程中不回调——"所见即所得实时生效"要据此
重新定义（确认即生效，或自建取色器）。游戏内确认：数值框能否键入、预览是否立刻变、是否模态：
```
/script COLOR_PICKER:Show(function(r,g,b,a) d(string.format("%.2f %.2f %.2f %.2f",r,g,b,a)) end,0.5,0.2,0.1,0.8)
```
若要有十六进制输入或拖动实时预览，自建小弹窗；LAM 的 `colorpicker` 控件就是调用
`COLOR_PICKER:Show(cb, r, g, b, a)`（本地 LAM 源码 controls/colorpicker.lua:85-87，DOCUMENTED），同样只在确认时回调。

S3 结果（09:30–09:33，owner 实测，MEASURED）：准模态（原话"非强制模态，但体验上足够优先"）；拖滑条不打印；确认打印
`picked 0.50 0.47 0.45 0.80`；取消打印初始值 `picked 0.50 0.20 0.10 0.80`。与源码一致。**决定（owner）：颜色不需要实时，
取色器关闭时所见即所得即可**——回调里应用并保存；取消回调（初始色）等于无操作。R/G/B/A 数值框能否键入：未报，待补。
补（owner 实测 + 截图，MEASURED）：四个 **0–255 整数框可直接键入**（alpha 0.8 显示为 204，即 ×255）；布局：NEW/CURRENT
色块、色轮、竖向 Value 滑条、OPACITY 横滑条、四数值框、Accept/Cancel；屏幕居中准模态。决定：复用 `COLOR_PICKER`，不自建。

**S4 LAM 独立控件**（离线，LAM r43 源码，DOCUMENTED）
入口：`LAMCreateControl.colorpicker(parent, data, name)`（controls/colorpicker.lua:57）、`LAMCreateControl.slider(…)`。
独立创建配方：`CreateBaseControl` 令 `control.panel = parent.panel or parent`，随后 `RegisterForRefreshIfNeeded` 读
`GetTopPanel(parent).data.registerForRefresh`（无 nil 守卫）——parent 必须是**带 `.data = {}` 的宿主控件**，宽度取
`parent:GetWidth() - 60`；`RefreshReloadUIButton` 有 `lam.applyButton` 守卫。
字段：colorpicker 必留 `getFunc()/setFunc(r,g,b,a)`；slider `getFunc/setFunc/min/max/step`，`inputLocation="right"`（源码注明供面板外用）。
行为：colorpicker 点色块 → `COLOR_PICKER:Show(cb,…)`，确认才回调；slider 的 `OnValueChanged` → `HandleValueChanged` 只刷显示，
`setFunc` 仅在 `OnSliderReleased` / 数值框回车时调用（**松手才生效**）。
模拟器跑不了真实 LAM（依赖 ZO 虚拟模板），独立配方在 P4 游戏内验证；模拟器用 `LAMCreateControl` mock 验证我们的调用。
决定（owner，P4 选 B）：颜色工具按钮直接调 `COLOR_PICKER:Show`（LAM 的标签+色块布局不适合衬底）；透明度弹窗自建
`CT_SLIDER`，拖动实时生效，不用 LAM 独立滑条（上面的配方仅作备查）。

**S5 衬底命中**（复用 ACBProbe；用 ADR 实测过的 `SetAlpha(0)`，不用 alpha 0 颜色）
```
/script _bd:SetAlpha(0) _bd:SetMouseEnabled(true) _bd:SetHandler("OnMouseEnter",function() d("enter") end) _bd:SetHandler("OnMouseExit",function() d("exit") end) d("S5 armed")
```
期望：色块不可见；鼠标移到被聊天窗口盖住的区域**不**打印；移到露出的区域打印 enter/exit。若用 `$(parent)Backdrop`
重建过，把 `_bd` 换成 `ACBProbeBackdrop`；若全程无打印，再加 `ACBProbe:SetMouseEnabled(true)`（单变量）。
ADR 已实测 alpha 0 可命中；此处验证的是与原生 UI 的上下关系。清理：`/script ACBProbe:SetHidden(true)`。
S5 首跑（owner）：`S5 armed` 有输出，enter/exit 全无——色块已被 S1 后的清理 `SetHidden(true)`，测量无效；重做：
`/script ACBProbe:SetHidden(false)` 后移鼠标（handler 仍挂着）。
重做（owner，MEASURED）：色块不可见；鼠标在色块区域内移动触发 enter/exit，原话"其输出能够匹配之前色块的区域"。被聊天
窗口盖住的部分是否不触发：未明确，P3 用真实衬底在游戏内再测（聊天区是否可鼠标决定能否"隔着聊天"抓到）。**S5 通过。**
补（owner 实测）：聊天框盖住的区域**没有** enter/exit，命中只到露出处；原话"所以大一圈的衬底是非常必要的"。

## 分期

### P3 设计（2026-12-06；暂定值按建议，owner 可改，全部集中在 `l.CFG` 一张表）

- **衬底**：每个色块外壳的第二个子控件 `$(parent)Handle`，CT_BACKDROP，四边各外扩 24 px（owner：12 px 缩放带 + 12 px 平移环），
  alpha 0（不 hidden）、**自身不取鼠标**；边贴图 `chat_bg_edge.dds` corner=12 就是那条亮带（边色不透明，owner：显示时要明显），**中心全透明**
  （owner：色块区不能有任何染色，要看真实效果）；平移环由子控件 `$(parent)MoveRing` 画（只画边、半透明 0.35、内缩 12）。色块本体永不取鼠标。
  显隐：淡入 150 ms / 淡出 100 ms（拖拽中忽略 exit，ADR 同）。
- **命中区（事件驱动，owner 要求不用 OnUpdate）**：衬底下面 9 个透明（alpha 0）可命中的子区 `$(parent)Zone{NW,N,NE,E,SE,S,SW,W,Pan}`，
  精确铺满衬底：角 24×24，边带 12，其余平移。每个子区的 OnMouseEnter 设该区光标 + 显示；OnMouseExit 时用当时的
  `GetUIMousePosition()` 判断是否已离开衬底矩形，没离开则不动（兄弟子区/按钮的 enter 随后到），离开才隐藏 + 复位光标。
  按钮同理（enter 设默认箭头）。ESO 没有 OnMouseMove（esoui 零处使用）；控件的 OnMouseExit 在鼠标移到其子控件时也会触发。
- **拖拽**（ADR 骨架：不用原生 movable——`StartMoving` 只移动收到按下的控件， defs 无 `StartMouseScaling`）：子区 OnMouseDown
  记起始鼠标与矩形，**仅在按住期间**给衬底挂 OnUpdate 按位移重算——pan = 整体平移，边/角 = 对边固定改尺寸，最小 10 px，
  至少 20 px 留在屏内；期间只改控件（临时 TOPLEFT 锚点 + 尺寸），不动数据；OnMouseUp → 撤 OnUpdate，`setRect`（重选参考点）
  + `applyBlock`，SV 即时写入（设计 4）；然后一次性判断鼠标：在按钮上→箭头，在子区上→该区光标，在衬底外→隐藏。
- **工具按钮**：衬底的子控件，上沿右侧一排：**齿轮 34**（编辑）/ **加号 28**（克隆）/ **红叉 28**（删除，最右）。owner 在游戏里从 8 个 ZOS 三态
  图标中挑的（`/script` 临时摆排）：删除 = `Buttons/decline_{up,over,down}`，编辑 = `SkillsAdvisor/advisor_tabIcon_settings_{up,over,down}`（图形在贴图里
  小且偏下，盒子 34 并上移 3 px 使图形对齐，像素测量），克隆 = `Buttons/plus_{up,over,down}`。悬浮提示用 `InformationTooltip`（ZOS 惯用法
  `InitializeTooltip(InformationTooltip, ctrl, TOPRIGHT, -10, 0, TOPLEFT)`，出现在按钮左侧）。**双击平移区（含色块）= 齿轮**：ZOS XML 元素
  `<OnMouseDoubleClick>`，Lua 里 `SetHandler("OnMouseDoubleClick", fn(self, button))`。
- **克隆**：同色同大小，放在源色块右下各 100 px（owner，原 50）；目标位若已有**完全重合**的色块则再往右下推一节，直到空位（连点几次排成斜线）；
  推出的目标若**有任何部分出屏则不克隆**（owner：不堆在边上），只回一行聊天说明。
- **编辑窗口（P4，owner 决定：颜色与透明度合并一处）**：准模态小窗，出现在色块右上角齿轮旁（上方优先，放不下则下方，
  出屏往左收），**不居中**——居中会盖住色块，滑条的实时预览就看不见。内容：色板（点击 → `COLOR_PICKER:Show`，确认时生效）+
  透明度滑条（自建 `CT_SLIDER`，拖动实时）+ 关闭 X；全屏透明点击捕捉层，点窗外即关。
- **P3 场景（模拟器）**：命中区判定表；平移后 setRect 与参考点重选；四边/四角各自固定对边 + 最小尺寸 + 屏内夹取；
  保存时机（拖动中 SV 不变、松手才变）；拖拽中 OnMouseExit 不隐藏。引擎事实（命中与原生 UI 的上下关系）已由 S5 关闭。

- **P1 spikes**：S1-S5，结果写回本文件；任何一条推翻假设就先改设计。
  状态（2026-12-06）：S1 ✓ S2 ✓ S3 ✓ S5 ✓（游戏内）；S4 ✓（离线，LAM r43）。无假设被推翻；两处修正（GetChild 1 起始、
  子控件命名 `$(parent)`）已写回。S4 结论与 P4 决定见 S4。
- **P2 核心**：容器 + 模型（锚点选择、序列化）+ 持久化 + 命令 + 场景门控；模拟器场景：
  add/delete/持久化、锚点选择（离哪边近选哪边）、改分辨率后的位置换算、场景切换显隐。
  状态（2026-12-06）：逻辑项全部由代码 + LuaLS（0）+ 模拟器闭环（`scenarios/p2_core.lua` 9 条，对上一版 9/9 失败）。
  待 owner 游戏内批量（观感/引擎事实）：① `/acb add` 后色块在聊天窗口等 HUD 之下；② `/script
  d(GuiRoot:GetChild(1):GetName())` 加载后与地图开关后都是 `ACBContainer`；③ 聚焦聊天框时色块不闪；
  ④ 地图/背包/Esc 菜单里隐藏，回来后显示；⑤ `/acb add|list|delete` 与 `/reloadui` 后保留；⑥ 改分辩率后位置跟随参考边。
  批量结果（2026-12-06，owner 实测，2560×1369 根，scale 1）：①②③④⑥ 通过；⑤ 通过，list 整行改为链接 + 抬头；
  ⓪ 加载提示：PLAYER_ACTIVATED 时打不出来（聊天容器尚未建，路由无队列）。照 LUIE 的做法（`ChatOutput:
  OnChatSystemPlayerActivatedDeferred`）：PLAYER_ACTIVATED 后 `zo_callLater(…, 0)` 推一帧再打，flag 保证只打一次；
  冷启动 / /reloadui / 换区同一条路径，不挂场景。
  ⑦ 色块未出屏的根因（MEASURED，五个探针）：**ESO 每个锚点同时约束两轴**——点所在轴显式，另一轴隐式居中；两个
  单轴锚点时后者覆盖前者，所以 `LEFT -500` 随后被 `TOP 100` 的隐式水平居中覆盖，x 恒为 1280-w/2。修法：每块一个
  组合点锚点（`TOPLEFT/RIGHT/CENTER…`），两轴偏移原样给。模拟器 `resolveRect` 已按此语义重写并锁定实验数字。
  待复测：⑦ 出屏脚本后色块不可见且 `/acb list` 标"在屏幕外"；⓪ 冷启动（非 /reloadui）也能看到加载提示。
  层级补测（2026-12-06，owner 报告 + `/acb debug`）：色块盖住了 LUI 的框架（0/0/0，GuiRoot #50）和 Votan 小地图（挂在 0/0/0 的
  ZO_WorldMap 内），却在聊天窗（1/1/30）之下。dump 显示外壳 wrapper 读 1/0/0（未设的 CT_CONTROL 默认 layer 1），色块面读
  0/0/0 却随外壳落在 layer 1——**未设 = 渲染时继承父控件的有效三元组，`GetDraw*` 对未设只报 0**。修法：我们创建的每个控件都经
  `lowest()` 显式钉到 (DL_BACKGROUND, DT_LOW, 0)。待 owner 复测：色块在 LUI 框架与小地图之下。
  顺序补测（owner）：reload 后容器是 GuiRoot #1，悬停/SetDraw 都不影响，但**点击色块后掉回 #58**（创建位置）——引擎在顶层窗口被点击时
  把它放回创建序。修法：我们自己的点击结束（子区松手、按钮点击）后 `l.ensureFirst()` 插回第一子，hud 场景每次显示再补一次；模拟器
  实现了该归一化规则并有场景。待 owner 复测：点击色块后 `/acb debug` 仍为 #1，LUI 框架与小地图在色块之上。
  按住期间也纠正（owner：按住时层级错、松手恢复）：按下时立刻 `ensureFirst()`，拖拽每帧再查一次。**owner 确认全部正确（2026-12-06）。**
- **P3 状态（2026-12-06）：关单。** 游戏内已确认：九区光标、平移/缩放/夹取、出屏拖拽提交、按钮三态与提示、克隆级推与出屏不克隆、
  重叠穿越只留一个衬底、色块在 LUI/Votan 之下且按住期间亦然。暂定值已定稿于 `l.CFG`（外扩 24 = 带 12 + 环 12，角 24，最小 10，
  屏内保留 20，按钮 28/22/20，克隆 100）。
- **P3 衬底**：靠近显示/离开隐藏、拖拽、窗口式边角缩放（含最小尺寸）、工具按钮布局；
  模拟器场景：命中区判定、拖拽后的锚点重选、缩放四方向各自固定对边、保存时机。
  状态（2026-12-06）：逻辑项闭环（`scenarios/p3_handle.lua` 10 条，LuaLS 0）。首批游戏内反馈（owner）已处理：缩放区太小 → 24/12/24；
  光标进入平移区不更新、松手后指针错 → 改事件驱动子区 + 松手一次性重判；悬浮按钮时衬底消失、色板看不见 → exit 时按位置判断、色板加已验证边框。
  待 owner 游戏内复测：① 缩放带/平移环各 12 px 且视觉可辨，九种光标随位置切换；② 从缩放区移入平移区光标变回移动，松手后指针仍对；
  ② 平移拖拽跟手，松手后 `/reloadui` 位置保留；③ 四边四角各拖一次，对边不动，最小 10 px；④ 整体往左拖，屏内至少留 20 px；
  ⑤ 聊天框盖住色块中部时只有露出的边可抓（S5）；⑥ 上沿右侧三个按钮：色板实时显色、删除可用、颜色/透明度暂无响应（P4）；
  ⑦ 拖拽中移出不停、松手在控件外仍提交；⑧ 边框粗细/颜色、中心微亮的观感一次给意见；⑨ 可选：UI 缩放非 100% 时拖拽仍 1:1。
  已知取舍：衬底外扩 12 px 的环带内点击不到世界（与 ADR 相同）。
- **P4 编辑器 + 面板**：颜色/透明度弹窗、LAM 面板列表；模拟器场景：改色/改透明度实时写入、面板与命令的一致性。
  决定（owner，2026-12-06）：颜色与透明度合并为一个小窗（齿轮/双击打开），不用 LAM 独立控件；位置在色块右上角齿轮上方
  （无余地则下方，出屏内收 8 px），不居中；透明度允许 0%；面板不放克隆。**改为自动隐藏（owner）：鼠标离开窗口即隐藏，
  不要关闭按钮、不要全屏捕捉层**——第一版的捕捉层在双击的第二次松开、滑条拖出去松开、甚至点窗内空白时都会关闭（ESO 的
  松开事件会落到作为父控件的全屏捕捉层上）。锁定：拖滑条期间、数值框有焦点期间不隐藏。外观照抄 ZOS 对话框件：
  `ZO_DefaultBackdrop`（Tooltips/UI-Border.dds + UI-TooltipCenter.dds）、标题 ZoFontWinH2 + horizontalDivider.dds、标签 ZoFontWinH4
  选中色、取色器的色板框/滑条轨道/滑块（旋转 90°）。
  状态（2026-12-06）：**编辑窗口已实现**（`scenarios/p4_editor.lua` 5 条，对上一版 5/5 失败，LuaLS 0）：`ACBEdit` 顶层窗口
  （1/2/0，在聊天窗之上）= 全屏捕捉层 + 300×124 窗口；色板 → `COLOR_PICKER:Show`，期间编辑窗隐藏，确认时写色与透明度并回来
  （取消回调初始值 = 无变化）；自建 `CT_SLIDER`（LAM 配方：`scrollbox_elevator` 滑块、0–100、步 1）拖动实时写；数值框
  （`ZO_EditBackdrop` + `ZO_DefaultEditForBackdrop`）回车生效、钳 0–100；删除色块或 hud 隐藏时关闭。待 owner 游戏内批量。
  编辑窗二版（owner 反馈）：全屏捕捉层在双击第二次松开/滑条拖出松开/点窗内空白时都会关窗（松开事件落到父控件）→ 改为**自动隐藏**
  （鼠标离开即隐藏；拖滑条、数值框聚焦、拖窗口期间锁定），无关闭按钮；外观照抄 ZOS 对话框件；滑条补 `SetOrientation(HORIZONTAL)`
  （CT_SLIDER 默认竖向）；窗口可拖拽（按住空白处）；加提示文字；数值框实时跟随滑条，去掉只读百分比。
  **LAM 面板（owner 决定：极简）**：只做可发现性——使用说明描述 + 「新建色块」+ 「在聊天框列出色块」两个按钮，不做列表；世界内编辑。
  状态（2026-12-06）：面板已实现（`scenarios/p4_panel.lua`）。待 owner 游戏内批量：编辑窗（横向滑条、拖拽、文字、自动隐藏）、面板。
  编辑窗三版（owner 反馈）：ZOS 的 `COLOR_PICKER` 对话框居中会盖住色块 → **自建取色器**（CT_COLORSELECT 色轮+点、竖向明度条 `1-value`、
  横向不透明度条 + 渐变、实时预览、hex）；英文提示被截断（固定高度 + WORD_WRAP，ZOS 从不用）→ 照 LAM 说明文字的做法
  **只设宽度不设高度**；再改为**游标式自动排版**：每段文字放好后用 `GetTextHeight()` 实测高度推进游标，窗口高度 =
  内容底边 + 16（任何翻译折行只撑高不重叠；间距集中在 GAP/SECTION/INSET）；**窗内只留短句，长说明放悬浮提示**
  （标题、Color、RGB、Opacity）。补 RGB 数值框（0–255，回车/失焦生效、钳位、非数字忽略），四个数值框在拖色轮/
  明度条/不透明度条时实时跟随（仅正在输入的框不覆盖）。UI 字符串统一美式英语（color/center）。
  **P4 状态（2026-12-06）：关单。** owner 复测通过（布局、RGB、实时跟随、间距、自适应高度、悬浮提示）。
- **P5 发布准备**：i18n 全量、changelog、esoui 描述（含 AI 使用声明）、上传。
  - [x] i18n 完整性（`scenarios/p5_release.lua`，对上一版失败）：每个 `t()` 键在 en/zh 都有条目、无死条目、zh 运行时可翻译。
    查出并修复：`HOW TO USE` 的键和值在语言包里写成单引号 `'...\\n...'`（字面反斜杠+n），与代码里的真换行键不相等 →
    **中文客户端的面板说明一直是英文且带字面 `\n`**；`Edit block #%d` 缺翻译；`centre` → `center`。
  - [x] 玩家可读文本全部美式英语（代码键、en 值、清单、changelog）；无全局泄漏（顶层无非 local 赋值；二次加载不新增全局）；
    清单形状（DependsOn `>=43`、AddOnVersion 占位、加载顺序）与 changelog 形状（首行版本号）。
  - [x] `changelog` 1.0.0（仅 MEASURED/DOCUMENTED 条目）。
  - [x] esoui 页面已建：ID **5165**（`https://www.esoui.com/downloads/fileinfo.php?id=5165`），v1.0.0 的 zip 由 owner 手工上传，
    `ext.addonId` 已填。`gradle distZip` 内容核对通过（仅插件目录，占位符已替换）。
  - [ ] esoui 页面文字：Description 用 `docs/esoui_description.txt`（BBCode；esoui 无 `[hr]`/`[table]`），
    Changelog 用仓库 `changelog`——**本机 curl 被 Cloudflare 挑战页拦下（`gradle updateChangelog` 无效且报成功）**，需在网页表单粘贴。
  - [x] esoui 描述已起草（功能、用法、命令、说明、致谢：ADR/CraftStore 的衬底想法、LAM、ZOS 贴图；AI 使用声明）。
  - [ ] 发布前游戏内最后一轮：删除 `SavedVariables/AddCustomBackdrops.lua` 冷启动 → add / list / edit / delete → `/reloadui` 保留；设置面板说明为中文（HOW TO USE 修复后）。
  - **v1.0.2（2026-12-07）**：esoui 管理员自动审核报告（Baertram）：① SV 名 `ACBSV` 太短 → 改 `AddCustomBackdrops_SV` +
    一次性迁移（老表若仍由引擎从同一文件加载则拷贝色块——**INFERRED，待游戏内验证**：升级后色块还在即可）；
    ② 链接回调与 `/acb` 改在 `EVENT_ADD_ON_LOADED` 内注册；③ 跨服共享保持（布局与服务器无关，有意）。
    场景：迁移、"不在文件顶层注册"静态检查、清单 SV 名（对上一版 3 条失败）；43/43，LuaLS 0。
  - **v1.0.1（2025-12-06）**：owner 决定其余六种语言自己补齐：de/es/fr/ja/pt/ru 全量翻译（AI 起草，changelog 与 esoui 描述已注明"machine-assisted，欢迎指正"）。
    场景新增"语言包要么为空要么完整"：键集与代码一致、格式占位符一致、运行时逐条能解析（42/42，LuaLS 0）。
- **P5 打磨**：i18n（zh 全量）、游戏内观感一次性批量验证、changelog、esoui 描述（AI 使用声明）、发布。

## 验证纪律

逻辑项由代码 + 类型检查器 + 模拟器闭环，不交给 owner "请验证"；观感项攒到每期末尾一次性批量
给 owner。每个阶段清单清零才算结束。
