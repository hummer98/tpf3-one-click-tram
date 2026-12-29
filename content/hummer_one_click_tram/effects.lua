-- 入口のツールで置き直したときの音と土煙。バニラのツールは敷設で両方を出すが、置き直しでは出ないため。
-- 飾りなので、口が無い・形が違うときは黙って何もしない。
local P = "hummer_one_click_tram::/hummer_one_click_tram/"
local geometry = ug_require(P .. "geometry.lua")

local M = {SPACING = 8}

local SOUND = "::/gui/construction/sound/tool_tram_track.builder_audio"
local HALF, HEIGHT = 2, 1

function M.sound()
	return (pcall(function()
		local rep = api.res.builderAudioSetRep
		local set = rep.get(rep.find(SOUND))
		local names = {}
		for i = 1, #set.build do
			local clip = set.build[i]
			names[i] = type(clip) == "string" and clip or clip.name
		end
		if #names > 0 then api.gui.sound.playRandomSoundEffect(names) end
	end))
end

-- 産業座標の曲線の列から、土煙を出す点。
function M.points(curves)
	local out = {}
	for _, curve in ipairs(type(curves) == "table" and curves or {}) do
		local n = math.max(1, math.ceil(geometry.curveLength(curve) / M.SPACING))
		for i = 1, n do out[#out + 1] = geometry.at(curve, (i - 0.5) / n) end
	end
	return out
end

function M.dust(curves, transf)
	return (pcall(function()
		local Vec3f = api.type.Vec3f
		local spawn = api.gui.rendering.spawnDust
		for _, p in ipairs(M.points(curves)) do
			local at = transf:transformPosition(Vec3f.new(p[1], p[2], p[3]))
			spawn(Vec3f.new(at.x - HALF, at.y - HALF, at.z), Vec3f.new(at.x + HALF, at.y + HALF, at.z + HEIGHT), api.type.Mat4f.new())
		end
	end))
end

return M
