-- 単体テスト。リポジトリのどこからでも: luajit tests/run.lua
-- 失敗が 1 つでもあれば終了コード 1。テスト名の頭は受入条件の番号。
local here = (arg and arg[0] or ""):match("^(.*)/[^/]*$") or "."
package.path = here .. "/?.lua;" .. package.path
local harness = require("harness")
harness.root = here .. "/.."

for _, name in ipairs({"test_layout", "test_poles", "test_entrance", "test_access", "test_section", "test_guard", "test_files"}) do
	require(name)
end
os.exit(harness.finish() and 0 or 1)
