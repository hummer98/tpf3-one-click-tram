-- 産業の update スクリプトに、線路を付ける段を後ろから継ぎ足す。
-- 線路の作り方（tracks）とログの口（say）は外から受ける。ゲームの口が無くても単体テストできるように。
local M = {}

local OWN = "hummer_one_click_tram::"

local Hook = {}
Hook.__index = Hook

-- tracks は {modeOf(params), keyOf(name), apply(result, mode, key)}。
function M.new(tracks, say)
	return setmetatable({
		tracks = tracks, say = say,
		-- 継ぎ足した関数 → その台帳。関数が捨てられたら、行も消える。
		made = setmetatable({}, {__mode = "k"}),
		-- 名前 → 台帳。読み直しで関数が新しくなっても、失敗を知らせたことを覚えておく。
		files = {},
	}, Hook)
end

function Hook:file(name)
	local file = self.files[name]
	if not file then
		file = {name = name, key = self.tracks.keyOf(name), told = false}
		self.files[name] = file
	end
	return file
end

-- 自分のスクリプトと、同じ表がもう一度 modifier を通ったときの、継ぎ足し済みの関数は対象にしない。
function Hook:wants(name, script)
	if name:sub(1, #OWN) == OWN or type(script) ~= "table" then return false end
	return type(script.updateFn) == "function" and self.made[script.updateFn] == nil
end

function Hook:lay(file, result, params)
	local mode = self.tracks.modeOf(params)
	if mode == "none" then return end
	local ok, problem = pcall(self.tracks.apply, result, mode, file.key)
	-- 建て直しのたびに通るので、知らせるのは 1 つのスクリプトにつき 1 回だけ。
	if ok or file.told then return end
	file.told = true
	self.say("One-Click Tram Tracks: no tracks for " .. file.name .. ": " .. tostring(problem))
end

function Hook:extend(file, update)
	-- 元の update のエラーは止めない。隠すと、産業の側の不具合に見えなくなる。
	local function extended(captureParams, params, ...)
		local result = update(captureParams, params, ...)
		self:lay(file, result, params)
		return result
	end
	self.made[extended] = file
	return extended
end

-- loadScript の modifier の本体。
function Hook:load(fileName, script)
	local name = tostring(fileName)
	if self:wants(name, script) then script.updateFn = self:extend(self:file(name), script.updateFn) end
	return script
end

return M
