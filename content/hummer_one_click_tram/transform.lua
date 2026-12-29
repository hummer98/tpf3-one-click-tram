-- 産業の update の結果に、線路・架線・通行をまとめて付ける。
local P = "hummer_one_click_tram::/hummer_one_click_tram/"
local geometry = ug_require(P .. "geometry.lua")
local lanes = ug_require(P .. "lanes.lua")
local routes = ug_require(P .. "routes.lua")
local modes = ug_require(P .. "modes.lua")
local rails = ug_require(P .. "rails.lua")
local poles = ug_require(P .. "poles.lua")
local entrance = ug_require(P .. "entrance.lua")

local M = {}

local done = setmetatable({}, {__mode = "k"})
local poleTable = nil

-- 表が無い・壊れているときも、予備の規則で動く。
function M.readPoleTable()
	if poleTable == nil then
		local ok, value = pcall(ug_require, P .. "pole_table.lua")
		poleTable = ok and type(value) == "table" and value or {}
	end
	return poleTable
end

-- loadScript の名前から表のキーへ。ほかの MOD の産業（<id>::/…）は、名前が似ていても別の形なので nil。
function M.keyOf(fileName)
	local path = type(fileName) == "string" and fileName:match("^::/(.+)$")
	if not path then return nil end
	path = path:gsub("@.*$", "")
	local folder, name = path:match("^(.*/)([^/]*)$")
	if not folder then folder, name = "", path end
	return folder .. name:gsub("%..*$", "")
end

function M.survey(result)
	local collected = lanes.collect(result)
	return routes.find(collected), collected.lanes
end

local function addTo(additions, part, models)
	local list = additions[part]
	if not list then
		list = {}
		additions[part] = list
	end
	for _, model in ipairs(models) do list[#list + 1] = model end
end

local function placed(models, matrix)
	local back = geometry.inverse(matrix)
	if not back then error("a part's transf has no inverse") end
	for _, model in ipairs(models) do model.transf = geometry.multiply(back, model.transf) end
	return models
end

-- 付けたものの内訳を返す。付けるものが無い・もう付いているときは nil。
function M.apply(result, mode, key, tableOverride)
	if (mode ~= "normal" and mode ~= "electric") or type(result) ~= "table" or done[result] then return nil end
	local found, allLanes = M.survey(result)
	if #found.routes == 0 then return nil end

	-- 先に全部計算し、最後にまとめて書く。途中で失敗しても、半分だけ付いた産業にならない。
	local additions, summary = {}, {routes = #found.routes, rails = 0, poles = {}}
	for _, lane in ipairs(found.lanes) do
		local laid = rails.rails(lane)
		summary.rails = summary.rails + #laid
		addTo(additions, lane.part, laid)
		if mode == "electric" then addTo(additions, lane.part, rails.wires(lane)) end
	end
	if mode == "electric" then
		local plan = poles.plan((tableOverride or M.readPoleTable())[key or false], found, allLanes)
		local first = found.lanes[1]
		addTo(additions, first.part, placed(poles.models(plan.poles), first.matrix))
		summary.poles, summary.source, summary.why, summary.skipped = plan.poles, plan.source, plan.why, plan.skipped
		summary.minLane, summary.minPole = poles.clearances(plan.poles, allLanes)
	end
	local streets = entrance.changes(result, mode)

	done[result] = true
	for part, models in pairs(additions) do
		if type(part.models) ~= "table" then part.models = {} end
		for _, model in ipairs(models) do table.insert(part.models, model) end
	end
	for _, lane in ipairs(found.lanes) do
		lane.lane.transportModes = modes.with(lane.lane.transportModes, mode)
	end
	for _, route in ipairs(found.routes) do
		route.terminal.transportModes = modes.with(route.terminal.transportModes, mode)
	end
	for _, change in ipairs(streets) do change.list.params = change.params end
	return summary
end

return M
