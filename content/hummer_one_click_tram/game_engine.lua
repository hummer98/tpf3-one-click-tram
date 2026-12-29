-- ゲームの口。描画の途中で呼ばず、enqueueJoin・onStep・選択肢の callback からだけ使う。
-- 有るか分からない口もあるので、呼ぶ側（access.lua・guard.lua）が pcall で包む。
local M = {}

M.SAVE_KEY = "hummer_one_click_tram.report"
local DIALOG_KEY = "hummer_one_click_tram.result"

local function scriptPath(construction, script)
	if script:find("::", 1, true) then return script end
	if script:sub(1, 1) == "/" then return (construction:match("^(.-::)") or "::") .. script end
	return (construction:match("^(.*/)") or "::/") .. script
end

-- 産業なら、それを建てた construction の id。ほかは渡された id のまま。
local function builtAs(entity)
	local industry = api.engine.getComponent(entity, api.type.ComponentType.INDUSTRY)
	return industry and industry.construction or entity
end

-- その種類の construction が産業のときだけ、update スクリプトの場所と引数。
local function industryUpdate(fileName)
	local rep = api.res.constructionRep
	local description = rep.get(rep.find(fileName))
	local update = description and description.isIndustry and description.updateScript
	if update then return scriptPath(fileName, update.fileName), update.params or {} end
end

local function messagesOf(errorState)
	local out = {}
	pcall(function()
		for i = 1, #errorState.messages do out[i] = tostring(errorState.messages[i]) end
	end)
	return out
end

local function dialogRecipe()
	return ug_require("::/gui/menu/dialog_react_util.tl").DialogWindow
end

-- options.join(fn): 画面の状態を変えてよい所で fn を呼ぶ。options.windows(): ウィンドウの入れ物。
function M.new(options)
	local engine = {}

	-- entity は、産業でも、その construction でもよい。
	function engine.industry(entity)
		if not api.engine.entityExists(entity) then return nil end
		local found = {id = builtAs(entity)}
		local built = api.engine.getComponent(found.id, api.type.ComponentType.CONSTRUCTION)
		if not built then return nil end
		found.script, found.captureParams = industryUpdate(built.fileName)
		if not found.script then return nil end
		for _, field in ipairs({"fileName", "params", "transf"}) do found[field] = built[field] end
		return found
	end

	-- 全産業の場所と params。
	function engine.industries()
		local out = {}
		for _, industry in ipairs(api.engine.getEntitiesWithComponent(api.type.ComponentType.INDUSTRY)) do
			local ok, one = pcall(engine.industry, industry)
			if ok and one then
				local at = one.transf:transformPosition(api.type.Vec3f.new(0, 0, 0))
				out[#out + 1] = {industry = industry, x = at.x, y = at.y, params = one.params}
			end
		end
		return out
	end

	-- 産業が持つ道の曲線（地図座標）。道は、産業そのものか、その部品の construction に付く。
	function engine.entrances(industry)
		local kinds = api.type.ComponentType
		local out = {}
		local function plain(v) return {v.x, v.y, v.z} end
		local function collect(id)
			local construction = api.engine.getComponent(id, kinds.CONSTRUCTION)
			if not construction then return end
			for _, edge in ipairs(construction.frozenEdges) do
				local shape = api.engine.getComponent(edge, kinds.BASE_EDGE)
				if shape and api.engine.getComponent(edge, kinds.BASE_EDGE_STREET) then
					out[#out + 1] = {plain(shape.position0), plain(shape.tangent0), plain(shape.position1), plain(shape.tangent1)}
				end
			end
			return construction
		end
		local subject = engine.industry(industry)
		local main = subject and collect(subject.id)
		for _, part in ipairs(main and main.subconstructions or {}) do pcall(collect, part) end
		return out
	end

	-- 建設メニューが見えているか。
	function engine.menuOpen() return api.gui.byId.isVisible("menu.construction.react") end

	-- カーソルの下の地面。地図の外では nil。
	function engine.cursor()
		local mouse = api.gui.mouse
		if not mouse or not mouse.hasTerrainPosition() then return nil end
		local at = mouse.getTerrainPosition()
		return {at.x, at.y, at.z}
	end

	function engine.update(subject, params)
		return ug_require("::/scripts/util.tl").useFn(subject.script)(subject.captureParams, params)
	end

	-- 置き直しの提案（createProposalReplaceConstruction）を makeProposalData に渡すと例外になるので【計測】、
	-- 評価だけは SimpleProposal で組む。
	function engine.evaluate(subject, params)
		local player = api.engine.util.getPlayer()
		local entity = api.type.SimpleProposal.ConstructionEntity.new()
		entity.fileName, entity.params, entity.transf = subject.fileName, params, subject.transf
		entity.name, entity.playerEntity = "One-Click Tram Tracks", player
		local proposal = api.type.SimpleProposal.new()
		proposal.constructionsToAdd = {entity}
		proposal.constructionsToRemove = {subject.id}
		local context = api.type.Context.new()
		context.player = player
		local refundable = api.gui.construction.getRefundableEntities()
		if refundable ~= nil then context.refundableEntities = refundable end
		local data = api.engine.util.proposal.makeProposalData(proposal, context)
		return {critical = data.errorState.critical == true, messages = messagesOf(data.errorState), cost = tonumber(data.costs)}
	end

	function engine.replace(subject, params, answer)
		local proposal = api.engine.util.proposal.createProposalReplaceConstruction(subject.id, params)
		if proposal == nil then error("no proposal") end
		api.cmd.sendCommand(api.cmd.makeWorldBuildProposalCmd(proposal, nil, false, true, false), function(command, success)
			local ok, errorState = pcall(function() return command.resultProposalData.errorState end)
			local reasons = ok and messagesOf(errorState) or {}
			options.join(function() answer(success == true, reasons) end)
		end)
	end

	function engine.translate(key) return _(key) end

	function engine.closeDialog()
		local windows = options.windows()
		if windows then pcall(windows.removeWindow, dialogRecipe(), DIALOG_KEY) end
	end

	function engine.showDialog(title, text, ok)
		-- 前の結果が残っていると、新しい結果が出ない。
		engine.closeDialog()
		options.windows().addWindow(dialogRecipe(), DIALOG_KEY, {
			x = 0.5, y = 0.5, windowTitle = title, displayText = text,
			choices = {{text = ok, onClick = function() end}}, onBackChoiceIndex = 1,
			onClose = engine.closeDialog,
		})
	end

	function engine.save(snapshot)
		api.gui.game.setGuiSaveData(M.SAVE_KEY, snapshot)
	end

	return engine
end

return M
