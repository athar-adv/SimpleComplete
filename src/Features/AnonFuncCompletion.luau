--!strict
--!optimize 2

--[[
	Anonymous Function Completion
	
	NOTES:
		[113]: task.wait() needs to be done before doing any operations related to ScriptDocument source, otherwise the operations wouldn't
		be using the latest version of the source.
]]

local ScriptEditorService = game:GetService("ScriptEditorService")

local main = script.Parent.Parent
local utilities = main.Utilities

local Editor = require(main.Editor)
local TextValidator = require(utilities.TextValidator)
local Cursor = require(utilities.Cursor)

local PluginValues: Editor.PluginValues

local function getFirstTypeName(typeString)
	local cleaned = typeString:gsub("[%(%)]", ""):gsub("^%s+", ""):gsub("%s+$", "")
	local firstType = cleaned:match("%.([^%s|&]+)")
	if not firstType then
		firstType = cleaned:match("([^%s|&]+)")
	end
	
	return firstType
end

local function anonFuncCompletion(request: Editor.AutocompleteRequest, response: Editor.AutocompleteResponse)
	local doc = request.textDocument.document
	if not doc then return end

	local foundIdx
	local anonfill
	for i, item in response.items do
		if not string.match(item.label, "function %(anonymous autofilled%)") then continue end
		foundIdx = i
		anonfill = item
		break
	end
	if not foundIdx or not anonfill then return end
	if not anonfill.detail then return end

	local pos = request.position

	local fn = "function("
	local params = {}
	local transform = PluginValues.transforms.anonParam
	
	for paramname, paramtype in string.gmatch(anonfill.detail, "(%w-):%s*(.-)[%s),]") do
		if not paramname or not paramtype then continue end

		local paramtype = getFirstTypeName(paramtype)
		
		local name = paramname
		if not name:match("%w") and paramtype then
			name = paramtype
		end
		if not name:match("%w") then continue end
		name = TextValidator.invalidNameToValid(name)
		if transform then
			name = transform(name)
		end
		
		table.insert(params, name)
	end
	fn ..= table.concat(params, ", ")
	fn ..= ")"

	local line = doc:GetLine(pos.line)
	local leadingIndents = string.match(line, "([	]+)") :: string
	if not leadingIndents then leadingIndents = "" end
	
	local item: Editor.AutocompleteItem = {
		label = "function (anonymous autofilled)",
		detail = anonfill.detail,
		kind = Enum.CompletionItemKind.Function,
		codeSample = `{fn}\n{leadingIndents.."	"}\nend`,
		documentation = {
			value = "The callback to pass to the function."
		}
	}
	local edit = anonfill.textEdit
	if edit then
		item.textEdit = {
			replace = edit.replace,
			newText = `{fn}\n{leadingIndents.."	"}\n{leadingIndents}end`
		}
	end

	table.remove(response.items, foundIdx)
	table.insert(response.items, item)

	return
end

local function repositionCursor(document: ScriptDocument, changesArray: {Editor.DocumentChange})
	local change = changesArray[1]
	
	Editor.setCasingConfig("AnonParam", Editor.getSetting(document, "AnonymousParamTransform"))
	
	local midindents = change.text:match("function%(.-%)\n(%s-)\n%s-end")
	if not midindents then return end
	local pos = change.range.start
	
	local _, lines = Cursor.getSourceLines(document, pos)
	
	task.wait()
	pcall(document.ForceSetSelectionAsync, document, pos.line + 1, #midindents + 1)
end

return {
	Name = script.Name,
	Enabled = false,
	
	Enable = function()
		if not Editor.PluginValues then return end
		PluginValues = Editor.PluginValues
		
		Editor.registerAutocomplete("anon-func-completion", PluginValues.completionPriorities.anonFunc, anonFuncCompletion)
		Editor.track("anon-func-connections", ScriptEditorService.TextDocumentDidChange:Connect(repositionCursor))
		
		Editor.setCasingConfig("AnonParam", Editor.getSetting(nil, "AnonymousParamTransform"))
	end,

	Disable = function()
		Editor.deregisterAutocomplete("anon-func-completion")
		Editor.clean("anon-func-connections")
	end,
} :: Editor.Feature