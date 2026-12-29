-- 読むだけの口。ゲームを変えない。
--   tf3ctl mod hummer_one_click_tram state '{"industry": <id>}' --read-only
-- 産業ウィンドウとは別の Lua の状態で動くので、最後の結果と、セクションを描いた回数は、
-- セクションが GUI の保存データに書いた写しから読む。ほかは、産業の update を
-- その場でもう一度回して読む。
local P = "hummer_one_click_tram::/hummer_one_click_tram/"
local access = ug_require(P .. "access.lua")
local gameEngine = ug_require(P .. "game_engine.lua")

-- 保存データは userdata のことも、壊れていることもある。書いた形より深い所は要らない。
local function plain(value, depth)
	local kind = type(value)
	if kind == "string" or kind == "number" or kind == "boolean" then return value end
	if kind ~= "table" or depth == 0 then return nil end
	local out = {}
	for key, item in pairs(value) do out[key] = plain(item, depth - 1) end
	return out
end

local function saved()
	local ok, record = pcall(function() return plain(api.gui.game.getGuiSaveData(gameEngine.SAVE_KEY), 6) end)
	-- 別の版の記録は、欄の意味が違うかもしれない。
	if ok and type(record) == "table" and record.version == access.VERSION then return record end
	return {}
end

local function state(args, ctx)
	local record = saved()
	local out = {}
	if type(args) == "table" and args.industry ~= nil then
		local industry = tonumber(args.industry)
		if not industry then return nil, "industry must be an entity id" end
		out = access.measure(gameEngine.new({}), industry)
		out.section = {drawn = type(record.drawn) == "table" and record.drawn[tostring(industry)] or 0}
	end
	out.version = access.VERSION
	out.lastResult = record.lastResult
	-- 空の一覧が {} でなく [] で出るように。
	local array = type(ctx) == "table" and ctx.array or function(list) return list end
	if out.poles then out.poles.list = array(out.poles.list) end
	if type(out.lastResult) == "table" and out.lastResult.messages then
		out.lastResult.messages = array(out.lastResult.messages)
	end
	return out
end

return {
	api = 1,
	commands = {
		state = {
			tag = "reads", run = state,
			description = "{industry}: supported, routes, mode, rails, poles, section, lastResult. Without industry: version and lastResult",
		},
	},
}
