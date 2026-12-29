-- 何も描かない差し込み。画面の読み込みのときに 1 回、ツールの守りを付けるために使う。
local react = ug_require("::/gui/main/react.lua")
local buttonArea = ug_require("::/gui/main/main_mod_button_area.tl")

local ok, problem = pcall(function()
	ug_require("hummer_one_click_tram::/hummer_one_click_tram/guard_tool.lua").install()
end)
if not ok then debugPrint("One-Click Tram Tracks: " .. tostring(problem)) end

local TramToolGuard = react.RegisterPluginRecipe(buttonArea.MainModButtonAreaExtension, "TramToolGuard", function() end)

function data()
	return {TramToolGuard = TramToolGuard}
end
