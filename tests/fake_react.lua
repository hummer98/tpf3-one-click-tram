-- 産業ウィンドウの描画の代わり。描いている間（drawing）にゲームの口を呼ぶと分かるようにする。
local H = require("harness")
local F = {}

function F.new()
	local game = {drawing = false, joins = {}, events = {}, unmounts = {}, slots = {}, steps = {}}
	local cursor, slots = 0, nil

	local function slot(initial, isState)
		cursor = cursor + 1
		local found = slots[cursor]
		if not found then
			local value = initial
			found = {
				set = function(_, new) value = new end,
				hasExpired = function() return game.closed == true end,
			}
			-- 本物と同じく、state は old だけ、ref は get だけを持つ。
			found[isState and "old" or "get"] = function() return value end
			slots[cursor] = found
		end
		return found
	end

	game.react = {
		useState = function(initial) return slot(initial, true) end,
		useRef = function(initial) return slot(initial, false) end,
		enqueueJoin = function(run) game.joins[#game.joins + 1] = run end,
		onEvent = function(name, run) game.events[name] = run end,
		onMount = function(run) game.mounts = run end,
		onUnmount = function(run) game.unmounts = {run} end,
		onStepTimer = function(run) game.steps = {run} end,
		setForceFocusable = function(on) game.focus = on end,
		setRestrictMouseFocus = function() end,
		iaHandler = function(run) return run end,
		useInputAction = function(name, run) game.inputs[name] = run end,
		RegisterPluginRecipe = function(_, name, recipe) return {name = name, recipe = recipe} end,
		RegisterRecipe = function(name, recipe) return setmetatable({name = name}, {__call = function(_, ...) return recipe(...) end}) end,
	}
	game.builtin = setmetatable({type = {Orientation = {Vertical = 1}}}, {__index = function(_, name)
		return function(param) return {kind = name, param = param} end
	end})

	function game.draw(recipe, params)
		-- 部品ごとに、自分の state を持つ。
		game.slots[recipe] = game.slots[recipe] or {}
		cursor, slots, game.drawing = 0, game.slots[recipe], true
		game.focus, game.inputs = nil, {}
		local ok, tree = pcall(recipe, params)
		game.drawing = false
		if not ok then error(tree, 0) end
		return tree
	end
	function game.settle()
		while #game.joins > 0 do
			local list = game.joins
			game.joins = {}
			for _, run in ipairs(list) do run() end
		end
	end

	H.fakes["::/gui/main/react.lua"] = game.react
	H.fakes["::/gui/main/builtin.lua"] = game.builtin
	H.fakes["::/gui/main/content_card.tl"] = {ContentCard = function(param) return {kind = "ContentCard", param = param} end}
	return game
end

-- 建設メニューの代わり。本物（construction.tl）と同じく、
-- isActive は、マウスで操作していれば、選ばれていない項目でも true。
-- 地図に伝わる action は、選ばれている定義の分だけ。登録が無ければバニラの action（ここでは nil）。
-- getCurrentParams は、選ばれている定義の値だけを返す。メニューを閉じても、選択は残る。
function F.menu(definitions, values)
	local menu = {open = true, map = {}, binds = {}, values = values, broken = {}}

	function menu.select(name)
		menu.selected = name
		local bound = name and menu.map[definitions[name]]
		menu.action = bound and bound[1] or nil
	end
	function menu.currentParams()
		if menu.broken.params then error("no params") end
		local out = {}
		for _, param in ipairs(menu.selected and definitions[menu.selected].params or {}) do
			local shown = param.checkEnabledFn and param.checkEnabledFn(menu.values)
			if shown ~= "Hidden" then out[param.key] = menu.values[param.key] or param.defaultIndex end
		end
		return out
	end
	-- 項目 name の recipe に渡る params。
	function menu.paramsOf(name)
		return {
			isActive = menu.isActive ~= false, definition = definitions[name],
			abort = function() menu.aborted = true end,
			getCurrentParams = menu.currentParams,
			setActionFn = function(fn, key)
				if menu.broken.bind then error("no list") end
				H.same(key, "octGuard")
				menu.binds[#menu.binds + 1] = fn and "guard" or "vanilla"
				menu.map[definitions[name]] = fn and {fn, key} or nil
				if menu.selected == name then menu.select(name) end
			end,
		}
	end
	return menu
end

-- update スクリプトの名前を決めていない産業に使う名前。表に無い。
local SCRIPT = "::/industries/x/y.script"

-- build(params) を、name という名前で読み込まれた update スクリプトとして、本物のフックに通す。
function F.hooked(name, build)
	local transform = H.use("transform")
	local hook = H.use("script_hook").new({
		modeOf = H.use("track_state").modeOf, keyOf = transform.keyOf, apply = transform.apply,
	}, function(text) error(text) end)
	local script = hook:load(name, {updateFn = function(_, params) return build(params) end})
	return function(params) return script.updateFn({}, params) end
end

-- engine の代わり。industries[id] = {params, build(params), fileName, script, x, y, entrances}。params と build のほかは省ける。
function F.engine(industries, options)
	options = options or {}
	local engine = {sent = {}, dialogs = {}, saves = 0, calls = 0, answers = {}, checked = {}, closed = 0}
	local function touch()
		engine.calls = engine.calls + 1
		if options.game and options.game.drawing then error("the engine was called while drawing") end
	end
	function engine.industry(id)
		touch()
		local one = industries[id]
		if not one then return nil end
		return {id = id + 1000, fileName = one.fileName or "x.con", script = one.script or SCRIPT, params = one.params, captureParams = {}}
	end
	function engine.update(subject, params)
		touch()
		-- 本物のゲームの update は、フックで包まれている。種類が none でなければ、敷設済みの結果が返る。
		local one = industries[subject.id - 1000]
		return F.hooked(one.script or SCRIPT, one.build)(params)
	end
	function engine.evaluate(_, params)
		touch()
		engine.checked[#engine.checked + 1] = params
		if type(engine.check) == "function" then return engine.check(params) end
		return engine.check
	end
	function engine.replace(subject, params, answer)
		touch()
		if engine.replaceFails then error("no proposal") end
		engine.sent[#engine.sent + 1] = {id = subject.id - 1000, params = params}
		engine.answers[#engine.answers + 1] = function(success, reasons)
			if success then industries[subject.id - 1000].params = params end
			answer(success, reasons or {})
		end
	end
	function engine.industries()
		touch()
		local out = {}
		for id, one in pairs(industries) do out[#out + 1] = {industry = id, x = one.x, y = one.y, params = one.params} end
		return out
	end
	function engine.entrances(id)
		touch()
		engine.read = (engine.read or 0) + 1
		if type(industries[id].entrances) == "function" then return industries[id].entrances() end
		return industries[id].entrances
	end
	function engine.cursor() touch(); return engine.at end
	-- 選ばれているかを見るだけの安い口なので、calls には数えない。
	function engine.menuOpen()
		if options.game and options.game.drawing then error("the engine was called while drawing") end
		return not options.menu or options.menu.open
	end
	engine.translate = function(key) return key end
	function engine.showDialog(title, text, ok) touch(); engine.dialogs[#engine.dialogs + 1] = {title, text, ok} end
	function engine.closeDialog() touch(); engine.closed = engine.closed + 1 end
	function engine.save(record) touch(); engine.saves, engine.saved = engine.saves + 1, record end
	return engine
end

return F
