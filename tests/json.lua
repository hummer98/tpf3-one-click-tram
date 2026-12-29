-- strings.json と mod.json を読むだけの、小さい JSON の読み手。
local J = {}

local ESCAPES = {n = "\n", t = "\t", r = "\r", b = "\b", f = "\f"}

function J.decode(text)
	local at = 1
	local value

	local function skip() at = text:find("[^ \t\r\n]", at) or #text + 1 end
	local function take(char)
		skip()
		if text:sub(at, at) ~= char then return false end
		at = at + 1
		return true
	end
	local function need(char)
		if not take(char) then error("expected " .. char .. " at " .. at) end
	end
	local function str()
		need('"')
		local out = {}
		while true do
			local stop = assert(text:find('["\\]', at), "open string")
			out[#out + 1] = text:sub(at, stop - 1)
			at = stop + 1
			if text:sub(stop, stop) == '"' then return table.concat(out) end
			local char = text:sub(at, at)
			if char == "u" then error("\\u is not used here") end
			out[#out + 1] = ESCAPES[char] or char
			at = at + 1
		end
	end
	function value()
		skip()
		local char = text:sub(at, at)
		if char == '"' then return str() end
		if take("{") then
			local out = {}
			if take("}") then return out end
			repeat
				skip()
				local key = str()
				if out[key] ~= nil then error("twice: " .. key) end
				need(":")
				out[key] = value()
			until not take(",")
			need("}")
			return out
		end
		if take("[") then
			local out = {}
			if take("]") then return out end
			repeat out[#out + 1] = value() until not take(",")
			need("]")
			return out
		end
		local word = text:match("^[%w%.%-+]+", at) or error("unexpected character at " .. at)
		at = at + #word
		if word == "null" then return J.null end
		if word == "true" or word == "false" then return word == "true" end
		return tonumber(word) or error("bad word " .. word)
	end

	local out = value()
	skip()
	if at <= #text then error("text after the end at " .. at) end
	return out
end

J.null = {}

return J
