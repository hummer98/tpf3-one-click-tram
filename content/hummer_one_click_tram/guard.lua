-- 入口のツールの守り: カーソルの下に、線路のある産業の入口の道があるかを探す（計算だけ）。
local P = "hummer_one_click_tram::/hummer_one_click_tram/"
local geometry = ug_require(P .. "geometry.lua")
local trackState = ug_require(P .. "track_state.lua")

-- RANGE: 産業の原点がこれより遠ければ、入口を読まない。バニラの 29 産業で一番遠い入口の端は、
-- 原点から 144.6 m（炭鉱、build 40464 の定義）。それに NEAR と、MOD の産業のための余りを足した。
local M = {NEAR = 6, RISE = 8, RANGE = 200}

-- トラム線路のツールの設定（1 = 架線あり）から、産業の線路の種類へ。
function M.modeOf(toolParams)
	local ok, catenary = pcall(function() return toolParams.catenary end)
	return ok and catenary == 1 and "electric" or "normal"
end

-- 線路のある産業だけを覚える。入口の形は、カーソルが近づいた産業の分だけ読む。
function M.scan(engine)
	local sites = {}
	for _, one in ipairs(engine.industries()) do
		local mode = trackState.modeOf(one.params)
		if mode ~= "none" and geometry.finite(one.x) and geometry.finite(one.y) then
			sites[#sites + 1] = {industry = one.industry, position = {one.x, one.y, 0}, mode = mode}
		end
	end
	return sites
end

local function linesOf(engine, site)
	if not site.lines then
		site.lines = {}
		local ok, curves = pcall(engine.entrances, site.industry)
		for i, curve in ipairs(ok and curves or {}) do site.lines[i] = geometry.polyline(curve) end
	end
	return site.lines
end

-- cursor に一番近い入口の産業。無ければ nil。
function M.find(engine, sites, cursor)
	if type(cursor) ~= "table" then return nil end
	for i = 1, 3 do
		if not geometry.finite(cursor[i]) then return nil end
	end
	local best, nearest = nil, M.NEAR
	for _, site in ipairs(sites) do
		if geometry.flatDistance(cursor, site.position) <= M.RANGE then
			for _, line in ipairs(linesOf(engine, site)) do
				local distance, where = geometry.toPolyline(cursor, line, true)
				if distance <= nearest and math.abs(where[3] - cursor[3]) <= M.RISE then
					best, nearest = site, distance
				end
			end
		end
	end
	return best
end

return M
