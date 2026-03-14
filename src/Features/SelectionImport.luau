--!optimize 2
--!strict

--?module-ancestors {script.Parent.Parent.Utilities}

--[[
	Instance Selection Automatic Imports
	
	NOTES:
		[191]: task.wait() needs to be done before doing any operations related to ScriptDocument source, otherwise the operations wouldn't
		be using the latest version of the source.
		
		[152]: Import order is still fricked up sometimes, fix that
]]

local Selection = game:GetService("Selection")
local ScriptEditorService = game:GetService("ScriptEditorService")

local main = script.Parent.Parent
local utilities = main.Utilities

local Editor = require(main.Editor)
local InstancePath = require(utilities.InstancePath)
local Cursor = require(utilities.Cursor)
local TextValidator = require(utilities.TextValidator)

local PluginValues: Editor.PluginValues

local function insertImport(doc: ScriptDocument, cursorPos: Editor.CursorPosition, cursorText: string, docValue: Editor.DocumentValue, inst: Instance, tbl: {}, 
	defined, nameToPath, itypes
)
	local existingImportPositions = docValue.moduleExistingImportPositions
	
	local name = inst.Name
	
	local path = `game.{inst:GetFullName()}`
	local findShortestPath = Editor.getSetting(doc, "FindShortestPath")
	
	local relativePath = string.gsub(inst:GetFullName(), "^game%.?", "")
	local fullPath = `game.{relativePath}`
	
	if findShortestPath == "true" then
		local scriptRelativePath = InstancePath.findScriptRelativePath("game", inst, doc:GetScript())
		fullPath = #scriptRelativePath < #fullPath and scriptRelativePath or fullPath
	end
	
	local transformService = PluginValues.transforms.service
	local _, endChar, service = string.find(fullPath, "game%.([^%.]+)")
	
	local importType = inst:IsA("ModuleScript") and "module" or "selection"
	local isService = endChar and string.sub(fullPath, endChar + 2) == ""
	
	if isService then
		if defined[service] then
			return
		end
		
		fullPath = `game.{service}`
		importType = "service"
	end
	if endChar and service and not isService then
		local serviceVar = string.match(cursorText, `local%s+([%w_]-)%s*=%s*game:GetService%s*%(%s*["'\`]{service}["'\`]%s*%)%s-`)
		
		local rest = string.sub(fullPath, endChar + 2)
		if serviceVar or defined[service] then
			fullPath = `{serviceVar or defined[service]}.{rest}`
		elseif not defined[service] then
			local serviceName = service
			if transformService then
				serviceName = TextValidator.invalidNameToValid(transformService(serviceName))
			end
			defined[service] = serviceName
			
			table.insert(tbl, {
				importType = "service",
				name = serviceName,
				path = `game.{service}`
			})
			fullPath = `{serviceName}.{rest}`
		end
	end
	
	itypes[name] = service
	nameToPath[name] = fullPath
	
	table.insert(tbl, {
		importType = importType,
		name = name,
		path = fullPath
	})
end

local function selectionImports(doc: ScriptDocument, changes: {Editor.DocumentChange})
	if doc:IsCommandBar() then return end
	local change = changes[1]

	local cursorPos = change.range.start
	local linecl, c = Cursor.linecharclamp(doc, cursorPos.line, cursorPos.character)

	local hash = Editor.hashDoc(doc)
	if not hash then return end

	local linetext = doc:GetLine(linecl)

	Editor.setCasingConfig("Selection", Editor.getSetting(doc, "ImportTransformSelection"))

	local docValue = Editor.DocumentValues[hash]
	
	local shorthand = Editor.getSetting(doc, "SelectionImportShorthand")
	local prefix = Cursor.checkShorthand(doc, cursorPos, shorthand, true)
	if not prefix then return end

	if Cursor.isInNonImportContext(doc, linecl, c) then
		return
	end

	local selected = Selection:Get()
	local source = doc:GetText(1, 1, linecl, c)

	local defined = {}
	local imported: {{importType: string, name: string, path: string}} = {}

	local nameToPath = {}
	local importPositions: {[string]: {line: number, startChar: number, endChar: number}} = {}
	local itypes = {}

	for i, v in selected do
		insertImport(doc, cursorPos, source, docValue, v, imported, defined, nameToPath, itypes)
	end
	
	linecl = Cursor.lineclamp(doc, cursorPos.line)
	local clampedStart = Cursor.charclamp(doc, linecl, cursorPos.character - #shorthand)
	local clampedEnd = Cursor.charclamp(doc, linecl, cursorPos.character + 1)
	
	pcall(doc.EditTextAsync, doc,"", linecl, clampedStart, linecl, clampedEnd)
	task.wait() -- Wait for document to update (see note [191])
	
	cursorPos.character = clampedStart
	table.sort(imported, function(a, b)
		local atype = a.importType
		local btype = b.importType

		if atype == "service" and (btype == "module" or btype == "selection") then
			return true
		elseif atype == "module" and (btype == "selection") then
			return false
		elseif atype == "selection" and btype == "module" then
			return true
		end
		return false
	end)

	local findSharedPath = Editor.getSetting(doc, "FindSharedPath")
	local totalLinesAdded = 0

	local transforms = PluginValues.transforms
	for _, v in imported do
		local itype = v.importType
		local findPos
		if itype == "module" then
			findPos = Cursor.findModuleImportPosition
		elseif itype == "service" then
			findPos = Cursor.findServiceImportPosition
		elseif itype == "selection" then
			findPos = Cursor.findSharedVarImportPosition
		end

		local originalPath = v.path
		task.wait()
		local currentSource = doc:GetText()
		linecl, c = Cursor.linecharclamp(doc, cursorPos.line, cursorPos.character)

		local insertLine, insertChar = findPos(doc, cursorPos)

		if findSharedPath == "true" then
			local sharedPath = InstancePath.findSharedPath(currentSource, v.path)
			if sharedPath then
				v.path = sharedPath
			end
		end

		local service = v.path:match("^%w+%.(%w+)$")
		if service and v.path:match("([^.]+)") == "game" then
			v.path = `game:GetService("{service}")`
		end

		local transform = transforms[itype]

		local name = v.name
		if transform then
			name = transform(name)
		end
		name = TextValidator.invalidNameToValid(name)

		local sanitized = itype ~= "service" and TextValidator.sanitizePath(v.path) or v.path
		local stringRequirePath = InstancePath.tryIntoStringRequirePath(v.path)
		local stringRequireSetting = Editor.getSetting(doc, "UseStringRequires")
		
		local importText
		local schar, echar = 1, 1
		if itype == "module" then
			if stringRequirePath ~= v.path then
				if stringRequireSetting == "true" then
					importText = `local {name} = require("{stringRequirePath}")`
					schar = 20 + #name
					echar = 20 + #name + #sanitized
				elseif stringRequireSetting == "true_noparens" then
					importText = `local {name} = require "{stringRequirePath}"`
					schar = 19 + #name
					echar = 19 + #name + #sanitized
				else
					importText = `local {name} = require({sanitized})`
					schar = 18 + #name
					echar = 18 + #name + #sanitized
				end
			else
				importText = `local {name} = require({sanitized})`
				schar = 18 + #name
				echar = 18 + #name + #sanitized
			end
		else
			importText = `local {name} = {sanitized}`
			schar = 10 + #name
			echar = 10 + #name + #sanitized
		end
		local linesAdded = 1
		local needsExtraLine = not string.match(doc:GetLine(insertLine), "^%s*$")

		if needsExtraLine then
			importText = importText .. "\n\n"
			linesAdded = 2
		else
			importText = importText .. "\n"
		end
		
		nameToPath[name] = originalPath
		itypes[name] = itype

		for _, v in importPositions do
			if v.line >= insertLine then
				v.line += linesAdded
			end
		end

		importPositions[name] = {
			line = insertLine,
			startChar = schar,
			endChar = echar
		}
		
		doc:EditTextAsync(importText, insertLine, insertChar, insertLine, insertChar)
		totalLinesAdded += linesAdded
		cursorPos.line += linesAdded
		task.wait()
	end
	task.wait()
	source = doc:GetText()
	linecl, c = Cursor.linecharclamp(doc, cursorPos.line, cursorPos.character)

	local transform = PluginValues.transforms.sharedvar
	local variables, newPaths = InstancePath.findCommonPaths(source, nameToPath, transform)
	for i = 1, 3 do
		for varName, path in variables do
			task.wait()
			local line, char = Cursor.findSharedVarImportPosition(doc, cursorPos)
			local pos = importPositions[varName]

			if pos then
				newPaths[varName] = path
			else
				local text = `local {varName} = {path}`

				local linesAdded = 1
				if not string.match(doc:GetLine(line), "^%s*$") then
					text = text .. "\n\n"
					linesAdded = 2
				else
					text = text .. "\n"
				end

				for _, v in importPositions do
					if v.line >= line then
						v.line += linesAdded
					end
				end

				importPositions[varName] = {
					line = line,
					startChar = 10 + #varName,
					endChar = 10 + #varName + #path
				}
				
				doc:EditTextAsync(text, line, char, line, char)
				cursorPos.line += linesAdded
			end

			task.wait()
			source = doc:GetText()
			linecl, c = Cursor.linecharclamp(doc, cursorPos.line, cursorPos.character)
			cursorPos.line, cursorPos.character = linecl, c
		end

		task.wait()
		source = doc:GetText()
		variables, newPaths = InstancePath.findCommonPaths(source, nameToPath, transform)
	end
	for varName, newPath in newPaths do
		local varPos = importPositions[varName]
		if not varPos then continue end

		if itypes[varName] == "module" then continue end
		doc:EditTextAsync(newPath, varPos.line, varPos.startChar, varPos.line, varPos.endChar)
		task.wait()
	end
end

return {
	Name = script.Name,
	Enabled = false,
	
	Enable = function()
		if not Editor.PluginValues then return end
		PluginValues = Editor.PluginValues
		local set = PluginValues.commandListeners.set
		
		Editor.setCasingConfig("Selection", Editor.getSetting(nil, "ImportTransformSelection"))
		Editor.track("select-imports-connections", ScriptEditorService.TextDocumentDidChange:Connect(selectionImports))
		Editor.track("select-imports-connections", set.ImportTransformSelection:Connect(function(value)
			Editor.setCasingConfig("Selection", value)
		end))
	end,
	Disable = function()
		Editor.clean("select-imports-connections")
	end,
} :: Editor.Feature