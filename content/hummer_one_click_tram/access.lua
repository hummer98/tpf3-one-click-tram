-- 産業 1 つの線路を切り替える判断と、その結果の記録。ゲームの口は engine（game_engine.lua）だけを通す。
local P = "hummer_one_click_tram::/hummer_one_click_tram/"
local geometry = ug_require(P .. "geometry.lua")
local lanes = ug_require(P .. "lanes.lua")
local rails = ug_require(P .. "rails.lua")
local poles = ug_require(P .. "poles.lua")
local transform = ug_require(P .. "transform.lua")
local trackState = ug_require(P .. "track_state.lua")
local resultDialog = ug_require(P .. "result_dialog.lua")

local M = {}

-- mod.json の revision と同じ。読む口が、どの版の記録かを見分ける。
M.VERSION = 101

local waiting, drawn, lastResult, complained = {}, {}, nil, {}

-- その種類で update をもう一度回した結果。
local function resultFor(engine, subject, mode)
	local params = trackState.with(subject.params, mode)
	-- 畑などの update は、ふだんエンジンが渡す state.groups を読む。
	params.state = type(params.state) == "table" and params.state or {}
	params.state.groups = params.state.groups or {}
	local ran, result = pcall(engine.update, subject, params)
	if ran and type(result) == "table" then return result end
	if not complained[subject.id] then
		complained[subject.id] = true
		debugPrint("One-Click Tram Tracks: update of " .. tostring(subject.fileName) .. " failed: " .. tostring(result))
	end
	return nil, "update failed"
end

-- 線路の無い状態での update の結果。包んだ update（mod.script.lua）が線路を付けないので、
-- 敷設の前でも後でも同じ経路になる。
local function bareResult(engine, industry)
	local found, subject = pcall(engine.industry, industry)
	if not found or not subject then return nil, "not an industry" end
	local result, why = resultFor(engine, subject, "none")
	if not result then return nil, why end
	return subject, result
end

local function subjectOf(engine, industry)
	local subject, result = bareResult(engine, industry)
	if not subject then return nil, result end
	local ok, found = pcall(transform.survey, result)
	if not ok or #found.routes == 0 then return nil, "no routes" end
	return subject, result, #found.routes
end

function M.status(engine, industry)
	local subject, result, routes = subjectOf(engine, industry)
	if not subject then return {industry = industry, supported = false, routes = 0, mode = "none", why = result} end
	return {
		industry = industry, supported = true, routes = routes,
		mode = trackState.modeOf(subject.params), busy = waiting[subject.id] == true,
	}
end

-- 敷設の結果に入っているレールの枚数と、電柱の足もと（産業の座標）。
local function laidIn(result)
	local count, feet = 0, {}
	lanes.eachPart(result.subconstructions, function(part, matrix)
		for _, model in ipairs(type(part.models) == "table" and part.models or {}) do
			local id = type(model) == "table" and model.id
			if id == rails.RAIL then count = count + 1 end
			local own = id == poles.MODEL and geometry.matrix(model.transf)
			if own then feet[#feet + 1] = geometry.point(geometry.multiply(matrix, own), {0, 0, 0}) end
		end
	end)
	return count, feet
end

-- 部品の座標に直して入れた電柱を、産業の座標に戻して読むので、小数の誤差が出る。
local SAME_PLACE = 0.005

local function isRow(row, feet)
	if type(row) ~= "table" or type(row.poles) ~= "table" or #row.poles ~= #feet then return false end
	for i, foot in ipairs(feet) do
		for axis = 1, 3 do
			if not (math.abs(foot[axis] - row.poles[i][axis]) <= SAME_PLACE) then return false end
		end
	end
	return true
end

local function rowOf(feet)
	for key, row in pairs(transform.readPoleTable()) do
		if isRow(row, feet) then return key end
	end
end

-- 表の行が使われていない理由。update のスクリプトはほかの MOD が包んで名前が替わるので、建物の名前で引く。
local function whyNoRow(subject, found, allLanes)
	local fits, why = poles.matches(transform.readPoleTable()[transform.keyOf(subject.fileName) or false], found, allLanes)
	return fits and "row not used" or why
end

-- 読む口だけが使う: いまの種類で付いているもの。敷設の計算をここでやり直すと、敷設の側が
-- 違うことをしていても気づけないので、update の結果に入っているものを読む。
function M.measure(engine, industry)
	local status = M.status(engine, industry)
	status.busy = nil
	if status.mode == "none" then return status end
	local subject, bare = subjectOf(engine, industry)
	if not subject then return status end
	local result, problem = resultFor(engine, subject, status.mode)
	if not result then
		status.why = problem
		return status
	end
	local count, feet = laidIn(result)
	status.rails = count
	status.poles = {count = #feet, list = feet}
	if status.mode ~= "electric" then return status end

	local found, allLanes = transform.survey(bare)
	local row = #feet > 0 and rowOf(feet) or nil
	status.poles.source = row and "table" or #feet > 0 and "fallback" or "none"
	status.poles.row = row
	if not row then status.poles.why = whyNoRow(subject, found, allLanes) end
	status.poles.minToLane, status.poles.minToPole = poles.clearances(feet, allLanes)
	return status
end

-- 経路の車線の曲線（産業座標）と、産業の transf。土煙を出す場所。
function M.trackLines(engine, industry)
	local subject, result = bareResult(engine, industry)
	if not subject then return {} end
	local curves = {}
	local ok, found = pcall(transform.survey, result)
	for _, lane in ipairs(ok and found.lanes or {}) do
		for _, curve in ipairs(lane.world) do curves[#curves + 1] = curve end
	end
	return curves, subject.transf
end

-- エンジンの評価を読む。評価できなかったときは送り、エンジンに決めさせる。
-- 額では断らない: 置き直しは請求されない【計測、build 40464】。
function M.decide(check)
	if type(check) ~= "table" then return true, {} end
	local messages = check.messages or {}
	return check.critical ~= true and #messages == 0, messages, tonumber(check.cost)
end

-- 送れるか、理由、見積もり。
function M.check(engine, subject, params)
	local ok, check = pcall(engine.evaluate, subject, trackState.forCheck(params))
	return M.decide(ok and check or nil)
end

function M.outcomeOf(before, after)
	if before == after then return "noop" end
	if after == "none" then return "removed" end
	if before == "none" then return "built" end
	return after == "electric" and "electrified" or "unelectrified"
end

-- GUI の保存データに書く形。セーブに残るので、結果待ちの印は入れない（読み直すと消す人がいない）。
function M.snapshot()
	return {version = M.VERSION, lastResult = lastResult, drawn = drawn}
end

function M.noteDrawn(engine, industry)
	local key = tostring(industry)
	drawn[key] = (drawn[key] or 0) + 1
	pcall(engine.save, M.snapshot())
end

local function settle(engine, result, options)
	if not options.quiet then
		result.dialogText = resultDialog.text(result.outcome, result.requested, result.messages, engine.translate)
	end
	lastResult = result
	pcall(engine.save, M.snapshot())
	if result.dialogText then
		pcall(engine.showDialog, resultDialog.say("OCT_SECTION", engine.translate), result.dialogText,
			resultDialog.say("OCT_OK", engine.translate))
	end
	if options.done then options.done(result) end
end

-- 切り替えを 1 回。options.quiet = ダイアログなし、options.done(result) は結果が決まったときに 1 回。
-- 受け付けなかったときは nil と理由（done は呼ばない）。
function M.set(engine, industry, mode, options)
	options = options or {}
	if not trackState.indexOf(mode) then return nil, "bad mode" end
	local subject, why = subjectOf(engine, industry)
	if not subject then return nil, why end
	if waiting[subject.id] then return nil, "busy" end

	local success = M.outcomeOf(trackState.modeOf(subject.params), mode)
	local result = {industry = industry, requested = mode, messages = {}}
	local function finish(outcome, messages)
		waiting[subject.id] = nil
		result.outcome, result.messages = outcome, messages or result.messages
		settle(engine, result, options)
		return true
	end
	if success == "noop" then return finish("noop") end

	local params = trackState.with(subject.params, mode)
	local allowed, messages, cost = M.check(engine, subject, params)
	result.cost = cost
	if not allowed then return finish("rejected", messages) end

	waiting[subject.id] = true
	local answered = false
	local sent, problem = pcall(engine.replace, subject, params, function(built, reasons)
		if answered then return end
		answered = true
		finish(built and success or "failed", not built and reasons or nil)
	end)
	if not sent and not answered then
		answered = true
		debugPrint("One-Click Tram Tracks: replace failed: " .. tostring(problem))
		finish("failed")
	end
	return true
end

return M
