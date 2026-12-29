-- 全部の産業の update スクリプトに、線路を付ける段を継ぎ足す。中身は script_hook.lua。
local function part(name)
	return ug_require("hummer_one_click_tram::/hummer_one_click_tram/" .. name .. ".lua")
end

local transform = part("transform")
local hook = part("script_hook").new({
	modeOf = part("track_state").modeOf, keyOf = transform.keyOf, apply = transform.apply,
}, function(text) debugPrint(text) end)

local function register()
	addModifier("loadScript", function(...) return hook:load(...) end)
end

function data()
	return {runFn = register}
end
