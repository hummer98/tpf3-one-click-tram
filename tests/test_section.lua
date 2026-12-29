-- A4 産業ウィンドウのセクション。
local H = require("harness")
local F = require("fake_react")
local test, same, yes = H.test, H.same, H.yes

local function open(params, build)
	H.reload()
	local game = F.new()
	local industries = {[7] = {params = params or {}, build = build or function() return H.straight() end}}
	local engine = F.engine(industries, {game = game})
	engine.check = {critical = false, messages = {}}
	local section = H.use("section")
	section.newEngine = function(options)
		engine.join = options.join
		return engine
	end
	local window = {game = game, engine = engine, industries = industries}
	function window.draw() return game.draw(section.recipe, {entityId = 7, gameCtx = {}}) end
	-- 描く → 積んだ関数 → 描き直す。戻りは選択肢の部品（無ければ nil）。
	function window.show()
		window.draw()
		game.settle()
		local card = window.draw().param.children[1]
		return card and card.param.extraChildrenPermanent[1].param, card
	end
	return window
end

test("A4 engine_calls_stay_out_of_render", function()
	local window = open()
	-- 偽のエンジンは、描いている間に呼ばれるとエラーを出す。
	same(#window.draw().param.children, 0)
	same(window.engine.calls, 0)
	window.game.settle()
	yes(window.engine.calls > 0)
	local calls = window.engine.calls
	for _ = 1, 3 do window.draw() end
	window.game.settle()
	same(window.engine.calls, calls, "the survey runs once per window")
	same(window.engine.saved.drawn, {["7"] = 1})
end)

test("A4 the_section_shows_the_mode", function()
	for value, selected in pairs({[0] = 1, [1] = 2, [2] = 3}) do
		local options, card = open({octTrack = value}).show()
		same({options.selected, #options.buttons, options.meta.enabled, card.param.title}, {selected, 3, true, "Tram access"})
	end
end)

test("A4 nothing_is_drawn_for_other_industries", function()
	for _, build in ipairs({function() return {subconstructions = {}} end, function() error("boom") end}) do
		local window = open(nil, build)
		same(window.show(), nil)
		same(window.engine.saved, nil)
	end
end)

test("A4 option_change_calls_set", function()
	local window = open()
	window.show().onValueChange(3)
	same(window.engine.sent[1], {id = 7, params = {octTrack = 2}})
	same(window.show().meta.enabled, false)
	window.engine.answers[1](true)
	local options = window.show()
	same({options.selected, options.meta.enabled, window.engine.dialogs[1][2]}, {3, true, "Tram tracks built."})
	options.onValueChange(3)
	same({#window.engine.sent, window.show().meta.enabled}, {1, true})
	-- 断られたら、いまの選択のまま、また押せる。
	window.engine.check = {critical = true}
	window.show().onValueChange(1)
	options = window.show()
	same({options.selected, options.meta.enabled, #window.engine.sent}, {3, true, 1})
end)

test("A4 the_test_events", function()
	local window = open()
	window.show()
	for _, event in ipairs({{industry = 8, mode = "normal"}, {mode = "normal"}, {industry = 7, mode = "bad"}, {industry = 7}, 3}) do
		window.game.events["oct.set"]("oct.set", event)
		window.game.settle()
	end
	window.game.events["oct.set"]("oct.set", nil)
	same({#window.engine.sent, window.show().meta.enabled}, {0, true})
	window.game.events["oct.set"]("oct.set", {industry = 7, mode = "normal", quiet = true})
	window.game.settle()
	window.engine.answers[1](true)
	same({#window.engine.dialogs, window.show().selected}, {0, 2})
	window.game.events["oct.close"]("oct.close")
	window.game.settle()
	same(window.engine.closed, 1)
end)

test("A4 a_result_after_closing_the_window", function()
	local window = open()
	window.show().onValueChange(2)
	window.game.closed = true
	for _, run in ipairs(window.game.unmounts) do run() end
	window.engine.answers[1](true)
	window.game.settle()
	same({H.logs, #window.engine.dialogs}, {{}, 1})
end)

-- 最初の調べが積まれたあと、走る前に閉じたとき。
test("A4 closing_before_the_first_survey", function()
	local window = open()
	window.draw()
	window.game.closed = true
	for _, run in ipairs(window.game.unmounts) do run() end
	window.game.settle()
	same({H.logs, window.engine.calls}, {{}, 0})
end)

test("A4 the_plugin_files", function()
	local resource = H.resource("hummer_one_click_tram/industry_section.res.lua", {resolve = function(path) return path end})
	same(resource, {type = "react-plugin ::IndustryEowExtensionPoint", data = {filePath = "industry_section.script@TramAccessSection", order = 50}})
	F.new()
	H.fakes["::/gui/entity_window/industry/industry_eow.script.tl"] = {IndustryEowExtensionPoint = {}}
	yes(H.resource("hummer_one_click_tram/industry_section.script.lua").TramAccessSection)
end)
