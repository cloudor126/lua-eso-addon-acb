-- P3 hover handle: geometry, hit zones, drag/resize math, hover fade + cursor, drag state machine and
-- save timing, clamp, tool buttons, scene inheritance. The engine fact behind the oversized handle
-- (parts covered by mouse-enabled native UI are not hittable) was closed by spike S5.
local CONT = "ACBContainer"
local W, Hh = 1920, 1080
local H1 = CONT .. "Block1Handle"
local MARGIN = 12

local function setup() -- one block at a known place: (600,400)-(900,600), 300x200
  H.reset()
  H.slash("/acb", "add")
  local b = H.sv().blocks[1]
  ACB.layout.setRect(b, 600, 400, 900, 600, W, Hh)
  ACB.applyBlock(b)
  return b
end
local function rect(name) local l, t, r, b = H.rect(name); return l, t, r, b end

H.test("handle: second child of the wrapper (drawn above the surface), extends the margin on all sides, alpha 0, mouse on, handlers wired", function()
  setup()
  local view, h = H.ctrl(CONT .. "Block1"), H.ctrl(H1)
  H.expect.truthy(h, "handle exists ($(parent)Handle)")
  H.expect.eq(h:GetParent(), view, "parented by the wrapper")
  H.expect.eq(view:GetChild(2), h, "second child: drawn above the colour surface")
  local l, t, r, b = rect(H1)
  H.expect.eq(l, 600 - MARGIN, "left"); H.expect.eq(t, 400 - MARGIN, "top")
  H.expect.eq(r, 900 + MARGIN, "right"); H.expect.eq(b, 600 + MARGIN, "bottom")
  H.expect.eq(h:GetAlpha(), 0, "transparent")
  H.expect.falsy(h:IsHidden(), "not hidden: hidden controls get no mouse events")
  H.expect.truthy(h:IsMouseEnabled(), "mouse enabled")
  H.expect.falsy(view:IsMouseEnabled(), "wrapper takes no mouse")
  H.expect.falsy(view.backdrop:IsMouseEnabled(), "colour surface takes no mouse")
  local hs = H.handlers(H1)
  for _, ev in ipairs({ "OnMouseEnter", "OnMouseExit", "OnMouseMove", "OnMouseDown", "OnMouseUp" }) do
    H.expect.truthy(hs[ev], "handler " .. ev)
  end
  H.expect.falsy(hs.OnUpdate, "no OnUpdate until a drag starts")
end)

H.test("tool buttons: 24x24 along the handle's top edge, right-aligned, delete rightmost; swatches show the block's colour/alpha", function()
  local b = setup()
  local del, alpha, colour = H.ctrl(H1 .. "Delete"), H.ctrl(H1 .. "Alpha"), H.ctrl(H1 .. "Colour")
  H.expect.truthy(del and alpha and colour, "three buttons")
  local _, ht, hr = rect(H1)
  local function right(c) local _, _, r = rect(c:GetName()); return r end
  H.expect.eq(right(del), hr - 4, "delete 4 px inside the handle's right edge")
  H.expect.eq(right(alpha), hr - 4 - 24 - 4, "alpha left of delete")
  H.expect.eq(right(colour), hr - 4 - 2 * (24 + 4), "colour left of alpha")
  local _, t = rect(del:GetName())
  H.expect.eq(t, ht + 4, "top 4 px inside the handle's top edge (straddles the block's top edge)")
  for _, c in ipairs({ del, alpha, colour }) do
    local w, hh = H.dims(c:GetName())
    H.expect.eq(w, 24, "button width"); H.expect.eq(hh, 24, "button height")
    H.expect.truthy(c:IsMouseEnabled(), "button takes the mouse")
    H.expect.eq(c:GetParent():GetName(), H1, "child of the handle (hit before the handle itself)")
  end
  H.expect.truthy(del.normalTexture:find("closebutton_up", 1, true), "delete uses the close button texture")
  H.expect.truthy(H.handlers(del:GetName()).OnMouseUp, "delete clickable")
  H.expect.eq(colour.centerColor[1], b.r, "colour swatch shows the colour")
  H.expect.eq(colour.centerColor[4], 1, "colour swatch opaque")
  H.expect.eq(H.ctrl(H1 .. "AlphaFill").centerColor[4], b.a, "alpha swatch shows the alpha")
  H.expect.falsy(H.handlers(colour:GetName()).OnMouseUp, "colour editor arrives in P4")
end)

H.test("hit zones: corners beat edges, edges beat the middle; cursor per zone", function()
  local z = ACB.handle.zoneAt
  H.expect.eq(z(2, 2, 324, 224), "nw", "nw corner"); H.expect.eq(z(322, 2, 324, 224), "ne", "ne corner")
  H.expect.eq(z(2, 222, 324, 224), "sw"); H.expect.eq(z(322, 222, 324, 224), "se")
  H.expect.eq(z(5, 50, 324, 224), "w", "west edge (6 px) outside the 12 px corner"); H.expect.eq(z(319, 50, 324, 224), "e")
  H.expect.eq(z(50, 4, 324, 224), "n"); H.expect.eq(z(50, 220, 324, 224), "s")
  H.expect.eq(z(50, 50, 324, 224), "pan"); H.expect.eq(z(160, 112, 324, 224), "pan")
  H.expect.eq(z(5, 5, 324, 224), "nw", "inside both an edge and a corner zone: the corner wins")
  H.expect.eq(ACB.handle.cursorFor("nw"), MOUSE_CURSOR_RESIZE_NWSE, "cursor nw/se")
  H.expect.eq(ACB.handle.cursorFor("se"), MOUSE_CURSOR_RESIZE_NWSE)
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

H.test("hover: enter fades in with the zone cursor, move re-zones, exit fades out and resets; exit during a drag is ignored", function()
  setup()
  local h = H.ctrl(H1)
  H.mouse(750, 500) -- middle: pan zone
  H.fire(H1, "OnMouseEnter")
  H.expect.eq(H.cursor(), MOUSE_CURSOR_PAN, "pan cursor in the middle")
  H.expect.eq(H.playingCount(), 1, "fade-in playing")
  H.tick(3); H.expect.near(h:GetAlpha(), 1, 1e-9, "faded in")
  H.fire(H1, "OnMouseExit")
  H.expect.eq(H.cursor(), MOUSE_CURSOR_DO_NOT_CARE, "cursor reset")
  H.tick(2); H.expect.near(h:GetAlpha(), 0, 1e-9, "faded out")
  H.mouse(600 - MARGIN + 2, 400 - MARGIN + 2) -- nw corner of the handle
  H.fire(H1, "OnMouseEnter"); H.expect.eq(H.cursor(), MOUSE_CURSOR_RESIZE_NWSE, "corner cursor")
  H.mouse(750, 400 - MARGIN + 3) -- north edge
  H.fire(H1, "OnMouseMove"); H.expect.eq(H.cursor(), MOUSE_CURSOR_RESIZE_NS, "move re-zones")
  H.tick(2); H.expect.near(h:GetAlpha(), 1, 1e-9, "shown")
  H.fire(H1, "OnMouseDown", 1)
  H.expect.truthy(H.handlers(H1).OnUpdate, "drag drives OnUpdate")
  H.fire(H1, "OnMouseExit"); H.tick(2)
  H.expect.near(h:GetAlpha(), 1, 1e-9, "exit during the drag does not hide the handle")
  H.expect.eq(H.cursor(), MOUSE_CURSOR_RESIZE_NS, "cursor kept during the drag")
  H.fire(H1, "OnMouseUp", 1)
  H.expect.falsy(H.handlers(H1).OnUpdate, "OnUpdate removed on release")
  H.expect.eq(H.cursor(), MOUSE_CURSOR_DO_NOT_CARE, "cursor reset on release")
  H.tick(2); H.expect.near(h:GetAlpha(), 1, 1e-9, "still shown until the mouse leaves")
  H.fire(H1, "OnMouseExit"); H.tick(2); H.expect.near(h:GetAlpha(), 0, 1e-9, "then hidden")
end)

H.test("drag pan: follows the mouse frame by frame without touching the saved data; release writes it once with re-selected references", function()
  local b = setup()
  local before = { b.hRef, b.hOff, b.vRef, b.vOff, b.w, b.h }
  H.mouse(750, 500); H.fire(H1, "OnMouseEnter"); H.fire(H1, "OnMouseDown", 1)
  H.mouse(700, 450) -- 50 px up-left
  H.tick(1)
  local l, t, r, bt = rect(CONT .. "Block1")
  H.expect.eq(l, 550, "moved left"); H.expect.eq(t, 350, "moved up"); H.expect.eq(r, 850); H.expect.eq(bt, 550)
  H.expect.eq(b.hRef, before[1], "SV untouched during the drag"); H.expect.eq(b.hOff, before[2]); H.expect.eq(b.vOff, before[4])
  local hl, _, hr = rect(H1); H.expect.eq(hl, 550 - MARGIN, "handle follows"); H.expect.eq(hr, 850 + MARGIN)
  H.mouse(400, 350); H.tick(1)
  l, t, r, bt = rect(CONT .. "Block1"); H.expect.eq(l, 250, "second frame"); H.expect.eq(t, 250)
  H.fire(H1, "OnMouseUp", 1)
  H.expect.falsy(H.handlers(H1).OnUpdate)
  -- (250,250)-(550,450): x -> LEFT 250 (RIGHT -1370, CENTRE -560); y -> CENTRE -190 (TOP 250, BOTTOM -630)
  H.expect.eq(b.hRef, LEFT, "hRef re-selected"); H.expect.eq(b.hOff, 250)
  H.expect.eq(b.vRef, CENTER, "vRef re-selected"); H.expect.eq(b.vOff, -190)
  H.expect.eq(b.w, 300); H.expect.eq(b.h, 200)
  H.expect.eq(H.anchor(CONT .. "Block1").point, LEFT, "re-anchored with the combined point")
  H.tick(1); l, t, r, bt = rect(CONT .. "Block1"); H.expect.eq(l, 250, "stable after release"); H.expect.eq(t, 250)
end)

H.test("drag resize: east edge grows with the left side fixed, nw corner moves both, min size 10, clamp keeps 20 px on screen", function()
  local b = setup()
  H.mouse(909, 500); H.fire(H1, "OnMouseEnter"); H.expect.eq(H.cursor(), MOUSE_CURSOR_RESIZE_EW, "east edge cursor")
  H.fire(H1, "OnMouseDown", 1); H.mouse(959, 530); H.tick(1) -- dx 50, dy ignored
  local l, t, r, bt = rect(CONT .. "Block1")
  H.expect.eq(l, 600, "left fixed"); H.expect.eq(r, 950, "right +50"); H.expect.eq(t, 400); H.expect.eq(bt, 600)
  H.fire(H1, "OnMouseUp", 1)
  H.expect.eq(b.w, 350, "SV width on release"); H.expect.eq(b.h, 200)
  H.mouse(600 - MARGIN + 2, 400 - MARGIN + 2); H.fire(H1, "OnMouseEnter"); H.expect.eq(H.cursor(), MOUSE_CURSOR_RESIZE_NWSE, "nw corner cursor")
  H.fire(H1, "OnMouseDown", 1); H.mouse(640 - MARGIN + 2, 440 - MARGIN + 2); H.tick(1) -- corner 40 px down-right
  l, t, r, bt = rect(CONT .. "Block1")
  H.expect.eq(l, 640, "left +40"); H.expect.eq(t, 440); H.expect.eq(r, 950, "right fixed"); H.expect.eq(bt, 600, "bottom fixed")
  H.fire(H1, "OnMouseUp", 1); H.expect.eq(b.w, 310, "SV width"); H.expect.eq(b.h, 160, "SV height")
  H.mouse(640 - MARGIN + 2, 520); H.fire(H1, "OnMouseEnter"); H.expect.eq(H.cursor(), MOUSE_CURSOR_RESIZE_EW, "west edge cursor")
  H.fire(H1, "OnMouseDown", 1); H.mouse(640 + 400, 520); H.tick(1) -- far past the right edge
  l, t, r, bt = rect(CONT .. "Block1"); H.expect.eq(r - l, 10, "min size 10"); H.expect.eq(r, 950, "right fixed")
  H.fire(H1, "OnMouseUp", 1); H.expect.eq(b.w, 10)
  H.mouse(945, 520); H.fire(H1, "OnMouseEnter"); H.expect.eq(H.cursor(), MOUSE_CURSOR_PAN, "10 px wide block: only the pan zone is left")
  H.fire(H1, "OnMouseDown", 1); H.mouse(-5000, 520); H.tick(1)
  l, t, r, bt = rect(CONT .. "Block1"); H.expect.eq(r, 20, "20 px stay on screen"); H.expect.eq(l, 10)
  H.fire(H1, "OnMouseUp", 1); H.expect.eq(b.hOff, 10, "SV: clamped position")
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

H.test("scene gating reaches the handle: hidden with the container in every non-hud scene", function()
  setup()
  H.showScene("inventory"); H.expect.truthy(H.hidden(H1), "handle hidden in inventory")
  H.showScene("hud"); H.expect.falsy(H.hidden(H1), "back in hud")
end)
