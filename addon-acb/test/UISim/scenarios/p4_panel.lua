-- P4 settings panel: discoverability only (owner): a how-to description, a new-block button and a
-- list-in-chat button; everything else happens in the world.
H.test("LAM panel: registered under the addon name with a how-to text and two buttons that work", function()
  H.reset()
  H.expect.truthy(LibAddonMenu2.panels["ACB_Options"], "panel registered")
  H.expect.eq(LibAddonMenu2.panels["ACB_Options"].name, "AddCustomBackdrops")
  local howto
  for _, e in ipairs(LibAddonMenu2.options) do if e.option.type == "description" then howto = e.option end end
  H.expect.truthy(howto, "how-to description")
  H.expect.truthy(howto.text:find("/acb add", 1, true), "mentions /acb add")
  H.expect.truthy(howto.text:find("double-click", 1, true), "mentions the double-click")
  H.expect.truthy(howto.text:find("/acb list", 1, true), "mentions /acb list")
  H.expect.eq(H.sv().blocks and #H.sv().blocks, 0)
  H.menu("New block").func(); H.tick(1)
  H.expect.eq(#H.sv().blocks, 1, "the button adds a block")
  H.expect.truthy(H.chat()[#H.chat()]:find("Block added #1", 1, true), "with the usual reply")
  H.menu("List blocks in chat").func(); H.tick(1)
  H.expect.truthy(H.chat()[#H.chat()]:find("|H0:ACB:1|h", 1, true), "the list button prints the clickable lines")
  -- no list widgets, no colour pickers: the world is the editor
  local kinds = {}
  for _, e in ipairs(LibAddonMenu2.options) do kinds[e.option.type] = true end
  H.expect.truthy(kinds.description and kinds.button, "description + button")
  H.expect.falsy(kinds.colorpicker or kinds.slider or kinds.dropdown, "no per-block widgets (owner)")
end)
