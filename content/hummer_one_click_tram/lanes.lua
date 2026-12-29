-- 産業の update の結果から、トラックかバスが通る車線と、荷の積み降ろし場所を集める。
-- ほかの MOD の産業の結果も通るので、形の違うもの・userdata・循環は、黙って読み飛ばす。
local geometry = ug_require("hummer_one_click_tram::/hummer_one_click_tram/geometry.lua")

local M = {}

function M.isRoad(modes)
	if type(modes) ~= "table" then return false end
	for _, mode in ipairs(modes) do
		if mode == "TRUCK" or mode == "BUS" then return true end
	end
	return false
end

local function vector(value)
	if type(value) ~= "table" then return nil end
	local x, y, z = value[1], value[2], value[3]
	if geometry.finite(x) and geometry.finite(y) and geometry.finite(z) then return {x, y, z} end
	return nil
end

-- 節は 2 つで 1 本の曲線。奇数・0 個・数でない座標なら nil。
local function curvesOf(lane, laneMatrix)
	local nodes = lane.nodes
	if type(nodes) ~= "table" or #nodes < 2 or #nodes % 2 ~= 0 then return nil end
	local curves = {}
	for i = 1, #nodes, 2 do
		local a, b = nodes[i], nodes[i + 1]
		if type(a) ~= "table" or type(b) ~= "table" then return nil end
		local p, t, q, s = vector(a[1]), vector(a[2]), vector(b[1]), vector(b[2])
		if not (p and t and q and s) then return nil end
		curves[#curves + 1] = geometry.moved(laneMatrix, {p, t, q, s})
	end
	return curves
end

local function addPart(out, part, matrix)
	local byNumber = {}
	if type(part.laneLists) == "table" then
		for number, lane in ipairs(part.laneLists) do
			if type(lane) == "table" and M.isRoad(lane.transportModes) then
				local laneMatrix = geometry.matrix(lane.transf)
				local curves = laneMatrix and curvesOf(lane, laneMatrix)
				if curves then
					local entry = {part = part, matrix = matrix, lane = lane, curves = curves, world = {}, length = 0}
					for i, curve in ipairs(curves) do
						entry.world[i] = geometry.moved(matrix, curve)
						entry.length = entry.length + geometry.curveLength(entry.world[i])
					end
					byNumber[number] = entry
					out.lanes[#out.lanes + 1] = entry
				end
			end
		end
	end
	local station = part.station
	if type(station) ~= "table" or type(station.terminals) ~= "table" then return end
	for _, terminal in ipairs(station.terminals) do
		local at = type(terminal) == "table" and M.isRoad(terminal.transportModes) and terminal.vehicleNode
		if type(at) == "table" and type(at[1]) == "number" and type(at[2]) == "number" then
			local entry = byNumber[at[1] + 1]
			local curve = entry and entry.world[math.floor(at[2] / 2) + 1]
			if curve then
				out.terminals[#out.terminals + 1] = {
					terminal = terminal, position = at[2] % 2 == 0 and curve[1] or curve[3],
				}
			end
		end
	end
end

-- 産業の中の部品を、親・子の順に fn(part, matrix) へ渡す。matrix は産業の座標への行列。
-- 開いている段を自分で積む: 段の数がそのまま入れ子の深さなので、深すぎる枝はそこで開かない。
local OPEN_LEVELS = 64

function M.eachPart(root, fn)
	local met, levels = {}, {}
	-- 一度通った表は開かない。循環と、2 か所から指される部品の二重の数えを防ぐ。
	local function firstTime(value)
		if type(value) ~= "table" or met[value] then return false end
		met[value] = true
		return true
	end
	local function open(list, matrix)
		if #levels < OPEN_LEVELS and firstTime(list) then
			levels[#levels + 1] = {list = list, at = 0, matrix = matrix}
		end
	end

	open(root, geometry.matrix(nil))
	while #levels > 0 do
		local level = levels[#levels]
		level.at = level.at + 1
		local part = level.list[level.at]
		if part == nil then
			levels[#levels] = nil
		elseif firstTime(part) then
			local own = geometry.matrix(part.transf)
			if own then
				local matrix = geometry.multiply(level.matrix, own)
				fn(part, matrix)
				open(part.subconstructions, matrix)
			end
		end
	end
end

local function before(a, b)
	local p, q = a.world[1][1], b.world[1][1]
	for i = 1, 3 do
		if p[i] ~= q[i] then return p[i] < q[i] end
	end
	p, q = a.world[#a.world][3], b.world[#b.world][3]
	for i = 1, 3 do
		if p[i] ~= q[i] then return p[i] < q[i] end
	end
	return false
end

-- curves は部品の座標、world は産業の座標。
function M.collect(result)
	local out = {lanes = {}, terminals = {}}
	if type(result) ~= "table" then return out end
	M.eachPart(result.subconstructions, function(part, matrix) addPart(out, part, matrix) end)
	-- バニラは車線を pairs の順に入れる。並べ替えて、電柱の位置が作り直しのたびに変わらないようにする。
	table.sort(out.lanes, before)
	return out
end

return M
