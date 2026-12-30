-- A1〜A3 状態・判断・結果の文。
local H = require("harness")
local F = require("fake_react")
local test, same, yes = H.test, H.same, H.yes
local trackState = H.use("track_state")
local dialog = H.use("result_dialog")
local json = require("json")

local function fresh(params, options)
	H.reload()
	local access = H.use("access")
	local industries = {[7] = {params = params or {seed = 5, modules = {{name = "a"}}}, build = function() return H.straight() end}}
	return access, F.engine(industries, options), industries
end

test("A1 mode_from_octTrack", function()
	for _, case in ipairs({{nil, "none"}, {0, "none"}, {1, "normal"}, {2, "electric"}, {3, "none"}, {"1", "none"}, {true, "none"}}) do
		same(trackState.modeOf({octTrack = case[1]}), case[2])
	end
	same(trackState.modeOf(nil), "none")
	same(trackState.modeOf(H.userdata()), "none")
end)

test("A1 set_writes_only_octTrack", function()
	local before = {seed = 5, modules = {{name = "a"}}}
	local shown = H.show(before)
	for mode, value in pairs({none = 0, normal = 1, electric = 2}) do
		local after = trackState.with(before, mode)
		same(after.octTrack, value)
		yes(after.modules ~= before.modules, "nested tables are copied")
		after.octTrack = nil
		same(H.show(after), shown)
	end
	same(H.show(before), shown)
	local loop = {}
	loop.self = loop
	local after = trackState.with(loop, "normal")
	yes(after.self == after and loop.octTrack == nil)
	same(trackState.with({}, "bad"), nil)
	same(trackState.with(nil, "normal"), {octTrack = 1})

	local access, engine = fresh()
	access.set(engine, 7, "electric")
	same(engine.sent[1].params, {seed = 5, modules = {{name = "a"}}, octTrack = 2})
	-- 評価だけに upgrade を付ける。
	same(engine.checked[1].upgrade, true)
end)

test("A1 set_same_mode_is_noop", function()
	for _, params in ipairs({{octTrack = 1}, {octTrack = 2}, {octTrack = 0}, {}}) do
		local access, engine = fresh(params)
		local got
		yes(access.set(engine, 7, trackState.modeOf(params), {done = function(result) got = result end}))
		same({#engine.sent, #engine.dialogs, #engine.checked, got.outcome}, {0, 0, 0, "noop"})
	end
end)

test("A2 decide_rejects_on_critical", function()
	local access, engine = fresh()
	same(access.decide({critical = true, messages = {}}), false)
	engine.check = {critical = true, messages = {}, cost = 5}
	access.set(engine, 7, "normal")
	local last = access.snapshot().lastResult
	same({#engine.sent, last.outcome, last.cost}, {0, "rejected", 5})
	same(engine.dialogs, {{"Tram access", "Tram tracks cannot be built or changed.", "OK"}})
end)

test("A2 decide_rejects_on_messages", function()
	local access, engine = fresh({octTrack = 1})
	engine.check = {critical = false, messages = {"Collision", "100% bad"}}
	access.set(engine, 7, "none")
	same(#engine.sent, 0)
	same(engine.dialogs[1][2], "Tram tracks could not be removed. Collision 100% bad")
end)

test("A2 decide_sends_whatever_the_cost", function()
	for _, cost in ipairs({0, 431155, 1e12, -5}) do
		local access, engine = fresh()
		engine.check = {critical = false, messages = {}, cost = cost}
		access.set(engine, 7, "normal")
		same(#engine.sent, 1)
	end
	-- 評価できないときは送り、エンジンが決める。
	for _, check in ipairs({false, function() error("no such call") end}) do
		local access, engine = fresh()
		engine.check = check or nil
		access.set(engine, 7, "normal")
		same(#engine.sent, 1)
	end
end)

test("A2 never_reads_the_balance", function()
	for _, name in ipairs(H.files()) do
		if name:match("^content/.*%.lua$") then
			local text = H.readFile(name):lower()
			for _, word in ipairs({"balance", "getmoney", "player_finance", "account", "journal"}) do
				yes(not text:find(word, 1, true), name .. " has " .. word)
			end
		end
	end
end)

local strings = json.decode(H.readFile("strings.json") or "{}")
local REASON = "Too steep"
local TEXTS = {
	{"built", "normal", ja = "トラム線路を敷設しました。", en = "Tram tracks built.", de = "Tramgleise verlegt."},
	{"electrified", "electric", ja = "トラム線路を電化しました。", en = "Tram tracks electrified.", de = "Tramgleise elektrifiziert."},
	{"unelectrified", "normal", ja = "トラム線路を非電化にしました。", en = "Catenaries removed.", de = "Oberleitung entfernt."},
	{"removed", "none", ja = "トラム線路を撤去しました。", en = "Tram tracks removed.", de = "Tramgleise entfernt."},
	{"rejected", "electric", ja = "トラム線路を敷設・変更できません。Too steep", en = "Tram tracks cannot be built or changed. Too steep", de = "Tramgleise können nicht verlegt oder geändert werden. Too steep"},
	{"failed", "normal", ja = "トラム線路を敷設・変更できません。Too steep", en = "Tram tracks cannot be built or changed. Too steep", de = "Tramgleise können nicht verlegt oder geändert werden. Too steep"},
	{"rejected", "none", ja = "トラム線路を撤去できませんでした。Too steep", en = "Tram tracks could not be removed. Too steep", de = "Tramgleise konnten nicht entfernt werden. Too steep"},
	{"failed", "none", ja = "トラム線路を撤去できませんでした。Too steep", en = "Tram tracks could not be removed. Too steep", de = "Tramgleise konnten nicht entfernt werden. Too steep"},
}
for _, language in ipairs({"ja", "en", "de"}) do
	test("A3 dialog_text_" .. language, function()
		local function translate(key) return strings[language][key] or key end
		for _, row in ipairs(TEXTS) do
			same(dialog.text(row[1], row[2], {REASON}, translate), row[language])
		end
		same(dialog.text("noop", "none", {}, translate), nil)
	end)
end

-- 結果のダイアログのほかに出る文。
test("A3 title_and_tooltip_texts", function()
	local want = {
		ja = {"トラム乗り入れ", "この産業のトラム線路をすべて電化", "この産業のトラム線路をすべて非電化に変更", "なし", "非電化", "電化", "OK"},
		en = {"Tram access", "Electrify all tram tracks in this industry", "Remove all catenaries in this industry", "None", "Non-electrified", "Electrified", "OK"},
		de = {"Tramzufahrt", "Alle Tramgleise dieser Industrie elektrifizieren", "Alle Oberleitungen dieser Industrie entfernen", "Keine", "Nicht elektrifiziert", "Elektrifiziert", "OK"},
	}
	for language, texts in pairs(want) do
		local function translate(key) return strings[language][key] or key end
		for i, key in ipairs({"OCT_SECTION", "OCT_GUARD_ELECTRIC", "OCT_GUARD_NORMAL", "OCT_MODE_NONE", "OCT_MODE_NORMAL", "OCT_MODE_ELECTRIC", "OCT_OK"}) do
			same(dialog.say(key, translate), texts[i], language .. " " .. key)
		end
	end
end)

-- 全部の言語で、どの文も訳があり、理由が入り、置き換えの記号や鍵の名前が残らない。
for _, language in ipairs(H.LANGUAGES) do
	test("A3 every_text_is_translated_" .. language, function()
		local function translate(key) return (strings[language] or {})[key] or key end
		local function check(text, english, note)
			yes(type(text) == "string" and text:find("%S"), note .. " が空")
			yes(not text:find("%s", 1, true) and not text:find("OCT_", 1, true), note .. " に記号か鍵が残る: " .. text)
			-- 訳が無いときも英語が出るので、英語と同じ文は訳し忘れとみなす。
			if language ~= "en" then yes(text ~= english, note .. " が英語のまま: " .. text) end
		end
		for _, row in ipairs(TEXTS) do
			local note = language .. " " .. row[1] .. " " .. row[2]
			local text = dialog.text(row[1], row[2], {REASON}, translate)
			check(text, row.en, note)
			if row[1] == "rejected" or row[1] == "failed" then
				yes(text:sub(-#REASON) == REASON and #text > #REASON, note .. " の終わりに理由が無い: " .. text)
			end
		end
		for _, key in ipairs({"OCT_SECTION", "OCT_GUARD_ELECTRIC", "OCT_GUARD_NORMAL", "OCT_MODE_NONE", "OCT_MODE_NORMAL", "OCT_MODE_ELECTRIC"}) do
			check(dialog.say(key, translate), dialog.ENGLISH[key], language .. " " .. key)
		end
		-- OK は、英語と同じで正しい言語が多い。
		yes((strings[language] or {}).OCT_OK, language .. " OCT_OK が無い")
	end)
end

test("A3 dialog_text_without_a_translation", function()
	same(dialog.text("built", "normal", nil, nil), "Tram tracks built.")
	same(dialog.text("failed", "normal", nil, function() error("x") end), "Tram tracks cannot be built or changed.")
	for key, text in pairs(dialog.ENGLISH) do same(strings.en[key], text, key) end
end)

test("A3 every_change_has_its_outcome", function()
	local want = {
		none = {none = "noop", normal = "built", electric = "built"},
		normal = {none = "removed", normal = "noop", electric = "electrified"},
		electric = {none = "removed", normal = "unelectrified", electric = "noop"},
	}
	for before, row in pairs(want) do
		for after, outcome in pairs(row) do
			local access, engine = fresh({octTrack = trackState.indexOf(before) - 1})
			access.set(engine, 7, after)
			if engine.answers[1] then engine.answers[1](true) end
			same(access.snapshot().lastResult.outcome, outcome)
		end
	end
end)

test("A3 busy_blocks_second_request", function()
	local access, engine = fresh()
	yes(access.set(engine, 7, "normal"))
	same(access.status(engine, 7).busy, true)
	local ok, why = access.set(engine, 7, "electric")
	same({ok == nil, why, #engine.sent}, {true, "busy", 1})
	engine.answers[1](true)
	-- 同じ答えが 2 回来ても、ダイアログは 1 回。
	engine.answers[1](false)
	same({#engine.dialogs, access.status(engine, 7).busy, access.status(engine, 7).mode}, {1, false, "normal"})
	yes(access.set(engine, 7, "electric"))
	engine.answers[2](false, {"Blocked"})
	same(engine.dialogs[2][2], "Tram tracks cannot be built or changed. Blocked")
	-- 失敗のあとも、もう一度押せる。
	yes(access.set(engine, 7, "electric"))
	access, engine = fresh()
	engine.replaceFails = true
	yes(access.set(engine, 7, "normal"))
	same({access.snapshot().lastResult.outcome, access.status(engine, 7).busy}, {"failed", false})
end)

test("A3 quiet_shows_no_dialog", function()
	local access, engine = fresh()
	access.set(engine, 7, "normal", {quiet = true})
	engine.answers[1](true)
	local last = access.snapshot().lastResult
	same({#engine.dialogs, last.outcome, last.dialogText == nil}, {0, "built", true})
	engine.check = {critical = true}
	access.set(engine, 7, "none", {quiet = true})
	same({#engine.dialogs, access.snapshot().lastResult.outcome}, {0, "rejected"})
end)

test("A3 close_removes_the_dialog", function()
	H.reload()
	local shown = {}
	local windows = {
		addWindow = function(recipe, key, param) shown[key] = param; same(recipe, "DialogWindow") end,
		removeWindow = function(_, key) shown[key] = nil end,
	}
	H.fakes["::/gui/menu/dialog_react_util.tl"] = {DialogWindow = "DialogWindow"}
	local engine = H.use("game_engine").new({windows = function() return windows end})
	engine.showDialog("a", "one", "OK")
	engine.showDialog("a", "two", "OK")
	local _, param = next(shown)
	same({param.displayText, param.windowTitle, param.choices[1].text}, {"two", "a", "OK"})
	engine.closeDialog()
	same(next(shown), nil)
	engine.showDialog("a", "three", "OK")
	_, param = next(shown)
	param.onClose()
	same(next(shown), nil)
	H.fakes["::/gui/menu/dialog_react_util.tl"] = nil
end)

test("A4 unsupported_when_no_route", function()
	local access, engine, industries = fresh()
	industries[7].build = function() return {subconstructions = {}} end
	local status = access.status(engine, 7)
	same({status.supported, status.routes, status.why}, {false, 0, "no routes"})
	local ok, why = access.set(engine, 7, "normal")
	same({ok == nil, why, #engine.sent}, {true, "no routes", 0})
	same(access.status(engine, 99).why, "not an industry")
end)

test("A4 unsupported_when_update_script_fails", function()
	for _, build in ipairs({function() error("boom") end, function() return nil end, function() return H.userdata() end}) do
		local access, engine, industries = fresh()
		industries[7].build = build
		H.logs = {}
		same(access.status(engine, 7).why, "update failed")
		access.status(engine, 7)
		same(#H.logs, 1)
	end
end)

test("A4 the_survey_runs_without_tracks", function()
	local seen
	local access, engine, industries = fresh({octTrack = 2, state = {kept = 1}})
	industries[7].build = function(params) seen = params; return H.straight() end
	local status = access.status(engine, 7)
	same({status.supported, status.mode, status.routes}, {true, "electric", 1})
	same(seen, {octTrack = 0, state = {kept = 1, groups = {}}})
end)

test("probe state", function()
	local access, engine, industries = fresh({octTrack = 2})
	local version = access.VERSION  -- 数字で書くと、次の版を出すときに release の確認が落ちる
	H.use("game_engine").new = function() return engine end
	local record
	api = {gui = {game = {getGuiSaveData = function() return record end}}}
	H.reload()
	H.use("game_engine").new = function() return engine end
	local chunk = assert(loadfile(H.root .. "/content/remote_probe_ext.lua"))
	local state = chunk().commands.state
	same(state.tag, "reads")
	local got = state.run({industry = 7}, {})
	same({got.supported, got.mode, got.routes, got.poles.count, got.section.drawn, got.version}, {true, "electric", 1, 4, 0, version})
	yes(got.rails >= 15 and got.poles.minToLane >= 2.5 and got.poles.minToPole >= 8)
	same(got.skippedPoles, nil)
	record = {version = version, lastResult = {outcome = "built", messages = {}}, drawn = {["7"] = 2}}
	got = state.run({industry = 7}, nil)
	same({got.section.drawn, got.lastResult.outcome}, {2, "built"})
	same(state.run(nil, nil), {version = version, lastResult = {outcome = "built", messages = {}}})
	record.version = 99
	same(state.run({}, nil), {version = version})
	record = H.userdata()
	same(state.run(nil, nil), {version = version})
	same({state.run({industry = "x"})}, {nil, "industry must be an entity id"})
	industries[7].params = {}
	got = state.run({industry = 7}, nil)
	same({got.mode, got.rails == nil}, {"none", true})
	same(#engine.sent, 0)
	api = nil
end)
