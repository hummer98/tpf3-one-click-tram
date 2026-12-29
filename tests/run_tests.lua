-- release のツールが呼ぶ名前。中身は run.lua。
arg[0] = arg[0]:gsub("run_tests%.lua$", "run.lua")
dofile(arg[0])
