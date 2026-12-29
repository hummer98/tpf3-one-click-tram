-- A10 入口の道の型。
local H = require("harness")
local test, same, yes = H.test, H.same, H.yes
local transform = H.use("transform")

local SNAPSHOT = os.getenv("HOME") .. "/tf3_base_snapshot/40464/"
local STREETS = SNAPSHOT .. "content/infrastructure/street/street/"
local SMALL = "::/infrastructure/street/country/ind_country_%s_small.street_template"

local function own(age, mode)
	return "hummer_one_click_tram::/hummer_one_click_tram/street/entrance_" .. age .. "_" .. mode .. ".street_template"
end

local function lines(text)
	local out = {}
	for line in text:gmatch("([^\n]*)\n") do out[#out + 1] = line end
	return out
end

local function read(path)
	local file = assert(io.open(path, "rb"))
	local text = file:read("*a")
	file:close()
	return text
end

if io.open(SNAPSHOT .. "content/industries/industryutil.lua") then
	test("A10 entrance_templates_differ_only_in_the_modes", function()
		for _, age in ipairs({"old", "new"}) do
			local theirs = lines(read(STREETS .. H.STREET[age]:gsub("^::/infrastructure/street/", "") .. ".lua"))
			for mode, added in pairs({normal = '"TRAM", ', electric = '"TRAM", "ELECTRIC_TRAM", '}) do
				local ours = lines(H.readFile("content/hummer_one_click_tram/street/entrance_" .. age .. "_" .. mode .. ".street_template.lua"))
				same(#ours, #theirs)
				local changed = 0
				for i = 1, #ours do
					if ours[i] ~= theirs[i] then
						changed = changed + 1
						same(ours[i], (theirs[i]:gsub('"TRUCK", ', '"TRUCK", ' .. added)))
					end
				end
				same(changed, 2)
			end
		end
	end)

	-- バニラの産業の道を、バニラ自身の関数で作って当てる。
	local function cut(text, from, to)
		local a = assert(text:find(from, 1, true), from)
		return text:sub(a, assert(text:find(to, a, true), to) - 1)
	end
	local edges = cut(read(SNAPSHOT .. "scripts/scripts/construction/constructionutil.lua"), "local function subtract", "function constructionutil.addModels")
	local streets = cut(read(SNAPSHOT .. "content/industries/industryutil.lua"), "local newRoadStartDate", "local addTracks")
	local addStreets, addStreetsCross = assert(loadstring([[
		local constructionutil = {}
		local street_util_serialized = {freeAllNodes = function(edges)
			local all = {}
			for i = 1, #edges do all[i] = i - 1 end
			return all
		end}
	]] .. edges .. streets .. " return addStreets, addStreetsCross"))()

	-- run(その産業の道の曲線, 産業の名前)。道のある産業の数を返す。
	local function eachIndustry(run)
		local pipe = assert(io.popen("ls " .. SNAPSHOT .. "content/industries/*/*/*.script.lua"))
		local count = 0
		for path in pipe:lines() do
			local text, curves = read(path), {}
			for _, name in ipairs({"street", "street_cross", "street_cross_01", "street_cross_02"}) do
				local body = text:match('%["' .. name .. '"%] = (%b{})')
				curves[name] = body and assert(loadstring("return " .. body))()
			end
			if curves.street then
				count = count + 1
				run(curves, path:match("([^/]+)%.script%.lua$"))
			end
		end
		pipe:close()
		return count
	end

	test("A10 entrance_of_every_vanilla_industry", function()
		same(eachIndustry(function(curves)
			for _, year in ipairs({1900, 1939, 1940, 1990}) do
				for _, upgrade in ipairs({false, true}) do
					local result = H.straight()
					result.edgeLists = nil
					addStreets({curves = curves}, result, upgrade, year)
					if not upgrade then addStreetsCross({curves = curves}, result, year) end
					transform.apply(result, "electric")
					same(result.edgeLists[1].params, {type = own(year < 1940 and "old" or "new", "electric"), tramTrackType = "ELECTRIC"})
					-- 交差する側の 2 本は、建てたあとプレイヤーの道になる。
					same(#result.edgeLists, upgrade and 1 or 3)
					for i = 2, #result.edgeLists do
						same(result.edgeLists[i].params, {type = SMALL:format(year < 1940 and "old" or "new")})
					end
				end
			end
		end), 29)
	end)

	-- 守りは、カーソルから RANGE より遠い産業の入口を読まない。原点から入口の道の端までと、指せる幅が入ること。
	test("A9 guard_range_covers_every_vanilla_entrance", function()
		local geometry, guard = H.use("geometry"), H.use("guard")
		local farthest, name = 0, nil
		same(eachIndustry(function(curves, industry)
			local result = {}
			addStreets({curves = curves}, result, true, 1990)
			local edges = result.edgeLists[1].edges
			for i = 1, #edges, 2 do
				local a, b = edges[i], edges[i + 1]
				for _, point in ipairs(geometry.polyline({a[1], a[2], b[1], b[2]})) do
					local distance = geometry.flatDistance(point, {0, 0, 0})
					if distance > farthest then farthest, name = distance, industry end
				end
			end
		end), 29)
		yes(farthest + guard.NEAR <= guard.RANGE, name .. " " .. farthest)
		-- 産業の一覧は 1 つの地図に数百あるので、離れた産業まで読む広さにもしない。
		yes(guard.RANGE <= 2 * (farthest + guard.NEAR), name .. " " .. farthest)
	end)
else
	H.skip("A9 guard_range_covers_every_vanilla_entrance", "no vanilla snapshot on this computer")
	H.skip("A10 entrance_of_every_vanilla_industry", "no vanilla snapshot on this computer")
	H.skip("A10 entrance_templates_differ_only_in_the_modes", "no vanilla snapshot on this computer")
end

test("A10 entrance_is_replaced", function()
	for age in pairs({old = 1, new = 1}) do
		for mode, track in pairs({normal = "YES", electric = "ELECTRIC"}) do
			local result = H.straight()
			result.edgeLists = {H.street(age), H.street(age)}
			local params = result.edgeLists[1].params
			result.edgeLists[2].params.tramTrackType = "NO"
			transform.apply(result, mode)
			for _, list in ipairs(result.edgeLists) do same(list.params, {type = own(age, mode), tramTrackType = track}) end
			-- 元の params は、ほかの辺と共有かもしれない。
			same(params.tramTrackType, nil)
		end
	end
end)

test("A10 entrance_leaves_other_edges", function()
	local others = {
		H.street("old", {type = "TRACK"}),
		H.street("old", {edges = {}}),
		H.street("old", {freeNodes = {0, 1}}),
		H.street("old", {params = {type = "::/infrastructure/street/country/country_old_small.street_template"}}),
		H.street("old", {params = H.userdata()}),
		{}, 3,
	}
	local result = H.straight()
	result.edgeLists = others
	local before = H.show(others)
	transform.apply(result, "electric")
	same(H.show(others), before)
	result = H.straight()
	result.edgeLists = nil
	yes(transform.apply(result, "electric"))
end)

test("A10 entrance_stays_without_a_route", function()
	local result = {subconstructions = {}, edgeLists = {H.street("old")}}
	transform.apply(result, "electric")
	same(result.edgeLists, {H.street("old")})
end)
