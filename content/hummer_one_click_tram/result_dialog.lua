-- 結果のダイアログの文。額は書かない（置き直しは請求されない【計測、build 40464】）。
local M = {}

-- 訳が無いときの英語。文の正は strings.json で、同じであることをテストで見る。
M.ENGLISH = {
	OCT_SECTION = "Tram access",
	OCT_OK = "OK",
	OCT_MODE_NONE = "None",
	OCT_MODE_NORMAL = "Non-electrified",
	OCT_MODE_ELECTRIC = "Electrified",
	OCT_DONE_BUILT = "Tram tracks built.",
	OCT_DONE_ELECTRIFIED = "Tram tracks electrified.",
	OCT_DONE_UNELECTRIFIED = "Catenaries removed.",
	OCT_DONE_REMOVED = "Tram tracks removed.",
	OCT_REFUSED_BUILD = "Tram tracks cannot be built or changed. %s",
	OCT_REFUSED_REMOVE = "Tram tracks could not be removed. %s",
	OCT_GUARD_ELECTRIC = "Electrify all tram tracks in this industry",
	OCT_GUARD_NORMAL = "Remove all catenaries in this industry",
}

-- `_` は、訳が無いとキーをそのまま返す。
function M.say(key, translate)
	local ok, text = pcall(translate or _, key)
	if ok and type(text) == "string" and text ~= "" and text ~= key then return text end
	return M.ENGLISH[key]
end

-- 出すものが無い結果（noop）は nil。
function M.text(outcome, requested, messages, translate)
	if outcome == "rejected" or outcome == "failed" then
		local reasons = {}
		for i, message in ipairs(messages or {}) do reasons[i] = tostring(message) end
		local key = requested == "none" and "OCT_REFUSED_REMOVE" or "OCT_REFUSED_BUILD"
		-- 理由の文の % を、置き換えの記号と取り違えないように関数で渡す。
		local text = M.say(key, translate):gsub("%%s", function() return table.concat(reasons, " ") end)
		return (text:gsub("%s+$", ""))
	end
	local key = "OCT_DONE_" .. tostring(outcome):upper()
	return M.ENGLISH[key] and M.say(key, translate)
end

return M
