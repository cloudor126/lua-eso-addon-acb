-- P5 release checks (logic, closed here): i18n completeness, American English in everything the
-- player can read, no global leakage, manifest/changelog shape. Everything is read from the real
-- sources the way the client loads them.
local base = H.srcDir or (H.repoDir .. H.ADDON .. "/")
-- the changelog lives in the project root (always the current one, whatever revision is under test)
local function readChangelog()
  local f = assert(io.open(H.repoDir .. "changelog", "rb"))
  local s = f:read("*a")
  f:close()
  return s
end
local function read(rel)
  local f = assert(io.open(base .. rel, "rb"))
  local s = f:read("*a")
  f:close()
  return s
end

-- a Lua double-quoted literal -> its runtime value. Patterns are Lua 5.1 (no alternation): keys hold
-- no escaped quotes, only \n, so [^"]* is exact for them.
local function unescape(s)
  return (s:gsub("\\(.)", function(c)
    return ({ n = "\n", t = "\t", ['"'] = '"', ["\\"] = "\\" })[c] or c
  end))
end

-- keys of every t("...") in the code, in order of appearance (duplicates kept out)
local function codeKeys()
  local src = read("ACB.lua")
  local keys, seen = {}, {}
  for lit in src:gmatch('%f[%w_]t%("([^"]*)"') do -- a `t(` that is not the tail of format(/print(/hint(
    local k = unescape(lit)
    if not seen[k] then
      seen[k] = true
      keys[#keys + 1] = k
    end
  end
  return keys
end

-- keys of every put("...", ...) in a pack
local function packKeys(rel)
  local src = read(rel)
  local keys, seen = {}, {}
  for lit in src:gmatch('put%(["\']([^"\']*)["\']') do -- either quote style
    local k = unescape(lit)
    if not seen[k] then
      seen[k] = true
      keys[#keys + 1] = k
    end
  end
  return keys
end

-- { key, value } pairs of a pack, either quote style (Lua 5.1: one pass per combination)
local function packEntries(rel)
  local src = read(rel)
  local out, seen = {}, {}
  for _, p in ipairs({ -- long brackets: no escape processing inside
    [=[put%("([^"]*)",%s*"([^"]*)"%)]=], [=[put%('([^']*)',%s*'([^']*)'%)]=],
    [=[put%("([^"]*)",%s*'([^']*)'%)]=], [=[put%('([^']*)',%s*"([^"]*)"%)]=],
  }) do
    for k, v in src:gmatch(p) do
      if not seen[k] then
        seen[k] = true
        out[#out + 1] = { unescape(k), unescape(v) }
      end
    end
  end
  return out
end

local function specs(s) -- the format specifiers, in order: a translation must keep them
  local t = {}
  for d in s:gmatch("%%%a") do t[#t + 1] = d end
  return table.concat(t, ",")
end

local BRITISH = { "colour", "centre", "behaviour", "favour", "grey", "initialise", "organise", "recognise", "licence", "defence", "catalogue" }

H.test("i18n: every t() key has an en and a zh entry, packs hold no dead entries, HOW TO USE translates at runtime", function()
  local keys = codeKeys()
  H.expect.truthy(#keys >= 30, "found the code's keys (" .. #keys .. ")")
  local en, zh = {}, {}
  for _, k in ipairs(packKeys("i18n/en.lua")) do en[k] = true end
  for _, k in ipairs(packKeys("i18n/zh.lua")) do zh[k] = true end
  local missingEn, missingZh = {}, {}
  for _, k in ipairs(keys) do
    if not en[k] then missingEn[#missingEn + 1] = k end
    if not zh[k] then missingZh[#missingZh + 1] = k end
  end
  H.expect.eq(#missingEn, 0, "en entries missing: " .. table.concat(missingEn, " | "))
  H.expect.eq(#missingZh, 0, "zh entries missing: " .. table.concat(missingZh, " | "))
  local code = {}
  for _, k in ipairs(keys) do code[k] = true end
  local deadEn, deadZh = {}, {}
  for k in pairs(en) do if not code[k] then deadEn[#deadEn + 1] = k end end
  for k in pairs(zh) do if not code[k] then deadZh[#deadZh + 1] = k end end
  H.expect.eq(#deadEn, 0, "en entries no longer used: " .. table.concat(deadEn, " | "))
  H.expect.eq(#deadZh, 0, "zh entries no longer used: " .. table.concat(deadZh, " | "))
  -- runtime: the manifest loads en, then $(language); with zh loaded every key translates (a
  -- single-quoted '\n' key would be a literal backslash-n and never match - owner: English panel)
  H.reset()
  local zhSrc = read("i18n/zh.lua"):gsub("@@ADDON_VERSION@@", "1.0")
  assert(loadstring(zhSrc, "@i18n/zh.lua"))()
  local untranslated = {}
  for _, k in ipairs(keys) do
    if ACB.text(k) == k and not k:match("^%A*$") and k ~= "Color" and k ~= "Opacity" and k ~= "RGB" then untranslated[#untranslated + 1] = k end
  end
  H.expect.eq(#untranslated, 0, "zh does not translate: " .. table.concat(untranslated, " | "))
  local howto = ACB.text("HOW TO USE\n- /acb add (or the button below) puts a new block at the upper middle of the screen.\n- Hover a block: a ring appears. Drag the middle to move; drag the 12 px outer band or a corner to resize.\n- Buttons above the block: pencil = edit color and opacity (double-click does the same), + = clone, X = delete.\n- /acb list prints the blocks as clickable lines: click one to make that block pulse - the way to find a block that drifted off-screen.")
  H.expect.truthy(howto:find("使用方法", 1, true), "the panel's description translates (owner: it showed English)")
end)

H.test("other language packs: empty (English fallback) or complete - same keys, same format specifiers, every entry found at runtime", function()
  local keys = codeKeys()
  local codeSet = {}
  for _, k in ipairs(keys) do codeSet[k] = true end
  for _, lang in ipairs({ "de", "es", "fr", "ja", "pt", "ru" }) do
    local rel = "i18n/" .. lang .. ".lua"
    local entries = packEntries(rel)
    H.expect.truthy(#entries == 0 or #entries == #keys, lang .. ": " .. #entries .. " entries for " .. #keys .. " keys (a pack is a stub or complete)")
    if #entries > 0 then
      local problems = {}
      local packSet = {}
      for _, e in ipairs(entries) do
        packSet[e[1]] = true
        if not codeSet[e[1]] then problems[#problems + 1] = "dead: " .. e[1] end
        if specs(e[1]) ~= specs(e[2]) then problems[#problems + 1] = "specifiers: " .. e[1] end
      end
      for _, k in ipairs(keys) do
        if not packSet[k] then problems[#problems + 1] = "missing: " .. k end
      end
      H.expect.eq(#problems, 0, lang .. " problems: " .. table.concat(problems, " | "))
      -- runtime: load en, then the pack (the manifest's order); every key must resolve to the pack's value
      H.reset()
      local chunk = assert(loadstring(read(rel):gsub("@@ADDON_VERSION@@", "1.0"), "@" .. rel))
      chunk()
      local unresolved = {}
      for _, e in ipairs(entries) do
        if ACB.text(e[1]) ~= e[2] then unresolved[#unresolved + 1] = e[1] end
      end
      H.expect.eq(#unresolved, 0, lang .. " entries not found at runtime: " .. table.concat(unresolved, " | "))
    end
  end
end)

H.test("American English in everything the player can read (keys, en values, manifest, changelog)", function()
  local texts = {}
  for _, k in ipairs(codeKeys()) do texts[#texts + 1] = k end
  local en = read("i18n/en.lua")
  local function addEnValues(pat) -- Lua 5.1 has no backreferences: one pass per quote style
    for lit in en:gmatch(pat) do texts[#texts + 1] = unescape(lit) end
  end
  addEnValues('put%("[^"]*",%s*"([^"]*)"')
  addEnValues("put%('[^']*',%s*'([^']*)'")
  texts[#texts + 1] = read("AddCustomBackdrops.txt")
  texts[#texts + 1] = readChangelog()
  local hits = {}
  for _, s in ipairs(texts) do
    for _, w in ipairs(BRITISH) do
      if s:lower():find(w, 1, true) then hits[#hits + 1] = w end
    end
  end
  H.expect.eq(#hits, 0, "British spellings: " .. table.concat(hits, ", "))
end)

H.test("no global leakage: ACB is the only top-level assignment; the addon's globals are ACB.* only", function()
  local src = read("ACB.lua")
  local leaks = {}
  for line in src:gmatch("[^\n]*\n?") do
    local name = line:match("^([A-Za-z_][%w_]*)%s*=") -- column 0, no `local`: a global
    if name then leaks[#leaks + 1] = name end
  end
  H.expect.eq(#leaks, 0, "top-level global assignments: " .. table.concat(leaks, ", "))
  -- esoui review best practices: callbacks and slash commands are registered from EVENT_ADD_ON_LOADED,
  -- never at file scope (a column-0 call is file scope; ours sit inside onLoaded, indented)
  local early = {}
  for line in src:gmatch("[^\n]*\n?") do
    if line:match("^LINK_HANDLER:RegisterCallback%(") or line:match("^SLASH_COMMANDS%[") then early[#early + 1] = line end
  end
  H.expect.eq(#early, 0, "registered at file scope: " .. table.concat(early, " | "))
  local before = {}
  H.reset()
  for k in pairs(_G) do before[k] = true end
  H.reset() -- a second load must not add globals either
  local added = {}
  for k in pairs(_G) do if not before[k] then added[#added + 1] = k end end
  H.expect.eq(#added, 0, "globals added by a reload: " .. table.concat(added, ", "))
end)

H.test("manifest and changelog shape (esoui.com compliance)", function()
  local manifest = read("AddCustomBackdrops.txt")
  H.expect.truthy(manifest:find("## Version: @@ADDON_VERSION@@"), "version placeholder")
  H.expect.truthy(manifest:find("## AddOnVersion: @@ADDON_VERSION_NO@@"), "integer AddOnVersion")
  H.expect.truthy(manifest:find("## DependsOn: LibAddonMenu%-2%.0>=%d+"), "DependsOn uses >= with the library's AddOnVersion")
  H.expect.truthy(manifest:find("## SavedVariables: AddCustomBackdrops_SV"), "SavedVariables declared: full addon name + _SV (esoui review)")
  H.expect.truthy(manifest:find("## APIVersion: 101051 101052"), "API versions for live + pts")
  -- load order in the manifest = ACB.lua, en, then the client language
  local order = {}
  for rel in manifest:gmatch("([^\r\n]+%.lua)\r?\n") do order[#order + 1] = rel end
  H.expect.eq(table.concat(order, ","), "ACB.lua,i18n/en.lua,i18n/$(language).lua", "load order")
  local changelog = readChangelog()
  local first = changelog:match("^[^\r\n]*")
  H.expect.truthy(first:match("^%d+%.%d+%.%d+$"), "changelog's first line is the version: " .. first)
  H.expect.truthy(changelog:find("\n%- "), "changelog has bullet points")
end)
