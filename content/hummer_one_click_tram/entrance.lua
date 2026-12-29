-- 入口の道を、トラムも通れる自前の道の型に替える。
local M = {}

local OWN = "hummer_one_click_tram::/hummer_one_click_tram/street/entrance_%s_%s.street_template"

-- バニラが構内側の道に使う型は、1940 年を境に名前の付け方から違う。
-- ind_entrance_old_country は外の道と交差する側だけで、そこは全部自由な辺。
local AGE = {
	["::/infrastructure/street/country/ind_country_old_small.street_template"] = "old",
	["::/infrastructure/street/constructions/ind_entrance_new_country.street_template"] = "new",
}
local TRACK = {normal = "YES", electric = "ELECTRIC"}

-- 替える辺ごとの params（新しい表）。edgeLists には触らない。
function M.changes(result, mode)
	local out = {}
	if type(result) ~= "table" or type(result.edgeLists) ~= "table" or not TRACK[mode] then return out end
	for _, list in ipairs(result.edgeLists) do
		local params = type(list) == "table" and list.type == "STREET" and list.params
		local age = type(params) == "table" and AGE[params.type]
		if age and type(list.edges) == "table" and #list.edges > 0 then
			local free = type(list.freeNodes) == "table" and #list.freeNodes or 0
			-- 節が全部自由な辺は、産業ではなくプレイヤーの道になる。
			if free < #list.edges then
				local changed = {}
				for key, value in pairs(params) do changed[key] = value end
				changed.type = OWN:format(age, mode)
				if changed.tramTrackType == nil or changed.tramTrackType == "NO" then changed.tramTrackType = TRACK[mode] end
				out[#out + 1] = {list = list, params = changed}
			end
		end
	end
	return out
end

return M
