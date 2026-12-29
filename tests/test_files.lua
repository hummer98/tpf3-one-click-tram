-- 配るファイルそのものの点検。
local H = require("harness")
local json = require("json")

local TITLE = "One-Click Tram Tracks for Industries"
local LANGUAGES = {"en", "ja", "de"}

local function isBinary(name) return name:match("%.blob$") ~= nil or name:match("%.png$") ~= nil end
-- docs は、元の MOD の名前と置き場を書く記録なので、名前の点検から外す。
local function shipped()
	local out = {}
	for _, name in ipairs(H.files()) do
		if not name:match("^docs/") and not isBinary(name) then out[#out + 1] = name end
	end
	H.yes(#out > 20, "点検するファイルの一覧が取れない")
	return out
end
local function code()
	local out = {}
	for _, name in ipairs(shipped()) do
		if name:match("^content/.*%.lua$") then out[#out + 1] = name end
	end
	return out
end
local function characters(text) return select(2, text:gsub("[^\128-\191]", "")) end

-- 見つけた禁止語の一覧。自分自身が当たらないよう、禁止語は分けて組む。
local SHORT = "i" .. "ta"
local OLD = {"industry_" .. "tram_access", "%f[%w_]" .. SHORT .. "[%u_]", "%f[%w_]" .. SHORT .. "%f[^%w_]"}
local function oldNames(text)
	local found = {}
	for _, pattern in ipairs(OLD) do
		for hit in text:gmatch(pattern) do found[#found + 1] = hit end
	end
	return found
end

H.test("A10 strings_have_all_languages", function()
	local strings = json.decode(H.readFile("strings.json"))
	local english = H.use("result_dialog").ENGLISH
	for _, language in ipairs(LANGUAGES) do
		local texts = strings[language]
		H.yes(texts, language .. " が無い")
		for key, fallback in pairs(english) do
			local text = texts[key]
			H.yes(type(text) == "string" and text ~= "", language .. " に " .. key .. " が無い")
			H.same(select(2, text:gsub("%%s", "")), select(2, fallback:gsub("%%s", "")), language .. " " .. key .. " の %s")
		end
		for key in pairs(texts) do H.yes(english[key], language .. " に余りの " .. key) end
	end
	for language in pairs(strings) do
		H.yes(language == "en" or language == "ja" or language == "de", "知らない言語 " .. language)
	end
	H.same(strings.en, english, "コードの英語と strings.json")
end)

H.test("A10 strings_cover_the_keys_in_code", function()
	local english = H.use("result_dialog").ENGLISH
	for _, name in ipairs(code()) do
		for key in H.readFile(name):gmatch('"(OCT_[A-Z_]+)"') do
			-- 末尾が _ のものは、結果の名前をつなげて作るキーの頭。
			if not key:match("_$") then H.yes(english[key], name .. " の " .. key) end
		end
	end
	for _, outcome in ipairs({"built", "electrified", "unelectrified", "removed"}) do
		H.yes(english["OCT_DONE_" .. outcome:upper()], outcome)
	end
end)

H.test("A10 no_old_names", function()
	-- 点検が当たること自体を先に見る。
	H.same(#oldNames("industry_" .. "tram_access"), 1)
	H.same(#oldNames("params." .. SHORT .. "Mode"), 1)
	H.same(#oldNames("'" .. SHORT .. ".set'"), 1)
	H.same(#oldNames("capital italic digital"), 0)
	for _, name in ipairs(shipped()) do
		H.same(oldNames(name), {}, name .. " の名前")
		H.same(oldNames(H.readFile(name)), {}, name)
	end
end)

H.test("B2 history_has_no_old_files", function()
	local pipe = io.popen("git -C '" .. H.root .. "' log --all --name-only --format= 2>/dev/null")
	local count = 0
	for name in pipe:lines() do
		if name ~= "" then
			count = count + 1
			H.same(oldNames(name), {}, name)
		end
	end
	pipe:close()
	H.yes(count > 0, "履歴が読めない")
end)

-- CHANGELOG と版の食い違い。無ければ nil。最初の release の前は版の節が無いので、Unreleased に項目があることを見る。
local function changelogProblem(text, version)
	local unreleased, rest = text:match("\n## %[Unreleased%]\n(.*)$"), nil
	if not unreleased then return "Unreleased の節が無い" end
	local at = unreleased:find("\n## ", 1, true)
	if at then unreleased, rest = unreleased:sub(1, at), unreleased:sub(at + 1) end
	if not rest then
		return not ("\n" .. unreleased):find("\n%- %S") and "Unreleased に項目が無い" or nil
	end
	local newest = rest:match("^## %[([%d%.]+)%] %- %d%d%d%d%-%d%d%-%d%d\n")
	if not newest then return "一番新しい版の節に、版か日付が無い" end
	return newest ~= version and "一番新しい版の節が " .. newest or nil
end

H.test("7 changelog_check_finds_each_problem", function()
	local item, released = "- a\n", "\n## [0.1.0] - 2026-01-02\n\n- a\n"
	local open = "# C\n\n## [Unreleased]\n"
	H.same(changelogProblem(open .. "\n### Added\n" .. item, "0.1.0"), nil)
	H.same(changelogProblem(open .. released, "0.1.0"), nil)
	H.same(changelogProblem(open .. item .. released, "0.1.0"), nil)
	H.yes(changelogProblem(open, "0.1.0"), "項目が無い")
	H.yes(changelogProblem("# C\n" .. released, "0.1.0"), "Unreleased が無い")
	H.yes(changelogProblem(open .. released, "0.1.1"), "版が違う")
	H.yes(changelogProblem(open .. "\n## [0.1.0] - Unreleased\n" .. item, "0.1.0"), "日付が無い")
	H.yes(changelogProblem(open .. "\n## [0.2.0] - 2026-02-02\n" .. released, "0.1.0"), "古い節だけが合う")
end)

H.test("7 versions_agree", function()
	local version = H.readFile("VERSION"):gsub("%s+$", "")
	local x, y, z = version:match("^(%d+)%.(%d+)%.(%d+)$")
	local revision = x * 10000 + y * 100 + z
	local mod = json.decode(H.readFile("mod.json"))
	H.same(mod.revision, revision)
	H.same(H.use("access").VERSION, revision)
	H.same(changelogProblem(H.readFile("CHANGELOG.md"), version), nil)
	H.same(mod.modId, "hummer_one_click_tram")
	H.same(mod.severityAdd, "None")
	H.same(mod.severityRemove, "Warning")
	H.same(mod.cosmetic, false)
	local script, entry = mod.runScript.fileName:match("^hummer_one_click_tram::/(.+)@(%w+)$")
	H.yes(H.readFile("content/" .. script .. ".lua"):find(entry, 1, true), "runScript の先が無い")
end)

H.test("7 texts_match_the_draft_rules", function()
	local info = json.decode(H.readFile("_metadata/modinfo.json"))
	local readme = H.readFile("README.md")
	H.same(info.name, TITLE)
	H.yes(#info.name <= 50, "題が 50 文字を超える")
	H.yes(characters(info.summary) <= 250, "概要が 250 文字を超える")
	H.yes(readme:find("# " .. TITLE, 1, true) == 1, "README の題")
	local english, japanese = info.description:match("^%[English%]\n(.-)\n\n%[日本語%]\n(.-)\n$")
	H.yes(english and japanese, "説明文の英・日")
	local at = readme:find(english, 1, true)
	H.yes(at and readme:find(japanese, at, true), "README と説明文が違う、または英・日の順でない")
	for _, text in ipairs({english, japanese}) do
		H.yes(text:find("**Special Thanks**", 1, true) and text:find("ohrkeks", 1, true), "Special Thanks")
	end
	H.yes(english:find("Do not enable this mod together with Industry Tram Access", 1, true), "同時に有効にしない（英）")
	H.yes(japanese:find("Industry Tram Access と同時に有効にしない", 1, true), "同時に有効にしない（日）")
	local wrong = "トラム" .. "軌道"
	for _, name in ipairs(shipped()) do H.yes(not H.readFile(name):find(wrong, 1, true), name .. " の用語") end
end)

-- 公開するファイルに、公開していない場所のパスと担当の名前を書かない。docs は tools/export_public.py が点検する。
H.test("7 no_private_places", function()
	for _, name in ipairs(shipped()) do
		local text = H.readFile(name)
		for _, pattern in ipairs({"tf3_" .. "research", "mod[_-]" .. "keeper", "aom" .. "[_-]%l"}) do
			H.same(text:match(pattern), nil, name)
		end
	end
end)

-- 個人の情報。例として使う example.com と、GitHub の SSH の宛先は、メールではない。
local function personal(text)
	for _, pattern in ipairs({"/home" .. "/%w", "userdata" .. "/%d", "7656" .. "119%d"}) do
		local hit = text:match(pattern)
		if hit then return hit end
	end
	for mail in text:gmatch("[%w._%-]+@[%w%-]+%.[%w.%-]*%a") do
		if mail ~= "git@github.com" and not mail:match("@example%.com$") then return mail end
	end
end

H.test("7 no_personal_data", function()
	H.yes(personal("a@" .. "mail.jp") and personal("a@" .. "example.com.jp") and personal("/home" .. "/a"), "点検が当たらない")
	H.same(personal("test@example.com git@github.com:o/r.git"), nil)
	for _, name in ipairs(shipped()) do H.same(personal(H.readFile(name)), nil, name) end
end)

-- 公開しない文書は、公開版には無い。無い文書の点検だけを飛ばす。
for _, name in ipairs({"docs/spec" .. ".md", "docs/e2e" .. ".md"}) do
	local text = H.readFile(name)
	if text then
		H.test("7 no_personal_data " .. name:match("(%w+)%.md$"), function() H.same(personal(text), nil) end)
	else
		H.skip("7 no_personal_data " .. name:match("(%w+)%.md$"), "公開版には無い文書")
	end
end

-- TF3 の Lua に無いもの【計測、build 40444】。luajit には在るので、動かすだけでは見つからない。
H.test("7 no_functions_missing_in_the_game", function()
	for _, name in ipairs(code()) do
		local text = H.readFile(name):gsub("%-%-[^\n]*", "")
		for _, word in ipairs({"rawget", "rawequal", "collectgarbage", "dofile", "loadfile", "debug", "os%.clock", "goto"}) do
			H.same(text:match("%f[%w_]" .. word .. "%f[^%w_]"), nil, name)
		end
	end
end)
