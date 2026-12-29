-- A9 入口のツールの守り。
local H = require("harness")
local F = require("fake_react")
local test, same, near, yes = H.test, H.same, H.near, H.yes

local TOOL = "::/gui/construction/tools/tram_track_tool.script.tl"

-- 入口の道: 地図の (100,0,10) から (120,0,10) まで。
local function site(value)
	return {
		params = {octTrack = value, seed = 3}, x = 130, y = 0,
		entrances = {{{100, 0, 10}, {20, 0, 0}, {120, 0, 10}, {20, 0, 0}}},
		build = function() return H.straight() end,
	}
end

local function withApi(fake, run)
	local before = api
	api = fake
	local ok, problem = pcall(run)
	api = before
	if not ok then error(problem, 0) end
end

local BUTTONS = {type = {enum = {ScriptParamType = {Button = 7}}}}

local function vanillaDefinition()
	return {name = "Tram Track Tool", params = {
		{key = "catenary", defaultIndex = 1}, {key = "symmetricLanes", defaultIndex = 2}, {key = "undergroundMode", defaultIndex = 2},
	}}
end

-- 守りを付けたトラム線路のツールと、値の名前が重なるバスレーンのツールが並ぶメニュー。
local function open(industries, catenary)
	H.reload()
	local game = F.new()
	H.fakes["::/gui/construction/construction_react_util.tl"] = {SimpleTooltipRecipe = "tip"}
	H.fakes[TOOL] = {getDefinition = vanillaDefinition}
	local tool = H.use("guard_tool")
	yes(tool.install())
	local tram
	withApi(BUTTONS, function() tram = H.fakes[TOOL].getDefinition() end)
	H.fakes[TOOL] = nil
	local menu = F.menu({
		tram = tram,
		bus = {params = {{key = "catenary", defaultIndex = 1}, {key = "symmetricLanes", defaultIndex = 2}, {key = "undergroundMode", defaultIndex = 2}}},
	}, {catenary = catenary or 1})
	menu.select("tram")
	local engine = F.engine(industries, {game = game, menu = menu})
	engine.check = {critical = false, messages = {}, cost = 1e9}
	local effects = H.use("effects")
	local w = setmetatable({game = game, engine = engine, tool = tool, menu = menu, sounds = 0, dusts = {}},
		{__index = function(_, key) if key == "action" or key == "binds" then return menu[key] end end})
	effects.sound = function() w.sounds = w.sounds + 1 end
	effects.dust = function(curves, transf) w.dusts[#w.dusts + 1] = {#curves, transf} end
	tool.newEngine = function(options) engine.join = options.join; return engine end
	function w.draw() game.draw(tool.recipe, menu.paramsOf("tram")) end
	-- 0.1 秒ごとの見回りを 1 回。
	function w.look(at)
		engine.at = at
		w.draw()
		game.steps[1]()
		game.settle()
		w.draw()
	end
	function w.tip()
		local tree = game.draw(w.action)
		game.mounts()
		local param = tree.param.children[2].param
		return param.param and param.param.message or nil, tree
	end
	function w.click()
		local _, tree = w.tip()
		yes(tree.param.children[1].param.onSelect())
		game.settle()
	end
	return w
end

local ON = {110, 2, 10}

test("A9 guard_only_on_an_entrance_with_tracks", function()
	for _, case in ipairs({{0, false}, {1, true}, {2, true}}) do
		local w = open({[7] = site(case[1])})
		w.look(ON)
		same(w.action ~= nil, case[2], "octTrack " .. case[1])
	end
	local w = open({[7] = site(1)})
	w.look({500, 500, 10})
	same(w.binds, {"vanilla"})
	same(w.game.focus, nil)
	same(w.game.inputs, {})
end)

test("A9 guard_distance_6_and_height_8", function()
	for _, case in ipairs({
		{{110, 6, 10}, true}, {{110, 6.05, 10}, false}, {{126, 0, 10}, true}, {{126.05, 0, 10}, false},
		{{110, 0, 18}, true}, {{110, 0, 18.05}, false}, {{110, 0, 2}, true}, {{110, 0, 1.95}, false},
	}) do
		local w = open({[7] = site(1)})
		w.look(case[1])
		same(w.action ~= nil, case[2], H.show(case[1]))
	end
end)

test("A9 guard_picks_the_nearest_industry", function()
	local other = site(1)
	other.entrances = {{{100, 8, 10}, {20, 0, 0}, {120, 8, 10}, {20, 0, 0}}}
	local w = open({[7] = site(1), [8] = other})
	w.look({110, 5, 10})
	w.click()
	same(w.engine.sent[1].id, 8)
end)

test("A9 guard_ignores_far_industries", function()
	local far = site(1)
	far.x = 1000
	local w = open({[7] = far})
	w.look(ON)
	same(w.action, nil)
	same(w.engine.read, nil, "entrances are read only when the cursor is near")
end)

test("A9 guard_click_replaces_with_the_tool_setting", function()
	for _, case in ipairs({{1, 1, 2, "OCT_GUARD_ELECTRIC"}, {2, 0, 1, "OCT_GUARD_NORMAL"}}) do
		local w = open({[7] = site(case[1])}, case[2])
		w.look(ON)
		yes(w.game.focus and w.game.inputs.IA_APPLY)
		same(w.tip(), {message = H.use("result_dialog").ENGLISH[case[4]], good = true})
		w.click()
		-- 額（1e9）では断らない。
		same({#w.engine.sent, w.engine.sent[1].params.octTrack, w.engine.sent[1].params.seed}, {1, case[3], 3})
		yes(w.engine.checked[1].upgrade)
		same({w.sounds, #w.dusts}, {0, 0}, "effects wait for the answer")
		w.engine.answers[1](true)
		w.game.settle()
		same({w.sounds, w.dusts[1][1]}, {1, 2})
		same(#w.engine.dialogs, 0)
		-- 種類がそろったあとは、守ったままで何も送らない。
		w.look(ON)
		same(w.tip(), nil)
		w.click()
		same({#w.engine.sent, w.sounds}, {1, 1})
	end
end)

test("A9 guard_the_tool_setting_can_change_while_pointing", function()
	local w = open({[7] = site(1)}, 0)
	w.look(ON)
	same(w.tip(), nil)
	w.menu.values.catenary = 1
	w.look(ON)
	yes(w.tip().good)
end)

test("A9 guard_refused_is_not_sent", function()
	local w = open({[7] = site(1)})
	w.engine.check = {critical = true, messages = {"Collision"}}
	w.look(ON)
	same(w.tip(), {message = "Tram tracks cannot be built or changed. Collision", good = false})
	w.click()
	same({#w.engine.sent, w.sounds, #w.engine.dialogs}, {0, 0, 0})
end)

test("A9 guard_a_failed_replacement_is_told", function()
	local w = open({[7] = site(1)})
	w.look(ON)
	w.click()
	w.engine.answers[1](false, {"Late"})
	w.game.settle()
	same(w.tip(), {message = "Tram tracks cannot be built or changed. Late", good = false})
	same({w.sounds, #w.dusts}, {0, 0})
end)

test("A9 guard_gives_the_tool_back", function()
	local w = open({[7] = site(1)})
	w.look(ON)
	w.look({300, 0, 10})
	same(w.binds, {"guard", "vanilla"})
	w.look(nil)
	w.look(ON)
	same(w.binds, {"guard", "vanilla", "guard"})
end)

test("A9 guard_sleeps_while_another_tool_is_selected", function()
	for _, other in ipairs({"bus", "none"}) do
		local w = open({[7] = site(1)})
		w.menu.select(other == "bus" and "bus" or nil)
		for _ = 1, 30 do w.look(ON) end
		same({w.engine.calls, w.action, w.game.focus, next(w.game.inputs)}, {0, nil, nil, nil}, other)
		same({next(w.menu.map), #w.engine.sent, #H.logs}, {nil, 0, 0})
		-- 選び直せば働く。
		w.menu.select("tram")
		w.look(ON)
		yes(w.action and w.game.inputs.IA_APPLY)
	end
end)

test("A9 guard_leaves_nothing_behind_when_the_selection_changes", function()
	for _, how in ipairs({"bus", "none", "closed", "gamepad"}) do
		local w = open({[7] = site(1)})
		w.look(ON)
		local apply = w.game.inputs.IA_APPLY
		if how == "closed" then w.menu.open = false
		elseif how == "gamepad" then w.menu.isActive = false; w.draw()
		else w.menu.select(how == "bus" and "bus" or nil) end
		local calls = w.engine.calls
		-- 次の見回りまでに決定キーが来ても、受け取らない。
		same(apply(), false, how)
		w.game.settle()
		w.look(ON)
		same({w.engine.calls, #w.engine.sent, next(w.menu.map)}, {calls, 0, nil}, how)
		same({w.game.focus, next(w.game.inputs)}, {nil, nil}, how)
		-- 戻ってきたときは、バニラのツールから始まる。
		w.menu.open, w.menu.isActive = true, nil
		w.menu.select("tram")
		same(w.action, nil, how)
		w.look(ON)
		yes(w.action, how)
	end
end)

test("A9 guard_reads_the_industries_again_after_a_break", function()
	local list = {[7] = site(1)}
	local w = open(list)
	w.look(ON)
	w.menu.select("bus")
	w.look(ON)
	list[7] = site(0)
	w.menu.select("tram")
	w.look(ON)
	same(w.action, nil)
end)

test("A9 guard_binds_again_for_a_new_definition", function()
	local w = open({[7] = site(1)})
	w.look(ON)
	local before = w.menu.paramsOf
	local other = {}
	w.menu.paramsOf = function(name)
		local params = before(name)
		params.definition = other
		return params
	end
	w.look(ON)
	w.look(ON)
	same(w.binds, {"guard", "guard"})
end)

test("A9 guard_returns_the_tool_when_a_look_fails", function()
	for _, what in ipairs({"cursor", "params", "check"}) do
		local logs = #H.logs
		local w = open({[7] = site(1)})
		w.look(ON)
		yes(w.action)
		local cursor, industry = w.engine.cursor, w.engine.industry
		if what == "cursor" then w.engine.cursor = function() error("boom") end
		elseif what == "params" then w.menu.broken.params = true
		else
			w.engine.industry = function() error("boom") end
			w.menu.values.catenary = 2
		end
		for _ = 1, 3 do w.look(ON) end
		same({w.action, next(w.menu.map), w.game.focus, next(w.game.inputs)}, {nil, nil, nil, nil}, what)
		same(#H.logs - logs, 1, what)
		w.engine.cursor, w.engine.industry, w.menu.broken.params, w.menu.values.catenary = cursor, industry, nil, 1
		w.look(ON)
		yes(w.action, what .. ": it works again")
	end
	-- クリックの見直しで落ちたときも、押した先に登録を残さない。
	local logs = #H.logs
	local w = open({[7] = site(1)})
	w.look(ON)
	w.engine.cursor = function() error("boom") end
	w.click()
	same({w.action, #w.engine.sent, #H.logs - logs}, {nil, 0, 1})
	-- 外すこと自体が落ちても、ログは 1 回。
	w = open({[7] = site(1)})
	w.look(ON)
	w.menu.broken.bind, w.menu.broken.params = true, true
	for _ = 1, 3 do w.look(ON) end
	same(#H.logs - logs, 2)
end)

test("A9 guard_click_after_moving_away_does_nothing", function()
	local w = open({[7] = site(1)})
	w.look(ON)
	w.engine.at = {300, 0, 10}
	w.click()
	same(#w.engine.sent, 0)
end)

test("A9 guard_two_clicks_send_once", function()
	local w = open({[7] = site(1)})
	w.look(ON)
	w.click()
	w.click()
	same(#w.engine.sent, 1)
end)

test("A9 guard_stops_when_the_tool_is_gone", function()
	local w = open({[7] = site(1)})
	w.look(ON)
	w.click()
	local step = w.game.steps[1]
	w.draw()
	w.game.unmounts[1]()
	w.game.closed = true
	local calls, binds = w.engine.calls, #w.binds
	step()
	w.game.settle()
	same({w.engine.calls, #w.binds}, {calls, binds})
	w.engine.answers[1](true)
	w.game.settle()
	same(w.sounds, 1)
end)

test("A9 guard_bad_values", function()
	for _, at in ipairs({{0 / 0, 0, 0}, {110}, H.userdata()}) do
		local w = open({[7] = site(1)})
		w.look(at)
		same(w.action, nil)
	end
	for _, entrances in ipairs({{}, function() error("gone") end}) do
		local one = site(1)
		one.entrances = entrances
		local w = open({[7] = one, [8] = {params = H.userdata(), x = 0 / 0}, [9] = {}})
		w.look(ON)
		same({w.action, #H.logs}, {nil, 0})
	end
	local guard = H.use("guard")
	for _, params in ipairs({{}, {catenary = 2}, {catenary = "1"}, H.userdata()}) do same(guard.modeOf(params), "normal") end
	same(guard.modeOf(nil), "normal")
end)

test("A9 guard_logs_a_failure_once", function()
	local w = open({[7] = site(1)})
	w.engine.industries = function() error("boom") end
	for _ = 1, 5 do w.look(ON) end
	same(#H.logs, 1)
end)

test("A9 guard_install_wraps_the_tool_once", function()
	H.reload()
	F.new()
	local params = {{key = "catenary"}}
	local tool = {getDefinition = function(a, b) return a and {name = a, b = b, params = params} or nil end}
	H.fakes[TOOL] = tool
	local installer = H.use("guard_tool")
	yes(installer.install())
	same(installer.install(), false)
	local made, again
	withApi(BUTTONS, function() made, again = tool.getDefinition("tram", 5), tool.getDefinition("tram", 5) end)
	-- 選ばれている印。画面には出ず、値の表にだけ残る形。
	same({#params, #made.params, made.params[1].key}, {1, 2, "catenary"})
	local mark = made.params[2]
	same({mark.key, #mark.values, mark.defaultIndex, mark.uiType, mark.yearFrom, mark.yearTo, mark.location},
		{"hummer_one_click_tram_selected", 1, 1, 7, 0, 0, nil})
	same(mark.checkEnabledFn({}), "InputActionOnly")
	yes(mark.checkEnabledFn == again.params[2].checkEnabledFn, "the game compares definitions by value")
	same({made.name, made.b, made.customAction.recipe.name}, {"tram", 5, "OneClickTramGuard"})
	same(tool.getDefinition(nil), nil)
	tool = {getDefinition = function() return {customAction = "theirs", params = params} end}
	H.fakes[TOOL] = tool
	yes(installer.install())
	same({tool.getDefinition().customAction, #tool.getDefinition().params}, {"theirs", 1})
	-- 印を足せない定義には、動きも付けない。
	tool = {getDefinition = function() return {} end}
	H.fakes[TOOL] = tool
	yes(installer.install())
	same(tool.getDefinition().customAction, nil)
	for _, bad in ipairs({H.MISSING, {}, {getDefinition = 5}, H.userdata()}) do
		H.fakes[TOOL] = bad
		same(installer.install(), false)
	end
end)

test("A9 guard_plugin_draws_nothing", function()
	H.reload()
	F.new()
	H.fakes[TOOL] = H.MISSING
	H.fakes["::/gui/main/main_mod_button_area.tl"] = {MainModButtonAreaExtension = "ext"}
	local resource = H.resource("hummer_one_click_tram/guard_plugin.res.lua", {resolve = function(path) return path end})
	same(resource.type, "react-plugin ::MainModButtonAreaExtension")
	same(resource.data.filePath, "guard_plugin.script@TramToolGuard")
	local plugin = H.resource("hummer_one_click_tram/guard_plugin.script.lua").TramToolGuard
	same(plugin.recipe(), nil)
	H.fakes[TOOL] = nil
end)

local function vec(x, y, z) return {x = x, y = y, z = z} end

test("A9 guard_effects", function()
	H.reload()
	local effects = H.use("effects")
	local played, dust = {}, {}
	local fake = {
		type = {Vec3f = {new = vec}, Mat4f = {new = function() return "identity" end}},
		res = {builderAudioSetRep = {find = function(name) return name end, get = function() return {build = {{name = "a.wav"}, "b.wav"}} end}},
		gui = {
			sound = {playRandomSoundEffect = function(list) played[#played + 1] = list end},
			rendering = {spawnDust = function(low, high, transf) dust[#dust + 1] = {low, high, transf} end},
		},
	}
	local transf = {transformPosition = function(_, p) return vec(p.x + 1000, p.y, p.z) end}
	local curve = {{0, 0, 0}, {20, 0, 0}, {20, 0, 0}, {20, 0, 0}}
	withApi(fake, function()
		yes(effects.sound() and effects.dust({curve}, transf))
		same(played, {{"a.wav", "b.wav"}})
		same(#dust, 3)
		near((dust[2][1].x + dust[2][2].x) / 2, 1010, 0.01)
		yes(dust[1][2].z > dust[1][1].z)
		effects.dust({}, transf)
		effects.dust(nil, transf)
		effects.dust(H.userdata(), transf)
		same(#dust, 3)
	end)
	-- 口の無い本体でも落ちない。
	for _, missing in ipairs({{}, {res = {}, gui = {}}, H.userdata()}) do
		withApi(missing, function()
			effects.sound()
			effects.dust({curve}, transf)
		end)
	end
end)

test("A9 guard_reads_the_entrances_from_the_game", function()
	H.reload()
	local edge = {position0 = vec(1, 2, 3), tangent0 = vec(4, 5, 6), position1 = vec(7, 8, 9), tangent1 = vec(1, 1, 1)}
	local con = {fileName = "::/a/b.con", params = {octTrack = 1}, frozenEdges = {31, 32}, subconstructions = {21, 22},
		transf = {transformPosition = function() return vec(50, 60, 0) end}}
	local parts = {
		[1] = {INDUSTRY = {construction = 20}}, [2] = {INDUSTRY = {construction = 99}},
		[20] = {CONSTRUCTION = con}, [21] = {CONSTRUCTION = {frozenEdges = {33}}},
		[31] = {BASE_EDGE = edge, BASE_EDGE_STREET = {}}, [32] = {BASE_EDGE = edge}, [33] = {BASE_EDGE = edge, BASE_EDGE_STREET = {}},
	}
	local pointing, asked = true, nil
	withApi({
		type = {Vec3f = {new = vec}, ComponentType = setmetatable({}, {__index = function(_, key) return key end})},
		engine = {
			entityExists = function(id) return parts[id] ~= nil end,
			getComponent = function(id, kind) return parts[id] and parts[id][kind] end,
			getEntitiesWithComponent = function() return {1, 2} end,
		},
		res = {constructionRep = {find = function(name) return name end, get = function(name)
			return name and {isIndustry = true, updateScript = {fileName = "b.script"}}
		end}},
		gui = {byId = {isVisible = function(id) asked = id; return true end}, mouse = {hasTerrainPosition = function() return pointing end, getTerrainPosition = function() return vec(1, 2, 3) end}},
	}, function()
		local engine = H.use("game_engine").new({})
		same(engine.industries(), {{industry = 1, x = 50, y = 60, params = con.params}})
		same(engine.entrances(1), {{{1, 2, 3}, {4, 5, 6}, {7, 8, 9}, {1, 1, 1}}, {{1, 2, 3}, {4, 5, 6}, {7, 8, 9}, {1, 1, 1}}})
		same(engine.entrances(2), {})
		same(engine.cursor(), {1, 2, 3})
		pointing = false
		same(engine.cursor(), nil)
		same({engine.menuOpen(), asked}, {true, "menu.construction.react"})
	end)
end)

test("A9 guard_industry_from_either_entity", function()
	H.reload()
	local function construction(fileName) return {CONSTRUCTION = {fileName = fileName, params = {octTrack = 1}, transf = "here"}} end
	local parts = {
		[1] = {INDUSTRY = {construction = 20}}, [2] = {INDUSTRY = {construction = 99}}, [3] = {},
		[20] = construction("m::/a/mine.con"), [21] = construction("::/depot.con"),
		[22] = construction("::/plain.con"), [23] = construction("::/unknown.con"),
	}
	local kinds = {
		["m::/a/mine.con"] = {isIndustry = true, updateScript = {fileName = "mine.script@updateFn", params = {size = 2}}},
		["::/depot.con"] = {isIndustry = false, updateScript = {fileName = "depot.script"}},
		["::/plain.con"] = {isIndustry = true},
	}
	withApi({
		type = {ComponentType = {INDUSTRY = "INDUSTRY", CONSTRUCTION = "CONSTRUCTION"}},
		engine = {
			entityExists = function(id) return parts[id] ~= nil end,
			getComponent = function(id, kind) return parts[id] and parts[id][kind] end,
		},
		res = {constructionRep = {find = function(name) return name end, get = function(name) return kinds[name] end}},
	}, function()
		local engine = H.use("game_engine").new({})
		local want = {id = 20, fileName = "m::/a/mine.con", params = {octTrack = 1}, transf = "here",
			script = "m::/a/mine.script@updateFn", captureParams = {size = 2}}
		same(engine.industry(1), want)
		same(engine.industry(20), want)
		-- 建物の無い産業、何でもない物、産業でない建物、update の無い産業、知らない種類、居ない物。
		for _, id in ipairs({2, 3, 21, 22, 23, 404}) do same(engine.industry(id), nil, "entity " .. id) end
		kinds["m::/a/mine.con"].updateScript.params = nil
		same(engine.industry(1).captureParams, {})
	end)
end)
