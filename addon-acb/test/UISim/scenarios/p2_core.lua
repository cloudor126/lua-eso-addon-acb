-- P2 core: container layering, block views, anchor selection, resolution change, scene gating,
-- commands, persistence. Every state-logic fix in this area ships with a case here that fails on the
-- previous revision (run with ACB_SIM_SRC=<old addon dir> to prove it).
local CONT = "ACBContainer"

local function setRect(b, lt, tp, rg, bt, w, h)
  ACB.layout.setRect(b, lt, tp, rg, bt, w or 1920, h or 1080)
  ACB.applyBlock(b)
end

H.test("container: GuiRoot's first child, lowest draw triple, fills the root, never takes the mouse", function()
  H.reset()
  H.expect.eq(GuiRoot:GetChild(1):GetName(), CONT, "first child of GuiRoot")
  H.expect.eq(H.ctrl(CONT):GetDrawLayer(), DL_BACKGROUND, "draw layer")
  H.expect.eq(H.ctrl(CONT):GetDrawTier(), DT_LOW, "draw tier")
  H.expect.eq(H.ctrl(CONT):GetDrawLevel(), 0, "draw level")
  local l, t, r, b = H.rect(CONT)
  H.expect.eq(l, 0, "left"); H.expect.eq(t, 0, "top")
  H.expect.eq(r, 1920, "right"); H.expect.eq(b, 1080, "bottom")
  H.expect.falsy(H.ctrl(CONT):IsMouseEnabled(), "container mouse")
  H.expect.falsy(H.hidden(CONT), "visible in hud")
end)

H.test("container is hidden during the loading scene and shown when hud arrives", function()
  H.reset({ noHud = true })
  H.expect.truthy(H.hidden(CONT), "hidden while loading")
  H.showScene("hud")
  H.expect.falsy(H.hidden(CONT), "shown with hud")
end)

H.test("add: default block at the middle of the upper half (owner), 300x200, dark grey 80%, no mouse, named under the container", function()
  H.reset()
  H.slash("/acb", "add")
  local sv = H.sv()
  H.expect.eq(#sv.blocks, 1, "one block")
  local view = H.ctrl(CONT .. "Block1")
  H.expect.truthy(view, "view " .. CONT .. "Block1 exists ($(parent) expansion)")
  H.expect.eq(view:GetParent():GetName(), CONT, "parented by the container")
  local l, t, r, b = H.rect(CONT .. "Block1")
  H.expect.eq(l, 810, "left"); H.expect.eq(t, 170, "top: upper-half centre (1080/4 - 100)")
  H.expect.eq(r, 1110, "right"); H.expect.eq(b, 370, "bottom")
  local surface = H.ctrl(CONT .. "Block1Backdrop")
  H.expect.truthy(surface and surface:GetParent() == view, "colour surface is a child of the block wrapper")
  H.expect.eq(H.anchor(CONT .. "Block1Backdrop").point, CENTER, "surface centred on its wrapper (pulse scales about the centre)")
  local c = surface.centerColor
  H.expect.near(c[1], 0.12, 1e-9, "r"); H.expect.near(c[4], 0.8, 1e-9, "a")
  H.expect.falsy(view:IsMouseEnabled(), "block mouse"); H.expect.falsy(surface:IsMouseEnabled(), "surface mouse")
  H.expect.falsy(H.hidden(CONT .. "Block1"), "visible")
  H.expect.truthy(H.chat()[#H.chat()]:find("|cFFA500[AddCustomBackdrops]|r |cFFFFFFBlock added #1|r", 1, true), "chat: added, orange tag, white text")
end)

H.test("anchor selection: nearest reference per axis, round-trips through rectOf", function()
  local W, Hh = 1920, 1080
  local cases = {
    { 10, 20, 310, 220, LEFT, 10, TOP, 20 }, -- near the top-left corner
    { 1600, 800, 1900, 1000, RIGHT, -20, BOTTOM, -80 }, -- near the bottom-right corner
    { 810, 440, 1110, 640, CENTER, 0, CENTER, 0 }, -- dead centre
    { 900, 500, 1000, 600, CENTER, -10, CENTER, 10 }, -- slightly off centre: centre still nearest
    { 0, 0, 1920, 1080, LEFT, 0, TOP, 0 }, -- full screen: tie goes to the edge
    { 400, 0, 700, 300, LEFT, 400, TOP, 0 }, -- left-of-centre block snaps to the left edge
  }
  for i, c in ipairs(cases) do
    local b = { id = 1, w = 0, h = 0, hRef = CENTER, vRef = CENTER, hOff = 0, vOff = 0 }
    ACB.layout.setRect(b, c[1], c[2], c[3], c[4], W, Hh)
    H.expect.eq(b.hRef, c[5], "case " .. i .. " hRef"); H.expect.eq(b.hOff, c[6], "case " .. i .. " hOff")
    H.expect.eq(b.vRef, c[7], "case " .. i .. " vRef"); H.expect.eq(b.vOff, c[8], "case " .. i .. " vOff")
    H.expect.eq(b.w, c[3] - c[1], "case " .. i .. " w"); H.expect.eq(b.h, c[4] - c[2], "case " .. i .. " h")
    local l, t, r, bt = ACB.layout.rectOf(b, W, Hh)
    H.expect.eq(l, c[1], "case " .. i .. " rect l"); H.expect.eq(t, c[2], "case " .. i .. " rect t")
    H.expect.eq(r, c[3], "case " .. i .. " rect r"); H.expect.eq(bt, c[4], "case " .. i .. " rect b")
  end
end)

H.test("resolution change: offsets are kept, blocks move with their reference edge", function()
  H.reset()
  H.slash("/acb", "add"); H.slash("/acb", "add"); H.slash("/acb", "add")
  local sv = H.sv()
  setRect(sv.blocks[1], 1620, 880, 1920, 1080) -- bottom-right corner
  setRect(sv.blocks[2], 20, 30, 320, 230) -- top-left corner
  -- block 3: explicitly the default placement (the cascade had moved it: #2 and #3 are +100/+200)
  setRect(sv.blocks[3], 810, 170, 1110, 370)
  H.resize(2560, 1440)
  local l, t, r, b = H.rect(CONT .. "Block1")
  H.expect.eq(r, 2560, "right-anchored keeps its distance to the right edge"); H.expect.eq(b, 1440, "... and bottom")
  H.expect.eq(l, 2260, "left"); H.expect.eq(t, 1240, "top")
  l, t, r, b = H.rect(CONT .. "Block2")
  H.expect.eq(l, 20, "left-anchored stays"); H.expect.eq(t, 30, "top-anchored stays")
  l, t, r, b = H.rect(CONT .. "Block3")
  H.expect.eq((l + r) / 2, 1280, "default block follows the new centre x")
  H.expect.eq(t, 170, "... and keeps its distance to the top (upper-half placement)")
  H.resize(1920, 1080)
  l, t, r, b = H.rect(CONT .. "Block1")
  H.expect.eq(l, 1620, "and back"); H.expect.eq(t, 880, "and back")
end)

H.test("scene gating: hud and hudui show the blocks, everything else hides them, hud<->hudui does not flicker", function()
  H.reset()
  H.slash("/acb", "add")
  H.expect.falsy(H.hidden(CONT), "hud: visible")
  local n = #H.sceneLog()
  H.showScene("hudui") -- typing in chat
  H.expect.falsy(H.hidden(CONT), "hudui: visible")
  H.expect.eq(#H.sceneLog(), n, "no Show/Hide between hud and hudui")
  for _, s in ipairs({ "inventory", "worldMap", "interact", "gameMenuInGame" }) do
    H.showScene(s)
    H.expect.truthy(H.hidden(CONT), s .. ": hidden")
    H.expect.truthy(H.hidden(CONT .. "Block1"), s .. ": block hidden with the container")
  end
  H.expect.eq(H.sceneLog()[#H.sceneLog()], "hide " .. CONT, "hidden once for the non-hud scenes")
  H.showScene("hudui")
  H.expect.falsy(H.hidden(CONT), "back in hudui: visible")
  H.expect.eq(H.sceneLog()[#H.sceneLog()], "show " .. CONT, "shown again")
  H.showScene("hud")
  H.expect.falsy(H.hidden(CONT), "back in hud: visible")
end)

H.test("delete: view hidden and pooled, pool reused by the next block, ids keep increasing", function()
  H.reset()
  H.slash("/acb", "add"); H.slash("/acb", "add")
  H.slash("/acb", "delete 1")
  local sv = H.sv()
  H.expect.eq(#sv.blocks, 1, "one block left")
  H.expect.eq(sv.blocks[1].id, 2, "block 2 remains")
  H.expect.truthy(H.hidden(CONT .. "Block1"), "view 1 hidden")
  H.expect.falsy(H.hidden(CONT .. "Block2"), "view 2 visible")
  H.expect.truthy(H.chat()[#H.chat()]:find("Block #1 deleted", 1, true), "chat: deleted")
  H.slash("/acb", "add")
  H.expect.eq(sv.blocks[2].id, 3, "new id is 3")
  H.expect.falsy(H.hidden(CONT .. "Block1"), "pooled view 1 reused for block 3")
  H.expect.falsy(H.ctrl(CONT .. "Block3"), "no third control created")
  H.slash("/acb", "delete 99")
  H.expect.truthy(H.chat()[#H.chat()]:find("No block #99", 1, true), "chat: no such block")
  H.slash("/acb", "delete abc")
  H.expect.truthy(H.chat()[#H.chat()]:find("Usage:", 1, true), "chat: usage for a non-numeric id")
  H.expect.eq(#sv.blocks, 2, "nothing deleted by bad input")
end)

H.test("list: one line per block with geometry, references and colour", function()
  H.reset()
  H.slash("/acb", "list")
  H.expect.truthy(H.chat()[#H.chat()]:find("No blocks", 1, true), "empty list message")
  H.slash("/acb", "add")
  setRect(H.sv().blocks[1], 10, 20, 310, 220)
  H.slash("/acb", "list")
  local n = #H.chat()
  H.expect.truthy(H.chat()[n - 1]:find("|cFFA500[AddCustomBackdrops]|r |cFFFFFFClick a line to make that block pulse:|r", 1, true), "header line: " .. H.chat()[n - 1])
  local line = H.chat()[n]
  H.expect.truthy(line:find("^    |H0:ACB:1|h#1  300x200  L%+10 T%+20  rgb%(31,31,31%) 80%%|h$", 1), "untagged indented row, whole row is the link: " .. line)
end)

H.test("persistence: blocks survive a reload with their geometry and colour", function()
  H.reset()
  H.slash("/acb", "add"); H.slash("/acb", "add")
  local b = H.sv().blocks[2]
  setRect(b, 1620, 880, 1920, 1080)
  b.r, b.g, b.b, b.a = 1, 0, 0, 0.5
  ACB.applyBlock(b)
  H.slash("/acb", "delete 1")
  H.reset({ persistSV = true })
  local sv = H.sv()
  H.expect.eq(#sv.blocks, 1, "one block after reload")
  H.expect.eq(sv.blocks[1].id, 2, "block 2")
  local l, t, r, bt = H.rect(CONT .. "Block1")
  H.expect.eq(l, 1620, "restored left"); H.expect.eq(r, 1920, "restored right")
  local c = H.ctrl(CONT .. "Block1Backdrop").centerColor
  H.expect.eq(c[1], 1, "restored r"); H.expect.near(c[4], 0.5, 1e-9, "restored a")
  H.expect.falsy(H.hidden(CONT .. "Block1"), "restored view visible")
end)

H.test("startup line prints one frame after PLAYER_ACTIVATED (not in the event), once, regardless of scenes", function()
  H.reset({ ticks = 0, noHud = true }) -- no scene show inside reset, so no frame has passed yet
  H.expect.eq(#H.chat(), 0, "not inside the PLAYER_ACTIVATED dispatch")
  H.tick(1)
  H.expect.eq(#H.chat(), 1, "next frame")
  local chat = H.chat()
  H.expect.truthy(chat[1]:find("|cFFA500[AddCustomBackdrops]|r |cFFFFFFAdd Custom Backdrops by |r|c00C000@Cloudor[PC_NA]|r |cFFFFFFv1.0 loaded. Type /acb for help.|r", 1, true), "startup line: " .. chat[1])
  H.fireEvent(EVENT_PLAYER_ACTIVATED) -- every zone load fires it again
  H.showScene("inventory"); H.showScene("hud"); H.showScene("hudui"); H.showScene("hud")
  H.tick(3)
  H.expect.eq(#chat, 1, "never repeated")
end)

H.test("fresh client start (hud already SHOWN before the addon loads): the line still prints once", function()
  H.reset({ freshStart = true, ticks = 0 })
  H.expect.eq(#H.chat(), 0, "not before the next frame")
  H.tick(1)
  H.expect.eq(#H.chat(), 1, "printed one frame after PLAYER_ACTIVATED")
  H.showScene("hudui"); H.showScene("hud")
  H.expect.eq(#H.chat(), 1, "never repeated")
end)

H.test("anchor semantics as the engine measured them (2026-12-06): implicit centring, later anchor decides", function()
  H.reset({ w = 2560, h = 1369 })
  local function probe(name, setAnchors)
    local p = GuiRoot:CreateControl(name, CT_BACKDROP)
    p:SetDimensions(100, 100)
    setAnchors(p)
    return p:resolveRect().l, p:resolveRect().t
  end
  -- experiment 5 in-game: LEFT -200 then TOP 600 -> x centred (1230), y 600
  local l, t = probe("ACBProbeA", function(p) p:SetAnchor(LEFT, GuiRoot, LEFT, -200, 0); p:SetAnchor(TOP, GuiRoot, TOP, 0, 600) end)
  H.expect.eq(l, 1230, "LEFT then TOP: x centred (later anchor's implicit centring wins)"); H.expect.eq(t, 600, "y explicit")
  -- the fix: one combined point, both offsets verbatim
  l, t = probe("ACBProbeB", function(p) p:SetAnchor(TOPLEFT, GuiRoot, TOPLEFT, -200, 600) end)
  H.expect.eq(l, -200, "TOPLEFT combined: x explicit"); H.expect.eq(t, 600, "y explicit")
  -- single-axis alone: other axis centred (ZOS idiom)
  l, t = probe("ACBProbeC", function(p) p:SetAnchor(RIGHT, GuiRoot, RIGHT, -40, 0) end)
  H.expect.eq(l, 2560 - 40 - 100, "RIGHT alone: x explicit"); H.expect.eq(t, 1369 / 2 - 50, "y centred")
  -- order swapped (PREDICTION of the mock's model, to be confirmed in-game): TOP then LEFT -> LEFT wins x
  l, t = probe("ACBProbeD", function(p) p:SetAnchor(TOP, GuiRoot, TOP, 0, 600); p:SetAnchor(LEFT, GuiRoot, LEFT, -200, 0) end)
  H.expect.eq(l, -200, "TOP then LEFT: x explicit (prediction)"); H.expect.eq(t, 1369 / 2 - 50, "y centred (prediction)")
  -- a fill still stretches
  l, t = probe("ACBProbeE", function(p) p:SetAnchor(TOPLEFT, GuiRoot, TOPLEFT, 10, 20); p:SetAnchor(BOTTOMRIGHT, GuiRoot, BOTTOMRIGHT, -10, -20) end)
  H.expect.eq(l, 10, "fill left"); H.expect.eq(t, 20, "fill top")
  local r = H.ctrl("ACBProbeE"):resolveRect(); H.expect.eq(r.r, 2550, "fill right"); H.expect.eq(r.b, 1349, "fill bottom")
end)

H.test("startup line once; /acb and /acb help print the help block", function()
  H.reset()
  local chat = H.chat()
  H.expect.eq(#chat, 1, "one chat line after load")
  H.fireEvent(EVENT_PLAYER_ACTIVATED) -- fires on every zone load and after /reloadui
  H.showScene("inventory"); H.showScene("hud"); H.showScene("hudui"); H.showScene("hud")
  H.expect.eq(#chat, 1, "startup line is not repeated")
  H.slash("/acb", "")
  H.expect.eq(#chat, 7, "help block is 6 lines")
  H.expect.truthy(chat[2]:find("|cFFA500[AddCustomBackdrops]|r |cFFFFFFv1.0 - commands:|r", 1, true), "header: orange tag + white: " .. chat[2])
  for i, cmd in ipairs({ "/acb add", "/acb list", "/acb delete <n>", "/acb help", "/acb debug" }) do
    local row = chat[2 + i]
    H.expect.truthy(row:sub(1, #("    |cFFFFFF" .. cmd)) == "    |cFFFFFF" .. cmd, "untagged row, white command: " .. row)
    H.expect.truthy(row:find("|r  |cC8C8C8", 1, true), "grey description: " .. row)
  end
  H.slash("/acb", "help")
  H.expect.eq(#chat, 13, "help again on /acb help")
  H.slash("/acb", "add"); H.slash("/acb", "debug")
  local n = #chat
  H.expect.truthy(chat[n - 2]:find("container 0/0/0  wrapper 0/0/0  surface 0/0/0  handle 0/0/0", 1, true), "debug: our triples: " .. chat[n - 2])
  H.expect.truthy(chat[n - 1]:find("ACBContainer is #1", 1, true), "debug: container index: " .. chat[n - 1])
  H.expect.truthy(chat[n]:find("#1 ACBContainer 0/0/0", 1, true), "debug: GuiRoot row: " .. chat[n])
  H.slash("/acb", "bogus")
  H.expect.truthy(chat[#chat]:find("Unknown command: bogus", 1, true), "unknown command still shows the usage")
end)

H.test("list lines carry a clickable [#id] link; clicking pulses that block; off-screen blocks are flagged", function()
  H.reset()
  H.slash("/acb", "add")
  local bd = H.ctrl(CONT .. "Block1Backdrop")
  H.slash("/acb", "list")
  local line = H.chat()[#H.chat()]
  local link = line:match("|H0:ACB:1|h.-|h")
  H.expect.truthy(link, "whole-line link in: " .. line)
  H.expect.falsy(line:find("off-screen", 1, true), "on-screen block has no flag")
  H.expect.eq(H.playingCount(), 0, "nothing playing")
  H.expect.eq(H.fireLink(link, 1), true, "click handled")
  H.expect.eq(H.playingCount(), 2, "the pulse + the handle fade-in (the ring goes up with the beat - owner)")
  local h1 = H.ctrl(CONT .. "Block1Handle")
  -- the beat: scale + alpha together, opaque at the top, back to the saved opacity (owner)
  local tl = ACB and nil
  for t in pairs(require("mock.engine").playingTimelines) do tl = t end
  H.expect.eq(tl:GetNumAnimations(), 4, "one beat = scale+alpha up, scale+alpha down")
  H.expect.eq(bd.centerColor[4], 1, "colour alpha parked at 1 during the pulse")
  H.expect.near(bd:GetAlpha(), 0.8, 1e-9, "control alpha carries the opacity at the start")
  local a1, a2 = tl:GetAnimation(0), tl:GetAnimation(1)
  H.expect.eq(a1.endScale, 1.12, "grows"); H.expect.near(a2.endAlpha, 1, 1e-9, "and turns fully opaque")
  H.fireLink(link, 1) -- the chat fires clicked AND mouse-up for one click: a restart, not a stack
  H.expect.eq(H.playingCount(), 2, "restarted, not stacked")
  H.tick(10) -- 1000 ms > one 420 ms beat
  H.expect.eq(H.playingCount(), 0, "pulse finished")
  H.expect.near(h1:GetAlpha(), 0, 1e-9, "the ring came back down (mouse elsewhere)")
  H.expect.near(bd:GetScale(), 1, 1e-9, "scale back to 1")
  H.expect.near(bd.centerColor[4], 0.8, 1e-9, "colour alpha back from the SV")
  H.expect.near(bd:GetAlpha(), 1, 1e-9, "control alpha back to 1")
  -- a block that drifted off-screen: flagged, and still pulseable (it is the rescue case)
  setRect(H.sv().blocks[1], -500, 100, -200, 400)
  H.slash("/acb", "list")
  line = H.chat()[#H.chat()]
  H.expect.truthy(line:find("off-screen", 1, true), "flag in: " .. line)
  H.fireLink(link, 1)
  H.expect.eq(H.playingCount(), 2, "off-screen block still pulses (pulse + ring)")
  -- a stale link (block deleted meanwhile) is handled but does nothing
  H.slash("/acb", "delete 1")
  H.tick(20)
  H.expect.eq(H.fireLink(link, 1), true, "stale link handled")
  H.expect.eq(H.playingCount(), 0, "no pulse for a deleted block")
end)

H.test("/acb add: exact duplicates cascade down-right like clones; when nothing fits nothing is added", function()
  H.reset({ w = 1000, h = 500 })
  H.slash("/acb", "add"); H.slash("/acb", "add"); H.slash("/acb", "add")
  local sv = H.sv()
  H.expect.eq(#sv.blocks, 3, "three blocks")
  local function pos(i) local l, t = H.rect(CONT .. "Block" .. i); return l, t end
  local l1, t1 = pos(1); H.expect.eq(l1, 350, "#1 upper-half centre"); H.expect.eq(t1, 25)
  local l2, t2 = pos(2); H.expect.eq(l2, 450, "#2 one step down-right"); H.expect.eq(t2, 125)
  local l3, t3 = pos(3); H.expect.eq(l3, 550, "#3 two steps"); H.expect.eq(t3, 225)
  H.slash("/acb", "add")
  H.expect.eq(#sv.blocks, 3, "the fourth would leave the screen: not added")
  H.expect.truthy(H.chat()[#H.chat()]:find("No room for a new block", 1, true), "reply")
  H.expect.falsy(H.ctrl(CONT .. "Block4"), "no view")
end)

H.test("SavedVariables renamed ACBSV -> AddCustomBackdrops_SV (esoui review): the legacy table's blocks are copied once; no legacy table = fresh start", function()
  rawset(_G, "ACBSV", { blocks = { { id = 1, w = 10, h = 10, hRef = CENTER, vRef = CENTER, hOff = 0, vOff = 0, r = 1, g = 0, b = 0, a = 1 } } })
  H.reset()
  local sv = H.sv()
  H.expect.eq(#sv.blocks, 1, "the legacy block was copied into the new table")
  H.expect.eq(sv.blocks[1].r, 1, "verbatim")
  H.expect.truthy(H.ctrl(CONT .. "Block1"), "and its view exists")
  rawset(_G, "ACBSV", nil)
  H.reset()
  H.expect.eq(#H.sv().blocks, 0, "no legacy table: a fresh start (no phantom blocks)")
end)

H.test("legacy import is fingerprinted: a foreign ACBSV, a malformed entry, a duplicate id are skipped; only our exact block structure is imported", function()
  local good = { id = 1, w = 10, h = 10, hRef = CENTER, vRef = CENTER, hOff = 0, vOff = 0, r = 1, g = 0, b = 0, a = 1 }
  rawset(_G, "ACBSV", { blocks = { good } }) -- the same key by coincidence, but not our entries
  H.reset()
  H.expect.eq(#H.sv().blocks, 1, "one valid entry")
  rawset(_G, "ACBSV", { something = true }) -- a foreign addon's table of the same name
  H.reset()
  H.expect.eq(#H.sv().blocks, 0, "no blocks key: nothing imported")
  rawset(_G, "ACBSV", { blocks = { { foo = 1 }, "text", 42 } })
  H.reset()
  H.expect.eq(#H.sv().blocks, 0, "nothing that looks like a block: nothing imported")
  rawset(_G, "ACBSV", { blocks = { { id = 1, w = 10, h = 10, hRef = "LEFT", vRef = CENTER, hOff = 0, vOff = 0, r = 1, g = 0, b = 0, a = 1 } } })
  H.reset()
  H.expect.eq(#H.sv().blocks, 0, "a reference that is not one of our anchor constants: skipped")
  rawset(_G, "ACBSV", { blocks = { { id = 1, w = 10, h = 10, hRef = CENTER, vRef = CENTER, hOff = 0, vOff = 0, r = 2, g = 0, b = 0, a = 1 } } })
  H.reset()
  H.expect.eq(#H.sv().blocks, 0, "a color outside 0..1: skipped")
  local bad = { id = 2, w = 10 } -- truncated entry
  local dup = { id = 1, w = 20, h = 20, hRef = CENTER, vRef = CENTER, hOff = 0, vOff = 0, r = 0, g = 1, b = 0, a = 1 }
  rawset(_G, "ACBSV", { blocks = { good, bad, dup } })
  H.reset()
  H.expect.eq(#H.sv().blocks, 1, "the good one only: the truncated entry and the duplicate id are skipped")
  H.expect.eq(H.sv().blocks[1].w, 10, "the first occurrence wins")
  rawset(_G, "ACBSV", nil)
end)
