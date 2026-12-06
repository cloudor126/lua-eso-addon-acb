-- Control mock: enough of ESO's Control API for layout/visibility verification.
-- Geometry: anchors resolve in the PARENT's local space; a child's size in that space is
-- dims x ownScale (x 1/parentScale when inheritScale is false); screen = local x parentScale.
-- SetScale keeps the anchored point fixed because the anchor constraint is solved with the
-- scaled size (measured in game: a bottom-anchored bar grows upward).
local M = {}
M.version = 0
M.registry = {}

local TOP, LEFT, BOTTOM, RIGHT, CENTER = 1, 2, 4, 8, 128
local function has(point, bit)
  return point ~= nil and (point % (2 * bit)) >= bit
end
local function pointX(p, l, r)
  if has(p, RIGHT) then return r end
  if has(p, LEFT) then return l end
  return (l + r) / 2
end
local function pointY(p, t, b)
  if has(p, BOTTOM) then return b end
  if has(p, TOP) then return t end
  return (t + b) / 2
end

local Control = {}
Control.__index = Control
M.Control = Control

local function bump()
  M.version = M.version + 1
end
M.bump = bump

local function new(name, parent, ctype)
  -- name tokens the engine expands (ZOS convention, zo_charactercreatebucket_keyboard.lua:114)
  if type(name) == "string" and parent then
    name = name:gsub("%$%(parent%)", parent.name or ""):gsub("%$%(grandparent%)", parent.parent and parent.parent.name or "")
  end
  local c = setmetatable({
    name = name, ctype = ctype, parent = parent, children = {}, handlers = {},
    hidden = false, alpha = 1, scale = 1, inheritScale = true, inheritAlpha = true,
    -- MEASURED 2026-12-06: a never-set CT_CONTROL defaults to layer 1 (DL_CONTROLS); other types to 0
    dims = nil, anchors = {}, draw = { layer = (ctype == CT_CONTROL) and 1 or 0, tier = 0, level = 0 }, mouseEnabled = false,
    text = "", enabled = true, movable = false, texture = "",
  }, Control)
  if parent then
    table.insert(parent.children, c)
  end
  if parent == M.GuiRoot then
    M.topSeq = (M.topSeq or 0) + 1
    c.seq = M.topSeq -- creation position among GuiRoot children
  end
  if name and name ~= "" then
    M.registry[name] = c
  end
  bump()
  return c
end
M.new = new

-- anchors -------------------------------------------------------------------
function Control:SetAnchor(point, relTo, relPoint, ox, oy)
  ox, oy = ox or 0, oy or 0
  relPoint = relPoint or point
  for _, a in ipairs(self.anchors) do
    if a.point == point then
      a.relTo, a.relPoint, a.ox, a.oy = relTo, relPoint, ox, oy
      bump()
      return
    end
  end
  table.insert(self.anchors, { point = point, relTo = relTo, relPoint = relPoint, ox = ox, oy = oy })
  bump()
end
function Control:SetAnchorFill(target)
  self:ClearAnchors()
  target = target or self.parent
  self.anchors = {
    { point = TOPLEFT, relTo = target, relPoint = TOPLEFT, ox = 0, oy = 0 },
    { point = BOTTOMRIGHT, relTo = target, relPoint = BOTTOMRIGHT, ox = 0, oy = 0 },
  }
  self.dims = nil
  bump()
end
function Control:SetSimpleAnchor(relTo, ox, oy)
  self:SetAnchor(TOPLEFT, relTo, TOPLEFT, ox, oy)
end
function Control:ClearAnchors()
  self.anchors = {}
  bump()
end
function Control:GetNumAnchors()
  return #self.anchors
end
function Control:GetAnchor(i)
  local a = self.anchors[i + 1]
  if not a then return false end
  return true, a.point, a.relTo, a.relPoint, a.ox, a.oy
end

-- dims/scale ---------------------------------------------------------------
function Control:SetDimensions(w, h)
  self.dims = { w, h }
  bump()
end
function Control:SetWidth(w) self.dims = self.dims or {}; self.dims[1] = w; bump() end -- no height: a label wraps and grows
function Control:SetHeight(h) self.dims = self.dims or {}; self.dims[2] = h; bump() end
function Control:ClearDimensions() self.dims = nil; bump() end
function Control:SetScale(s) self.scale = s; bump() end
function Control:GetScale()
  local p = self.parent
  local ps = p and p:GetScale() or M.rootScale
  if self.inheritScale then return ps * self.scale end
  return self.scale
end
function Control:SetInheritScale(b) self.inheritScale = b; bump() end
function Control:GetInheritsScale() return self.inheritScale end

function Control:resolveRect()
  if self._v == M.version then return self._rect end
  local parent = self.parent
  local ps = parent and parent:GetScale() or M.rootScale
  local pr = parent and parent:resolveRect() or { l = 0, t = 0, r = M.rootW, b = M.rootH }
  local sizeMult = self.scale * (self.inheritScale and 1 or 1 / ps)
  local w, h
  if self.dims then
    w = self.dims[1] and self.dims[1] * sizeMult or nil
    h = self.dims[2] and self.dims[2] * sizeMult or nil
  end
  -- a label with a width but no height wraps and takes the text's height (engine behaviour, LAM's recipe)
  if h == nil and w and self.text and #self.text > 0 then
    h = math.max(1, math.ceil(#self.text * 7 / math.max(w, 1))) * 18
  end
  local L, R, T, B, CX, CY
  -- MEASURED 2026-12-06 (in-game probes): every anchor constrains BOTH axes - explicitly on the axes
  -- its point names, implicitly CENTRED on the others (ZOS relies on it: thumb:SetAnchor(LEFT, ...)
  -- is vertically centred). Per axis the latest anchor decides the mode: an edge constraint switches
  -- to edge mode (min and max accumulate: TOPLEFT + BOTTOMRIGHT stretches), a centre constraint
  -- switches to centre mode and discards earlier edges. So LEFT -200 followed by TOP 600 lands
  -- horizontally centred - exactly what the engine did.
  local xc, yc = {}, {}
  for _, a in ipairs(self.anchors) do
    local rel = a.relTo or parent
    if type(rel) ~= "table" then error(("SIM: control %s anchor relTo is %s (%s)"):format(tostring(self.name), type(rel), tostring(rel))) end
    local rr = rel and rel:resolveRect() or pr
    local rl, rt, rright, rb = (rr.l - pr.l) / ps, (rr.t - pr.t) / ps, (rr.r - pr.l) / ps, (rr.b - pr.t) / ps
    local sx, sy = pointX(a.relPoint, rl, rright) + a.ox, pointY(a.relPoint, rt, rb) + a.oy
    if has(a.point, LEFT) then
      if xc.mode ~= "edge" then xc = { mode = "edge" } end
      xc.min = sx
    elseif has(a.point, RIGHT) then
      if xc.mode ~= "edge" then xc = { mode = "edge" } end
      xc.max = sx
    else
      xc = { mode = "center", v = sx }
    end
    if has(a.point, TOP) then
      if yc.mode ~= "edge" then yc = { mode = "edge" } end
      yc.min = sy
    elseif has(a.point, BOTTOM) then
      if yc.mode ~= "edge" then yc = { mode = "edge" } end
      yc.max = sy
    else
      yc = { mode = "center", v = sy }
    end
  end
  local l, t
  w = w or 0
  h = h or 0
  if xc.mode == "edge" then
    if xc.min and xc.max then l, w = xc.min, xc.max - xc.min
    elseif xc.min then l = xc.min
    elseif xc.max then l = xc.max - w
    else l = 0 end
  elseif xc.mode == "center" then l = xc.v - w / 2
  else l = 0 end
  if yc.mode == "edge" then
    if yc.min and yc.max then t, h = yc.min, yc.max - yc.min
    elseif yc.min then t = yc.min
    elseif yc.max then t = yc.max - h
    else t = 0 end
  elseif yc.mode == "center" then t = yc.v - h / 2
  else t = 0 end
  local rect = { l = pr.l + l * ps, t = pr.t + t * ps, r = pr.l + (l + w) * ps, b = pr.t + (t + h) * ps,
    w = w * ps, h = h * ps }
  self._v, self._rect = M.version, rect
  return rect
end
function Control:GetDimensions()
  local r = self:resolveRect()
  return r.w, r.h
end
function Control:GetWidth() local w = self:GetDimensions(); return w end
function Control:GetHeight() local _, h = self:GetDimensions(); return h end
function Control:GetTextHeight() return self:GetHeight() end -- a width-only label: its wrapped height
function Control:GetLeft() return self:resolveRect().l end
function Control:GetTop() return self:resolveRect().t end
function Control:GetRight() return self:resolveRect().r end
function Control:GetBottom() return self:resolveRect().b end
function Control:GetCenter()
  local r = self:resolveRect()
  return (r.l + r.r) / 2, (r.t + r.b) / 2
end

-- visibility ---------------------------------------------------------------
function Control:SetHidden(h) self.hidden = h and true or false end
function Control:IsHidden() return self.hidden end
function Control:IsControlHidden()
  local c = self
  while c do
    if c.hidden then return true end
    c = c.parent
  end
  return false
end
function Control:SetAlpha(a) self.alpha = a end
function Control:GetAlpha()
  local a = self.alpha
  if self.inheritAlpha and self.parent then a = a * self.parent:GetAlpha() end
  return a
end

-- tree ---------------------------------------------------------------------
function Control:GetParent() return self.parent end
function Control:SetParent(p)
  if self.parent then
    for i, c in ipairs(self.parent.children) do
      if c == self then table.remove(self.parent.children, i) break end
    end
  end
  self.parent = p
  if p then table.insert(p.children, self) end
  bump()
end
function Control:GetNumChildren() return #self.children end
-- MEASURED 2026-12-06 in-game: GetChild is 1-based and never returns a nil-named child, although
-- GetNumChildren counts it. Name every child you need to look up (AGENTS.md).
function Control:GetChild(i)
  local n = 0
  for _, c in ipairs(self.children) do
    if c.name and c.name ~= "" then
      n = n + 1
      if n == i then return c end
    end
  end
  return nil
end
function Control:CreateControl(name, ctype) return new(name, self, ctype) end
-- no Control:CreateControlFromVirtual: in the engine it exists on WindowManager only (defs)
-- slider (esoui/LAM usage); SetValue is software and tells the handler why
function Control:SetThumbTexture(...)
  self.thumbTexture = { ... }
  if not self.thumb then self.thumb = new(nil, self, CT_TEXTURE) end
end
function Control:GetThumbTextureControl() return self.thumb end
function Control:SetTextureRotation() end
function Control:SetCenterTexture(file) self.centerTexture = file end
function Control:SetGradientColors(o, ...) self.gradientColors = { orientation = o, ... } end
-- ColorSelect: HSV model. The wheel holds hue/saturation (SetColorAsRGB at the current value), the
-- value axis is SetValue; OnColorSelected fires for USER selections only (software sets are silent).
local function rgb2hsv(r, g, b)
  local mx, mn = math.max(r, g, b), math.min(r, g, b)
  local h = 0
  if mx > mn then
    local d = mx - mn
    if mx == r then h = ((g - b) / d) % 6 elseif mx == g then h = (b - r) / d + 2 else h = (r - g) / d + 4 end
    h = h / 6
  end
  return h, mx == 0 and 0 or (mx - mn) / mx, mx
end
local function hsv2rgb(h, s, v)
  local i = math.floor(h * 6) % 6
  local f = h * 6 - i
  local p, q, t = v * (1 - s), v * (1 - f * s), v * (1 - (1 - f) * s)
  local c = { { v, t, p }, { q, v, p }, { p, v, t }, { p, q, v }, { t, p, v }, { v, p, q } }
  return unpack(c[i + 1])
end
function Control:SetColorAsRGB(r, g, b)
  local h, s, v = rgb2hsv(r, g, b)
  self.hsv = { h = h, s = s, v = v }
end
function Control:GetValue()
  if self.ctype == CT_COLORSELECT then return self.hsv and self.hsv.v or 1 end
  return self.value -- slider
end
function Control:SetValue(v)
  if self.ctype == CT_COLORSELECT then
    if not self.hsv then self.hsv = { h = 0, s = 0, v = v } else self.hsv.v = v end
    self:Fire("OnColorSelected", self:GetColorAsRGB()) -- as the engine does (ZOS's picker relies on it)
    return
  end
  self.value = v -- slider, software
  if self.handlers.OnValueChanged then self.handlers.OnValueChanged(self, v, EVENT_REASON_SOFTWARE) end
end
function Control:GetColorAsRGB() local h = self.hsv or { h = 0, s = 0, v = 1 }; return hsv2rgb(h.h, h.s, h.v) end
function Control:GetFullValuedColorAsRGB() local h = self.hsv or { h = 0, s = 0, v = 1 }; return hsv2rgb(h.h, h.s, 1) end
function Control:SetColorWheelThumbTextureControl(t) self.wheelThumb = t end
function Control:SelectWheelAt(h, s) -- the user drags the pip: the engine fires OnColorSelected
  self.hsv = self.hsv or { v = 1 }
  self.hsv.h, self.hsv.s = h, s
  self:Fire("OnColorSelected", self:GetColorAsRGB())
end
function Control:SetMinMax(lo, hi) self.min, self.max = lo, hi end
function Control:SetOrientation(o) self.orientation = o end
function Control:SetValueStep(step) self.step = step end
function Control:SetMaxInputChars(n) self.maxInputChars = n end
function Control:LoseFocus() self.focused = false end
function Control:GetName() return self.name or "" end
function Control:GetNamedChild(suffix)
  local full = self.name .. suffix
  for _, c in ipairs(self.children) do
    if c.name == full then return c end
  end
  return nil
end
function Control:InsertChildBefore(child, nextChild)
  for i, c in ipairs(self.children) do
    if c == child then table.remove(self.children, i) break end
  end
  for i, c in ipairs(self.children) do
    if c == nextChild then table.insert(self.children, i, child); bump(); return end
  end
  table.insert(self.children, child)
  bump()
end

-- handlers/misc ------------------------------------------------------------
function Control:SetHandler(name, fn) self.handlers[name] = fn end
function Control:GetHandler(name) return self.handlers[name] end
-- MEASURED 2026-12-06 in-game: GuiRoot puts a top-level window back at its CREATION position as soon
-- as it is clicked (hover and SetDraw* change nothing). Modelled here on OnMouseDown/OnMouseUp.
function M.normalizeTop(top)
  local g = M.GuiRoot
  for i, c in ipairs(g.children) do if c == top then table.remove(g.children, i) break end end
  local pos = #g.children + 1
  for i, c in ipairs(g.children) do
    if (c.seq or 0) > (top.seq or 0) then pos = i break end
  end
  table.insert(g.children, pos, top)
  bump()
end
function Control:Fire(name, ...)
  if name == "OnMouseDown" or name == "OnMouseUp" then
    local c, p = self, self.parent
    while p and p.parent do c, p = p.parent, p.parent end
    if p == M.GuiRoot then M.normalizeTop(c) end
  end
  if self.handlers[name] then self.handlers[name](self, ...) end
end
function Control:SetMouseEnabled(b) self.mouseEnabled = b end
function Control:IsMouseEnabled() return self.mouseEnabled end
function Control:SetMovable(b) self.movable = b end
function Control:SetDrawLayer(v) self.draw.layer = v end
function Control:SetDrawTier(v) self.draw.tier = v end
function Control:SetDrawLevel(v) self.draw.level = v end
function Control:GetDrawLayer() return self.draw.layer end
function Control:GetDrawTier() return self.draw.tier end
function Control:GetDrawLevel() return self.draw.level end
function Control:SetDimensionConstraints() end
function Control:SetResizeToFitDescendents() end
function Control:SetResizeToFitConstrains() end
function Control:SetResizeToFitPadding() end
function Control:SetClampedToScreen() end
function Control:SetHorizontalAlignment() end
function Control:SetVerticalAlignment() end
function Control:SetFont() end
function Control:SetWrapMode() end
function Control:SetText(t) self.text = t end
function Control:GetText() return self.text end
function Control:SetColor(r, g, b, a) self.color = { r, g, b, a } end
function Control:SetTexture(t) self.texture = t end
function Control:SetTextureCoords() end
function Control:SetDesaturation(d) self.desaturation = d end
function Control:SetBlendMode() end
function Control:SetCenterColor(r, g, b, a) self.centerColor = { r, g, b, a } end
function Control:SetEdgeColor(r, g, b, a) self.edgeColor = { r, g, b, a } end
function Control:SetEdgeTexture(file, w, h, corner) self.edgeTexture = { file, w, h, corner } end
function Control:SetNormalTexture(t) self.normalTexture = t end
function Control:SetPressedTexture(t) self.pressedTexture = t end
function Control:SetMouseOverTexture(t) self.mouseOverTexture = t end
function Control:SetNormalOffset(x, y) self.normalOffset = { x, y } end
function Control:SetPressedOffset(x, y) self.pressedOffset = { x, y } end
function Control:SetNormalFontColor(r, g, b, a) self.normalFontColor = { r, g, b, a } end
function Control:SetPressedFontColor(r, g, b, a) self.pressedFontColor = { r, g, b, a } end
function Control:SetMouseOverFontColor(r, g, b, a) self.mouseOverFontColor = { r, g, b, a } end
function Control:SetDisabledFontColor(r, g, b, a) self.disabledFontColor = { r, g, b, a } end
-- engine behaviour the addon relies on: SetEnabled(true) re-shows a hidden control
function Control:SetEnabled(e)
  self.enabled = e and true or false
  if self.enabled then self.hidden = false end
end
function Control:IsEnabled() return self.enabled end
function Control:SetHiddenForReason() end
function Control:SetInheritAlpha(b) self.inheritAlpha = b end
function Control:GetInheritsAlpha() return self.inheritAlpha end
function Control:SetExcludeFromResizeToFitExtents() end
function Control:GetAnchorCenter() end

-- WINDOW_MANAGER -----------------------------------------------------------
M.WINDOW_MANAGER = {}
WINDOW_MANAGER = M.WINDOW_MANAGER
function M.WINDOW_MANAGER:CreateControl(name, parent, ctype)
  return new(name, parent, ctype)
end
function M.WINDOW_MANAGER:CreateControlFromVirtual(name, parent, template)
  local c = new(name, parent, nil)
  local apply = rawget(_G, "ApplyTemplateToControl") -- optional in the mock (strict globals)
  if apply then apply(c, template) end
  return c
end
function M.WINDOW_MANAGER:CreateTopLevelWindow(name)
  return new(name, M.GuiRoot, "TOPLEVEL")
end
function M.WINDOW_MANAGER:SetMouseCursor(c) M.cursor = c end
function M.WINDOW_MANAGER:GetMouseCursor() return M.cursor end

return M
