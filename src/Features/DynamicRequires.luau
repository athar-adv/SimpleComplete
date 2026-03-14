--!strict
local main = script.Parent.Parent
local ScriptEditorService = game:GetService("ScriptEditorService")

local utilities = main.Utilities
local Editor = require(main.Editor)
local Cursor = require(utilities.Cursor)
local Path = require(utilities.InstancePath)

local PluginValues: Editor.PluginValues

local function updateRequirePaths(script: LuaSourceContainer & {Source: string}, renamedModule: ModuleScript, newName: string, oldName: string)
	local docValue = Editor.getDocValue(script)
	if not docValue then return end
	
	local source = script.Source
	local lines = string.split(source, "\n")
	local updatedSource = source
	local offset = 0
	local newlineIndex = docValue.newLineIndex or Cursor.buildNewlineIndex(source)
	
	for varName, importData in docValue.moduleExistingImports do
		local line, char, startChar, endChar = 0, 0, 0, 0 do
			if importData.RawPath:match("[^%.]+$") ~= oldName then continue end
			if not importData.Declaration.values then continue end
			local valnode = importData.Declaration.values.exprs[1].node
			if valnode.kind ~= "var" then continue end
			local var = valnode.var
			local root = var.root
			if root.kind ~= "name" then continue end
			local ident = root.tok.text
			if ident ~= "require" then continue end
			local suffix = var.suffixes[1]
			if not suffix or suffix.kind ~= "call" then continue end
			local arg = suffix.arg
			if arg.kind == "pack" then
				startChar = arg.parens.open.span.y
				endChar = arg.parens.close.span.x
				-- Get line and char from the first expression in the pack
				if arg.exprs and arg.exprs[1] then
					local firstExpr = arg.exprs[1].node
					if firstExpr.kind == "var" then
						local absPos = firstExpr.var.root.tok.span.x
						line, char = Cursor.findLineIndex(newlineIndex, absPos)
						char = absPos - char + 1 -- Convert to relative position in line
					end
				end
			elseif arg.kind == "string" then
				startChar = arg.tok.span.x
				endChar = arg.tok.span.y
				line, char = Cursor.findLineIndex(newlineIndex, startChar)
				char = startChar - char + 1 -- Convert to relative position in line
			end
		end
		
		local sharedPath = importData.RawPath
		local dataModelPath = Path.findRawPath(
			lines,
			line,
			char,
			sharedPath,
			nil,  -- prefix (optional)
			nil   -- suffix (optional)
		)
		
		if not dataModelPath or dataModelPath == "" then
			dataModelPath = sharedPath
		end
		local file = Path.getInstanceFromPath(dataModelPath:gsub("[^%.]+$", newName), script)
		if not file or file ~= renamedModule then continue end
		
		local newPath = Path.findSharedPath(source, "game."..file:GetFullName()) or "game."..file:GetFullName()
		if not newPath then continue end
		newPath = newPath:gsub("[^%.]+$", newName)
		
		local adjustedStart = startChar + offset
		local adjustedEnd = endChar + offset
		local oldPathText = updatedSource:sub(adjustedStart, adjustedEnd)
		local before = updatedSource:sub(1, adjustedStart)
		local after = updatedSource:sub(adjustedEnd + 1)

		updatedSource = before .. newPath .. after
		offset += #newPath - #oldPathText
	end
	if offset == 0 then return end
	Editor.setSrc(script, updatedSource)
	-- Reparse for new source
	Editor.parseFullFile(script)
end

return {
	Name = script.Name,
	Enabled = false,
	Enable = function()
		if not Editor.PluginValues then return end
		
		PluginValues = Editor.PluginValues
		
		function PluginValues.eventListeners.invokeDynamicRequires(module: ModuleScript, requiringScripts: {LuaSourceContainer}, oldName: string)
			local newName = module.Name
			if newName == oldName then return end
			
			for _, script in requiringScripts do
				local success, err = pcall(function()
					updateRequirePaths(script::any, module, newName, oldName)
				end)

				if not success then
					warn(`Failed to update require path in {script:GetFullName()}: {err}`)
				end
			end
		end
	end,
	Disable = function()
		PluginValues.eventListeners.invokeDynamicRequires = nil :: any
	end,
} :: Editor.Feature