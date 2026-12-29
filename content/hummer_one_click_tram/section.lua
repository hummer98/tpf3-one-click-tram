-- 産業ウィンドウのセクション「トラム乗り入れ」。描くだけの関数で、エンジンは join と callback から呼ぶ。
local react = ug_require("::/gui/main/react.lua")
local builtin = ug_require("::/gui/main/builtin.lua")
local contentCard = ug_require("::/gui/main/content_card.tl")
local P = "hummer_one_click_tram::/hummer_one_click_tram/"
local access = ug_require(P .. "access.lua")
local gameEngine = ug_require(P .. "game_engine.lua")
local trackState = ug_require(P .. "track_state.lua")
local say = ug_require(P .. "result_dialog.lua").say

local M = {newEngine = gameEngine.new}

local LABELS = {"OCT_MODE_NONE", "OCT_MODE_NORMAL", "OCT_MODE_ELECTRIC"}

-- ゲームは、積んだ関数を包まずに呼ぶ（gui/main/react.lua）。失敗をここで止める。
local function join(run)
	react.enqueueJoin(function()
		local ok, problem = pcall(run)
		if not ok then debugPrint("One-Click Tram Tracks: " .. tostring(problem)) end
	end, "OneClickTram")
end
M.join = join

-- 開いているセクション → その描き直し。同じ産業のウィンドウが 2 つあっても、両方に結果が届く。
local open = setmetatable({}, {__mode = "k"})

local function refresh(industry)
	local list = {}
	for _, one in pairs(open) do
		if one.industry == industry then list[#list + 1] = one.refresh end
	end
	for _, run in ipairs(list) do run() end
end
M.refresh = refresh

local function column(children)
	return builtin.BoxLayout{
		meta = {class = "box-plugin-vertical-space"},
		orientation = builtin.type.Orientation.Vertical,
		children = children,
	}
end

function M.recipe(first, second)
	-- 拡張点によって、params の前に ref の情報が付く。
	local params = type(first) == "table" and first.is_react_ref_info and second or first
	local industry = params.entityId
	local status = react.useState(nil)
	local pending = react.useState(false)
	local asked = react.useRef(nil)
	local token = react.useRef(nil)

	local engine = M.newEngine({
		join = join,
		windows = function() return params.gameCtx.windowContainer:get():getApi() end,
	})

	-- 結果は、ウィンドウを閉じたあとに届くことがある。
	local function reread()
		if status:hasExpired() then return end
		local fresh = access.status(engine, industry)
		status:set(fresh)
		pending:set(false)
		return fresh
	end

	local function choose(mode, quiet)
		pending:set(true)
		local taken, why = access.set(engine, industry, mode, {
			quiet = quiet,
			done = function() join(function() refresh(industry) end) end,
		})
		-- "busy" のときは、先の切り替えの結果が届いたときに戻る。
		if not taken and why ~= "busy" then pending:set(false) end
	end

	-- 引けるかどうかは、開いたとき（と、別の産業に替わったとき）に 1 回だけ調べる。
	if asked:get() ~= industry then
		asked:set(industry)
		join(function()
			local fresh = reread()
			if fresh and fresh.supported then access.noteDrawn(engine, industry) end
		end)
	end
	local key = token:get()
	if not key then
		key = {}
		token:set(key)
	end
	open[key] = {industry = industry, refresh = reread}
	react.onUnmount(function() open[key] = nil end)

	-- 試験用。押したときと同じ choose を通す。
	react.onEvent("oct.set", function(_, event)
		if type(event) == "table" and tonumber(event.industry) == industry then
			join(function() choose(event.mode, event.quiet == true) end)
		end
	end)
	react.onEvent("oct.close", function() join(engine.closeDialog) end)

	local now = status:old()
	if not now or now.industry ~= industry or not now.supported then return column({}) end

	local enabled = not (pending:old() or now.busy)
	local buttons = {}
	for i, label in ipairs(LABELS) do
		buttons[i] = {
			meta = {enabled = enabled},
			content = builtin.TextView{meta = {class = "font-scale-body"}, text = say(label)},
		}
	end
	return column({contentCard.ContentCard{
		title = say("OCT_SECTION"),
		initialCalloutTextPermanent = "",
		extraChildrenPermanent = {builtin.ToggleButtonGroup{
			meta = {enabled = enabled},
			buttons = buttons,
			selected = trackState.indexOf(now.mode),
			onValueChange = function(index) choose(trackState.modeAt(index)) end,
		}},
		hasPermanentFocusables = true,
		gameCtx = params.gameCtx,
		showOnRightSide = params.showCalloutOnRightSide,
	}})
end

return M
