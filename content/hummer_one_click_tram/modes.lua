-- 車線と積み降ろし場所に付ける、トラムの通行。
local M = {}

local ADDED = {normal = {"TRAM"}, electric = {"TRAM", "ELECTRIC_TRAM"}}

-- 新しい表を返す。バニラは、同じ一覧の表を車線と積み降ろし場所で使い回すので、書き換えると、
-- 経路でない車線やほかの産業にまで付く。
function M.with(modes, mode)
	local out, has = {}, {}
	for i, name in ipairs(modes) do
		out[i] = name
		has[name] = true
	end
	for _, name in ipairs(ADDED[mode] or {}) do
		if not has[name] then out[#out + 1] = name end
	end
	return out
end

return M
