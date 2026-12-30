-- ゲームの代わり: ug_require・debugPrint と、テストの数え上げ。
local H = {root = "..", logs = {}, fakes = {}, passed = 0, failed = 0, skipped = 0}

-- strings.json にある言語の全部。言語を増やすときは、ここだけを直す。
H.LANGUAGES = {"en", "ja", "de", "es", "fr", "it", "ko", "nl", "pl", "pt_BR", "ru", "zh_CN", "zh_TW"}

local OWN = "hummer_one_click_tram::/"
local loaded = {}
H.MISSING = {}

function debugPrint(text) H.logs[#H.logs + 1] = tostring(text) end

function ug_require(path)
	if H.fakes[path] == H.MISSING then error("no such module: " .. path) end
	if H.fakes[path] ~= nil then return H.fakes[path] end
	if loaded[path] then return loaded[path] end
	if path:sub(1, #OWN) == OWN then
		local chunk, problem = loadfile(H.root .. "/content/" .. path:sub(#OWN + 1))
		if not chunk then error(problem) end
		loaded[path] = chunk()
		return loaded[path]
	end
	error("no such module: " .. path)
end

function H.use(name)
	return ug_require(OWN .. "hummer_one_click_tram/" .. name .. ".lua")
end

-- 新しい状態で読み直す（名前を省くと全部）。
function H.reload()
	loaded = {}
end

function H.readFile(name)
	local file = io.open(H.root .. "/" .. name, "rb")
	if not file then return nil end
	local text = file:read("*a")
	file:close()
	return text
end

-- リソースのファイル（data() を返すもの）を読む。
function H.resource(name, env)
	local chunk = assert(loadfile(H.root .. "/content/" .. name))
	local scope = setmetatable(env or {}, {__index = _G})
	setfenv(chunk, scope)
	chunk()
	return scope.data(), scope
end

function H.files()
	local out, pipe = {}, io.popen("cd '" .. H.root .. "' && git ls-files --cached --others --exclude-standard")
	for line in pipe:lines() do out[#out + 1] = line end
	pipe:close()
	return out
end

function H.userdata(fields)
	local made = newproxy(true)
	getmetatable(made).__index = fields or function() error("no such field") end
	return made
end

function H.test(name, run)
	H.logs = {}
	local ok, problem = xpcall(run, debug.traceback)
	if ok then
		H.passed = H.passed + 1
	else
		H.failed = H.failed + 1
		print("NG " .. name .. "\n   " .. tostring(problem))
	end
	H.names = H.names or {}
	H.names[#H.names + 1] = (ok and "ok " or "NG ") .. name
end

function H.skip(name, why)
	H.skipped = H.skipped + 1
	print("SKIP " .. name .. ": " .. why)
end

function H.finish()
	if os.getenv("VERBOSE") then print(table.concat(H.names, "\n")) end
	print(("%d passed, %d failed, %d skipped"):format(H.passed, H.failed, H.skipped))
	return H.failed == 0
end

local function show(value, depth)
	if type(value) ~= "table" or (depth or 0) > 12 then return tostring(value) end
	local keys, out = {}, {}
	for key in pairs(value) do keys[#keys + 1] = key end
	table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
	for i, key in ipairs(keys) do out[i] = tostring(key) .. "=" .. show(value[key], (depth or 0) + 1) end
	return "{" .. table.concat(out, ",") .. "}"
end
H.show = show

function H.same(got, want, note)
	local a, b = show(got), show(want)
	if a ~= b then error((note or "") .. " got " .. a .. ", want " .. b, 2) end
end

function H.near(got, want, tolerance, note)
	if type(got) ~= "number" or math.abs(got - want) > tolerance then
		error((note or "") .. " got " .. tostring(got) .. ", want " .. want .. " +-" .. tolerance, 2)
	end
end

function H.yes(value, note)
	if not value then error(note or "expected a true value", 2) end
end

-- ---- 小さい産業 ----

-- a から b への曲線の節 2 つ。接線を省くとまっすぐ。
function H.span(a, b, ta, tb)
	local d = {b[1] - a[1], b[2] - a[2], b[3] - a[3]}
	return {a, ta or d, 4}, {b, tb or d, 4}
end

function H.lane(points, modes, transf)
	local nodes = {}
	for i = 2, #points do
		nodes[#nodes + 1], nodes[#nodes + 2] = H.span(points[i - 1], points[i])
	end
	return {nodes = nodes, transportModes = modes or {"TRUCK", "BUS"}, transf = transf, linkable = true}
end

function H.terminal(lane, node, modes)
	return {vehicleNode = {lane, node or 0}, transportModes = modes or {"TRUCK", "BUS"}}
end

function H.part(lanes, terminals, transf)
	return {laneLists = lanes, models = {}, transf = transf, station = terminals and {terminals = terminals} or nil}
end

function H.shift(x, y, z)
	return {1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, x, y, z or 0, 1}
end

-- まっすぐな 60 m の構内。x 方向に進み、真ん中に積み降ろし場所。
function H.straight()
	return {
		subconstructions = {H.part(
			{H.lane({{0, 0, 0}, {30, 0, 0}}), H.lane({{30, 0, 0}, {60, 0, 0}})},
			{H.terminal(1, 0)})},
		edgeLists = {H.street("old")},
	}
end

-- バニラの industryutil.lua（addStreets）が構内側の道に使う型。境は 1940 年。
H.STREET = {
	old = "::/infrastructure/street/country/ind_country_old_small.street_template",
	new = "::/infrastructure/street/constructions/ind_entrance_new_country.street_template",
}

function H.street(age, extra)
	local list = {
		type = "STREET",
		params = {type = H.STREET[age]},
		edges = {{{-10, 0, 0}, {10, 0, 0}}, {{0, 0, 0}, {10, 0, 0}}},
		snapNodes = {0}, freeNodes = {0},
	}
	for key, value in pairs(extra or {}) do list[key] = value end
	return list
end

return H
