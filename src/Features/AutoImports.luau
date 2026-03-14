--!strict
--!optimize 2

--?module-ancestors {script.Parent.Parent.Utilities}

--[[
	Module & Service Automatic Imports
	
	NOTES:
		[@ModuleCleanup]: Idrk if recalculating the best path everytime is bad or not but so far no big performance hits
		so I'm keeping it for the sake of simplicity
]]

local CollectionService = game:GetService("CollectionService")
local ScriptEditorService = game:GetService("ScriptEditorService")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

local main = script.Parent.Parent
local utilities = main.Utilities

local info = utilities.AutocompleteInfo
local DefaultServiceNames = require(info.DefaultServiceNames)
local DefaultServiceInfo = require(info.DefaultServiceInfo)

local Editor = require(main.Editor)
local Cursor = require(utilities.Cursor)
local TextValidator = require(utilities.TextValidator)
local InstancePath = require(utilities.InstancePath)

local DocumentValues: {[Editor.HashedDoc]: Editor.DocumentValue}
local PluginValues: Editor.PluginValues

local setCasingConfig = Editor.setCasingConfig

local VARNAME_ATTR = "SC_VarName"
local DOCSTR_ATTR = "SC_Docstring"
local CODESAMPLE_ATTR = "SC_CodeSample"

type DocumentValue = Editor.DocumentValue

-- Can be modified by casing transforms
local ServiceNames = table.clone(DefaultServiceNames)

local SERVICE_CALLBACK_TBL = {
	Service = function(transform)
		for i, v in DefaultServiceNames do
			ServiceNames[i] = TextValidator.invalidNameToValid(transform(v))
		end
	end,
	None = function()
		ServiceNames = table.clone(DefaultServiceNames)
	end,
}

local function setImportCasingConfig(doc: ScriptDocument?)
	setCasingConfig("Module", Editor.getSetting(doc, "ImportTransformModule"))
	setCasingConfig("Service", Editor.getSetting(doc, "ImportTransformService"), SERVICE_CALLBACK_TBL)
	setCasingConfig("SharedVar", Editor.getSetting(doc, "SharedPathVarTransform"))
end

local function isScriptClient(scr: LuaSourceContainer)
	if not scr then return false end
	return scr:IsA("LocalScript") or (scr:IsA("Script") and scr.RunContext == Enum.RunContext.Client)
end

local function findBestModulePath(
	doc: ScriptDocument, cursorText: string, child: Instance, parentName: string, ancestorPath: string, 
	findShortestPath: string, findSharedPath: string, findRelativePath: string
): string
	local relativePath = string.gsub(child:GetFullName(), parentName, "")
	local fullPath = `{ancestorPath}.{relativePath}`
	local shortestPath, sharedPath, scriptRelativePath

	if findRelativePath == "true" then
		scriptRelativePath = InstancePath.findScriptRelativePath(ancestorPath, child, doc:GetScript())
	end

	if findSharedPath == "true" then
		sharedPath = InstancePath.findSharedPath(cursorText, fullPath)
	end
	
	if findShortestPath == "true" then
		if sharedPath and #sharedPath < #fullPath then
			fullPath = sharedPath
		elseif scriptRelativePath and #scriptRelativePath < #fullPath then
			fullPath = scriptRelativePath
		end
	end
	
	return fullPath
end

local function processModule(
	transform: any, doc: ScriptDocument, cursorText: string, docValue: Editor.DocumentValue, child: ModuleScript, parentName, ancestorPath, 
	findShortestPath, findSharedPath, findRelativePath
)
	local moduleName = child.Name
	if docValue.storedRawPaths[child] == child:GetFullName() then return end

	local fullPath = findBestModulePath(
		doc, cursorText, child, parentName, ancestorPath, findSharedPath, findSharedPath, findRelativePath
	)
	
	local name = child.Name
	if transform then
		name = transform(name)
	end
	local valid = TextValidator.invalidNameToValid(name)
	
	docValue.modulePathsValid[moduleName] = fullPath
	docValue.moduleNameToFile[moduleName] = child
	docValue.moduleNamesRaw[moduleName] = true
	docValue.moduleNamesValid[child:GetAttribute(VARNAME_ATTR) or valid] = moduleName
	docValue.storedRawPaths[child] = child:GetFullName()
	task.wait()
end

local function scanForModules(doc: ScriptDocument, cursorText: string, docValue: DocumentValue, ancestors: {[Instance]: number}, paths: {string})
	local scr = doc:GetScript()
	--local scriptPath = "game." .. scr:GetFullName()

	local transform = PluginValues.transforms.module
	local moduleSearchMode = Editor.getSetting(doc, "ModuleSearchMode")
	local findShortestPath = Editor.getSetting(doc, "FindShortestPath")
	local findSharedPath = Editor.getSetting(doc, "FindSharedPath")
	local findRelativePath = Editor.getSetting(doc, "FindScriptRelativePath")

	local tagGroupsTuple = Editor.getSetting(doc, "ImportTagGroups", nil, true)
	local tagExcludeBehaviour = Editor.getSetting(doc, "TagExcludeBehaviour")

	local tagGroups = {}
	Cursor.setStringTuple(tagGroups, tagGroupsTuple)
	
	local appliedTagGroups = scr:GetTags()
	Cursor.insertStringTuple(appliedTagGroups, Editor.getSetting(doc, "AppliedTagGroups", nil, true))
	
	if isScriptClient(scr) then
		table.insert(appliedTagGroups, "Client")
	else
		table.insert(appliedTagGroups, "Server")
	end
	
	local notModules = {}
	for tag in tagGroups do
		if not table.find(appliedTagGroups, tag) then continue end
		
		local items = CollectionService:GetTagged(tag)
		for _, child in items do
			if child == scr then continue end
			if not child:IsA("ModuleScript") then
				table.insert(notModules, child)
				continue
			end
			processModule(
				transform, doc, cursorText, docValue, child, "^game%.?", "game", 
				findShortestPath, findSharedPath, findRelativePath
			)
		end
	end
	
	local docTagGroupsSet = {}
	for _, v in appliedTagGroups do
		if tagGroups[v] then
			docTagGroupsSet[v] = true
		end
	end
	
	local numOfAncestors = #paths
	for _, child in notModules do
		numOfAncestors += 1
		table.insert(paths, `game.{child:GetFullName()}`)
		ancestors[child] = numOfAncestors
	end
	
	for ancestor, i in ancestors do
		local ancestorChildren: {Instance} = moduleSearchMode == "children" 
			and ancestor:GetChildren() or ancestor:GetDescendants()

		local parentName = `^{ancestor:GetFullName()}%.?`
		local ancestorPath = paths[i]
		
		for _, child in ancestorChildren do
			if child == scr then continue end
			if not child:IsA("ModuleScript") then continue end
			
			-- Tag group exclusion
			if tagExcludeBehaviour == "otherGroups" then
				local hasCommonTag = true
				for _, v in child:GetTags() do
					if tagGroups[v] and not docTagGroupsSet[v] then
						hasCommonTag = false
						break
					end
				end
				if not hasCommonTag then continue end
			elseif tagExcludeBehaviour == "all" then
				local hasGroupTag = false
				for _, v in child:GetTags() do
					if tagGroups[v] then
						hasGroupTag = true
						break
					end
				end
				if hasGroupTag then continue end
			end
			
			processModule(
				transform, doc, cursorText, docValue, child, parentName, ancestorPath, 
				findShortestPath, findSharedPath, findRelativePath
			)
		end
	end
end

local function refreshModules(doc: ScriptDocument, docValue: DocumentValue, cursorText: string)
	if doc:IsCommandBar() then return end
	local scr = doc:GetScript()

	local ancestorPaths = {}

	local m = Editor.getSetting(doc, "ModuleAncestors", nil, true)
	if m and m ~= "" then
		Cursor.insertStringTuple(ancestorPaths, m)
	end
	
	local ancestorInstances = {}
	local a = Editor.getSetting(doc, "AncestorIncludeTags", nil, true)
	
	if a and a ~= "" then
		local includeTags = {}
		Cursor.insertStringTuple(includeTags, a)
		
		for _, tag in includeTags do
			local ancestors = CollectionService:GetTagged(tag)
			for _, v in ancestors do
				table.insert(ancestorPaths, `game.{v:GetFullName()}`)
			end
		end
	end
	if #ancestorPaths > 0 then
		for i, ancestorPath in ancestorPaths do
			local instance = InstancePath.getInstanceFromPath(ancestorPath, doc:GetScript())
			if not instance then continue end
			ancestorInstances[instance] = i
		end
	end
	
	docValue.registeredAncestors = ancestorInstances
	
	local findSharedPath = Editor.getSetting(doc, "FindSharedPath")
	local findRelativePath = Editor.getSetting(doc, "FindScriptRelativePath")

	-- Remove modules that no longer exist in any registered ancestor
	for validName, moduleName in docValue.moduleNamesValid do
		local found = false
		local module = docValue.moduleNameToFile[moduleName]
		if not module then continue end

		-- Check if module still exists in another registered ancestor
		for ancestor in docValue.registeredAncestors do
			found = module:IsDescendantOf(ancestor)
			if found then break end
		end
		
		local newPath = findBestModulePath(
			doc, cursorText, module, "^game%.?", "game", 
			findSharedPath, findSharedPath, findRelativePath
		)
		
		local varName = module:GetAttribute(VARNAME_ATTR)
		local varNameChanged = if varName ~= nil then varName ~= validName else false
		local nameChanged = module.Name ~= moduleName
		local pathChanged = module:GetFullName() ~= docValue.storedRawPaths[module]
		local validNameChanged = TextValidator.invalidNameToValid(moduleName) ~= validName
		
		-- If the module hasn't changed AT ALL, continue
		if found 
			and not validNameChanged 
			and not nameChanged 
			and not pathChanged 
			and not varNameChanged 
			and newPath == docValue.modulePathsValid[moduleName] 
		then continue end

		docValue.modulePathsValid[moduleName] = nil
		docValue.moduleNameToFile[moduleName] = nil
		docValue.moduleNamesRaw[moduleName] = nil
		docValue.moduleNamesValid[validName] = nil
		docValue.storedRawPaths[module] = nil
		task.wait()
	end

	scanForModules(doc, cursorText, docValue, ancestorInstances, ancestorPaths)
end

local function ascending(a: string, b: string) return a > b end
local function descending(a: string, b: string) return a < b end
local function ascendinglen(a: string, b: string) return #a > #b end
local function descendinglen(a: string, b: string) return #a < #b end

local function sortImports(doc: ScriptDocument, mode: string)
	local source = doc:GetText()
	local lines = source:split("\n")

	local serviceImports, moduleImports = {}, {}
	local serviceStart, moduleStart = nil, nil
	local serviceEnd, moduleEnd = nil, nil
	local lastDirectiveLine = nil

	for i, line in lines do
		if line:match("^%s*%-%-!%S") then
			lastDirectiveLine = i
		elseif line:match("^%s*local%s+[%w_]+%s*=%s*game:GetService%s*%(") then
			serviceStart = serviceStart or i
			serviceEnd = i
			table.insert(serviceImports, line)
		elseif line:match("^%s*local%s+[%w_]+%s*=%s*require%s*%(") then
			moduleStart = moduleStart or i
			moduleEnd = i
			table.insert(moduleImports, line)
		end
	end

	if #serviceImports == 1 and #moduleImports == 1 then return end

	local sortFunc
	if not string.match(mode, "length") then
		sortFunc = (mode == "descending") and descending or ascending
	else
		sortFunc = (mode == "descending_length") and descendinglen or ascendinglen
	end
	if not sortFunc then return end

	local sortedServiceImports = table.clone(serviceImports)
	local sortedModuleImports = table.clone(moduleImports)
	table.sort(sortedServiceImports, sortFunc)
	table.sort(sortedModuleImports, sortFunc)

	local c1 = table.concat(sortedServiceImports, "\n")
	local c2 = table.concat(sortedModuleImports, "\n")

	if table.concat(serviceImports, "\n") ~= c1 then
		doc:EditTextAsync(c1, serviceStart, 1, serviceEnd, #lines[serviceEnd] + 1)
	end

	if table.concat(moduleImports, "\n") ~= c2 then
		doc:EditTextAsync(c2, moduleStart, 1, moduleEnd, #lines[moduleEnd] + 1)
	end
end

-- Helper: Handle shared path variables
local function handleSharedPathVars(doc: ScriptDocument, docValue: DocumentValue, source: string, cursorPos: Editor.CursorPosition, existingImportPositions: any)
	local identToPath = {}
	for name, v in docValue.moduleExistingImports do
		identToPath[name] = v.RawPath
	end

	local varsToDefine, newPaths = InstancePath.findCommonPaths(source, identToPath)
	local defined = {}
	local transform = PluginValues.transforms.sharedvar

	-- Lock editor if adding new variables
	if next(varsToDefine) then
		docValue.editorOnDocumentChangeDb = true
	end

	for name, path in varsToDefine do
		local sharedp = InstancePath.findSharedPath(source, path)
		if not sharedp then continue end

		local split = string.split(sharedp, ".")
		if #split == 1 then continue end

		defined[name] = true

		cursorPos.line = Cursor.lineclamp(doc, cursorPos.line)
		local insertLine, insertChar = Cursor.findSharedVarImportPosition(doc, cursorPos)

		-- Replace game.Service with game:GetService("Service")
		local s, e, service = string.find(sharedp, "game%.(%w+)")
		if service and e then
			sharedp = `game:GetService("{service}"){string.sub(sharedp, e + 1)}`
		end

		if transform then
			name = transform(name)
		end

		local importText = `local {name} = {sharedp}\n`
		local lineShift = 1

		if not string.match(doc:GetLine(insertLine), "^%s*$") then
			lineShift = 2
			importText ..= "\n"
		end

		-- Shift all line positions
		cursorPos.line += lineShift
		for _, v in existingImportPositions do
			v.line += lineShift
		end

		doc:EditTextAsync(importText, insertLine, insertChar, insertLine, insertChar)
	end

	-- Update existing paths
	for name, newPath in newPaths do
		local s, e, var = string.find(newPath, "([^.]+)")

		if var and not defined[var] then continue end
		if newPath == docValue.moduleSharedVarPaths[name] then continue end

		if transform and var and e then
			var = transform(var)
			newPath = var .. string.sub(newPath, e + 1)
		end

		local pos = existingImportPositions[name]
		if not pos then continue end

		docValue.moduleSharedVarPaths[name] = newPath
		newPath = TextValidator.sanitizePath(newPath)
		doc:EditTextAsync(newPath, pos.line, pos.startChar, pos.line, pos.endChar)
	end
end

-- Helper: Insert service import
local function insertServiceImport(doc: ScriptDocument, serviceName: string, cursorPos: Editor.CursorPosition)
	local index = table.find(ServiceNames, serviceName)
	if not index then return end

	local actualName = DefaultServiceNames[index]
	local insertLine, insertChar = Cursor.findServiceImportPosition(doc, cursorPos)

	local importText = `local {serviceName} = game:GetService("{actualName}")\n`
	local lineShift = 1

	if not string.match(doc:GetLine(insertLine), "^%s*$") then
		lineShift = 2
		importText ..= "\n"
	end
	cursorPos.line += lineShift

	doc:EditTextAsync(importText, insertLine, insertChar, insertLine, insertChar)
end

-- Helper: Define intermediate path segments
local function definePathSegments(doc: ScriptDocument, modulePath: string, cursorPos: Editor.CursorPosition, transformVar: Editor.Transform)
	local parts = string.split(modulePath, ".")
	local prevVarName = parts[1]
	local finalVarName = parts[1]

	for i = 2, #parts - 1 do
		local part = parts[i]
		local insertLine, insertChar = Cursor.findSharedVarImportPosition(doc, cursorPos)

		local varName = part
		if transformVar then
			varName = TextValidator.invalidNameToValid(transformVar(part))
		end

		local importText = `local {varName} = {prevVarName}.{part}\n`
		local lineShift = 1

		if not string.match(doc:GetLine(insertLine), "^%s*$") then
			lineShift = 2
			importText ..= "\n"
		end

		cursorPos.line += lineShift
		doc:EditTextAsync(importText, insertLine, insertChar, insertLine, insertChar)

		prevVarName = varName
		finalVarName = varName
	end

	if #parts > 2 then
		return finalVarName .. "." .. parts[#parts]
	end
	return modulePath
end

-- Helper: Insert module import
local function insertModuleImport(doc: ScriptDocument, docValue: DocumentValue, text: string, source: string, cursorPos: Editor.CursorPosition,
	transformService: Editor.Transform, transformVar: Editor.Transform)
	local moduleName = docValue.moduleNamesValid[text]
	local modulePaths = docValue.modulePathsValid
	if not modulePaths then return end

	local modulePath = modulePaths[moduleName]

	-- Handle game.Service conversion
	local _, endChar, service = string.find(modulePath, "game%.([^%.]+)")
	if endChar and service and not docValue.serviceExistingImports[service] then
		local serviceVar = string.match(source, `local%s+([%w_]-)%s*=%s*game:GetService%s*%(%s*["'\`]{service}["'\`]%s*%)%s-`)
		local rest = string.sub(modulePath, endChar + 2)

		if serviceVar then
			modulePath = `{serviceVar}.{rest}`
		else
			local insertLine, insertChar = Cursor.findServiceImportPosition(doc, cursorPos)
			local serviceName = service
			if transformService then
				serviceName = TextValidator.invalidNameToValid(transformService(serviceName))
			end

			local importText = `local {serviceName} = game:GetService("{service}")\n`
			local lineShift = 1

			if not string.match(doc:GetLine(insertLine), "^%s*$") then
				lineShift = 2
				importText ..= "\n"
			end

			cursorPos.line += lineShift
			doc:EditTextAsync(importText, insertLine, insertChar, insertLine, insertChar)
			modulePath = `{serviceName}.{rest}`
		end
	end

	-- Handle path segment definitions
	local shouldDefine = Editor.getSetting(doc, "DefineAllPathSegments")
	local stringRequirePath = InstancePath.tryIntoStringRequirePath(modulePath)
	local isStringRequire = stringRequirePath ~= modulePath

	if shouldDefine == "true" and not isStringRequire then
		modulePath = definePathSegments(doc, modulePath, cursorPos, transformVar)
	end

	-- Insert the final require statement
	local insertLine, insertChar = Cursor.findModuleImportPosition(doc, cursorPos)
	local sanitized = TextValidator.sanitizePath(modulePath)
	local stringRequireSetting = Editor.getSetting(doc, "UseStringRequires")

	local importText
	if isStringRequire then
		if stringRequireSetting == "true" then
			importText = `local {text} = require("{stringRequirePath}")\n`
		elseif stringRequireSetting == "true_noparens" then
			importText = `local {text} = require "{stringRequirePath}"\n`
		else
			importText = `local {text} = require({sanitized})\n`
		end
	else
		importText = `local {text} = require({sanitized})\n`
	end

	local lineShift = 1
	if not string.match(doc:GetLine(insertLine), "^%s*$") then
		lineShift = 2
		importText ..= "\n"
	end

	cursorPos.line += lineShift
	doc:EditTextAsync(importText, insertLine, insertChar, insertLine, insertChar)
end

-- This function is connected to ScriptEditorService.TextDocumentDidChange
local function handleAutoImportDefinitions(doc: ScriptDocument, changes: {Editor.DocumentChange})
	if doc:IsCommandBar() then return end

	local change = changes[1]
	if not change then return end

	local hash = Editor.hashDoc(doc)
	if not hash then return end

	local text = change.text
	local start, strEnd, void = string.find(text, "([\0]+)")

	local startPos = change.range.start
	local cursorPos = change.range["end"]
	local selectionLine = doc:GetSelection()
	
	local docValue = Editor.getDocValue(doc)
	local existingImportPositions = docValue.moduleExistingImportPositions

	-- Module refresh (throttled)
	local refreshRate = tonumber(Editor.getSetting(doc, "ModuleRefreshRate")) or 1
	local now = os.clock()
	if not docValue.lastModuleRefresh or now - docValue.lastModuleRefresh > refreshRate then
		docValue.lastModuleRefresh = now
		
		task.defer(function()
			local linecl, charcl = Cursor.linecharclamp(doc, cursorPos.line, cursorPos.character)
			local source = doc:GetText(1, 1, linecl, charcl)
			
			refreshModules(doc, docValue, source)
			setImportCasingConfig(doc)

			local declareSharedPath = Editor.getSetting(doc, "UseSharedPathVars")
			if declareSharedPath == "true" then
				handleSharedPathVars(doc, docValue, source, cursorPos, existingImportPositions)
			end

			-- Cleanup unused shared var paths
			for label in docValue.moduleSharedVarPaths do
				if not docValue.moduleExistingImports[label] then
					docValue.moduleSharedVarPaths[label] = nil
				end
			end
		end)
	end
	
	if not strEnd then return end
	-- Early exit: only proceed if this is an import trigger
	if not void or not start or start ~= 1 or strEnd > 2 then return end
	if selectionLine ~= startPos.line then
		return
	end

	-- Extract the actual import name
	local l = #text
	text = string.sub(text, strEnd + 1)

	local isService = void == PluginValues.constants.serviceId and table.find(ServiceNames, text) ~= nil
	local isModule = void == PluginValues.constants.moduleId and docValue.moduleNamesValid and docValue.moduleNamesValid[text] ~= nil
	if not isService and not isModule then return end

	-- Check if already imported
	if isService and docValue.serviceExistingImports[text] then return end
	if isModule and docValue.moduleExistingImports[text] then return end

	-- Get transforms once
	local transformService = PluginValues.transforms.service
	local transformVar = PluginValues.transforms.sharedvar

	if isService then
		insertServiceImport(doc, text, cursorPos)
	elseif isModule then
		local linecl, charcl = Cursor.linecharclamp(doc, cursorPos.line, cursorPos.character)
		local source = doc:GetText(1, 1, linecl, charcl)
		
		insertModuleImport(doc, docValue, text, source, cursorPos, transformService, transformVar)
	end

	-- Replace the trigger text (use cursorPos.line which has been updated by helpers)
	local blank = Editor.getSetting(doc, "ReplaceImportWithBlank")
	local replaceText = blank == "true" and "" or text

	local clampedEnd = Cursor.charclamp(doc, cursorPos.line, startPos.character + l)
	local clampedStart = Cursor.charclamp(doc, cursorPos.line, startPos.character)

	doc:EditTextAsync(replaceText, cursorPos.line, clampedStart, cursorPos.line, clampedEnd)

	-- Sort imports if enabled
	local importSortingMode = Editor.getSetting(doc, "ImportSort")
	if importSortingMode ~= "off" then
		sortImports(doc, importSortingMode)
	end
end

local function moduleAutoImports(request: Editor.AutocompleteRequest, response: Editor.AutocompleteResponse, prefix: string)
	local doc = request.textDocument.document
	if not doc then return end
	
	local pos = request.position

	local docValue = DocumentValues[Editor.hashDoc(doc)]
	if not docValue then return end

	local replace = {
		start = {
			line = pos.line,
			character = pos.character - #prefix
		},
		["end"] = pos
	}

	local existingImports = docValue.moduleExistingImports
	local scr = doc:GetScript()
	
	for validName, rawName in docValue.moduleNamesValid do
		if existingImports[validName] then continue end
		local file = docValue.moduleNameToFile[rawName]
		if isScriptClient(scr) and (file:IsDescendantOf(ServerScriptService) or file:IsDescendantOf(ServerStorage)) then
			continue
		end
		local path = docValue.modulePathsValid[rawName]
		local docstring = file:GetAttribute(DOCSTR_ATTR)

		local item: Editor.AutocompleteItem = {
			label = validName,
			kind = Enum.CompletionItemKind.EnumMember,
			detail = path,
			documentation = {
				value = `{docstring or ""}{Editor.ImportDocstringId}`
			},
			codeSample = file:GetAttribute(CODESAMPLE_ATTR),
			textEdit = {
				newText = `{PluginValues.constants.moduleId}{validName}`,
				replace = replace
			}
		}

		table.insert(response.items, item)
	end
end

local function serviceAutoImports(request: Editor.AutocompleteRequest, response: Editor.AutocompleteResponse, prefix: string)
	local doc = request.textDocument.document
	if not doc then return end

	local pos = request.position
	
	local docValue = DocumentValues[Editor.hashDoc(doc)]
	if not docValue then return end

	local replace = {
		start = {
			line = pos.line,
			character = pos.character - #prefix
		},
		["end"] = pos
	}

	local existingImports = docValue.serviceExistingImports
	local scr = doc:GetScript()

	for i, name in ServiceNames do
		local default = DefaultServiceNames[i]
		if existingImports[name] then continue end
		if isScriptClient(scr) and (default == "ServerScriptService" or default == "ServerStorage") then
			continue
		end
		local serviceInfo = DefaultServiceInfo[default]

		local item: Editor.AutocompleteItem = {
			label = name,
			kind = Enum.CompletionItemKind.Text,
			detail = name,
			documentation = {
				value = `{serviceInfo.docstring}{Editor.ImportDocstringId}`
			},
			learnMoreLink = serviceInfo.learnMoreLink,
			textEdit = {
				newText = `{PluginValues.constants.serviceId}{name}`,
				replace = replace
			}
		}

		table.insert(response.items, item)
	end
end

local function imports(request: Editor.AutocompleteRequest, response: Editor.AutocompleteResponse)
	local doc = request.textDocument.document
	if not doc then return end

	local pos = request.position
	
	local shorthand = Editor.getSetting(doc, "ImportShorthand")
	local prefix = Cursor.checkShorthand(doc, pos, shorthand)
	
	if not prefix then return end
	
	local isInvalid, context = Cursor.isInNonImportContext(doc, pos.line, pos.character)
	if isInvalid then
		return
	end
	
	if shorthand ~= "" and shorthand ~= "nil" then
		Cursor.clearOtherItems(Editor, response)
	end
	
	moduleAutoImports(request, response, prefix)
	serviceAutoImports(request, response, prefix)
	
	return response
end

return {
	Name = script.Name,
	Enabled = false,

	Enable = function()
		if not Editor.PluginValues then return end
		DocumentValues = Editor.DocumentValues
		PluginValues = Editor.PluginValues

		local set = PluginValues.commandListeners.set
		
		Editor.registerAutocomplete("auto-imports", PluginValues.completionPriorities.autoImports, imports)

		setImportCasingConfig()
		
		for _, v in ScriptEditorService:GetScriptDocuments() do
			setImportCasingConfig(v)
		end
		
		Editor.track("auto-import-connections", ScriptEditorService.TextDocumentDidChange:Connect(function(doc, changes: {Editor.DocumentChange})
			local start = os.clock()
			handleAutoImportDefinitions(doc, changes)
			
			if Editor.getSetting(doc, "PrintCompletionTime") == 'true' then
				warn(`connection [autoImports-onDocumentChange]: {os.clock() - start}`)
			end
		end))
		Editor.track("auto-import-connections", set.ImportTransformModule:Connect(function(value)
			setCasingConfig("Module", value)
		end))
		Editor.track("auto-import-connections", set.ImportTransformService:Connect(function(value)
			setCasingConfig("Service", value, SERVICE_CALLBACK_TBL)
		end))
		Editor.track("auto-import-connections", set.SharedPathVarTransform:Connect(function(value)
			setCasingConfig("SharedVar", value)
		end))
	end,
	Disable = function()
		Editor.clean("auto-import-connections")
		Editor.deregisterAutocomplete("auto-imports")
	end,
} :: Editor.Feature