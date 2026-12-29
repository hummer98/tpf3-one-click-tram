local react = ug_require("::/gui/main/react.lua")
local industryWindow = ug_require("::/gui/entity_window/industry/industry_eow.script.tl")
local section = ug_require("hummer_one_click_tram::/hummer_one_click_tram/section.lua")

local TramAccessSection = react.RegisterPluginRecipe(industryWindow.IndustryEowExtensionPoint, "TramAccessSection", section.recipe)

function data()
	return {TramAccessSection = TramAccessSection}
end
