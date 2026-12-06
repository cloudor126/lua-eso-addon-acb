-- Scene manager mock (P2). Scenes own fragments; showing a scene hides the fragments only the old
-- scene has and shows the fragments the new scene has that are not already shown. A fragment shared
-- by both scenes is left untouched - esoui zo_scenefragment.lua: "Force Refresh causes a fragment to
-- hide and show again even if it is part of the next scene", i.e. by default it does not.
-- M.log records every Show/Hide ("show ACBContainer" / "hide ACBContainer") so scenarios can prove
-- the absence of a flicker.
local M = {}
M.scenes = {}
M.current = nil
M.log = {}

local function newClass(base)
  local c = setmetatable({}, { __index = base })
  c.__index = c
  c.Subclass = function(self) return newClass(self) end
  c.New = function(self, ...)
    local o = setmetatable({}, self)
    if o.Initialize then o:Initialize(...) end
    return o
  end
  return c
end

local SceneFragment = newClass(nil)
function SceneFragment:Initialize() self.state = SCENE_FRAGMENT_HIDDEN end
function SceneFragment:SetState(s) self.state = s end
function SceneFragment:IsShowing()
  return self.state == SCENE_FRAGMENT_SHOWING or self.state == SCENE_FRAGMENT_SHOWN
end
function SceneFragment:Show() self:OnShown() end
function SceneFragment:Hide() self:OnHidden() end
function SceneFragment:OnShown() self:SetState(SCENE_FRAGMENT_SHOWN) end
function SceneFragment:OnHidden() self:SetState(SCENE_FRAGMENT_HIDDEN) end

local SimpleSceneFragment = SceneFragment:Subclass()
function SimpleSceneFragment:Initialize(control)
  SceneFragment.Initialize(self)
  self.control = control
end
function SimpleSceneFragment:Show()
  self.control:SetHidden(false)
  M.log[#M.log + 1] = "show " .. self.control:GetName()
  self:OnShown()
end
function SimpleSceneFragment:Hide()
  self.control:SetHidden(true)
  M.log[#M.log + 1] = "hide " .. self.control:GetName()
  self:OnHidden()
end

ZO_SceneFragment = SceneFragment
ZO_SimpleSceneFragment = SimpleSceneFragment

local Scene = {}
Scene.__index = Scene
function Scene:GetName() return self.name end
function Scene:AddFragment(f) table.insert(self.fragments, f) end
function Scene:HasFragment(f)
  for _, x in ipairs(self.fragments) do if x == f then return true end end
  return false
end

local SM = {}
SCENE_MANAGER = SM
function SM:GetScene(name)
  local s = M.scenes[name]
  if not s then
    s = setmetatable({ name = name, fragments = {} }, Scene)
    M.scenes[name] = s
  end
  return s
end
function SM:GetCurrentScene() return M.current end
function SM:GetCurrentSceneName() return M.current and M.current.name or nil end
function SM:IsShowing(name) return M.current ~= nil and M.current.name == name end

function M.reset()
  M.scenes, M.log = {}, {}
  M.current = SM:GetScene("loading") -- addons load during the loading screen; hud shows afterwards
end

function M.show(name)
  local nextScene = SM:GetScene(name)
  local old = M.current
  M.current = nextScene
  if old then
    for _, f in ipairs(old.fragments) do
      if not nextScene:HasFragment(f) then f:Hide() end
    end
  end
  for _, f in ipairs(nextScene.fragments) do
    if not f:IsShowing() then f:Show() end
  end
end

return M
