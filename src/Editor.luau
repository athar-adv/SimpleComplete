--!strict
--!optimize 2

local ScriptEditorService = game:GetService('ScriptEditorService')
local CollectionService = game:GetService("CollectionService")

local main = script.Parent
local utilities = main.Utilities

local SimpleSignal = require(utilities.SimpleSignal)
local CasingTransforms = require(utilities.CasingTransforms)
local InstanceUtility = require(utilities.InstanceUtility)
local Cursor = require(utilities.Cursor)
local InstancePath = require(utilities.InstancePath)
local TextValidator = require(utilities.TextValidator)
local t = require(utilities.t)
local CSTUtils = require(utilities.CSTUtils)

local luaup = utilities.Luaup
local parse = require(luaup.parse)
local cst = require(luaup.cst)

local MEASURE_TIME = false
local EDITOR_PARSE_YIELD_COUNT = 2

export type CursorPosition = {
	line: number,
	character: number
}

export type DocumentChange = {
	text: string,
	range: {
		start: CursorPosition,
		["end"]: CursorPosition
	}
}

export type AutocompleteRequest = {
	position: CursorPosition,
	textDocument: {
		document: ScriptDocument?,
		script: LuaSourceContainer?
	}
}

export type AutocompleteItem = {
	label: string,
	kind: Enum.CompletionItemKind?,
	tags: {Enum.CompletionItemTag}?,
	detail: string?,
	documentation: {value: string}?,
	overloads: number?,
	learnMoreLink: string?,
	codeSample: string?,
	preselect: boolean?,
	textEdit: {
		newText: string,
		replace: {
			start: CursorPosition,
			["end"]: CursorPosition
		}
	}?
}

export type AutocompleteResponse = {
	items: {AutocompleteItem}
}

export type AnalysisRequest = {
	script: LuaSourceContainer,
}

export type AnalysisItem = {
	range: {
		start: {
			line: number,
			character: number,
		},
		["end"]: {
			line: number,
			character: number,
		}
	},
	code: string?,
	message: string,
	severity: Enum.Severity?,
	codeDescription: { href: string }?,
}

export type AnalysisResponse = {
	diagnostics: {AnalysisItem}
}

export type TemplateItem = {
	label: string,
	kind: Enum.CompletionItemKind?,
	tags: {Enum.CompletionItemTag}?,
	detail: string?,
	documentation: {value: string}?,
	learnMoreLink: string?,
	codeSample: string?,
	textEdit: {
		newText: string,
		replace: {
			start: CursorPosition,
			["end"]: CursorPosition
		}?
	}
}

export type Cleanable = RBXScriptConnection | Instance | thread

export type PluginSettings = {[string]: string}

export type Transform = ((string) -> string)?
export type PluginValues = {
	tracker: {[string]: {Cleanable}},
	transforms: {
		module: Transform,
		service: Transform,
		sharedvar: Transform,
		selection: Transform,
		anonParam: Transform
	},
	completionPriorities: {
		autoImports: number,
		anonFunc: number,
		snippets: number
	},
	features: {[string]: Feature},
	constants: {[string]: any},
	commandListeners: {
		set: {[string]: SimpleSignal.RBXScriptSignal<string>},
	},
	changedCooldown: number,
	eventListeners: {[string]: (...any) -> ()}
}

export type DocumentValue = {
	moduleNamesRaw: {[string]: boolean}, -- {moduleName => true}
	moduleNamesValid: {[string]: string}, -- {validName(nosymbols) => originalModuleName}

	storedRawPaths: {[ModuleScript]: string}, -- {moduleScript => rawStoredFullName}
	modulePathsValid: {[string]: string}, -- {moduleName => validFullName}

	registeredAncestors: {[Instance]: number}, -- {[ancestor]: number}
	moduleNameToFile: {[string]: ModuleScript}, -- {moduleName => moduleScript}
	
	moduleSharedVarPaths: {[string]: string},
	
	moduleExistingImportPositions: {[string]: {
		line: number,
		startChar: number,
		endChar: number
	}},
	existingOtherVariables: {[string]: {
		Expr: cst.Expr,
		Declaration: cst.Stat_LocalVariable
	}},
	moduleExistingImports: {[string]: {
		RawPath: string,
		Declaration: cst.Stat_LocalVariable
	}},
	serviceExistingImports: {[string]: {
		ServiceName: string,
		Declaration: cst.Stat_LocalVariable
	}},
	
	cachedDocstrings: {[string]: string}, -- {label => docstring(unprocessed)}

	lastModuleRefresh: number?,
	lastDocstringRefresh: number?,
	lastEditorCheckExisting: number?,
	lastFileParse: number?,
	
	editorOnDocumentChangeDb: boolean,
	newLineIndex: {number},
	
	cst: cst.Cst?,
	
	lastChangedFire: number?,
	hash: HashedDoc,
	file: LuaSourceContainer
}

export type Feature = {
	Name: string,
	Enabled: boolean,
	
	Enable: () -> (),
	Disable: () -> ()
}

local Destructors = {
	["RBXScriptConnection"] = function(item)
		item:Disconnect()
	end,
	["thread"] = function(item)
		task.cancel(item)
	end,
	['table'] = function(item)
		if item.Disconnect then
			item:Disconnect()
			return
		end
		table.clear(item)
		setmetatable(item, nil)
	end,
}

local Editor = {
	SnippetDocstringId = "\0",
	ImportDocstringId = "\0\0",
	
	PluginValues = nil :: PluginValues?,
	PluginSettings = nil :: PluginSettings?,
	PlacePluginSettings = nil :: PluginSettings?,
	DocumentValues = {} :: {[HashedDoc]: DocumentValue},
	ReverseDependencyMap = {} :: {[ModuleScript]: {LuaSourceContainer}}
}

local hashCounter = 0
local hashes: {[Instance]: number} = {}

local pascalToKebabSettingNames = {}
local ruler = "=========================="

local last = os.clock()
local function displayWithinTimerange(id: string, msg: string)
	if os.clock() - last < 0.1 then warn(msg) return end
	warn(`[{id}] >> {ruler}`)
	warn(msg)
	last = os.clock()
end

local function getDebugFile(): Script
	return CollectionService:GetTagged("SC_DEBUG_FILE")[1]
end

local function setcompletionpriorities(value: string)
	if not Editor.PluginValues then return end
	local t = {}
	Cursor.setNamedStringTuple(t, value)
	for name, value in t do
		if not Editor.PluginValues.completionPriorities[name] then continue end
		local n = tonumber(value)
		Editor.e_assert(n ~= nil, `Expected 'number' for 'CompletionPriorities' field value, got '{value}'`)
		Editor.PluginValues.completionPriorities[name] = n
	end
end

local parseQueue = {}
local isProcessingQueue = false
local lastQueueProcess = 0
local QUEUE_PROCESS_INTERVAL = 0.5
local MAX_PARSE_TIME = 0.016 -- Max 16ms per parse (1 frame at 60fps)

-- Core parsing logic extracted
local function parseFileOnChangeCore(hashableDoc: any, doc: LuaSourceContainer, changes, maybeYield)
	local change = changes[1] :: DocumentChange
	if not change then return end

	local docValue = Editor.getDocValue(hashableDoc)
	if docValue.editorOnDocumentChangeDb then 
		docValue.editorOnDocumentChangeDb = false
		return 
	end

	-- Throttle: only parse every 1 second
	local now = os.clock()
	if docValue.lastEditorCheckExisting and now - docValue.lastEditorCheckExisting < 1 then
		return
	end
	docValue.lastEditorCheckExisting = now

	local src = (doc::any).Source::string
	local lines = src:split("\n")
	maybeYield()

	local cursorPos = change.range.start

	local linecl, charcl = Cursor.linecharclamp_lines(lines, cursorPos.line, cursorPos.character)
	local fileChar = Cursor.lineCharacterToFileCharacter_lines(lines, linecl, charcl)

	-- Build full source with cursor line blanked out
	local success, fullSrc = pcall(function()
		local result = table.clone(lines)
		result[linecl] = string.rep(" ", #lines[linecl])
		return table.concat(result, "\n")
	end)

	if not success then return end
	maybeYield()

	-- Only reparse CST every 0.2s
	local cst: cst.Cst?
	if not docValue.lastFileParse or now - docValue.lastFileParse > 0.2 then
		docValue.lastFileParse = now
		local result = parse(fullSrc)
		docValue.cst = result.cst
		cst = result.cst
		docValue.newLineIndex = Cursor.buildNewlineIndex(fullSrc)
		maybeYield()
	else
		cst = docValue.cst
	end

	if not cst then return end

	-- Initialize storage
	local existingImportPositions = docValue.moduleExistingImportPositions
	local serviceExistingImports = {}
	local moduleExistingImports = {}
	local existingOtherVariables = {}

	docValue.serviceExistingImports = serviceExistingImports
	docValue.moduleExistingImports = moduleExistingImports
	docValue.existingOtherVariables = existingOtherVariables

	-- Get blocks containing cursor
	local leadingBlocks = {}
	CSTUtils.getBlocksToChar(cst.block, fileChar, leadingBlocks)
	maybeYield()

	-- Track most recent binding for each variable name
	local latestBindings = {}
	
	for blockIdx, block in leadingBlocks do
		maybeYield()
		for statIdx, stat in block.stats do
			maybeYield()

			local node = stat.node
			if node.kind ~= "localvariable" then continue end
			if node.local_tok.span.x > fileChar then continue end

			local values = node.values
			if not values then continue end

			for i, bindingNode in node.bindings do
				local binding = bindingNode.node
				local name = binding.name.text

				-- Skip if we already have a more recent binding for this name
				local existing = latestBindings[name]
				if existing and existing.x > binding.name.span.x then continue end
				latestBindings[name] = binding.name.span

				local valueNode = values.exprs[i]
				if not valueNode then continue end
				local expr = valueNode.node

				if expr.kind == "var" then
					local var = expr.var
					local root = var.root
					if root.kind ~= "name" then continue end

					local rootName = root.tok.text

					-- Handle require()
					if rootName == "require" then
						local suffix = var.suffixes[1]
						if not suffix or suffix.kind ~= "call" then continue end

						local arg = suffix.arg
						local startChar, endChar = 0, 0
						local pathParts = {}

						if arg.kind == "pack" then
							startChar = arg.parens.open.span.y
							endChar = arg.parens.close.span.x

							local pathExpr = arg.exprs[1]
							if pathExpr then
								local pathNode = pathExpr.node
								if pathNode.kind == "var" then
									local pathVar = pathNode.var
									if pathVar.root.kind == "name" then
										table.insert(pathParts, pathVar.root.tok.text)

										for _, index in pathVar.suffixes do
											if index.kind == "exprindex" and index.expr.kind == "string" then
												table.insert(pathParts, index.expr.tok.text)
											elseif index.kind == "nameindex" then
												table.insert(pathParts, index.name.text)
											end
										end
									end
								end
							end
						elseif arg.kind == "string" then
							startChar = arg.tok.span.x
							endChar = arg.tok.span.y
						end

						local path = table.concat(pathParts, ".")
						moduleExistingImports[name] = {
							RawPath = path,
							Declaration = node
						}

						local lineIndex, lineCharPos = Cursor.findLineIndex(docValue.newLineIndex, startChar)
						existingImportPositions[name] = {
							line = lineIndex,
							startChar = (startChar - lineCharPos) + 2,
							endChar = (endChar - lineCharPos) + 2
						}

						-- Handle game:GetService()
					elseif rootName == "game" then
						local suffix = var.suffixes[1]
						if not suffix or suffix.kind ~= "call" then continue end

						local method = suffix.method
						if not method then continue end
						local methodName = method.name.text
						if methodName ~= "GetService" and methodName ~= "FindService" then continue end

						local arg = suffix.arg
						local serviceName
						if arg.kind == "pack" then
							local arg1 = arg.exprs[1]
							if arg1 and arg1.node.kind == "string" then
								serviceName = arg1.node.tok.text
							end
						elseif arg.kind == "string" then
							serviceName = arg.tok.text
						end

						if serviceName then
							serviceExistingImports[name] = {
								ServiceName = serviceName,
								Declaration = node
							}
						end
					end
				else
					-- Other variables (including assertions)
					local actualExpr = expr.kind == "assertion" and expr.expr or expr
					existingOtherVariables[name] = {
						Expr = actualExpr,
						Declaration = node
					}
				end
			end
		end
	end
	maybeYield()

	-- Clean up import positions for variables no longer in scope
	for label in existingImportPositions do
		if not moduleExistingImports[label] then
			existingImportPositions[label] = nil
		end
	end

	for varName, importData in moduleExistingImports do
		local sharedPath = importData.RawPath
		if not sharedPath or sharedPath == "" then continue end

		local l, c = Cursor.findLineIndex(docValue.newLineIndex, importData.Declaration.local_tok.span.x)
		local rawPath = InstancePath.findRawPath(
			lines,
			l, c,
			sharedPath,
			nil,
			nil
		)
		local module = InstancePath.getInstanceFromPath(rawPath, doc)
		if module and module:IsA("ModuleScript") then
			Editor.registerDependency(doc, module)
		end
	end
end

-- Optimized async queue processor
local function processParseQueue()
	if isProcessingQueue then return end
	isProcessingQueue = true

	task.spawn(function()
		while #parseQueue > 0 do
			local now = os.clock()

			-- Rate limit queue processing
			if now - lastQueueProcess < QUEUE_PROCESS_INTERVAL then
				task.wait(QUEUE_PROCESS_INTERVAL - (now - lastQueueProcess))
			end

			lastQueueProcess = now

			-- Process one item from queue
			local item = table.remove(parseQueue, 1)
			if item then
				local startTime = os.clock()

				-- Yield periodically during parsing to prevent blocking
				local yieldCounter = 0
				local function maybeYield()
					yieldCounter += 1
					if yieldCounter % EDITOR_PARSE_YIELD_COUNT == 0 then
						if os.clock() - startTime > MAX_PARSE_TIME then
							task.wait(1/30)
							startTime = os.clock()
						end
					end
				end

				pcall(function()
					parseFileOnChangeCore(item.hashableDoc, item.doc, item.changes, maybeYield)
				end)
			end

			-- Yield between queue items
			task.wait()
		end

		isProcessingQueue = false
	end)
end

-- New wrapper that queues parsing instead of running immediately
local function parseFileOnChange(hashableDoc: any, doc: LuaSourceContainer, changes)
	-- Add to queue instead of processing immediately
	table.insert(parseQueue, {
		hashableDoc = hashableDoc,
		doc = doc,
		changes = changes,
		timestamp = os.clock()
	})

	-- Remove old queue items for the same document (keep only latest)
	local docHash = Editor.hashDoc(hashableDoc)
	local cleaned = {}
	local foundLatest = false
	for i = #parseQueue, 1, -1 do
		local item = parseQueue[i]
		if Editor.hashDoc(item.hashableDoc) == docHash then
			if not foundLatest then
				foundLatest = true
				table.insert(cleaned, 1, item)
			end
		else
			table.insert(cleaned, 1, item)
		end
	end
	parseQueue = cleaned

	-- Start processing if not already running
	processParseQueue()
end

function Editor.init(settings: PluginSettings, psettings: PluginSettings, values: PluginValues)
	Editor.PluginSettings, Editor.PlacePluginSettings, Editor.PluginValues = settings, psettings, values
	
	if settings.PrintCompletionTime == "true" then
		MEASURE_TIME = true
	end
	Editor.track("connections", values.commandListeners.set.PrintCompletionTime:Connect(function(value)
		MEASURE_TIME = value == "true"
	end))
	Editor.track("connections", ScriptEditorService.TextDocumentDidChange:Connect(function(doc, changes)
		if doc:IsCommandBar() then return end
		task.defer(parseFileOnChange, doc, doc:GetScript(), changes)
	end))
	
	setcompletionpriorities(Editor.getSetting(nil, "CompletionPriorities", nil, true))
	values.commandListeners.set.CompletionPriorities:Connect(function(value)
		setcompletionpriorities(value)
	end)
	
	for name in settings do
		local snake = CasingTransforms.KebabCase(name)
			:gsub("-", "%%-")
		pascalToKebabSettingNames[name] = snake
	end
	
	local debugFile = getDebugFile()
	if debugFile then
		Editor.resetDebugFile()
	end
	
	Editor.track("items", task.spawn(function()
		while true do
			for _, doc in ScriptEditorService:GetScriptDocuments() do
				if doc:IsCommandBar() then continue end
				Editor.parseFullFile(doc:GetScript())
				task.wait(1/10)
			end
			for _, v in game:GetDescendants() do
				if v:IsA("LuaSourceContainer") then Editor.parseFullFile(v) task.wait(1) end
			end
			task.wait() -- Forgot to add this :P
		end
	end))
	
	Editor.track("connections", game.DescendantRemoving:Connect(function(descendant)
		if descendant:IsA("LuaSourceContainer") then
			for module in Editor.ReverseDependencyMap do
				Editor.unregisterDependency(descendant, module)
			end
			
			local hash = Editor.hashDoc(descendant)
			if not hash then return end
			if not Editor.PluginValues then return end

			hashes[descendant] = nil
			Editor.DocumentValues[hash] = nil
		end
	end))
	Editor.track("items", hashes)
end

local dependencyToRefreshConns: {[ModuleScript]: {RBXScriptConnection}} = {}

function Editor.registerDependency(script: LuaSourceContainer, requiredModule: ModuleScript)
	local moduleDependencyMap = Editor.ReverseDependencyMap
	if not moduleDependencyMap[requiredModule] then
		moduleDependencyMap[requiredModule] = {}
	end
	-- Avoid duplicates
	if not table.find(moduleDependencyMap[requiredModule], script) then
		table.insert(moduleDependencyMap[requiredModule], script)
	end
	
	if not dependencyToRefreshConns[requiredModule] then
		local oldName = requiredModule.Name
		dependencyToRefreshConns[requiredModule] = {
			requiredModule:GetPropertyChangedSignal("Name"):Connect(function()
				if not Editor.PluginValues then return end
				
				for _, v in moduleDependencyMap[requiredModule] do
					Editor.parseFullFile(v)
				end
				local fn = Editor.PluginValues.eventListeners.invokeDynamicRequires
				if fn then
					fn(requiredModule, moduleDependencyMap[requiredModule], oldName)
				end
				oldName = requiredModule.Name
			end)
		}
	end
end

function Editor.unregisterDependency(script: LuaSourceContainer, requiredModule: ModuleScript)
	local moduleDependencyMap = Editor.ReverseDependencyMap
	local dependents = moduleDependencyMap[requiredModule]
	if not dependents then return end
	local index = table.find(dependents, script)
	if index then
		table.remove(dependents, index)
	end
	
	if dependencyToRefreshConns[requiredModule] then
		for _, v in dependencyToRefreshConns[requiredModule] do
			v:Disconnect()
		end
		dependencyToRefreshConns[requiredModule] = nil
	end
end

function Editor.getRequiringScripts(targetModule: ModuleScript): {LuaSourceContainer}
	local moduleDependencyMap = Editor.ReverseDependencyMap
	return moduleDependencyMap[targetModule] or {}
end

function Editor.parseFullFile(doc: LuaSourceContainer)
	local lines = string.split((doc::any).Source, "\n")

	parseFileOnChange(doc, doc, {
		{range = {start = {line = #lines, character = #lines[#lines]}}}
	})
end

function Editor.registerAutocomplete(id: string, priority: number, callback: (request: AutocompleteRequest, response: AutocompleteResponse) -> ())
	Editor.deregisterAutocomplete(id)
	pcall(ScriptEditorService.RegisterAutocompleteCallback, ScriptEditorService, id, priority, function(request, response)
		local s = os.clock()
		callback(request, response)
		
		if MEASURE_TIME then
			local elapsed = os.clock() - s
			displayWithinTimerange("autocomplete", `[{id}]: {elapsed}`)
		end
		return response
	end)
end

function Editor.deregisterAutocomplete(id: string)
	pcall(ScriptEditorService.DeregisterAutocompleteCallback, ScriptEditorService, id)
end

function Editor.registerAnalysis(id: string, priority: number, callback: (request: AnalysisRequest, response: AnalysisResponse) -> ())
	Editor.deregisterAnalysis(id)
	pcall(ScriptEditorService.RegisterScriptAnalysisCallback, ScriptEditorService, id, priority, function(request, response)
		if not response then
			response = {
				diagnostics = {}
			}
		end
		if not response.diagnostics then response.diagnostics = {} end
		
		local s = os.clock()
		callback(request, response)
		
		if MEASURE_TIME then
			local elapsed = os.clock() - s
			displayWithinTimerange("analysis", `[{id}]: {elapsed}`)
		end
		return response
	end)
end

function Editor.deregisterAnalysis(id: string)
	pcall(ScriptEditorService.DeregisterScriptAnalysisCallback, ScriptEditorService, id)
end

-- Returns a value usable as a hashmap key for the script document.
function Editor.hashDoc(doc: Instance): number
	local scr = if doc:IsA("LuaSourceContainer") then doc elseif doc:IsA("ScriptDocument") then doc:GetScript() else nil
	Editor.i_assert(scr, "doc mustn't be nil")
	if not scr then return 0 end
	
	if hashes[scr] then
		return hashes[scr]
	end
	local val = hashCounter
	hashCounter += 1
	hashes[scr] = val
	
	return val
end

local function initDocValue(doc: Instance, hash: number)
	local src
	if doc:IsA("ScriptDocument") then
		src = doc:GetText()
	else
		if typeof(doc) == "table" then
			src = (doc::any)[table.concat({"S", "o", "u", "rc", "e"})]
		else
			src = Editor.getSrc(doc)
		end
	end
	local result = parse(src)
	
	local cst
	if result.success then
		cst = result.cst
	end
	
	Editor.DocumentValues[hash] = {
		moduleNamesRaw = {},
		moduleNamesValid = {},

		storedRawPaths = {},
		modulePathsValid = {},

		registeredAncestors = {},
		moduleNameToFile = {},

		moduleExistingImports = {},
		serviceExistingImports = {},
		moduleSharedVarPaths = {},
		
		newLineIndex = {},
		
		moduleExistingImportPositions = {},
		existingOtherVariables = {},
		
		cst = cst,
		editorOnDocumentChangeDb = false,
		
		cachedDocstrings = {},
		hash = hash,
		file = (if doc:IsA("ScriptDocument") then doc:GetScript() else doc) :: any
	}
end

function Editor.getDocValue(doc: ScriptDocument | LuaSourceContainer)
	local hash = Editor.hashDoc(doc)
	if not Editor.DocumentValues[hash] then
		initDocValue(doc, hash)
	end
	return Editor.DocumentValues[hash]
end

--function Editor.changedConnDebounce(docValue: DocumentValue)
--	if not Editor.PluginValues then return true end
--	if docValue.lastChangedFire and os.clock() - docValue.lastChangedFire < Editor.PluginValues.changedCooldown then
--		return true
--	end
--	docValue.lastChangedFire = os.clock()
--	return false
--end

local s = table.concat({"S", "o", "u", "rc", "e"})
function Editor.getSrc(scr: Instance): string
	return InstanceUtility.get(scr, s)
end

function Editor.setSrc(scr: Instance, src: string)
	--InstanceUtility.set(scr, s, src)
	ScriptEditorService:UpdateSourceAsync(scr, function()
		return src
	end)
end

function Editor.editTextSafe(doc: ScriptDocument, newText: string, startLine: number, startChar: number, endLine: number, endChar: number)
	local success = false
	local retries = 0
	local err
	
	repeat
		success, err = doc:EditTextAsync(newText, startLine, startChar, endLine, endChar)
		if not success then
			retries += 1
			task.wait(0.4) 
		end
	until success or retries >= 5
	if not success then
		Editor.internfail(err)
	end
end

function Editor.getSetting(sourcec: ({string} | ScriptDocument)?, name: string, pattern: string?, tuple: boolean?): string
	if not Editor.PlacePluginSettings or not Editor.PluginSettings then return "" end
	if not Editor.PlacePluginSettings[name] and not Editor.PluginSettings[name] then
		Editor.internfail(`{name} is not a valid setting name.`)
	end
	if sourcec then
		local kebab = pascalToKebabSettingNames[name]
		if not pattern then
			if tuple then
				pattern = `%-%-%?{kebab}%s*\{(.-)\}`
			else
				pattern = `%-%-%?{kebab}%s*([%w%p]+)`
			end
		end
		
		if not pattern then return "" end
		
		local dirVal = Cursor.getDirectiveValue(sourcec, pattern)
		
		if dirVal then
			return dirVal
		end
	end
	
	if Editor.PlacePluginSettings[name] and Editor.PlacePluginSettings[name] ~= "" then
		return Editor.PlacePluginSettings[name]
	else
		return Editor.PluginSettings[name]
	end
end

type casingcallback = ((transform: any) -> ())?
function Editor.setCasingConfig(importType: string, value: string, callbacktbl: {
	None: (() -> ())?,
	Module: casingcallback,
	Service: casingcallback,
	SharedVar: casingcallback,
	Selection: casingcallback,
	AnonParam: casingcallback
}?)
	local PluginValues = Editor.PluginValues
	if not PluginValues then return end
	if value == nil or value == "" then
		PluginValues.transforms.module = nil
		PluginValues.transforms.service = nil
		if callbacktbl and callbacktbl.None then
			callbacktbl.None()
		end
		return 
	end

	local transform = CasingTransforms[value]
	if not transform then
		Editor.fail(`{value} is not a valid casing transform.`)
		return
	end
	if importType == "Module" then
		PluginValues.transforms.module = transform
		if callbacktbl and callbacktbl.Module then
			callbacktbl.Module(transform)
		end
	elseif importType == "Service" then
		PluginValues.transforms.service = transform
		if callbacktbl and callbacktbl.Service then
			callbacktbl.Service(transform)
		end
	elseif importType == "SharedVar" then
		PluginValues.transforms.sharedvar = transform
		if callbacktbl and callbacktbl.SharedVar then
			callbacktbl.SharedVar(transform)
		end
	elseif importType == "Selection" then
		PluginValues.transforms.selection = transform
		if callbacktbl and callbacktbl.Selection then
			callbacktbl.Selection(transform)
		end
	elseif importType == "AnonParam" then
		PluginValues.transforms.anonParam = transform
		if callbacktbl and callbacktbl.AnonParam then
			callbacktbl.AnonParam(transform)
		end
	end
end

function Editor.writeToDebugFile(...: any)
	local debugFile = getDebugFile()
	Editor.i_assert(debugFile ~= nil, "Attempt to write to debug file, but no debug file was found")

	local t = {...}
	local txt = {
		"{"
	}

	for _, value in t do
		if type(value) ~= "string" then
			table.insert(txt, `	{tostring(value)},`)
			continue
		end
		
		local split = string.split(value, "\n")
		local indented = {}
		for _, v in split do
			table.insert(indented, `	{v}`)
		end
		table.insert(txt, table.concat(indented, "\n"))
	end
	table.insert(txt, "}")
	
	local entryText = table.concat(txt, "\n")

	ScriptEditorService:UpdateSourceAsync(debugFile, function(src: string)
		-- Find the position to insert (before the closing ]]
		local insertPos = src:find("%]%]")
		if insertPos then
			-- Insert the new entry before the closing block comment
			local newSrc = src:sub(1, insertPos - 1) .. entryText .. "\n" .. src:sub(insertPos)
			return newSrc
		else
			-- If no closing block comment found, just append
			return src .. entryText .. "\n"
		end
	end)
end

function Editor.resetDebugFile()
	local debugFile = getDebugFile()
	Editor.i_assert(debugFile ~= nil, "Attempt to reset debug file, but no debug file was found")
	
	ScriptEditorService:UpdateSourceAsync(debugFile, function()
		return "--[[\n\n]]"
	end)
end

function Editor.track<T>(scope: string, item: T): T
	if not Editor.PluginValues or not item then error("track failed") end
	local tbl = Editor.PluginValues.tracker[scope]
	
	if not tbl then
		tbl = {}
		Editor.PluginValues.tracker[scope] = tbl
	end
	table.insert(tbl, item::any)
	return item
end

function Editor.clean(scope: string)
	if not Editor.PluginValues or not Editor.PluginValues.tracker[scope] then 
		Editor.internfail(`Unknown tracker scope {scope}`)
		return 
	end
	for _, v in Editor.PluginValues.tracker[scope] do
		Destructors[typeof(v)](v)
	end
	table.clear(Editor.PluginValues.tracker[scope])
	Editor.PluginValues.tracker[scope] = nil
end

function Editor.cleanAll()
	if not Editor.PluginValues then 
		Editor.internfail("No plugin values")
		return 
	end
	for scope, v in Editor.PluginValues.tracker do
		for _, item in v do
			Destructors[typeof(item)](item)
		end
		table.clear(v)
		Editor.PluginValues.tracker[scope] = nil
	end
	table.clear(Editor.PluginValues.tracker)
end

function Editor.t_assert<T>(paramName: string, v: T, expected: string | (...any) -> boolean, typeName: string?)
	if typeof(expected) == "string" then
		Editor.i_assert(t[expected](v), `From '{debug.info(3, "n")}': Expected '{expected}' for '{paramName}', got '{typeof(v)}' ({v})`)
	elseif typeof(expected) == "function" then
		Editor.i_assert(expected(v), `From '{debug.info(3, "n")}': Expected '{typeName or "unknown"}' for '{paramName}', got '{typeof(v)}' ({v})`)
	end
	return v
end

function Editor.i_assert<T>(c: T, msg: string?): T
	if not c then
		Editor.internfail(msg)
	end
	return c
end

function Editor.e_assert<T>(c: T, msg: string?): T
	if not c then
		Editor.fail(msg)
	end
	return c
end

function Editor.internfail(msg: string?)
	error(`\n<SimpleComplete !INTERNAL FAIL!>\n {msg}\n`, 0)
end

function Editor.fail(msg: string?)
	error(`\n<SimpleComplete !FAIL!>\n {msg}\n`, 0)
end

function Editor.success(msg: string?)
	warn(`\n<SimpleComplete>\n {msg}\n`)
end

export type HashedDoc = typeof(Editor.hashDoc(game::ScriptDocument))

return Editor