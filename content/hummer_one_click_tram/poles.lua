-- 架線の電柱の位置（産業の座標）。バニラの産業は計算済みの表から、ほかは予備の規則で決める。
local geometry = ug_require("hummer_one_click_tram::/hummer_one_click_tram/geometry.lua")
local rails = ug_require("hummer_one_click_tram::/hummer_one_click_tram/rails.lua")

local M = {}

M.MODEL = "::/assets/streets/tram_pole.mdl"
M.FROM_LANE, M.APART = 2.5, 8

local SPACING, BESIDE = 20, 3.5
-- 表の数の丸めと、曲線を折れ線で測る誤差の分。
local ROUNDING = 0.005
local LENGTH_MARGIN, WIRE_MARGIN = 1, 0.3

local function outlines(lanes)
	local out = {}
	for _, lane in ipairs(lanes) do
		for _, curve in ipairs(lane.world) do out[#out + 1] = geometry.polyline(curve) end
	end
	return out
end

local function nearest(p, lines)
	local best = math.huge
	for _, line in ipairs(lines) do best = math.min(best, (geometry.toPolyline(p, line, true))) end
	return best
end

-- 電柱どうしと、電柱から車線までの、一番近い距離。
function M.clearances(poles, lanes)
	local lines = outlines(lanes)
	local lane, pole = math.huge, math.huge
	for i, p in ipairs(poles) do
		lane = math.min(lane, nearest(p, lines))
		for j = 1, i - 1 do pole = math.min(pole, geometry.flatDistance(p, poles[j])) end
	end
	return lane < math.huge and lane or nil, pole < math.huge and pole or nil
end

local function validPoles(entry)
	if type(entry) ~= "table" or not geometry.finite(entry.length) or type(entry.poles) ~= "table" then return false end
	for _, pole in ipairs(entry.poles) do
		if type(pole) ~= "table" then return false end
		for i = 1, 6 do
			if not geometry.finite(pole[i]) then return false end
		end
	end
	return true
end

-- 表がいまの車線と合うか。合わなければ、2 つ目の戻り値に理由。
function M.matches(entry, found, lanes)
	if entry == nil then return false, "not in the table" end
	if not validPoles(entry) then return false, "broken entry" end
	if math.abs(entry.length - found.length) > LENGTH_MARGIN then return false, "route length" end
	local route, all = outlines(found.lanes), outlines(lanes)
	for _, pole in ipairs(entry.poles) do
		if nearest({pole[4], pole[5], pole[6]}, route) > WIRE_MARGIN + ROUNDING then return false, "wire off the route" end
		if nearest(pole, all) < M.FROM_LANE - ROUNDING then return false, "pole on a lane" end
	end
	return true
end

-- 車線の始まりから SPACING ごとの点と、進む向きの右。
local function candidates(lane)
	local out, travelled, due = {}, 0, 0
	for _, curve in ipairs(lane.world) do
		local points = geometry.polyline(curve)
		for i = 2, #points do
			local a, b = points[i - 1], points[i]
			local length, flat = geometry.distance(a, b), geometry.flatDistance(a, b)
			while flat > 1e-6 and due < travelled + length do
				local u = (due - travelled) / length
				out[#out + 1] = {
					at = {a[1] + u * (b[1] - a[1]), a[2] + u * (b[2] - a[2]), a[3] + u * (b[3] - a[3])},
					right = {(b[2] - a[2]) / flat, (a[1] - b[1]) / flat},
				}
				due = due + SPACING
			end
			travelled = travelled + length
		end
	end
	return out
end

local function fallback(found, lanes)
	local poles, skipped, all = {}, {lane = 0, pole = 0}, outlines(lanes)
	for _, lane in ipairs(found.lanes) do
		for _, candidate in ipairs(candidates(lane)) do
			local at, pole = candidate.at, nil
			for _, side in ipairs({BESIDE, -BESIDE}) do
				local p = {at[1] + candidate.right[1] * side, at[2] + candidate.right[2] * side, at[3], at[1], at[2], at[3]}
				if nearest(p, all) >= M.FROM_LANE then
					pole = p
					break
				end
			end
			if not pole then
				skipped.lane = skipped.lane + 1
			else
				local free = true
				for _, other in ipairs(poles) do
					if geometry.flatDistance(pole, other) < M.APART then free = false end
				end
				if free then
					poles[#poles + 1] = pole
				else
					skipped.pole = skipped.pole + 1
				end
			end
		end
	end
	return poles, skipped
end

-- 戻り値 = {poles = {{x,y,z,wx,wy,wz}}, source = "table"|"fallback", why, skipped}
function M.plan(entry, found, lanes)
	local ok, why = M.matches(entry, found, lanes)
	if ok then return {poles = entry.poles, source = "table", skipped = {lane = 0, pole = 0}} end
	local poles, skipped = fallback(found, lanes)
	return {poles = poles, source = "fallback", why = why, skipped = skipped}
end

-- 電柱と、電柱から架線への横の線（産業の座標）。
function M.models(poles)
	local out = {}
	for _, p in ipairs(poles) do
		out[#out + 1] = {id = M.MODEL, transf = {1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, p[1], p[2], p[3], 1}}
		out[#out + 1] = rails.wire({p[1], p[2], p[6]}, {p[4], p[5], p[6]})
	end
	return out
end

return M
