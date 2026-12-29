-- A8 電柱。
local H = require("harness")
local F = require("fake_react")
local test, same, near, yes = H.test, H.same, H.near, H.yes
local geometry, transform, poles = H.use("geometry"), H.use("transform"), H.use("poles")

local KEY = "industries/test/test"
local TABLE = {[KEY] = {length = 60, poles = {{5, -4, 0, 5, 0, 0}, {30, -4, 0, 30, 0, 0}, {55, 4, 0, 55, 0, 0}}}}

local function standing(result)
	local out = {}
	for _, part in ipairs(result.subconstructions) do
		local matrix = geometry.matrix(part.transf)
		for _, model in ipairs(part.models) do
			if model.id == poles.MODEL then out[#out + 1] = geometry.point(matrix, {model.transf[13], model.transf[14], model.transf[15]}) end
		end
	end
	return out
end

local function plan(result, entry)
	local found, all = transform.survey(result)
	return poles.plan(entry, found, all)
end

local function checkClear(result, list)
	local _, all = transform.survey(result)
	local lane, pole = poles.clearances(list, all)
	yes(not lane or lane >= 2.5 - 0.005, "a pole is " .. tostring(lane) .. " m from a lane")
	yes(not pole or pole >= 8 - 0.005, "two poles are " .. tostring(pole) .. " m apart")
end

test("A8 poles_table_is_used_one_for_one", function()
	local result = H.straight()
	local summary = transform.apply(result, "electric", KEY, TABLE)
	same(summary.source, "table")
	same(standing(result), {{5, -4, 0}, {30, -4, 0}, {55, 4, 0}})
	near(summary.minLane, 4, 1e-6)
	near(summary.minPole, 25, 0.1)
end)

test("A8 poles_table_brackets_reach_the_wire", function()
	local models = poles.models({{5, -4, 0, 5, 0, 1}})
	same(#models, 2)
	local a, b = geometry.point(models[2].transf, {0, -0.5, 0}), geometry.point(models[2].transf, {0, 0.5, 0})
	for i, want in ipairs({5, -4, 6.1}) do near(a[i], want, 1e-9) end
	for i, want in ipairs({5, 0, 6.1}) do near(b[i], want, 1e-9) end
end)

test("A8 poles_table_key", function()
	same(transform.keyOf("::/industries/a/b/farm.script"), "industries/a/b/farm")
	same(transform.keyOf("::/industries/a/b/farm.script.lua"), "industries/a/b/farm")
	same(transform.keyOf("::/industries/a.b/farm.script@updateFn"), "industries/a.b/farm")
	same(transform.keyOf("othermod::/industries/a/b/farm.script"), nil)
	same(transform.keyOf(nil), nil)
	same(transform.keyOf(H.userdata()), nil)
end)

test("A8 poles_mismatch_lane_added", function()
	-- 表の電柱の真上を通る車線。
	local result = H.straight()
	table.insert(result.subconstructions[1].laneLists, H.lane({{0, -4, 0}, {60, -4, 0}}))
	same(plan(result, TABLE[KEY]).source, "fallback")
	same(plan(result, TABLE[KEY]).why, "pole on a lane")
end)

test("A8 poles_mismatch_lane_removed", function()
	local result = H.straight()
	local lanes = result.subconstructions[1].laneLists
	table.insert(lanes, H.lane({{60, 0, 0}, {80, 0, 0}}))
	local whole = {length = 80, poles = {{70, -4, 0, 70, 0, 0}}}
	same(plan(result, whole).source, "table")
	table.remove(lanes)
	same(plan(result, whole).why, "route length")
end)

test("A8 poles_mismatch_lane_moved_half_a_metre", function()
	local result = H.straight()
	result.subconstructions[1].transf = H.shift(0, 0.5)
	same(plan(result, TABLE[KEY]).why, "wire off the route")
end)

test("A8 poles_mismatch_missing_or_broken_entry", function()
	for _, entry in ipairs({{}, {length = 60}, {length = 60, poles = {{1, 2}}}, {length = "60", poles = {}}, 5, H.userdata()}) do
		same(plan(H.straight(), entry).why, "broken entry")
	end
	local got = plan(H.straight(), nil)
	same(got.source, "fallback")
	-- 車線ごとに、始まりと 20 m: 0・20 と 30・50。
	same(#got.poles, 4)
end)

test("A8 poles_fallback_without_the_table_file", function()
	local path = "hummer_one_click_tram::/hummer_one_click_tram/pole_table.lua"
	for _, broken in ipairs({H.MISSING, false, 5}) do
		H.reload()
		H.fakes[path] = broken
		local result = H.straight()
		same(H.use("transform").apply(result, "electric", KEY).source, "fallback")
	end
	H.fakes[path] = nil
	H.reload()
end)

test("A8 poles_fallback_right_side_every_20_m", function()
	local result = {subconstructions = {H.part({H.lane({{0, 0, 0}, {50, 0, 0}}), H.lane({{50, 0, 0}, {55, 0, 0}})}, {H.terminal(1, 0)})}}
	local got = plan(result)
	same(#got.poles, 4)
	for i, x in ipairs({0, 20, 40, 50}) do
		near(got.poles[i][1], x, 0.01)
		near(got.poles[i][2], -3.5, 1e-6)
	end
end)

test("A8 poles_fallback_blocked_right_goes_left", function()
	local result = H.straight()
	table.insert(result.subconstructions[1].laneLists, H.lane({{-20, -4, 0}, {80, -4, 0}}))
	local got = plan(result)
	yes(#got.poles > 0)
	for _, pole in ipairs(got.poles) do near(pole[2], 3.5, 1e-6) end
	checkClear(result, got.poles)
end)

test("A8 poles_fallback_blocked_both_has_none", function()
	local result = H.straight()
	table.insert(result.subconstructions[1].laneLists, H.lane({{-20, -4, 0}, {80, -4, 0}}))
	table.insert(result.subconstructions[1].laneLists, H.lane({{-20, 4, 0}, {80, 4, 0}}))
	local got = plan(result)
	same(#got.poles, 0)
	same(got.skipped.lane, 4)
end)

test("A8 poles_fallback_keeps_8_m", function()
	local lanes = {}
	for i = 0, 9 do lanes[#lanes + 1] = H.lane({{i * 5, 0, 0}, {i * 5 + 5, 0, 0}}) end
	local result = {subconstructions = {H.part(lanes, {H.terminal(5, 0)})}}
	local got = plan(result)
	same(#got.poles, 5)
	same(got.skipped.pole, 5)
	checkClear(result, got.poles)
end)

test("A8 poles_fallback_same_across_two_parts", function()
	local one = {subconstructions = {H.part({H.lane({{0, 0, 0}, {30, 0, 0}}), H.lane({{30, 0, 0}, {60, 0, 0}}), H.lane({{0, -4, 0}, {60, -4, 0}})}, {H.terminal(1, 0)})}}
	local two = {subconstructions = {
		H.part({H.lane({{-200, 0, 0}, {-170, 0, 0}}), H.lane({{-200, -4, 0}, {-140, -4, 0}})}, nil, H.shift(200, 0)),
		H.part({H.lane({{-70, 0, 0}, {-40, 0, 0}})}, {H.terminal(0, 0)}, H.shift(100, 0)),
	}}
	transform.apply(one, "electric")
	transform.apply(two, "electric")
	local a, b = standing(one), standing(two)
	same(#a, #b)
	for i = 1, #a do near(geometry.distance(a[i], b[i]), 0, 1e-6) end
end)

test("A8 poles_fallback_ignores_the_lane_order", function()
	local function made(first, second)
		local lanes = {[first] = H.lane({{0, 0, 0}, {30, 0, 0}}), [second] = H.lane({{30, 0, 0}, {60, 0, 0}})}
		return plan({subconstructions = {H.part(lanes, {H.terminal(second - 1, 0)})}}).poles
	end
	same(made(1, 2), made(2, 1))
end)

-- ---- 本物の表と、バニラの産業の車線 ----

local PATH = "/content/hummer_one_click_tram/pole_table.lua"
local tableFile, laneFile = loadfile(H.root .. PATH), loadfile(H.root .. "/tests/fixtures/industry_lanes.lua")
if not (tableFile and laneFile) then
	H.skip("A8 poles_table_* (vanilla industries)", "pole_table.lua or fixtures/industry_lanes.lua is not there yet")
	return
end
local realTable = tableFile()

-- transform は車線の表に書き込む。塊を呼び直して、毎回まっさらな表から作る。
local function industry(key)
	local own = laneFile()[key]
	return {subconstructions = {H.part(own.laneLists, own.terminals)}}
end

test("A8 poles_table_covers_every_fixture", function()
	local a, b = {}, {}
	for key in pairs(realTable) do a[key] = true end
	for key in pairs(laneFile()) do b[key] = true end
	same(a, b)
	yes(next(a))
end)

for key, entry in pairs(realTable) do
	test("A8 poles_table_fits " .. key, function()
		local result = industry(key)
		local summary = transform.apply(result, "electric", key, realTable)
		yes(summary, "no route")
		same(summary.source, "table", tostring(summary.why))
		local list = standing(result)
		same(#list, #entry.poles)
		for i, pole in ipairs(entry.poles) do near(geometry.distance(pole, list[i]), 0, 1e-6) end
		checkClear(result, list)
		-- 予備の規則も、同じ産業で決まりを守る。
		local other = industry(key)
		checkClear(other, plan(other).poles)
	end)
	test("A8 poles_mismatch " .. key, function()
		local moved = industry(key)
		moved.subconstructions[1].transf = H.shift(0.5, 0.5)
		if #entry.poles > 0 then same(plan(moved, entry).source, "fallback") end
	end)
end

-- ---- ゲームの中の名前から、表の行まで ----

-- build 40464 の、線路を引けるバニラの産業。表のキーから作らない: 表のキーが違っていたら、ここで分かるように。
local NAMES = {
	"brewery", "bricks_works", "cement_plant", "chemical_plant", "clay_pit", "coal_mine", "cotton_farm", "farm",
	"food_factory", "forest", "furniture_factory", "glass_works", "iron_ore_mine", "livestock_farm", "machine_factory",
	"oil_refinery", "oil_well", "paper_mill", "printing_press", "quarry", "rubber_farm", "sand_pit", "saw_mill",
	"steel_mill", "textile_factory", "tire_factory", "tool_factory", "vehicle_factory", "weaving_mill",
}

local function inGame(name) return "::/industries/" .. name .. "/" .. name end

-- 産業の名前だけで探す。キーの形が違っても、位置の比べまで進む。
local function byName(list, name)
	for key, value in pairs(list) do
		if key:match("[^/]+$") == name then return value, key end
	end
end

local function laneOf(name)
	local _, key = byName(laneFile(), name)
	return industry(key)
end

local function railsIn(result)
	local count = 0
	for _, part in ipairs(result.subconstructions) do
		for _, model in ipairs(part.models) do
			if model.id == H.use("rails").RAIL then count = count + 1 end
		end
	end
	return count
end

local function sameAsRow(list, row)
	same(#list, #row.poles, "poles")
	for i, pole in ipairs(row.poles) do near(geometry.distance(pole, list[i]), 0, 0.005) end
end

test("A8 poles_table_key_set", function()
	local want, got = {}, {}
	for _, name in ipairs(NAMES) do want["industries/" .. name .. "/" .. name] = true end
	for key in pairs(realTable) do got[key] = true end
	same(#NAMES, 29)
	same(got, want)
end)

for _, name in ipairs(NAMES) do
	test("A8 poles_table_key_ " .. name, function()
		local row = byName(realTable, name)
		yes(row, "no row")
		for _, tail in ipairs({".script@updateFn", ".script", ".con"}) do
			local key = transform.keyOf(inGame(name) .. tail)
			yes(realTable[key] == row, tostring(key) .. " is not the key of the row")
		end
		same(transform.keyOf("othermod" .. inGame(name) .. ".script@updateFn"), nil)
		same(transform.keyOf("othermod" .. inGame(name) .. ".con"), nil)
	end)

	test("A8 poles_table_laid_ " .. name, function()
		local row = byName(realTable, name)
		local laid = F.hooked(inGame(name) .. ".script", function() return laneOf(name) end)
		local result = laid({octTrack = 2})
		sameAsRow(standing(result), row)
		local rails = railsIn(result)
		same(rails, H.use("transform").apply(laneOf(name), "normal").rails)
		-- ほかの MOD のスクリプトが、内側でこの産業のスクリプトを呼び、結果の表をそのまま返す。
		result = F.hooked("othermod::/wrap/" .. name .. ".script", laid)({octTrack = 2})
		sameAsRow(standing(result), row)
		same(railsIn(result), rails)
	end)
end

-- ---- 読む口が、敷設の結果を読むこと ----

-- one = {params, fileName, script, build}。答えと、同じ産業をもう一度回した結果。
local function readBack(one)
	local engine = F.engine({[7] = one})
	local got = H.use("access").measure(engine, 7)
	return got, engine.update(engine.industry(7), one.params)
end

local function sameAsLaid(got, result)
	local list = standing(result)
	same({got.poles.count, #got.poles.list, got.rails}, {#list, #list, railsIn(result)})
	for i, pole in ipairs(list) do near(geometry.distance(pole, got.poles.list[i]), 0, 1e-9) end
end

local function vanilla(name, mode, build)
	return {
		params = {octTrack = mode}, fileName = inGame(name) .. ".con", script = inGame(name) .. ".script",
		build = build or function() return laneOf(name) end,
	}
end

test("A8 poles_table_wrapped_script", function()
	local one = vanilla("farm", 2)
	one.build = F.hooked(one.script, one.build)
	one.script = "othermod::/wrap/industry.script"
	local got, result = readBack(one)
	same({got.poles.source, got.poles.row, got.poles.why}, {"table", "industries/farm/farm"})
	sameAsRow(got.poles.list, byName(realTable, "farm"))
	sameAsLaid(got, result)
	yes(got.poles.minToLane >= 2.5 - 0.005 and got.poles.minToPole >= 8 - 0.005)
end)

test("A8 poles_read_back_table_inside_another_industry", function()
	-- 建物の名前では引けなくても、立っている電柱がどの行のものかは分かる。
	local one = vanilla("farm", 2)
	one.build = F.hooked(one.script, one.build)
	one.script, one.fileName = "othermod::/berry.script", "othermod::/berry.con"
	local got = readBack(one)
	same({got.poles.source, got.poles.row, got.poles.why}, {"table", "industries/farm/farm"})
end)

test("A8 poles_read_back_in_a_moved_part", function()
	-- 部品の座標に直した電柱を、産業の座標に戻して読む。
	local turned = {0, 1, 0, 0, -1, 0, 0, 0, 0, 0, 1, 0, 30, -12, 2, 1}
	local got, result = readBack(vanilla("farm", 2, function()
		local own = laneOf("farm")
		return {subconstructions = {{transf = turned, models = {}, subconstructions = own.subconstructions}}}
	end))
	same(got.poles.source, "fallback")
	local inner = {}
	for i, pole in ipairs(standing(result.subconstructions[1])) do inner[i] = geometry.point(turned, pole) end
	same(got.poles.count, #inner)
	yes(#inner > 0)
	for i, pole in ipairs(inner) do near(geometry.distance(pole, got.poles.list[i]), 0, 1e-6) end
end)

test("A8 poles_read_back_fallback_and_why", function()
	local one = vanilla("nowhere", 2, H.straight)
	local got, result = readBack(one)
	same({got.poles.source, got.poles.why, got.poles.row}, {"fallback", "not in the table"})
	same(got.poles.count, 4)
	sameAsLaid(got, result)
	one = vanilla("farm", 2, H.straight)
	got, result = readBack(one)
	same({got.poles.source, got.poles.why}, {"fallback", "route length"})
	sameAsLaid(got, result)
end)

test("A8 poles_read_back_row_not_used", function()
	-- 行は合うのに、キーの無い敷設が先に済んでいる結果。
	-- 包む MOD があるとスクリプトの名前では行を引けないので、建物の名前で引けていることも見る。
	for _, script in ipairs({inGame("farm") .. ".script", "othermod::/wrap/industry.script"}) do
		local one = vanilla("farm", 2, function(params)
			local own = laneOf("farm")
			if params.octTrack == 2 then H.use("transform").apply(own, "electric", nil) end
			return own
		end)
		one.script = script
		local got, result = readBack(one)
		same({got.poles.source, got.poles.why, got.poles.row}, {"fallback", "row not used"})
		sameAsLaid(got, result)
	end
end)

test("A8 poles_read_back_5_mm", function()
	for shift, source in pairs({[0.004] = "table", [0.006] = "fallback"}) do
		for axis = 13, 15 do
			local got = readBack(vanilla("farm", 2, function(params)
				local own = laneOf("farm")
				if params.octTrack ~= 2 then return own end
				H.use("transform").apply(own, "electric", "industries/farm/farm")
				local last
				for _, model in ipairs(own.subconstructions[1].models) do
					if model.id == poles.MODEL then last = model end
				end
				last.transf[axis] = last.transf[axis] + shift
				return own
			end))
			same({got.poles.source, got.poles.why}, {source, source == "fallback" and "row not used" or nil})
		end
	end
end)

test("A8 poles_read_back_none", function()
	local function blocked()
		local result = H.straight()
		for _, y in ipairs({-4, 4}) do
			table.insert(result.subconstructions[1].laneLists, H.lane({{-20, y, 0}, {80, y, 0}}))
		end
		return result
	end
	local got = readBack(vanilla("nowhere", 2, blocked))
	same({got.poles.source, got.poles.why, got.poles.count, got.poles.list}, {"none", "not in the table", 0, {}})
	yes(got.rails > 0)
	-- 何も敷かれていない電化も、そのまま見える。
	got = readBack(vanilla("farm", 2, function(params)
		local own = laneOf("farm")
		if params.octTrack == 2 then own.subconstructions[1].laneLists = {} end
		return own
	end))
	same({got.poles.source, got.poles.why, got.rails}, {"none", "row not used", 0})
end)

test("A8 poles_read_back_without_wires", function()
	local got, result = readBack(vanilla("farm", 1))
	same(got.poles, {count = 0, list = {}})
	sameAsLaid(got, result)
	yes(got.rails > 0)
	got = readBack(vanilla("farm", 0))
	same({got.mode, got.poles == nil, got.rails == nil}, {"none", true, true})
end)

test("A8 poles_read_back_update_fails", function()
	local engine = F.engine({[7] = vanilla("farm", 2, function(params)
		if params.octTrack == 2 then error("broken") end
		return laneOf("farm")
	end)})
	local got = H.use("access").measure(engine, 7)
	same({got.supported, got.mode, got.why, got.poles == nil}, {true, "electric", "update failed", true})
end)
