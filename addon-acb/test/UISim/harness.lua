-- Harness: loads the REAL addon sources (manifest order, tokens substituted) against the mock
-- environment and exposes a scenario API. Nothing here ships with the addon.
local C = require("mock.control")
local E = require("mock.engine")
local S = require("mock.scene")

local H = {}
H.tests = {}
H.srcDir = os.getenv("ACB_SIM_SRC") -- override to run the same scenarios against another revision
H.repoDir = os.getenv("ACB_SIM_REPO") or ("../../")
H.ADDON = "AddCustomBackdrops"

local function readFile(path)
  local f = assert(io.open(path, "rb"), "cannot open " .. path)
  local s = f:read("*a")
  f:close()
  return s
end

-- keep in sync with AddCustomBackdrops/AddCustomBackdrops.txt (the manifest is the truth)
local MANIFEST = { "ACB.lua", "i18n/en.lua" }

function H.loadAddon()
  local base = H.srcDir or (H.repoDir .. H.ADDON .. "/")
  for _, rel in ipairs(MANIFEST) do
    local src = readFile(base .. rel)
    src = src:gsub("@@ADDON_VERSION@@", "1.0"):gsub("@@ADDON_VERSION_NO@@", "010000"):gsub("@@API_VERSION@@", "101052")
    local chunk = assert(loadstring(src, "@" .. rel))
    chunk()
  end
end

-- world ----------------------------------------------------------------------
function H.reset(opts)
  opts = opts or {}
  C.registry = {}
  C.bump()
  E.EM.events, E.updates, E.timers, E.playingTimelines, E.platformStyles = {}, {}, {}, {}, {}
  E.clock = 0
  E.chat = {}
  E.state.gamepad = opts.gamepad or false
  if not opts.persistSV then E.svStore = {} end
  LibAddonMenu2.options, LibAddonMenu2.panels = {}, {} -- options belong to the previous run
  E.onTick = C.bump
  C.rootW, C.rootH, C.rootScale = opts.w or 1920, opts.h or 1080, opts.uiScale or 1
  C.GuiRoot = C.new("GuiRoot", nil, "ROOT")
  C.GuiRoot:SetDimensions(C.rootW, C.rootH)
  GuiRoot = C.GuiRoot
  E.controlRegistry = C.registry
  E.picker = nil
  LINK_HANDLER.callbacks, CALLBACK_MANAGER.callbacks = {}, {} -- a reload starts with fresh callback registries
  S.reset()
  if opts.freshStart then S.show("hud") end -- a fresh client start shows hud BEFORE the addons load
  H.loadAddon()
  E.fire(EVENT_ADD_ON_LOADED, H.ADDON)
  E.fire(EVENT_PLAYER_ACTIVATED)
  if not opts.noHud and not opts.freshStart then H.showScene("hud") end -- /reloadui: loading gives way to hud
  H.tick(opts.ticks or 2)
end

-- scenes ----------------------------------------------------------------------
function H.showScene(name)
  S.show(name)
  H.tick(1)
end
function H.sceneLog() return S.log end

-- screen ----------------------------------------------------------------------
function H.resize(w, h)
  C.rootW, C.rootH = w, h
  C.GuiRoot:SetDimensions(w, h)
  E.fire(EVENT_SCREEN_RESIZED)
  H.tick(1)
end
function H.chat() return E.chat end
function H.fireEvent(event, ...) E.fire(event, ...) end
-- chat links: fire the mouse-up event the way the chat does; returns true when a callback handled it
function H.fireLink(link, button)
  return LINK_HANDLER:FireCallbacks(LINK_HANDLER.LINK_MOUSE_UP_EVENT, link, button or 1, ZO_LinkHandler_ParseLink(link))
end
function H.playingCount()
  local n = 0
  for _ in pairs(E.playingTimelines) do n = n + 1 end
  return n
end

-- mouse / handlers (P3) ---------------------------------------------------------
function H.mouse(x, y) E.mouseX, E.mouseY = x, y end
function H.cursor() return WINDOW_MANAGER:GetMouseCursor() end
function H.fire(name, handler, ...)
  local c = assert(H.ctrl(name), "no control " .. name)
  c:Fire(handler, ...)
end
function H.handlers(name)
  local c = assert(H.ctrl(name), "no control " .. name)
  local out = {}
  for k in pairs(c.handlers) do out[k] = true end
  return out
end
function H.tooltip() return InformationTooltip.text end
-- colour picker (P4): the pending picker dialog, confirm/cancel like the game
function H.picker() return E.picker end
function H.pickerConfirm(r, g, b, a) E.pickerConfirm(r, g, b, a); H.tick(1) end
function H.pickerCancel() E.pickerCancel(); H.tick(1) end
function H.tooltipOwner() return InformationTooltip.owner end

function H.tick(n)
  for _ = 1, (n or 1) do E.tick(100) end
end
function H.gamepad(flag)
  E.state.gamepad = flag and true or false
  E.runPlatformStyles()
  E.fire(EVENT_GAMEPAD_PREFERRED_MODE_CHANGED, E.state.gamepad)
  H.tick(3)
end
function H.slash(cmd, args)
  local fn = assert(SLASH_COMMANDS[cmd], "no slash command " .. cmd)
  fn(args or "")
  H.tick(1)
end

-- menu (LibAddonMenu-2.0 mock) ---------------------------------------------------
function H.menu(namePart, pathPart)
  for _, e in ipairs(LibAddonMenu2.options) do
    local n = e.option.name
    local name = type(n) == "function" and n() or n
    if type(name) == "string" and name:find(namePart, 1, true) and (not pathPart or (e.path or ""):find(pathPart, 1, true)) then
      return e.option, e.path
    end
  end
  return nil
end
function H.menuSet(option, value)
  assert(option, "menu option not found")
  option.setFunc(value)
  H.tick(1)
end
function H.menuOrder()
  local out = {}
  for _, e in ipairs(LibAddonMenu2.options) do out[#out + 1] = (e.option.type or "?") .. ":" .. tostring(e.option.name) end
  return out
end

-- queries ----------------------------------------------------------------------
function H.ctrl(name) return C.registry[name] end
function H.has(name) return C.registry[name] ~= nil end
function H.hidden(name)
  local c = assert(H.ctrl(name), "no control " .. name)
  return c:IsControlHidden()
end
function H.ownHidden(name) return assert(H.ctrl(name), name):IsHidden() end
function H.scale(name) return assert(H.ctrl(name), name):GetScale() end
function H.dims(name) local w, h = assert(H.ctrl(name), name):GetDimensions(); return w, h end
function H.localDims(name)
  local c = assert(H.ctrl(name), name)
  local w, h = c:GetDimensions()
  return w / c:GetScale(), h / c:GetScale()
end
function H.rect(name)
  local c = assert(H.ctrl(name), name)
  local r = c:resolveRect()
  return r.l, r.t, r.r, r.b
end
function H.anchor(name)
  local c = assert(H.ctrl(name), name)
  local valid, point, relTo, relPoint, ox, oy = c:GetAnchor(0)
  if not valid then return nil end
  return { point = point, relTo = relTo and relTo:GetName() or "?", relPoint = relPoint, ox = ox, oy = oy, n = c:GetNumAnchors() }
end
function H.onScreen(name)
  local c = H.ctrl(name)
  if not c or c:IsControlHidden() then return false end
  local l, t, r, b = c:resolveRect().l, c:resolveRect().t, c:resolveRect().r, c:resolveRect().b
  return r > 0 and l < C.rootW and b > 0 and t < C.rootH
end
function H.sv() return ACB.getSavedVars() end

-- assertions -----------------------------------------------------------------------
H.expect = {}
local function fail(msg) error(msg, 2) end
function H.expect.eq(a, b, what) if a ~= b then fail((what or "") .. ": expected " .. tostring(b) .. ", got " .. tostring(a)) end end
function H.expect.ne(a, b, what) if a == b then fail((what or "") .. ": expected ~= " .. tostring(b)) end end
function H.expect.near(a, b, eps, what)
  if math.abs(a - b) > (eps or 0.01) then fail((what or "") .. ": expected " .. tostring(b) .. " +- " .. tostring(eps or 0.01) .. ", got " .. tostring(a)) end
end
function H.expect.truthy(v, what) if not v then fail((what or "") .. ": expected truthy, got " .. tostring(v)) end end
function H.expect.falsy(v, what) if v then fail((what or "") .. ": expected falsy, got " .. tostring(v)) end end

function H.test(name, fn) H.tests[#H.tests + 1] = { name = name, fn = fn } end

function H.run()
  local failed = 0
  for _, t in ipairs(H.tests) do
    local ok, err = xpcall(t.fn, function(e) return debug.traceback(tostring(e), 2) end)
    if ok then
      print("PASS  " .. t.name)
    else
      failed = failed + 1
      print("FAIL  " .. t.name .. "\n      " .. tostring(err):gsub("\n", "\n      "))
    end
  end
  print(string.format("%d tests, %d failed", #H.tests, failed))
  return failed
end

return H
