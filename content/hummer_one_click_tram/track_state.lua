-- 産業の params に残す、ただ 1 つの値 octTrack の読み書き。
local M = {}

M.KEY = "octTrack"
M.MODES = {"none", "normal", "electric"}

local VALUE = {none = 0, normal = 1, electric = 2}

function M.modeOf(params)
	local value = type(params) == "table" and params[M.KEY] or 0
	if value == 1 then return "normal" end
	if value == 2 then return "electric" end
	return "none"
end

function M.indexOf(mode)
	return VALUE[mode] and VALUE[mode] + 1
end

function M.modeAt(index)
	return M.MODES[index]
end

-- 元の params は、エンジンが持つ表のことがあるので、中の表まで写す。同じ表は同じ写しに（循環でも止まる）。
local function clone(value, copies)
	if type(value) ~= "table" then return value end
	local made = copies[value]
	if not made then
		made = {}
		copies[value] = made
		for key, item in pairs(value) do made[clone(key, copies)] = clone(item, copies) end
	end
	return made
end

function M.with(params, mode)
	if not VALUE[mode] then return nil end
	local out = clone(type(params) == "table" and params or {}, {})
	out[M.KEY] = VALUE[mode]
	return out
end

-- 評価だけに使う params。置き直しの印が無いと、一度も置き直していない産業は、ぶつかる物が無くても
-- 「建設できません」になる【計測、build 40464】。
function M.forCheck(params)
	local out = clone(type(params) == "table" and params or {}, {})
	out.upgrade = true
	return out
end

return M
