-- 入口 → 荷の積み降ろし場所 → 出口の、一番短い道のりを、積み降ろし場所ごとに 1 本とる。
local geometry = ug_require("hummer_one_click_tram::/hummer_one_click_tram/geometry.lua")

local M = {}

M.JOIN = 0.15

-- 近い端どうしを 1 つの節にまとめる（つながりの連なりも、同じ節）。
local function cluster(points)
	local parent = {}
	for i = 1, #points do parent[i] = i end
	local function root(i)
		while parent[i] ~= i do
			parent[i] = parent[parent[i]]
			i = parent[i]
		end
		return i
	end
	for i = 1, #points do
		for j = i + 1, #points do
			if geometry.distance(points[i], points[j]) <= M.JOIN + 1e-9 then parent[root(j)] = root(i) end
		end
	end
	return root
end

-- start から、行き先の無い節までの最短路。edges[節] = {{to, length, lane}, …}。通った車線の一覧か nil。
local function shortest(edges, start)
	local cost, via, done = {[start] = 0}, {}, {}
	while true do
		local here, best = nil, math.huge
		for node, value in pairs(cost) do
			-- 同じ長さなら小さい番号。pairs の順に左右されないようにする。
			if not done[node] and (value < best or (value == best and (not here or node < here))) then
				here, best = node, value
			end
		end
		if not here then return nil end
		if not edges[here] or #edges[here] == 0 then
			local lanes = {}
			while via[here] do
				lanes[#lanes + 1] = via[here].lane
				here = via[here].from
			end
			return lanes
		end
		done[here] = true
		for _, edge in ipairs(edges[here]) do
			local value = best + edge.length
			if not cost[edge.to] or value < cost[edge.to] then
				cost[edge.to] = value
				via[edge.to] = {from = here, lane = edge.lane}
			end
		end
	end
end

-- collected は lanes.collect の結果。戻り値 = {routes = {{terminal, lanes}}, lanes = 重複なし, length}
function M.find(collected)
	local points, spans = {}, {}
	for _, lane in ipairs(collected.lanes) do
		for _, curve in ipairs(lane.world) do
			points[#points + 1] = curve[1]
			points[#points + 1] = curve[3]
			spans[#spans + 1] = {lane = lane, length = geometry.curveLength(curve), from = #points - 1, to = #points}
		end
	end
	for _, terminal in ipairs(collected.terminals) do
		points[#points + 1] = terminal.position
	end
	local root = cluster(points)
	local forward, backward = {}, {}
	for _, span in ipairs(spans) do
		local from, to = root(span.from), root(span.to)
		if from ~= to then
			forward[from], backward[to] = forward[from] or {}, backward[to] or {}
			table.insert(forward[from], {to = to, length = span.length, lane = span.lane})
			table.insert(backward[to], {to = from, length = span.length, lane = span.lane})
		end
	end
	local out = {routes = {}, lanes = {}, length = 0}
	local onRoute = {}
	for i, terminal in ipairs(collected.terminals) do
		local node = root(#spans * 2 + i)
		-- 入って来る車線と出て行く車線の両方が無ければ、トラムは通り抜けられない。
		local entry = backward[node] and shortest(backward, node)
		local exit = forward[node] and shortest(forward, node)
		if entry and exit then
			local route = {terminal = terminal.terminal, lanes = {}}
			for _, list in ipairs({entry, exit}) do
				for _, lane in ipairs(list) do
					route.lanes[#route.lanes + 1] = lane
					onRoute[lane] = true
				end
			end
			out.routes[#out.routes + 1] = route
		end
	end
	for _, lane in ipairs(collected.lanes) do
		if onRoute[lane] then
			out.lanes[#out.lanes + 1] = lane
			out.length = out.length + lane.length
		end
	end
	return out
end

return M
