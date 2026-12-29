-- 経路の車線に沿ったレールと架線の、部品の並び（部品の座標）。
local geometry = ug_require("hummer_one_click_tram::/hummer_one_click_tram/geometry.lua")

local M = {}

local HERE = "hummer_one_click_tram::/hummer_one_click_tram/models/"
M.RAIL = HERE .. "rail.mdl"
M.WIRE = HERE .. "wire.mdl"
M.WIRE_HEIGHT = 5.1

-- メッシュの長さ（tools/make_models.py と同じ値）。
local RAIL_MESH, WIRE_MESH = 2, 1
-- つなぎ目は、すき間が見えないように重ねる。
M.RAIL_OVERLAP = 0.008

-- error を変えたら、板の高さ（make_models.py の RAIL_HEIGHT）も変える。道の面に沈むため。
local RAIL = {length = 2, error = 0.003}
-- 架線は細く高い所にあり、見て分かるずれは大きい。部品の数を抑えるために粗くする。
local WIRE = {length = 6, error = 0.02}

local MAX_SPLITS = 14

local function straightEnough(curve, from, to, a, b, limit)
	if geometry.distance(a, b) > limit.length then return false end
	for i = 1, 7 do
		local p = geometry.at(curve, from + (to - from) * i / 8)
		-- 標本の間の分だけ、内側で見る。
		if geometry.toSegment(p, a, b) > limit.error * 0.9 then return false end
	end
	return true
end

local function split(curve, from, to, limit, depth, emit)
	local a, b = geometry.at(curve, from), geometry.at(curve, to)
	if depth >= MAX_SPLITS or straightEnough(curve, from, to, a, b, limit) then return emit(a, b) end
	local middle = (from + to) / 2
	split(curve, from, middle, limit, depth + 1, emit)
	split(curve, middle, to, limit, depth + 1, emit)
end

function M.rails(lane)
	local out = {}
	for _, curve in ipairs(lane.curves) do
		split(curve, 0, 1, RAIL, 0, function(a, b)
			local transf = geometry.along(a, b, RAIL_MESH, M.RAIL_OVERLAP)
			if transf then out[#out + 1] = {id = M.RAIL, transf = transf} end
		end)
	end
	return out
end

function M.wire(a, b)
	local transf = geometry.along(a, b, WIRE_MESH, 0, M.WIRE_HEIGHT)
	return transf and {id = M.WIRE, transf = transf}
end

function M.wires(lane)
	local out = {}
	for _, curve in ipairs(lane.curves) do
		split(curve, 0, 1, WIRE, 0, function(a, b) out[#out + 1] = M.wire(a, b) end)
	end
	return out
end

return M
