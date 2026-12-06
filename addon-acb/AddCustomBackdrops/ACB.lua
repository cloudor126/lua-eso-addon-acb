local NAME = "AddCustomBackdrops"
local GLOBAL = "ACB" -- the addon's global handle (language packs and other addons use it)
local VERSION = "@@ADDON_VERSION@@"
local SV_NAME = "ACBSV"
local SV_VERSION = 1

-- One-file addon. Sections below are in load order; the manifest loads the language packs
-- (i18n/en.lua, then i18n/$(language).lua) AFTER this file, so putText must exist when they run.
--   1. addon frame + i18n
--   2. saved variables (account-wide)
--   3. block model: new / serialize / apply anchors
--   4. container + layering (GuiRoot's first child, lowest draw triple)
--   5. scene gating (normal gameplay scene only)
--   6. hover panel: drag, window-style edge/corner resize, tool buttons
--   7. editors: colour picker + alpha slider (WYSIWYG)
--   8. settings panel + slash commands
--   9. bootstrap
-- Design contract and phased plan: docs/design.md.

local m = { NAME = NAME, VERSION = VERSION }
_G[GLOBAL] = m -- the only intended global
local l = {}

--========================================
--        1. i18n
--========================================
---@type table<string, string>
local dict = {}

---Register a translation. Key = the English text (also the fallback).
---@type fun(key: string, value: string)
m.putText = function(key, value)
  dict[key] = value
end

---Translate: returns dict[key] or key; extra arguments go through string.format.
---@type fun(key: string, ...): string
m.text = function(key, ...)
  local s = dict[key] or key
  if select("#", ...) == 0 then
    return s
  end
  return string.format(s, ...)
end

---@type fun(key: string, ...): string
local function t(key, ...)
  return m.text(key, ...)
end

--========================================
--        2. saved variables
--================================--------
---@class acb.block
---@field id number stable id, used by commands and the settings list
---@field w number width in UI pixels
---@field h number height in UI pixels
---@field hRef integer anchor point for the horizontal axis: LEFT, RIGHT or CENTER (nearest to the block)
---@field vRef integer anchor point for the vertical axis: TOP, BOTTOM or CENTER
---@field hOff number horizontal offset from hRef (UI pixels)
---@field vOff number vertical offset from vRef (UI pixels)
---@field r number 0..1
---@field g number 0..1
---@field b number 0..1
---@field a number 0..1

---@class acb.sv
---@field blocks acb.block[]

---@type acb.sv
local defaults = {
  blocks = {},
}

l.sv = nil

---@type fun(): acb.sv
l.getSV = function()
  return l.sv
end
m.getSavedVars = l.getSV

---@type fun(): acb.block[]
l.blocks = function()
  return l.sv.blocks
end

--========================================
--        3. block model  (TODO: phase 2 - see docs/design.md)
--========================================

---@type fun(): acb.block
l.newBlock = function()
  local n = 0
  for _, b in ipairs(l.blocks()) do
    if b.id > n then n = b.id end
  end
  -- default block: screen centre, 300x200, dark grey, 80% alpha
  return { id = n + 1, w = 300, h = 200, hRef = CENTER, vRef = CENTER, hOff = 0, vOff = 0, r = 0.12, g = 0.12, b = 0.12, a = 0.8 }
end

---@type fun(id: number)
l.deleteBlock = function(id)
  local blocks = l.blocks()
  for i = #blocks, 1, -1 do
    if blocks[i].id == id then
      table.remove(blocks, i)
    end
  end
end

--========================================
--        4-7. container, scenes, hover panel, editors  (TODO: phases 2-4)
--========================================

--========================================
--        8. settings panel + slash commands
--========================================
l.USAGE = "/acb add | list | delete <n> | help"

---@type fun(msg: string)
local function printLine(msg)
  CHAT_SYSTEM:AddMessage(string.format("|cFFD7B4ACB|r %s", msg))
end

---@type fun(args: string)
l.onSlash = function(args)
  args = (args or ""):gsub("^%s+", ""):gsub("%s+$", "")
  local cmd, rest = args:match("^(%S*)%s*(.*)$")
  if cmd == "" or cmd == "help" then
    printLine(l.USAGE)
  elseif cmd == "add" then
    if not l.sv then
      printLine(t("Not loaded yet."))
      return
    end
    local b = l.newBlock()
    l.blocks()[#l.blocks() + 1] = b
    printLine(string.format("%s #%d", t("Block added"), b.id))
  elseif cmd == "list" then
    for _, b in ipairs(l.blocks()) do
      printLine(string.format("#%d %dx%d", b.id, b.w, b.h))
    end
  elseif cmd == "delete" then
    local id = tonumber(rest)
    if not id then
      printLine(t("Usage:") .. " " .. l.USAGE)
      return
    end
    l.deleteBlock(id)
  else
    printLine(t("Unknown command:") .. " " .. cmd .. " - " .. l.USAGE)
  end
end

--========================================
--        9. bootstrap
--========================================
---@type fun(event: number, name: string)
local function onLoaded(_, name)
  if name ~= NAME then
    return
  end
  EVENT_MANAGER:UnregisterForEvent(NAME, EVENT_ADD_ON_LOADED)
  l.sv = ZO_SavedVars:NewAccountWide(SV_NAME, SV_VERSION, nil, defaults)
end

EVENT_MANAGER:RegisterForEvent(NAME, EVENT_ADD_ON_LOADED, onLoaded)
SLASH_COMMANDS["/acb"] = l.onSlash
