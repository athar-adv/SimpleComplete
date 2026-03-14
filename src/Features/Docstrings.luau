--!optimize 2
--!strict

local ScriptEditorService = game:GetService("ScriptEditorService")

local main = script.Parent.Parent
local utilities = main.Utilities

local Editor = require(main.Editor)
local Cursor = require(utilities.Cursor)
local TextValidator = require(utilities.TextValidator)
local InstancePath = require(utilities.InstancePath)

local visit = require(utilities.Luaup.visit)
local cst = require(utilities.Luaup.cst)

-- Stupid :(
local r = table.concat({"r", "e", "q", "u", "i", "r", "e"})
local rp = `local%s+([%w_]+)%s-=%s-{r}%((.-)%)`

local DocumentValues: {[Editor.HashedDoc]: Editor.DocumentValue}
local PluginValues: Editor.PluginValues

local function insertTag(item: Editor.AutocompleteItem, tag: Enum.CompletionItemTag)
	local tags = item.tags :: {Enum.CompletionItemTag}
	if not tags then
		tags = {}
		item.tags = tags
	end
	
	if not table.find(tags, tag) then
		table.insert(tags, tag)
	end
end

local Tags: {[string]: (request: Editor.AutocompleteRequest, item: Editor.AutocompleteItem) -> ()} = {
	["deprecated"] = function(request, item)
		insertTag(item, Enum.CompletionItemTag.Deprecated)
	end,
	["client_only"] = function(request, item)
		if not request.textDocument then return end
		local file = request.textDocument.script
		if not file then return end
		
		-- Script is local
		if file:IsA("ModuleScript") or file:IsA("LocalScript") or (file:IsA("Script") and file.RunContext == Enum.RunContext.Client) then
			return
		end
		insertTag(item, Enum.CompletionItemTag.ClientServerBoundaryViolation)
	end,
	["server_only"] = function(request, item)
		local file = request.textDocument.script
		if not file then return end
		
		-- Script is server
		if file:IsA("ModuleScript") or (file:IsA("Script") and file.RunContext ~= Enum.RunContext.Client) and not file:IsA("LocalScript") then
			return
		end
		insertTag(item, Enum.CompletionItemTag.ClientServerBoundaryViolation)
	end,
	["plugin_only"] = function(request, item)
		insertTag(item, Enum.CompletionItemTag.PluginPermissions)
	end,
	["cmd_line_only"] = function(request, item)
		insertTag(item, Enum.CompletionItemTag.CommandLinePermissions)
	end,
	["corescript_only"] = function(request, item)
		insertTag(item, Enum.CompletionItemTag.RobloxPermissions)
	end,
	["cursor_after_parens"] = function(request, item)
		insertTag(item, Enum.CompletionItemTag.AddParens)
	end,
	["cursor_in_parens"] = function(request, item)
		insertTag(item, Enum.CompletionItemTag.PutCursorInParens)
	end,
	["cursor_before_end"] = function(request, item)
		insertTag(item, Enum.CompletionItemTag.PutCursorBeforeEnd)
	end,
}

local Attributes: {[string]: (request: Editor.AutocompleteRequest, item: Editor.AutocompleteItem, value: any, persistent: any) -> ()} = {
	["override_docstring #string"] = function(request, item, docstring)
		item.documentation = {value = docstring}
	end,
	["code_sample #string"] = function(request, item, codeSample)
		item.codeSample = codeSample
	end,
	["learn_more #string"] = function(request, item, link)
		item.learnMoreLink = link
	end,
	["preselect #bool"] = function(request, item, preselect)
		item.preselect = preselect
	end,
	["detail #string"] = function(request, item, detail)
		item.detail = detail
	end,
	["num_overloads #number"] = function(request, item, num)
		item.overloads = num
	end,
	["kind #string"] = function(request, item, name)
		local kind = Enum.CompletionItemKind:FromName(name)
		if kind then
			item.kind = kind
		end
	end,
	["label #string"] = function(request, item, name)
		item.label = name
	end,
	["param #string"] = function(request, item, param, persistent)
		if not persistent.paramIndex then return end
		local values = string.split(param, " ")
		local name, paramDescription = values[1], values[2] or ""
		
		local doc = request.textDocument.document
		if not doc then return end
		
		local pos = request.position
		local id = persistent.paramIndex
		persistent.paramIndex += 1
		
		if id == persistent.commaIndex then
			if not item.documentation then return end
			item.documentation.value ..= `<strong>{name}</strong>: {paramDescription}`
		end
	end,
}

local attributePatterns = {}
for pattern, callback in Attributes do
	local attrName, attrType = pattern:match("(.-)%s+#(.+)")
	--if not attrName then
	--	attrName, attrType = pattern:match("(@.-)%s+#(.+)")
	--end

	if attrName and attrType then
		attributePatterns[attrName] = {
			type = attrType,
			callback = callback,
			--singleLinePattern = `@{attrName}%s*%$(.-)%$`,
			--multiLinePattern = `@{attrName}%s*%$%$%s*(.-)%s*%$%$`,
		}
	end
end

local function cleanDocString(docstring)
	if not docstring then return "" end
	return docstring
		:gsub("<doc><br>%s*", "")
		:gsub("<doc>%s*", "")
		:gsub("<p>", "")
		:gsub("</p>", "")
		:gsub("<br>", "\n")
end

local function processDocstring(persistent: any, request: Editor.AutocompleteRequest, item: Editor.AutocompleteItem, docstring: string)
	docstring = cleanDocString(docstring).."\n"
	
	if docstring == nil then return docstring end
	
	for tagName in string.gmatch(docstring, "@(.-)%f[^%w%p]") do
		if attributePatterns[tagName] then continue end
		if not Tags[tagName] then continue end
		
		Tags[tagName](request, item)
	end
	for attrName, delim, start in string.gmatch(docstring, "@([%w%p]-)%s*([$%s])()") do
		if not delim then continue end
		local value = string.match(docstring, `(.-){delim:match("%s") and "[\n\r]" or "%$"}`, start)
		if not value then continue end
		
		local patternInfo = attributePatterns[attrName]
		if not patternInfo then continue end
		
		value = TextValidator.getIndentNormalized(value)
		
		local typedValue = value :: any
		
		local attrType = patternInfo.type
		if attrType == "number" then
			typedValue = tonumber(value)
		elseif attrType == "bool" then
			typedValue = value == "true"
		end
		
		patternInfo.callback(request, item, typedValue, persistent)
	end
	
	return docstring
		:gsub("@([%w%p]-)%s*%$(.-)%$", "")
		:gsub("(@[%w%p]-%s*.-[\n\r])", "")
		--:gsub("(@[%w%p]-%s*.-%f[^%s%w%p])", "")
		:gsub("@(.-)%f[^%w%p]", "")
		:gsub("^%s*<br>%s*", "")
		:gsub("<br>%s*<br>", "<br>")
		:match("^%s*(.-)%s*$") or ""
end

local function parseIdentifierDocstrings(source): {[string]: string}
	local docstrings = {}
	
	local function process(docstringContent: string?, afterDocstring: string?)
		if not afterDocstring or not docstringContent then return end
		local identifier = afterDocstring:match("\n%s*local%s+([%w_]+)") or
			afterDocstring:match("\n%s*([%w_]+)%s*=") or
			afterDocstring:match("\n%s*([%w_]+)[,\n]")

		if identifier then
			docstrings[identifier] = docstringContent
		end
	end
	for docstringContent, afterDocstring in string.gmatch(source, "%-%-%[%[<doc>(.-)%]%]([^\n]*\n%s*[^\n]*)") do
		process(docstringContent, afterDocstring)
	end
	for docstringContent, afterDocstring in string.gmatch(source, "%-%-%-(.-)([^\n]*\n%s*[^\n]*)") do
		process(docstringContent, afterDocstring)
	end
	
	return docstrings
end

return {
	Name = script.Name,
	Enabled = false,
	
	Enable = function()
		-- TEMPORARILY DISABLED
		if true then return end
		if not Editor.PluginValues then return end
		DocumentValues = Editor.DocumentValues
		PluginValues = Editor.PluginValues
		
		Editor.registerAutocomplete("function-docstrings", 10, function(request, response)
			local persistent = {}
			for _, item in response.items do
				if item.kind ~= Enum.CompletionItemKind.Function then continue end
				if not item.documentation then continue end
				
				item.documentation.value = processDocstring(persistent, request, item, item.documentation.value)
			end
			return
		end)
		Editor.registerAutocomplete("identifier-docstrings", 10, function(request, response)
			if not request.textDocument or not request.textDocument.document then
				return
			end
			local doc = request.textDocument.document
			if not doc then return end
			if doc:IsCommandBar() then return end
			
			local itemNameToItem = {}
			for _, v in response.items do
				itemNameToItem[v.label] = v
			end

			local docValue = Editor.getDocValue(doc)
			local persistent = {}
			
			type CommentItem = {
				comment: cst.Trivia,
				kind: "variable",
				path: {string},
				sourceFile: string
			} | {
				comment: cst.Trivia,
				kind: "field",
				path: {string},
				sourceFile: string
			}

			local comments = {} :: {
				[string]: {CommentItem}
			}
			
			local function collectDocstringsFromDocument(targetDoc: ScriptDocument | LuaSourceContainer, sourceFilePath, returnVarAssigneeNames: {string}?)
				if targetDoc:IsA("LuaSourceContainer") then
					Editor.parseFullFile(targetDoc)
				end
				local targetDocValue = Editor.getDocValue(targetDoc)
				if not targetDocValue then return end
				
				local function processTableFields(tbl, currentPath, sourceFile)
					for _, pair in tbl.fields do
						local field = pair.node
						if field.kind ~= "namekey" then continue end

						local fieldName = field.name.text
						local fieldPath = {}
						for i = 1, #currentPath do
							fieldPath[i] = currentPath[i]
						end
						table.insert(fieldPath, fieldName)

						-- Check for comments on this field
						for _, v in field.name.trivia do
							if v.kind ~= "comment" then continue end

							if not comments[fieldName] then
								comments[fieldName] = {}
							end

							table.insert(comments[fieldName], {
								comment = v,
								kind = "field",
								path = fieldPath,
								sourceFile = sourceFile
							})
						end
						
						-- If this field contains a nested table, recurse into it
						if field.value and field.value.kind == "table" then
							processTableFields(field.value.table, fieldPath, sourceFile)
						end
					end
				end
				
				for name, info in targetDocValue.existingOtherVariables do
					local decl = info.Declaration
					local expr = info.Expr
					local trivia = decl.local_tok.trivia
					for _, v in trivia do
						if v.kind ~= "comment" then continue end
						if not comments[name] then
							comments[name] = {}
						end
						table.insert(comments[name], {
							comment = v,
							kind = "variable",
							path = {name},
							sourceFile = sourceFilePath
						})
					end
					
					if expr.kind == "table" then
						processTableFields(expr.table, {name}, sourceFilePath)
					end
				end
				
				if not returnVarAssigneeNames then return end
				local lastStat = targetDocValue.cst and targetDocValue.cst.block.last_stat
				if not lastStat then return end

				local stat = lastStat.stat
				if stat.kind == "return" then
					local fexpr = stat.exprs[1]
					if not fexpr then return end
					local node = fexpr.node
					if node.kind == "var" then
						local root = node.var.root
						if root.kind ~= "name" then return end
						local originalName = root.tok.text
						local commentsList = comments[originalName]
						if not commentsList then return end
						
						for _, returnVarAssigneeName in returnVarAssigneeNames do
							comments[returnVarAssigneeName] = commentsList
							comments[originalName] = nil
							for _, comment in commentsList do
								table.remove(comment.path, 1)
								table.insert(comment.path, returnVarAssigneeName)
							end
						end
					end
				end
			end
			
			collectDocstringsFromDocument(doc, doc:GetFullName())
			local fileLines = {}
			for i = 1, doc:GetLineCount() do
				table.insert(fileLines, doc:GetLine(i))
			end
			
			local function collectDocstringsFromModule()
				local currentLine = doc:GetLine(request.position.line)
				
				local fullExpression = string.match(currentLine, "([%w_.]+)") or ""
				local rootVar = string.split(fullExpression, ".")[1]
				
				local rawPath = InstancePath.findRawPath(
					fileLines,
					request.position.line + 1,
					request.position.character,
					rootVar,
					"require%(%s*",
					"%s*%)"
				)
				
				local parts = string.split(rawPath, ".")
				local inst = parts[1] == "script" and doc:GetScript() or game
				for i = 2, #parts do
					local part = parts[i]
					local success = pcall(function()
						inst = inst[part]
					end)
					if not success then break end
				end
				
				if inst ~= game and inst ~= script then
					local names = {}
					for _, v in response.items do
						table.insert(names, v.label)
					end
					collectDocstringsFromDocument(inst, inst:GetFullName(), names)
					return string.split(fullExpression, "."), inst:GetFullName()
				else
					return string.split(fullExpression, "."), doc:GetFullName()
				end
			end
			
			local function pathsMatch(definitionPath, accessPath, fieldName, definitionSourceFile, currentSourceFile)
				if definitionSourceFile ~= currentSourceFile then
					return false
				end
				
				local expectedParentPath = {}
				for i = 1, #definitionPath - 1 do
					expectedParentPath[i] = definitionPath[i]
				end
				
				for i = 1, #accessPath -1 do
					if accessPath[i] ~= expectedParentPath[i] then
						print(accessPath, expectedParentPath)
						return false
					end
				end
				
				return definitionPath[#definitionPath] == fieldName
			end
			
			local currentAccessPath, currentSourceFile = collectDocstringsFromModule()
			
			for name, commentList in comments do
				local item: Editor.AutocompleteItem
				if itemNameToItem[name] then
					item = itemNameToItem[name]
				else
					continue
				end

				-- Find the matching comment for the current context
				local matchingComment: any = nil
				for _, comment in commentList do
					if comment.kind == "field" and item.kind == Enum.CompletionItemKind.Property then
						if pathsMatch(comment.path, currentAccessPath, name, comment.sourceFile, currentSourceFile) then
							matchingComment = comment
							break
						end
					elseif comment.kind == "variable" and item.kind == Enum.CompletionItemKind.Variable then
						if #currentAccessPath == 1 then
							matchingComment = comment
							break
						end
					end
				end
				
				if matchingComment then
					local docstr = processDocstring(persistent, request, item, matchingComment.comment.text)
					if docstr:sub(1, 5) == "<doc>" then
						docstr = docstr:sub(6)
					elseif docstr:sub(1, 3) == "---" then
						docstr = docstr:sub(4)
					else
						continue
					end

					item.documentation = {
						value = docstr
					}
				end
			end

			return response
		end)
	end,
	Disable = function()
		if true then return end
		Editor.deregisterAutocomplete("function-docstrings")
		Editor.deregisterAutocomplete("identifier-docstrings")
	end,
} :: Editor.Feature