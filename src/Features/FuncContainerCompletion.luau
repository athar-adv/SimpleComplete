--!strict
local main = script.Parent.Parent
local utilities = main.Utilities
local Editor = require(main.Editor)
local Cursor = require(utilities.Cursor)

local function extractFunctionName(str: string): string?
	if str:match("local%s+function%s") then
		return nil
	end
	return str:match("function%s+([%w_.:]+)")
end

local function funcContainerCompletion(request: Editor.AutocompleteRequest, response: Editor.AutocompleteResponse)
	local doc = request.textDocument.document
	if not doc then return end

	local pos = request.position
	local linecl, charcl = Cursor.linecharclamp(doc, pos.line, pos.character)
	local lineText = doc:GetLine(linecl)
	local beforeCursor = lineText:sub(1, charcl)
	if beforeCursor:match(":") then return end
	
	local functionPattern = "function%s+([%w_.]*)$"
	local functionMatch = beforeCursor:match(functionPattern)
	if not functionMatch then return end
	if beforeCursor:match("local function") then return end
	
	local isAtPathEnd = functionMatch:match("%.$")
	local docValue = Editor.getDocValue(doc)
	local labels = {}

	-- Case 1: Simple function name completion (function ta|)
	if not functionMatch:match("%.") then
		-- Look for table variables that could be completed
		for label, info in docValue.existingOtherVariables do
			if info.Expr.kind == "table" then
				table.insert(labels, label)
			end
		end
	-- Case 2: Nested keys (function table.key1.key2|)
	else
		local parts = string.split(functionMatch, ".")
		if #parts == 0 then return end

		-- Start with the root table
		local tableName = parts[1]
		local info = docValue.existingOtherVariables[tableName]
		if not info or info.Expr.kind ~= "table" then return end
		local currentExpr = info.Expr
		
		-- Only traverse if we have a complete path (ending with . or :)
		local traverseCount = isAtPathEnd and #parts or (#parts - 1)
		
		for i = 2, traverseCount do
			local keyName = parts[i]
			local found = false

			-- Debug: check whats being looking for and what's available
			for _, field in currentExpr.table.fields do
				local node = field.node
				if node.kind == "namekey" and node.name.text == keyName then
					-- Check if this field is also a table
					if field.node.value and field.node.value.kind == "table" then
						currentExpr = field.node.value
						found = true
						break
					else
						-- Field exists but is not a table, can't continue
						break
					end
				end
			end

			if not found then
				break
			end
		end
		
		for _, field in currentExpr.table.fields do
			local node = field.node
			if node.kind == "namekey" and node.value.kind == "table" then
				table.insert(labels, node.name.text)
			end
		end
	end
	
	local items = response.items
	for _, label in labels do
		local item: Editor.AutocompleteItem = {
			label = label,
			kind = Enum.CompletionItemKind.Property,
			insertText = label,
		}
		table.insert(items, item)
	end
	return
end

return {
	Name = script.Name,
	Enabled = false,
	Enable = function()
		Editor.registerAutocomplete("func-container-completion", 1, funcContainerCompletion)
	end,
	Disable = function()
		Editor.deregisterAutocomplete("func-container-completion")
	end,
} :: Editor.Feature