-- トラム線路のツールの守り。産業の入口の道だけを敷き替えると、構内の線路と種類が食い違うので、
-- 線路のある産業の入口を指している間だけ、クリックを産業の置き直しに替える。
local react = ug_require("::/gui/main/react.lua")
local builtin = ug_require("::/gui/main/builtin.lua")
local P = "hummer_one_click_tram::/hummer_one_click_tram/"
local access = ug_require(P .. "access.lua")
local effects = ug_require(P .. "effects.lua")
local gameEngine = ug_require(P .. "game_engine.lua")
local guard = ug_require(P .. "guard.lua")
local resultDialog = ug_require(P .. "result_dialog.lua")
local section = ug_require(P .. "section.lua")
local trackState = ug_require(P .. "track_state.lua")

local M = {newEngine = gameEngine.new}

local TOOL = "::/gui/construction/tools/tram_track_tool.script.tl"
local FLAG = "hummer_one_click_tram_guard"
-- 「このツールが選ばれている」の印。recipe に渡る isActive は、マウスで操作していれば、選ばれていなくても
-- true なので使えない。getCurrentParams は選ばれている定義の値だけを返すので、自分だけの値を定義に 1 つ混ぜて見分ける。
local MARK = "hummer_one_click_tram_selected"
local LOOK_SECONDS = 0.1
-- 産業の一覧を作り直す間隔（見る回数）。約 2 秒。
local RESCAN = 20

local function tooltipOf(text, good)
	if not text then return {} end
	return {
		recipe = ug_require("::/gui/construction/construction_react_util.tl").SimpleTooltipRecipe,
		param = {message = {message = text, good = good}},
	}
end

-- 1 つのツールの項目の守り。props は、いちばん新しい recipe の params。
function M.newWatch(engine, setGuarded)
	local watch = {tooltip = {}, looks = 0}
	local sites, held = nil, nil
	-- 前に選んだときの登録が残っていることがあるので、最初に 1 回は外す。
	local bound, boundTo = nil, nil

	local function show(text, good)
		watch.tooltip = tooltipOf(text, good)
		if watch.onTooltip then watch.onTooltip(watch.tooltip) end
	end

	local function bind(on)
		local definition = watch.props.definition
		-- 登録は定義の表ごとなので、表が替わったら登録し直す。
		if bound == on and boundTo == definition then return end
		if not on then setGuarded(false) end
		watch.props.setActionFn(on and watch.action or nil, "octGuard")
		bound, boundTo = on, definition
		if on then setGuarded(true) end
	end

	-- メニューを閉じても選択は残るので、メニューが見えているかも見る。
	function watch.selected()
		local props = watch.props
		return not watch.dead and props ~= nil and props.isActive == true
			and props.getCurrentParams()[MARK] ~= nil and engine.menuOpen() == true
	end

	function watch.release()
		held = nil
		if watch.props then bind(false) end
	end

	local function judge(site, mode)
		held = {site = site, mode = mode}
		local subject = engine.industry(site.industry)
		if not subject or trackState.modeOf(subject.params) == mode then return show(nil) end
		local allowed, messages = access.check(engine, subject, trackState.with(subject.params, mode))
		if allowed then
			show(resultDialog.say(mode == "electric" and "OCT_GUARD_ELECTRIC" or "OCT_GUARD_NORMAL", engine.translate), true)
		else
			show(resultDialog.text("rejected", mode, messages, engine.translate), false)
		end
	end

	local function look()
		if not watch.selected() then
			-- 離れている間に産業が変わるので、次は一覧から作り直す。
			sites = nil
			return watch.release()
		end
		if not sites or watch.looks % RESCAN == 0 then sites = guard.scan(engine) end
		watch.looks = watch.looks + 1
		local site = guard.find(engine, sites, engine.cursor())
		if not site then return watch.release() end
		local mode = guard.modeOf(watch.props.getCurrentParams())
		if not held or held.site.industry ~= site.industry or held.mode ~= mode or held.site.mode ~= site.mode then
			judge(site, mode)
		end
		bind(true)
	end

	-- 見られないときは、バニラのツールに戻してから知らせる。
	function watch.look()
		if watch.dead or not watch.props then return end
		local ok, problem = pcall(look)
		if ok then return end
		pcall(watch.release)
		-- 0.1 秒ごとに同じログを出さない。
		if watch.complained then return end
		watch.complained = true
		error(problem, 0)
	end

	-- クリック。送る前の評価は access.set がもう一度行う。
	function watch.click()
		-- 最後に見てから動いていることがあるので、いまの場所で見直す。
		watch.look()
		if watch.dead or not held then return end
		local industry, mode = held.site.industry, held.mode
		local curves, transf = access.trackLines(engine, industry)
		access.set(engine, industry, mode, {quiet = true, done = function(result)
			sites = nil
			if result.outcome == "electrified" or result.outcome == "unelectrified" then
				effects.sound()
				effects.dust(curves, transf)
			end
			section.join(function() section.refresh(industry) end)
			if watch.dead then return end
			local text = result.outcome == "rejected" or result.outcome == "failed"
			show(text and resultDialog.text(result.outcome, mode, result.messages, engine.translate) or nil, false)
		end})
	end

	return watch
end

-- 指している間だけツールの代わりに描く action。
local function actionOf(watch)
	return function()
		local tooltip = react.useState(watch.tooltip)
		react.onMount(function()
			watch.onTooltip = function(value)
				if not tooltip:hasExpired() then tooltip:set(value) end
			end
		end)
		react.onUnmount(function() watch.onTooltip = nil end)
		return builtin.ActionDescriptor{
			tool = "construction-menu-perks",
			onBack = function() watch.props.abort() end,
			children = {
				builtin.Selector{
					onSelect = function()
						section.join(watch.click)
						return true
					end,
					filter = function() return true end,
				},
				builtin.ActionTooltip(tooltip:old()),
			},
			terrainCirclePolicy = "Never",
		}
	end
end

function M.recipe(params)
	local guarded = react.useState(false)
	local holder = react.useRef(nil)
	local watch = holder:get()
	if not watch then
		local engine = M.newEngine({join = section.join, windows = function() return nil end})
		watch = M.newWatch(engine, function(on)
			if not guarded:hasExpired() then guarded:set(on) end
		end)
		watch.action = actionOf(watch)
		holder:set(watch)
	end
	watch.props = params
	react.onStepTimer(function()
		section.join(watch.look)
	end, LOOK_SECONDS)
	-- 項目が消えたあとは、ゲームの口を呼ばない。
	react.onUnmount(function() watch.dead = true end)

	-- 指していない間は、入力をすべてバニラのツールに任せる。
	if params.isActive and guarded:old() then
		react.setForceFocusable(true)
		react.setRestrictMouseFocus(true)
		react.useInputAction("IA_APPLY", react.iaHandler(function()
			-- 選択が外れてから次の見回りまでの間に来たキーは、受け取らない。
			local ok, selected = pcall(watch.selected)
			if not (ok and selected) then return false end
			section.join(watch.click)
			return true
		end))
	end
end

-- 定義どうしの比較で同じと見られるように、関数は 1 つだけにする。
-- この答えのパラメータは、画面には出ず、値の表にだけ残る（バニラの消しゴムの設定と同じ形）。
local function valueOnly() return "InputActionOnly" end

-- 元の一覧は、ほかの定義と共有かもしれないので、写しに足す。
local function withMark(params)
	local out = {}
	for i, param in ipairs(params) do out[i] = param end
	out[#out + 1] = {
		key = MARK, name = "", values = {"1"}, defaultIndex = 1,
		uiType = api.type["enum"].ScriptParamType.Button, yearFrom = 0, yearTo = 0,
		checkEnabledFn = valueOnly,
	}
	return out
end

-- ツールの定義に守りを付ける。付けたら true。
function M.install()
	local ok, tool = pcall(ug_require, TOOL)
	if not ok or type(tool) ~= "table" or type(tool.getDefinition) ~= "function" or tool[FLAG] then return false end
	local recipe = react.RegisterRecipe("OneClickTramGuard", M.recipe)
	local vanilla = tool.getDefinition
	tool.getDefinition = function(...)
		local definition = vanilla(...)
		-- ほかの MOD が先に付けた動きは、上書きしない。
		if type(definition) == "table" and definition.customAction == nil and type(definition.params) == "table" then
			definition.params = withMark(definition.params)
			definition.customAction = {recipe = recipe}
		end
		return definition
	end
	tool[FLAG] = true
	return true
end

return M
