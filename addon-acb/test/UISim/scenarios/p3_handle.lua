-- P3 hover handle: zone tiling, hit-zone math, drag/resize math, event-driven hover + cursor, drag state
-- machine and save timing (OnUpdate only while held), clamp, tool buttons, scene inheritance. The
-- engine fact behind the oversized handle (parts covered by mouse-enabled native UI are not
-- hittable) was closed by spike S5.
local CONT = "ACBContainer"
local W, Hh = 1920, 1080
local H1 = CONT .. "Block1Handle"
local MARGIN, BAND, CORNER = 24, 12, 24

local function setup() -- one block at a known place: (600,400)-(900,600), 300x200; handle (576,376)-(924,624)
  H.reset()
  H.slash("/acb", "add")
  local b = H.sv().blocks[1]
  ACB.layout.setRect(b, 600, 400, 900, 600, W, Hh)
  ACB.applyBlock(b)
  return b
end
local function rect(name) local l, t, r, b = H.rect(name); return l, t, r, b end
local function Z(name) return H1 .. "Zone" .. name end
-- the engine's event order when the mouse moves from control A to control B: A.OnMouseExit, B.OnMouseEnter
local function moveTo(from, to, x, y)
  H.mouse(x, y)
  if from then H.fire(from, "OnMouseExit") end
  if to then H.fire(to, "OnMouseEnter") end
end

H.test("handle: second child of the wrapper (drawn above the surface), extends the margin, visual only; nine zone children tile it exactly", function()
  setup()
  local view, h = H.ctrl(CONT .. "Block1"), H.ctrl(H1)
  H.expect.truthy(h, "handle exists ($(parent)Handle)")
  H.expect.eq(h:GetParent(), view, "parented by the wrapper")
  H.expect.eq(view:GetChild(2), h, "second child: drawn above the colour surface")
  -- every control we create is pinned to the lowest triple explicitly (an unset CT_CONTROL would
  -- default to layer 1 and render above other addons' 0/0/0 frames - measured with /acb debug)
  local function lowest3(name, c)
    H.expect.eq(c:GetDrawLayer(), 0, name .. " layer"); H.expect.eq(c:GetDrawTier(), 0, name .. " tier"); H.expect.eq(c:GetDrawLevel(), 0, name .. " level")
  end
  lowest3("container", H.ctrl(CONT)); lowest3("wrapper", view); lowest3("surface", view.backdrop); lowest3("handle", h)
  for _, n in ipairs({ "ZonePan", "ZoneNW", "BandTop", "RingLeft", "Delete", "Edit", "Clone" }) do lowest3(n, H.ctrl(H1 .. n)) end
  local l, t, r, b = rect(H1)
  H.expect.eq(l, 600 - MARGIN, "left"); H.expect.eq(t, 400 - MARGIN, "top")
  H.expect.eq(r, 900 + MARGIN, "right"); H.expect.eq(b, 600 + MARGIN, "bottom")
  H.expect.eq(h:GetAlpha(), 0, "transparent")
  H.expect.falsy(h:IsHidden(), "not hidden")
  H.expect.falsy(h:IsMouseEnabled(), "the handle itself takes no mouse: the zones do")
  H.expect.falsy(view:IsMouseEnabled(), "wrapper takes no mouse")
  H.expect.falsy(view.backdrop:IsMouseEnabled(), "colour surface takes no mouse")
  H.expect.eq(h.centerColor[4], 0, "handle itself draws nothing (block area never tinted, owner)")
  -- flat visuals: 4 opaque band strips tiling the outer 12 px, 4 semi-transparent ring strips inside
  local function pieceRect(name, tr)
    local p = H.ctrl(H1 .. name)
    H.expect.truthy(p, name)
    local pl, pt, pr, pb = rect(H1 .. name)
    H.expect.eq(pl, tr[1], name .. " l"); H.expect.eq(pt, tr[2], name .. " t"); H.expect.eq(pr, tr[3], name .. " r"); H.expect.eq(pb, tr[4], name .. " b")
    H.expect.falsy(p:IsMouseEnabled(), name .. " no mouse")
    H.expect.eq(p.ctype, CT_TEXTURE, name .. " is a plain texture: no backdrop edge, no seams")
    H.expect.truthy(p.color and p.color[4], name .. " flat colour")
    H.expect.falsy(p.edgeTexture or p.edgeColor, name .. " no edge at all")
    return p
  end
  H.expect.eq(pieceRect("BandTop", { 576, 376, 924, 388 }).color[4], 1, "band opaque")
  H.expect.eq(pieceRect("BandLeft", { 576, 388, 588, 612 }).color[4], 1, "band opaque")
  H.expect.eq(pieceRect("BandBottom", { 576, 612, 924, 624 }).color[4], 1, "band opaque")
  H.expect.eq(pieceRect("BandRight", { 912, 388, 924, 612 }).color[4], 1, "band opaque")
  local r1 = pieceRect("RingTop", { 588, 388, 912, 400 })
  H.expect.truthy(r1.color[4] > 0 and r1.color[4] < 1, "ring semi-transparent")
  pieceRect("RingLeft", { 588, 400, 600, 600 }); pieceRect("RingBottom", { 588, 600, 912, 612 }); pieceRect("RingRight", { 900, 400, 912, 600 })
  local _, blockTop = rect(CONT .. "Block1")
  H.expect.eq(blockTop, 400, "nothing is drawn over the block: the ring ends at its edge")
  local hs = H.handlers(H1)
  H.expect.falsy(hs.OnMouseEnter or hs.OnMouseExit or hs.OnMouseDown or hs.OnMouseUp or hs.OnUpdate or hs.OnMouseMove, "no handlers on the handle")
  -- zones: exact tiling of (576,376)-(924,624) with band 12 and corner 24
  local tiles = {
    NW = { 576, 376, 600, 400 }, N = { 600, 376, 900, 388 }, NE = { 900, 376, 924, 400 },
    W = { 576, 400, 588, 600 }, Pan = { 588, 388, 912, 612 }, E = { 912, 400, 924, 600 },
    SW = { 576, 600, 600, 624 }, S = { 600, 612, 900, 624 }, SE = { 900, 600, 924, 624 },
  }
  for name, tr in pairs(tiles) do
    local z = H.ctrl(Z(name))
    H.expect.truthy(z, "zone " .. name)
    local zl, zt, zr, zb = rect(Z(name))
    H.expect.eq(zl, tr[1], name .. " l"); H.expect.eq(zt, tr[2], name .. " t"); H.expect.eq(zr, tr[3], name .. " r"); H.expect.eq(zb, tr[4], name .. " b")
    H.expect.eq(z.zone, name == "Pan" and "pan" or name:lower(), name .. " zone tag")
    H.expect.truthy(z:IsMouseEnabled(), name .. " mouse"); H.expect.eq(z:GetAlpha(), 0, name .. " invisible")
    local zs = H.handlers(Z(name))
    for _, ev in ipairs({ "OnMouseEnter", "OnMouseExit", "OnMouseDown", "OnMouseUp" }) do
      H.expect.truthy(zs[ev], name .. " handler " .. ev)
    end
    H.expect.falsy(zs.OnMouseMove, "no OnMouseMove anywhere")
  end
end)

H.test("tool buttons: gear (34) / plus (28) / X (28) along the handle's top edge, right-aligned, X rightmost; tooltips on hover; gear / double-click open the editor", function()
  setup()
  local del, edit, clone = H.ctrl(H1 .. "Delete"), H.ctrl(H1 .. "Edit"), H.ctrl(H1 .. "Clone")
  H.expect.truthy(del and edit and clone, "three buttons")
  local _, ht, hr = rect(H1)
  local function right(c) local _, _, r = rect(c:GetName()); return r end
  H.expect.eq(right(del), hr - 4, "X 4 px inside the handle's right edge")
  H.expect.eq(right(clone), hr - 28, "plus left of X"); H.expect.eq(right(edit), hr - 54, "gear left of plus")
  local _, t = rect(del:GetName())
  local _, _, _, delBottom = rect(del:GetName())
  local _, blockTop, _, blockBottom = rect(CONT .. "Block1")
  H.expect.eq(delBottom, blockTop - 1, "X bottom 1 px above the block (owner: no overlap)")
  H.expect.eq(t, blockTop - 1 - 20, "X top")
  local ew, eh = H.dims(edit:GetName())
  H.expect.eq(ew, 22, "gear box 22x22"); H.expect.eq(eh, 22)
  local _, _, _, editBottom = rect(edit:GetName())
  H.expect.eq(editBottom, delBottom, "gear bottom-aligned with the X")
  for _, c in ipairs({ del, edit, clone }) do
    local _, ct, _, cb = rect(c:GetName())
    H.expect.truthy(cb <= blockTop, c:GetName() .. " does not overlap the block")
    H.expect.truthy(ct >= ht, c:GetName() .. " stays inside the band above the block (owner: nothing sticks out)")
  end
  for _, c in ipairs({ del, edit, clone }) do
    local w, hh = H.dims(c:GetName())
    H.expect.truthy(w >= 20, "button width"); H.expect.truthy(hh >= 20, "button height")
    H.expect.truthy(w <= 24, "button fits the 24 px band")
    H.expect.truthy(c:IsMouseEnabled(), "button takes the mouse")
    H.expect.eq(c:GetParent():GetName(), H1, "child of the handle")
    H.expect.truthy(H.handlers(c:GetName()).OnMouseEnter and H.handlers(c:GetName()).OnMouseExit, "enter/exit for the cursor + tooltip")
    H.expect.truthy(H.handlers(c:GetName()).OnMouseUp, "clickable")
  end
  H.expect.truthy(del.normalTexture:find("decline_up", 1, true), "X = decline (owner's pick #4, three states)")
  H.expect.truthy(del.mouseOverTexture:find("decline_over", 1, true), "X over state")
  H.expect.truthy(edit.normalTexture:find("advisor_tabIcon_settings_up", 1, true), "gear = skills advisor settings (owner's pick #5)")
  H.expect.truthy(edit.mouseOverTexture:find("advisor_tabIcon_settings_over", 1, true), "gear over state")
  H.expect.truthy(edit.pressedTexture:find("advisor_tabIcon_settings_down", 1, true), "gear down state")
  H.expect.truthy(clone.normalTexture:find("plus_up", 1, true), "clone = plus (three states)")
  H.expect.truthy(clone.mouseOverTexture:find("plus_over", 1, true), "plus over state")
  -- tooltips: text per button, anchored left of the button, cleared on exit
  H.mouse(0, 0)
  H.fire(del:GetName(), "OnMouseEnter"); H.expect.eq(H.tooltip(), "Delete block #1", "X tooltip"); H.expect.eq(H.tooltipOwner(), del, "tooltip owned by the X")
  H.fire(del:GetName(), "OnMouseExit"); H.expect.falsy(H.tooltip(), "cleared on exit")
  H.fire(clone:GetName(), "OnMouseEnter"); H.expect.truthy(H.tooltip():find("Clone this block", 1, true), "plus tooltip")
  H.fire(clone:GetName(), "OnMouseExit")
  H.fire(edit:GetName(), "OnMouseEnter"); H.expect.eq(H.tooltip(), "Edit colour and opacity (double-clicking the block does the same)", "gear tooltip mentions the double-click (owner)")
  H.fire(edit:GetName(), "OnMouseExit"); H.expect.falsy(H.tooltip(), "cleared")
  -- the editor entry (P4 opens the window; P3 records the target)
  H.expect.falsy(H.handlers(Z("Pan")).OnDoubleClick, "no OnDoubleClick (the ZOS XML name is OnMouseDoubleClick)")
  H.expect.truthy(H.handlers(Z("Pan")).OnMouseDoubleClick, "the move area handles the double-click")
  H.expect.falsy(H.handlers(Z("N")).OnMouseDoubleClick, "resize zones do not")
  H.fire(edit:GetName(), "OnMouseUp", 2, true); H.expect.falsy(ACB.editorTarget(), "right button ignored")
  H.fire(edit:GetName(), "OnMouseUp", 1, false); H.expect.falsy(ACB.editorTarget(), "release outside ignored")
  H.fire(edit:GetName(), "OnMouseUp", 1, true); H.expect.eq(ACB.editorTarget(), 1, "gear opens the editor for this block")
  H.fire(Z("Pan"), "OnMouseDoubleClick", 2); H.expect.eq(ACB.editorTarget(), 1, "right double-click ignored")
  H.fire(Z("NW"), "OnMouseDoubleClick", MOUSE_BUTTON_INDEX_LEFT); H.expect.eq(ACB.editorTarget(), 1, "corner double-click ignored")
  H.fire(Z("Pan"), "OnMouseDoubleClick", MOUSE_BUTTON_INDEX_LEFT); H.expect.eq(ACB.editorTarget(), 1, "double-click on the move area opens the editor")
  H.slash("/acb", "add")
  H.fire(CONT .. "Block2HandleZonePan", "OnMouseDoubleClick", MOUSE_BUTTON_INDEX_LEFT); H.expect.eq(ACB.editorTarget(), 2, "... for the block actually under the mouse")
end)

H.test("clone button: same colour and size, 100 px right and down (overlap allowed), clamped near the screen edge, saved and listed", function()
  local b = setup()
  b.r, b.g, b.b, b.a = 1, 0.5, 0.25, 0.4; ACB.applyBlock(b)
  H.fire(H1 .. "Clone", "OnMouseUp", 2, true); H.expect.eq(#H.sv().blocks, 1, "right button ignored")
  H.fire(H1 .. "Clone", "OnMouseUp", 1, false); H.expect.eq(#H.sv().blocks, 1, "release outside ignored")
  H.fire(H1 .. "Clone", "OnMouseUp", 1, true)
  local sv = H.sv()
  H.expect.eq(#sv.blocks, 2, "one clone"); H.expect.eq(sv.blocks[2].id, 2, "new id")
  local c = sv.blocks[2]
  H.expect.eq(c.w, 300, "same width"); H.expect.eq(c.h, 200, "same height")
  H.expect.eq(c.r, 1, "same colour"); H.expect.eq(c.g, 0.5); H.expect.eq(c.b, 0.25); H.expect.eq(c.a, 0.4, "same alpha")
  local l, t, r, bt = rect(CONT .. "Block2")
  H.expect.eq(l, 700, "100 px right"); H.expect.eq(t, 500, "100 px down"); H.expect.eq(r, 1000); H.expect.eq(bt, 700)
  H.expect.falsy(H.hidden(CONT .. "Block2"), "clone shown")
  H.expect.truthy(H.chat()[#H.chat()]:find("Block #1 cloned as #2", 1, true), "reply")
  -- clicking again: the first target is taken by #2, so the next clone cascades one step further
  H.fire(H1 .. "Clone", "OnMouseUp", 1, true); H.fire(H1 .. "Clone", "OnMouseUp", 1, true)
  H.expect.eq(#H.sv().blocks, 4, "three clones from block 1")
  local function pos(i) local l, t = rect(CONT .. "Block" .. i); return l, t end
  local l2, t2 = pos(2); local l3, t3 = pos(3); local l4, t4 = pos(4)
  H.expect.eq(l2, 700, "#2 one step"); H.expect.eq(t2, 500)
  H.expect.eq(l3, 800, "#2 occupies the first target: #3 two steps"); H.expect.eq(t3, 600)
  H.expect.eq(l4, 900, "#3 occupies the second: #4 three steps"); H.expect.eq(t4, 700)
  -- cloning #2 (at one step) skips the occupied second step too
  H.fire(CONT .. "Block2HandleClone", "OnMouseUp", 1, true)
  local l5, t5 = pos(5); H.expect.eq(l5, 1000, "from #2: (800,600) is #3's, (900,700) is #4's -> (1000,800)"); H.expect.eq(t5, 800)
  H.expect.eq(#H.sv().blocks, 5, "five blocks: a diagonal row")
  -- near the edge: a clone that would not fit entirely on screen is NOT made (owner: no piling at the edge)
  local c5 = H.sv().blocks[5]
  ACB.layout.setRect(c5, 1860, 1000, 2160, 1200, W, Hh); ACB.applyBlock(c5)
  H.fire(CONT .. "Block5HandleClone", "OnMouseUp", 1, true)
  H.expect.eq(#H.sv().blocks, 5, "no clone: (1960,1100)-(2260,1300) is off-screen")
  H.expect.falsy(H.ctrl(CONT .. "Block6"), "no view created")
  H.expect.truthy(H.chat()[#H.chat()]:find("No room to clone block #5", 1, true), "reply explains why")
  -- but a block whose clone fits is cloned normally
  ACB.layout.setRect(c5, 1400, 700, 1700, 900, W, Hh); ACB.applyBlock(c5)
  H.fire(CONT .. "Block5HandleClone", "OnMouseUp", 1, true)
  H.expect.eq(#H.sv().blocks, 6, "fits entirely: cloned")
  local l6, t6 = pos(6); H.expect.eq(l6, 1500); H.expect.eq(t6, 800)
end)

H.test("hit-zone math (zoneAt/cursorFor stay available for the one-off checks after a drag)", function()
  local z = ACB.handle.zoneAt
  H.expect.eq(z(2, 2, 348, 248), "nw", "nw corner"); H.expect.eq(z(23, 23, 348, 248), "nw", "corner square is 24x24")
  H.expect.eq(z(346, 2, 348, 248), "ne"); H.expect.eq(z(2, 246, 348, 248), "sw"); H.expect.eq(z(346, 246, 348, 248), "se")
  H.expect.eq(z(5, 100, 348, 248), "w", "west band (12 px)"); H.expect.eq(z(343, 100, 348, 248), "e")
  H.expect.eq(z(100, 4, 348, 248), "n"); H.expect.eq(z(100, 244, 348, 248), "s")
  H.expect.eq(z(18, 100, 348, 248), "pan", "inner 12 px ring: move"); H.expect.eq(z(30, 30, 348, 248), "pan")
  H.expect.eq(z(174, 124, 348, 248), "pan", "block centre: move")
  H.expect.eq(z(5, 5, 348, 248), "nw", "corner beats band")
  H.expect.eq(ACB.handle.cursorFor("nw"), MOUSE_CURSOR_RESIZE_NWSE, "cursor nw/se")
  H.expect.eq(ACB.handle.cursorFor("ne"), MOUSE_CURSOR_RESIZE_NESW, "cursor ne/sw")
  H.expect.eq(ACB.handle.cursorFor("n"), MOUSE_CURSOR_RESIZE_NS, "cursor n/s")
  H.expect.eq(ACB.handle.cursorFor("e"), MOUSE_CURSOR_RESIZE_EW, "cursor e/w")
  H.expect.eq(ACB.handle.cursorFor("pan"), MOUSE_CURSOR_PAN, "cursor pan")
end)

H.test("resize math: pan moves everything, edges/corners keep the opposite side, min size clamps on the dragged side; clamp keeps 20 px on screen", function()
  local r = { l = 600, t = 400, r = 900, b = 600 }
  local rs, cl = ACB.handle.resize, ACB.handle.clamp
  local p = rs(r, "pan", 30, -20)
  H.expect.eq(p.l, 630); H.expect.eq(p.t, 380); H.expect.eq(p.r, 930); H.expect.eq(p.b, 580)
  local e = rs(r, "e", 50, 999)
  H.expect.eq(e.l, 600, "east: left fixed"); H.expect.eq(e.r, 950); H.expect.eq(e.t, 400); H.expect.eq(e.b, 600, "dy ignored")
  local w = rs(r, "w", 50, 0); H.expect.eq(w.l, 650); H.expect.eq(w.r, 900, "west: right fixed")
  local n = rs(r, "n", 0, -40); H.expect.eq(n.t, 360); H.expect.eq(n.b, 600, "north: bottom fixed")
  local s = rs(r, "s", 0, 40); H.expect.eq(s.b, 640); H.expect.eq(s.t, 400, "south: top fixed")
  local nw = rs(r, "nw", -10, -10); H.expect.eq(nw.l, 590); H.expect.eq(nw.t, 390); H.expect.eq(nw.r, 900); H.expect.eq(nw.b, 600)
  local se = rs(r, "se", 10, 10); H.expect.eq(se.r, 910); H.expect.eq(se.b, 610); H.expect.eq(se.l, 600); H.expect.eq(se.t, 400)
  local tiny = rs(r, "w", 295, 0); H.expect.eq(tiny.r - tiny.l, 10, "min size: width clamps to 10"); H.expect.eq(tiny.l, 890, "right side fixed")
  local tiny2 = rs(r, "e", -400, 0); H.expect.eq(tiny2.r, 610, "min size with the left side fixed")
  local c1 = cl({ l = -500, t = 100, r = -200, b = 400 }, W, Hh)
  H.expect.eq(c1.r, 20, "off the left: pushed right so 20 px show"); H.expect.eq(c1.l, -280)
  local c2 = cl({ l = 1900, t = 100, r = 2200, b = 400 }, W, Hh); H.expect.eq(c2.l, W - 20, "off the right: pulled left")
  local c3 = cl({ l = 100, t = -300, r = 400, b = -100 }, W, Hh); H.expect.eq(c3.b, 20, "off the top: pushed down")
  local c4 = cl({ l = 100, t = 100, r = 400, b = 300 }, W, Hh)
  H.expect.eq(c4.l, 100, "inside: untouched"); H.expect.eq(c4.t, 100)
end)

H.test("hover is event driven: zone enter sets cursor + fade, exit inside the handle is a no-op, exit outside hides; buttons keep it shown; no OnUpdate while hovering", function()
  setup()
  local h = H.ctrl(H1)
  moveTo(nil, Z("Pan"), 750, 500)
  H.expect.eq(H.cursor(), MOUSE_CURSOR_PAN, "pan cursor in the move area")
  H.expect.eq(H.playingCount(), 1, "fade-in playing")
  H.expect.falsy(H.handlers(H1).OnUpdate, "no per-frame code while hovering")
  H.tick(3); H.expect.near(h:GetAlpha(), 1, 1e-9, "faded in")
  moveTo(Z("Pan"), Z("NW"), 578, 378); H.expect.eq(H.cursor(), MOUSE_CURSOR_RESIZE_NWSE, "nw corner cursor")
  H.expect.near(h:GetAlpha(), 1, 1e-9, "exit inside the handle did not hide it")
  moveTo(Z("NW"), Z("N"), 750, 380); H.expect.eq(H.cursor(), MOUSE_CURSOR_RESIZE_NS, "north band cursor")
  moveTo(Z("N"), Z("Pan"), 750, 392); H.expect.eq(H.cursor(), MOUSE_CURSOR_PAN, "back to pan in the inner ring (the reported stuck-cursor case)")
  moveTo(Z("Pan"), Z("E"), 920, 500); H.expect.eq(H.cursor(), MOUSE_CURSOR_RESIZE_EW, "east band cursor")
  -- onto the delete button (engine: E exit, button enter): shown, arrow cursor
  local dl, dt, dr, db = rect(H1 .. "Delete")
  moveTo(Z("E"), H1 .. "Delete", (dl + dr) / 2, (dt + db) / 2)
  H.expect.near(h:GetAlpha(), 1, 1e-9, "handle stays while over a button")
  H.expect.eq(H.cursor(), MOUSE_CURSOR_DO_NOT_CARE, "the button owns the cursor")
  -- outside: hidden, cursor reset
  moveTo(H1 .. "Delete", nil, 100, 100)
  H.expect.eq(H.cursor(), MOUSE_CURSOR_DO_NOT_CARE, "cursor reset outside")
  H.tick(2); H.expect.near(h:GetAlpha(), 0, 1e-9, "hidden once the mouse is outside")
end)

H.test("overlap: moving from one block into an overlapping block through the shared area hides the first handle (one handle at a time)", function()
  setup()
  H.slash("/acb", "add")
  local b2 = H.sv().blocks[2]
  ACB.layout.setRect(b2, 750, 450, 1050, 650, W, Hh); ACB.applyBlock(b2) -- overlaps block 1's lower-right
  local h1, h2 = H.ctrl(H1), H.ctrl(CONT .. "Block2Handle")
  local H2 = CONT .. "Block2Handle"
  moveTo(nil, Z("Pan"), 700, 450) -- block 1 only
  H.tick(2); H.expect.near(h1:GetAlpha(), 1, 1e-9, "handle 1 shown")
  moveTo(Z("Pan"), H2 .. "ZonePan", 850, 550) -- into the overlap: block 2's pan zone is on top there
  H.expect.near(h1:GetAlpha(), 1, 1e-9, "handle 1 fades out (one frame later it is gone)")
  H.tick(2)
  H.expect.near(h1:GetAlpha(), 0, 1e-9, "handle 1 hidden although the mouse is still inside its rect")
  H.expect.near(h2:GetAlpha(), 1, 1e-9, "handle 2 shown")
  H.expect.eq(H.cursor(), MOUSE_CURSOR_PAN, "pan cursor")
  moveTo(H2 .. "ZonePan", Z("Pan"), 700, 450) -- back into block 1 only
  H.tick(2)
  H.expect.near(h1:GetAlpha(), 1, 1e-9, "handle 1 back"); H.expect.near(h2:GetAlpha(), 0, 1e-9, "handle 2 hidden")
end)

H.test("drag pan: follows the mouse frame by frame (OnUpdate only while held) without touching the saved data; release writes it once with re-selected references", function()
  local b = setup()
  local before = { b.hRef, b.hOff, b.vRef, b.vOff, b.w, b.h }
  moveTo(nil, Z("Pan"), 750, 500)
  H.fire(Z("Pan"), "OnMouseDown", 1)
  H.expect.truthy(H.handlers(H1).OnUpdate, "the held drag drives OnUpdate")
  H.mouse(700, 450); H.tick(1)
  local l, t, r, bt = rect(CONT .. "Block1")
  H.expect.eq(l, 550, "moved left"); H.expect.eq(t, 350, "moved up"); H.expect.eq(r, 850); H.expect.eq(bt, 550)
  H.expect.eq(b.hRef, before[1], "SV untouched during the drag"); H.expect.eq(b.hOff, before[2]); H.expect.eq(b.vOff, before[4])
  local hl, _, hr = rect(H1); H.expect.eq(hl, 550 - MARGIN, "handle follows"); H.expect.eq(hr, 850 + MARGIN)
  H.mouse(400, 350); H.tick(1)
  l, t, r, bt = rect(CONT .. "Block1"); H.expect.eq(l, 250, "second frame"); H.expect.eq(t, 250)
  H.fire(Z("Pan"), "OnMouseUp", 1)
  H.expect.falsy(H.handlers(H1).OnUpdate, "OnUpdate gone with the release")
  -- (250,250)-(550,450): x -> LEFT 250 (RIGHT -1370, CENTRE -560); y -> CENTRE -190 (TOP 250, BOTTOM -630)
  H.expect.eq(b.hRef, LEFT, "hRef re-selected"); H.expect.eq(b.hOff, 250)
  H.expect.eq(b.vRef, CENTER, "vRef re-selected"); H.expect.eq(b.vOff, -190)
  H.expect.eq(b.w, 300); H.expect.eq(b.h, 200)
  H.expect.eq(H.anchor(CONT .. "Block1").point, LEFT, "re-anchored with the combined point")
  H.expect.eq(H.cursor(), MOUSE_CURSOR_PAN, "released over the move area: the cursor is the pan cursor")
  H.tick(1); l, t, r, bt = rect(CONT .. "Block1"); H.expect.eq(l, 250, "stable after release"); H.expect.eq(t, 250)
  H.expect.eq(GuiRoot:GetChild(1):GetName(), CONT, "a click drops the container to its creation position; our mouse-up puts it back first")
end)

H.test("stacking: a click drops the container to its creation position (engine rule); our mouse-up and every hud show put it back first", function()
  H.reset()
  H.slash("/acb", "add")
  local first = function() return GuiRoot:GetChild(1):GetName() end
  H.expect.eq(first(), CONT, "first after load")
  -- a click on a part of our container that has no handler of its own: the engine's normalisation shows
  H.fire(H1 .. "BandTop", "OnMouseUp", 1)
  H.expect.ne(first(), CONT, "engine rule: the clicked top-level window drops back to its creation position")
  -- our own click path: the zone mouse-up restores the position
  H.fire(Z("Pan"), "OnMouseDown", 1)
  H.expect.eq(first(), CONT, "the press itself already re-asserts it (the hold must stack correctly - owner)")
  H.fire(H1 .. "BandTop", "OnMouseUp", 1) -- some other click during the hold displaces it again...
  H.expect.ne(first(), CONT, "displaced mid-drag")
  H.mouse(751, 500); H.tick(1) -- ...and the next drag frame puts it back
  H.expect.eq(first(), CONT, "drag frames keep it first while the button is held")
  H.fire(Z("Pan"), "OnMouseUp", 1)
  H.expect.eq(first(), CONT, "zone mouse-up: still first")
  -- anything else that displaced it is fixed on the next hud show
  H.fire(H1 .. "BandTop", "OnMouseUp", 1)
  H.expect.ne(first(), CONT, "displaced again")
  H.showScene("inventory"); H.showScene("hud")
  H.expect.eq(first(), CONT, "hud show: back first")
  -- buttons too
  H.fire(H1 .. "Delete", "OnMouseUp", 1, false) -- release outside: no action, but the engine normalised on the down... fire a down first
  H.fire(H1 .. "Delete", "OnMouseDown", 1)
  H.expect.ne(first(), CONT, "displaced by the click")
  H.fire(H1 .. "Clone", "OnMouseUp", 1, true)
  H.expect.eq(first(), CONT, "button click: back first (the clone was made too)")
  H.expect.eq(#H.sv().blocks, 2, "clone happened")
end)

H.test("drag out and release outside: shown throughout, committed, then hidden and reset; exit during the drag is ignored", function()
  local b = setup()
  local h = H.ctrl(H1)
  moveTo(nil, Z("Pan"), 750, 500)
  H.fire(Z("Pan"), "OnMouseDown", 1)
  moveTo(Z("Pan"), nil, 1500, 1500) -- the zone's exit fires while the button is held
  H.tick(2)
  H.expect.near(h:GetAlpha(), 1, 1e-9, "exit during the drag does not hide the handle")
  H.expect.eq(H.cursor(), MOUSE_CURSOR_PAN, "cursor kept during the drag")
  H.fire(Z("Pan"), "OnMouseUp", 1)
  H.expect.falsy(H.handlers(H1).OnUpdate, "OnUpdate removed")
  H.tick(2)
  H.expect.near(h:GetAlpha(), 0, 1e-9, "released outside: hidden")
  H.expect.eq(H.cursor(), MOUSE_CURSOR_DO_NOT_CARE, "cursor reset")
  local l, t = rect(CONT .. "Block1")
  H.expect.eq(l, 1350, "committed: clamped rect"); H.expect.eq(t, 1060)
  H.expect.eq(b.hRef, RIGHT, "SV: nearest reference re-selected"); H.expect.eq(b.hOff, -270, "SV written once")
end)

H.test("drag resize: east band grows with the left side fixed, nw corner moves both, min size 10, clamp keeps 20 px on screen", function()
  local b = setup()
  moveTo(nil, Z("E"), 921, 500); H.expect.eq(H.cursor(), MOUSE_CURSOR_RESIZE_EW, "east band cursor")
  H.fire(Z("E"), "OnMouseDown", 1); H.mouse(959, 530); H.tick(1) -- dx 38, dy ignored
  local l, t, r, bt = rect(CONT .. "Block1")
  H.expect.eq(l, 600, "left fixed"); H.expect.eq(r, 938, "right +38"); H.expect.eq(t, 400); H.expect.eq(bt, 600)
  H.fire(Z("E"), "OnMouseUp", 1)
  H.expect.eq(b.w, 338, "SV width on release"); H.expect.eq(b.h, 200)
  moveTo(nil, Z("NW"), 578, 378); H.expect.eq(H.cursor(), MOUSE_CURSOR_RESIZE_NWSE, "nw corner cursor")
  H.fire(Z("NW"), "OnMouseDown", 1); H.mouse(618, 418); H.tick(1) -- corner 40 px down-right
  l, t, r, bt = rect(CONT .. "Block1")
  H.expect.eq(l, 640, "left +40"); H.expect.eq(t, 440); H.expect.eq(r, 938, "right fixed"); H.expect.eq(bt, 600, "bottom fixed")
  H.fire(Z("NW"), "OnMouseUp", 1); H.expect.eq(b.w, 298, "SV width"); H.expect.eq(b.h, 160, "SV height")
  moveTo(nil, Z("W"), 618, 520); H.expect.eq(H.cursor(), MOUSE_CURSOR_RESIZE_EW, "west band cursor")
  H.fire(Z("W"), "OnMouseDown", 1); H.mouse(1040, 520); H.tick(1) -- far past the right edge
  l, t, r, bt = rect(CONT .. "Block1"); H.expect.eq(r - l, 10, "min size 10"); H.expect.eq(r, 938, "right fixed")
  H.fire(Z("W"), "OnMouseUp", 1); H.expect.eq(b.w, 10)
  moveTo(nil, Z("Pan"), 935, 520); H.expect.eq(H.cursor(), MOUSE_CURSOR_PAN, "10 px wide block: the move area is still pan")
  H.fire(Z("Pan"), "OnMouseDown", 1); H.mouse(-5000, 520); H.tick(1)
  l, t, r, bt = rect(CONT .. "Block1"); H.expect.eq(r, 20, "20 px stay on screen"); H.expect.eq(l, 10)
  H.fire(Z("Pan"), "OnMouseUp", 1); H.expect.eq(b.hOff, 10, "SV: clamped position")
end)

H.test("delete button removes the block and replies; right button and a release outside do nothing; the pooled view comes back clean", function()
  setup(); H.slash("/acb", "add")
  local h2 = CONT .. "Block2Handle"
  H.fire(h2 .. "Delete", "OnMouseUp", 2, true); H.expect.eq(#H.sv().blocks, 2, "right button ignored")
  H.fire(h2 .. "Delete", "OnMouseUp", 1, false); H.expect.eq(#H.sv().blocks, 2, "release outside ignored")
  H.fire(H1 .. "Delete", "OnMouseUp", 1, true)
  H.expect.eq(#H.sv().blocks, 1, "block 1 deleted"); H.expect.eq(H.sv().blocks[1].id, 2)
  H.expect.truthy(H.hidden(CONT .. "Block1"), "view hidden")
  H.expect.eq(H.ctrl(H1):GetAlpha(), 0, "handle reset")
  H.expect.truthy(H.chat()[#H.chat()]:find("Block #1 deleted", 1, true), "reply")
  H.slash("/acb", "add")
  H.expect.falsy(H.hidden(CONT .. "Block1"), "pooled view reused")
  H.expect.eq(H.ctrl(H1):GetAlpha(), 0, "reused handle starts transparent")
  H.expect.falsy(H.handlers(H1).OnUpdate, "no stale drag")
end)

H.test("scene gating reaches the handle and zones: hidden with the container in every non-hud scene", function()
  setup()
  H.showScene("inventory"); H.expect.truthy(H.hidden(H1), "handle hidden in inventory"); H.expect.truthy(H.hidden(Z("Pan")), "zones too")
  H.showScene("hud"); H.expect.falsy(H.hidden(H1), "back in hud")
end)
