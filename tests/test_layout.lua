-- A5 経路、A6 通行、A7 レールと架線。
local H = require("harness")
local test, same, near, yes = H.test, H.same, H.near, H.yes
local geometry, transform, rails = H.use("geometry"), H.use("transform"), H.use("rails")
local modes = H.use("modes")

local function survey(...) return (transform.survey({subconstructions = {...}})) end

test("A5 routes_single_road", function()
	local found = (transform.survey(H.straight()))
	same(#found.routes, 1)
	same(#found.lanes, 2)
	near(found.length, 60, 1e-6)
end)

test("A5 routes_fork_takes_the_shorter_way", function()
	local long = H.lane({{0, 0, 0}, {0, 40, 0}, {30, 40, 0}, {30, 0, 0}})
	local short, out = H.lane({{0, 0, 0}, {30, 0, 0}}), H.lane({{30, 0, 0}, {60, 0, 0}})
	local found = survey(H.part({long, short, out}, {H.terminal(2, 0)}))
	same(#found.routes, 1)
	near(found.length, 60, 1e-6)
	for _, lane in ipairs(found.lanes) do yes(lane.lane ~= long, "the long way is on the route") end
end)

test("A5 routes_dead_end_has_none", function()
	-- 積み降ろし場所の先に、出口への車線が無い。
	same(#survey(H.part({H.lane({{0, 0, 0}, {30, 0, 0}})}, {H.terminal(0, 1)})).routes, 0)
	-- 入口が無い。
	same(#survey(H.part({H.lane({{0, 0, 0}, {30, 0, 0}})}, {H.terminal(0, 0)})).routes, 0)
end)

test("A5 routes_loop_without_entrance_has_none", function()
	local loop = H.lane({{0, 0, 0}, {30, 0, 0}, {30, 30, 0}, {0, 0, 0}})
	same(#survey(H.part({loop}, {H.terminal(0, 0)})).routes, 0)
end)

test("A5 routes_loop_beside_the_road_is_left_out", function()
	local loop = H.lane({{30, 0, 0}, {30, 20, 0}, {40, 20, 0}, {30, 0, 0}})
	local found = survey(H.part({H.lane({{0, 0, 0}, {30, 0, 0}}), H.lane({{30, 0, 0}, {60, 0, 0}}), loop}, {H.terminal(1, 0)}))
	near(found.length, 60, 1e-6)
end)

test("A5 routes_gap_of_015_joins_and_wider_does_not", function()
	local function gap(size)
		return #survey(H.part({H.lane({{0, 0, 0}, {30, 0, 0}}), H.lane({{30 + size, 0, 0}, {60, 0, 0}})}, {H.terminal(1, 0)})).routes
	end
	same(gap(0.15), 1)
	same(gap(0.16), 0)
end)

test("A5 routes_part_and_lane_transf", function()
	local entry = H.part({H.lane({{0, 0, 0}, {30, 0, 0}})}, nil, H.shift(100, 0, 2))
	-- 部品と車線の両方がずれている。
	local exit = H.part({H.lane({{0, 0, 0}, {30, 0, 0}}, nil, H.shift(10, 0))}, {H.terminal(0, 0)}, H.shift(120, 0, 2))
	local found = survey(entry, exit)
	same(#found.routes, 1)
	near(found.lanes[2].world[1][1][1], 130, 1e-9)
	near(found.lanes[2].world[1][1][3], 2, 1e-9)
end)

test("A5 routes_two_loading_bays", function()
	local entry, exit = H.lane({{0, 0, 0}, {10, 0, 0}}), H.lane({{40, 0, 0}, {50, 0, 0}})
	local a, b = H.lane({{10, 0, 0}, {25, 6, 0}, {40, 0, 0}}), H.lane({{10, 0, 0}, {25, -6, 0}, {40, 0, 0}})
	local found = survey(H.part({entry, a, b, exit}, {H.terminal(1, 1), H.terminal(2, 2)}))
	same(#found.routes, 2)
	-- 入口と出口の車線は 2 本の経路で共通。長さには 1 回だけ数える。
	same(#found.lanes, 4)
end)

test("A5 routes_ignore_other_vehicles", function()
	local ship = {"SHIP"}
	same(#survey(H.part({H.lane({{0, 0, 0}, {30, 0, 0}}, ship), H.lane({{30, 0, 0}, {60, 0, 0}}, ship)}, {H.terminal(1, 0, ship)})).routes, 0)
	same(#survey(H.part({H.lane({{0, 0, 0}, {30, 0, 0}}), H.lane({{30, 0, 0}, {60, 0, 0}})}, {H.terminal(1, 0, ship)})).routes, 0)
end)

test("A5 routes_survive_odd_input", function()
	local nan = 0 / 0
	local circular = H.part({}, {})
	circular.subconstructions = {circular}
	local deep = {}
	local top = {subconstructions = {deep}}
	for _ = 1, 200 do
		local inner = {}
		deep.subconstructions = {inner}
		deep = inner
	end
	local odd = {
		H.part({{nodes = {}, transportModes = {"TRUCK"}}, {nodes = {{{0, 0, 0}, {1, 0, 0}, 4}}, transportModes = {"TRUCK"}},
			H.lane({{0, 0, 0}, {nan, 0, 0}}), {transportModes = {"TRUCK"}}, {}, 5, H.userdata()}, {H.terminal(0), {}, 7, {vehicleNode = {}}}),
		H.part({H.lane({{0, 0, 0}, {9, 0, 0}}, nil, {1, 2})}, nil, {1, 2, 3}),
		H.userdata(), 3, circular,
	}
	for _, result in ipairs({{}, {subconstructions = 4}, {subconstructions = H.userdata()}, {subconstructions = odd}, top}) do
		same(#transform.survey(result).routes, 0)
		same(transform.apply(result, "electric"), nil)
	end
	same(#(transform.survey(nil)).routes, 0)
	same(#(transform.survey(H.userdata())).routes, 0)
	same(transform.apply(nil, "normal"), nil)
end)

-- 入れ子の n 段目に、60 m の構内の部品を置いた結果。
local function buried(n)
	local result = H.straight()
	for _ = 2, n do result = {subconstructions = {{subconstructions = result.subconstructions, transf = H.shift(1, 0)}}} end
	return result
end

test("A5 routes_nesting_adds_up_and_stops", function()
	for _, n in ipairs({1, 2, 64}) do
		local found, lanes = transform.survey(buried(n))
		same({#found.routes, #lanes}, {1, 2}, n .. " levels")
		local x = math.huge
		for _, lane in ipairs(lanes) do x = math.min(x, lane.world[1][1][1]) end
		near(x, n - 1, 1e-6)
	end
	same(#transform.survey(buried(65)).routes, 0)
	same(#transform.survey(buried(20000)).routes, 0)
end)

test("A5 routes_circular_parts_count_once", function()
	local result = H.straight()
	local list = result.subconstructions
	local part = list[1]
	-- 部品の子が親の並び・自分自身・同じ部品の 2 回目を指す。
	part.subconstructions = list
	list[2] = {subconstructions = {part, {subconstructions = list}}}
	list[3] = part
	local found, lanes = transform.survey(result)
	same({#found.routes, #lanes}, {1, 2})
end)

test("A5 routes_siblings_after_a_child_are_visited", function()
	local a, b, c = H.straight().subconstructions[1], H.straight().subconstructions[1], H.straight().subconstructions[1]
	b.transf, c.transf = H.shift(0, 100), H.shift(0, 200)
	a.subconstructions = {b}
	local found, lanes = transform.survey({subconstructions = {a, 5, {transf = "bad", subconstructions = {}}, c}})
	same({#found.routes, #lanes}, {3, 6})
end)

-- ---- A6 ----

test("A6 modes_normal_has_no_electric", function()
	local result = H.straight()
	yes(transform.apply(result, "normal"))
	local part = result.subconstructions[1]
	same(part.laneLists[1].transportModes, {"TRUCK", "BUS", "TRAM"})
	same(part.laneLists[2].transportModes, {"TRUCK", "BUS", "TRAM"})
	same(part.station.terminals[1].transportModes, {"TRUCK", "BUS", "TRAM"})
end)

test("A6 modes_electric_has_both", function()
	local result = H.straight()
	yes(transform.apply(result, "electric"))
	local part = result.subconstructions[1]
	same(part.laneLists[1].transportModes, {"TRUCK", "BUS", "TRAM", "ELECTRIC_TRAM"})
	same(part.station.terminals[1].transportModes, {"TRUCK", "BUS", "TRAM", "ELECTRIC_TRAM"})
end)

test("A6 modes_leave_the_shared_table_and_other_lanes", function()
	local shared = {"TRUCK", "BUS"}
	local result = H.straight()
	local part = result.subconstructions[1]
	part.laneLists[1].transportModes, part.laneLists[2].transportModes = shared, shared
	part.laneLists[3] = H.lane({{0, 50, 0}, {30, 50, 0}}, shared)
	transform.apply(result, "electric")
	same(shared, {"TRUCK", "BUS"})
	yes(part.laneLists[3].transportModes == shared)
end)

test("A6 modes_twice_is_the_same", function()
	local result = H.straight()
	transform.apply(result, "electric")
	local once = H.show(result)
	same(transform.apply(result, "electric"), nil)
	same(H.show(result), once)
	same(modes.with(modes.with({"TRUCK"}, "electric"), "electric"), {"TRUCK", "TRAM", "ELECTRIC_TRAM"})
end)

local function wrappedScript(updateFn, fileName)
	local modifier
	local env = {addModifier = function(kind, fn) same(kind, "loadScript"); modifier = fn end}
	H.resource("mod.script.lua", env).runFn({}, {}, {})
	local script = {updateFn = updateFn}
	return modifier(fileName or "::/industries/test/test.script", script), modifier
end

test("A6 modes_octTrack_0_changes_nothing", function()
	for _, params in ipairs({{}, {octTrack = 0}, {octTrack = 7}, {octTrack = "1"}}) do
		local script = wrappedScript(function() return H.straight() end)
		same(script.updateFn({}, params), H.straight())
	end
	local script = wrappedScript(function() return H.straight() end)
	same(script.updateFn({}, nil), H.straight())
end)

test("A6 modes_update_script_is_wrapped_once", function()
	local calls = 0
	local script, modifier = wrappedScript(function(_, _, extra) calls = calls + 1; same(extra, "x"); return H.straight() end)
	local first = script.updateFn
	modifier("::/industries/test/test.script", script)
	yes(script.updateFn == first)
	local result = script.updateFn({}, {octTrack = 1}, "x")
	same(calls, 1)
	yes(#result.subconstructions[1].models > 0)
end)

test("A6 modes_update_script_error_passes_through", function()
	local script = wrappedScript(function() error("vanilla broke") end)
	local ok, problem = pcall(script.updateFn, {}, {octTrack = 2})
	yes(not ok and tostring(problem):find("vanilla broke", 1, true))
end)

test("A6 modes_other_scripts_are_left_alone", function()
	local own = function() end
	same(wrappedScript(own, "hummer_one_click_tram::/x.script").updateFn == own, true)
	local _, modifier = wrappedScript(own)
	same(modifier("::/a", nil), nil)
	same(modifier("::/a", {}), {})
	local data = H.userdata()
	yes(modifier("::/a", data) == data)
	-- 産業でないものの結果（車線が無い・表でない）は、そのまま。
	local script = wrappedScript(function() return nil end)
	same(script.updateFn({}, {octTrack = 1}), nil)
	same(#H.logs, 0)
end)

test("A6 modes_failure_keeps_the_result_and_logs_once", function()
	-- つぶれた部品の行列では、電柱の座標を戻せない。
	local function flat()
		local result = H.straight()
		result.subconstructions[1].transf = {1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1}
		return result
	end
	local script = wrappedScript(flat)
	same(script.updateFn({}, {octTrack = 2}), flat())
	script.updateFn({}, {octTrack = 2})
	same(#H.logs, 1)
end)

-- ゲームの口も線路の作りも偽物にして、継ぎ足しの決まりだけを見る。
local function hooked(apply)
	local said, applied = {}, {}
	local hook = H.use("script_hook").new({
		modeOf = function(params) return params.mode end,
		keyOf = function(name) return "key of " .. name end,
		apply = function(result, mode, key) applied[#applied + 1] = {mode, key}; if apply then apply(result) end end,
	}, function(text) said[#said + 1] = text end)
	return hook, said, applied
end

test("A6 hook_extends_each_function_once", function()
	local hook, _, applied = hooked()
	local update = function() return "built" end
	local a = hook:load("::/a.script", {updateFn = update, other = 1})
	local once = a.updateFn
	yes(once ~= update)
	same(a.other, 1)
	-- 同じ表、継ぎ足し済みの関数を持つ別の表。どちらも二重にしない。
	yes(hook:load("::/a.script", a).updateFn == once)
	yes(hook:load("::/b.script", {updateFn = once}).updateFn == once)
	-- 元の関数を分け合う別のスクリプトには、そのスクリプトの名前で継ぎ足す。
	local b = hook:load("::/b.script", {updateFn = update})
	yes(b.updateFn ~= update and b.updateFn ~= once)
	same(a.updateFn({}, {mode = "none"}), "built")
	same(#applied, 0)
	same(a.updateFn({}, {mode = "normal"}), "built")
	same(b.updateFn({}, {mode = "electric"}), "built")
	same(applied, {{"normal", "key of ::/a.script"}, {"electric", "key of ::/b.script"}})
end)

test("A6 hook_leaves_its_own_scripts", function()
	local hook = hooked()
	local update = function() end
	yes(hook:load("hummer_one_click_tram::/mod.script", {updateFn = update}).updateFn == update)
	yes(hook:load("another_mod::/mod.script", {updateFn = update}).updateFn ~= update)
end)

test("A6 hook_reports_once_per_script", function()
	local hook, said = hooked(function() error("no room", 0) end)
	local function build(name)
		return hook:load(name, {updateFn = function() return "built" end}).updateFn({}, {mode = "normal"})
	end
	-- 2 回目は、読み直して関数が新しくなった同じスクリプト。
	for _, name in ipairs({"::/a.script", "::/a.script", "::/b.script"}) do same(build(name), "built") end
	same(said, {
		"One-Click Tram Tracks: no tracks for ::/a.script: no room",
		"One-Click Tram Tracks: no tracks for ::/b.script: no room",
	})
end)

-- ---- A7 ----

local function curved()
	local a, b = H.span({0, 0, 0}, {20, 20, 1}, {31.4, 0, 0}, {0, 31.4, 3})
	return {curves = {{a[1], a[2], b[1], b[2]}}}
end

local function ends(model, half)
	local m = model.transf
	return geometry.point(m, {0, -half, 0}), geometry.point(m, {0, half, 0})
end

test("A7 rail_pieces_at_most_2_m", function()
	for _, lane in ipairs({curved(), {curves = {{{0, 0, 0}, {30, 0, 0}, {30, 0, 0}, {30, 0, 0}}}}}) do
		for _, rail in ipairs(rails.rails(lane)) do
			local a, b = ends(rail, 1)
			yes(geometry.distance(a, b) <= 2 + rails.RAIL_OVERLAP + 1e-6)
		end
	end
end)

test("A7 rail_error_within_3_mm", function()
	local lane = curved()
	local line = {}
	for _, rail in ipairs(rails.rails(lane)) do
		local a, b = ends(rail, 1)
		line[#line + 1] = {a, b}
	end
	for i = 0, 2000 do
		local p = geometry.at(lane.curves[1], i / 2000)
		local best = math.huge
		for _, piece in ipairs(line) do best = math.min(best, (geometry.toSegment(p, piece[1], piece[2]))) end
		yes(best <= 0.003, "off by " .. best)
	end
end)

-- .mdl・.msh の data() の中身。
local function data(name)
	local env = {}
	setfenv(assert(loadstring(H.readFile("content/hummer_one_click_tram/models/" .. name))), env)()
	return env.data()
end

-- メッシュの三角形の角を、{位置, 模様の座標} で並べる。
local function corners(name)
	local mesh, blob = data(name), H.readFile("content/hummer_one_click_tram/models/" .. name .. ".blob")
	local function numbers(range, kind)
		local out = require("ffi").cast("const " .. kind .. "*", blob:sub(range.offset + 1, range.offset + range.count))
		local list = {}
		for i = 0, range.count / 4 - 1 do list[i] = tonumber(out[i]) end
		return list
	end
	local out, of = {}, mesh.subMeshes[1].indices
	local at, uv = numbers(mesh.vertexAttr.position, "float"), numbers(mesh.vertexAttr.uv0, "float")
	local first, second = numbers(of.position, "uint32_t"), numbers(of.uv0, "uint32_t")
	for i = 0, of.position.count / 4 - 1 do
		local p, t = first[i] * 3, second[i] * 2
		out[#out + 1] = {{at[p], at[p + 1], at[p + 2]}, {uv[t], uv[t + 1]}}
	end
	return out
end

test("A7 rail_model_fits_its_mesh", function()
	local model = data("rail.mdl")
	same(#model.lods, 1)
	local materials = {}
	for i, child in ipairs(model.lods[1].node.children) do
		materials[i] = child.materials[1]
		same(child.mesh, "hummer_one_click_tram::/hummer_one_click_tram/models/rail.msh")
	end
	-- バニラの道と同じく、舗装の上に線路。
	same(materials, {
		"::/infrastructure/street/shared/mat/new_tram_paving.mtl",
		"::/infrastructure/street/shared/mat/new_tram_track.mtl",
	})
	same(model.lods[1].visibleTo, 830)
	local low, high = model.boundingInfo.bbMin, model.boundingInfo.bbMax
	same({low[1], low[2], high[1], high[2]}, {-1, -1, 1, 1})
	local list = corners("rail.msh")
	same(#list, 6)
	for _, corner in ipairs(list) do
		local p, uv = corner[1], corner[2]
		for axis = 1, 3 do yes(low[axis] - 1e-6 <= p[axis] and p[axis] <= high[axis] + 1e-6, "outside the box") end
		-- 曲線とのずれ 3 mm の分だけ沈んでも、道の面より上に残る。
		yes(p[3] >= 0.003 + 0.001 - 1e-6 and p[3] <= 0.01, "height " .. p[3])
		-- 模様は 2 m で 1 回り（バニラの道の型の size）。縮めも伸ばしもしない。
		near(uv[1], (p[2] + 1) / 2, 1e-6)
		near(uv[2], (1 - p[1]) / 2, 1e-6)
	end
	for i = 1, #list, 3 do
		local a, b, c = list[i][1], list[i + 1][1], list[i + 2][1]
		yes((b[1] - a[1]) * (c[2] - a[2]) - (b[2] - a[2]) * (c[1] - a[1]) > 0, "faces down")
	end
end)

test("A7 rail_joints_overlap", function()
	local pieces = rails.rails({curves = {{{0, 0, 0}, {9, 0, 0}, {9, 0, 0}, {9, 0, 0}}}})
	for i = 2, #pieces do
		local _, before = ends(pieces[i - 1], 1)
		local after = ends(pieces[i], 1)
		near(before[1] - after[1], 0.008, 1e-6)
	end
end)

test("A7 rail_normal_has_no_wire_or_pole", function()
	local result = H.straight()
	local summary = transform.apply(result, "normal")
	for _, model in ipairs(result.subconstructions[1].models) do same(model.id, rails.RAIL) end
	same(#result.subconstructions[1].models, summary.rails)
	same(#summary.poles, 0)
end)

test("A7 rail_wire_is_51_above_the_lane", function()
	local result = H.straight()
	transform.apply(result, "electric")
	local wires = 0
	for _, model in ipairs(result.subconstructions[1].models) do
		if model.id == rails.WIRE then
			wires = wires + 1
			near(model.transf[15], 5.1, 1e-9)
		end
	end
	yes(wires > 0)
end)

test("A7 rail_goes_to_the_lanes_own_part", function()
	local result = {subconstructions = {
		H.part({H.lane({{0, 0, 0}, {30, 0, 0}})}, nil, H.shift(100, 0)),
		H.part({H.lane({{0, 0, 0}, {30, 0, 0}})}, {H.terminal(0, 0)}, H.shift(130, 0)),
	}}
	result.subconstructions[1].models = nil
	transform.apply(result, "normal")
	same(#result.subconstructions, 2)
	for _, part in ipairs(result.subconstructions) do
		yes(#part.models >= 15)
		for _, model in ipairs(part.models) do yes(model.transf[13] > 0 and model.transf[13] < 30) end
	end
end)

test("A7 geometry_inverse", function()
	local m = geometry.multiply(H.shift(5, -3, 2), {0, 1, 0, 0, -1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1})
	local p = geometry.point(geometry.inverse(m), geometry.point(m, {1, 2, 3}))
	for i = 1, 3 do near(p[i], i, 1e-9) end
	same(geometry.inverse({0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1}), nil)
end)
