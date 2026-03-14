--!strict
--!optimize 2

--[[
	Script Snippets

	NOTES:
		
]]

local main = script.Parent.Parent
local utilities = main.Utilities

local Editor = require(main.Editor)
local InstancePath = require(utilities.InstancePath)
local Cursor = require(utilities.Cursor)
local TextValidator = require(utilities.TextValidator)

local PluginValues: Editor.PluginValues

local fail = Editor.fail

local function snippets(request: Editor.AutocompleteRequest, response: Editor.AutocompleteResponse)
	local doc = request.textDocument.document
	if not doc then return end

	local pos = request.position
	
	local path = Editor.getSetting(doc, "SnippetsModulePath")
	if path == nil then return end

	local instance = InstancePath.getInstanceFromPath(path, doc:GetScript())
	if not instance then return end
	if not instance:IsA("ModuleScript") then
		fail(`Module {instance} is not a ModuleScript.`)
		return
	end
	
	local s, snippetsModule = pcall(require, instance)
	if not s then
		fail(snippetsModule)
		return
	end
	if type(snippetsModule) ~= "table" then
		fail(`Module {instance} did not return a table so it cannot be used for snippets.`)
		return
	end
	
	local shorthand = Editor.getSetting(doc, "SnippetShorthand")
	local prefix = Cursor.checkShorthand(doc, pos, shorthand)
	if not prefix then return end
	
	if Cursor.isInNonImportContext(doc, pos.line, pos.character) then
		return
	end
	
	if shorthand ~= "" and shorthand ~= "nil" then
		Cursor.clearOtherItems(Editor, response)
	end
	
	local replace = {
		start = {
			line = pos.line,
			character = pos.character - #prefix
		},
		["end"] = pos
	}
	
	for label, snippetInfo in snippetsModule do
		if type(snippetInfo) ~= "table" then
			fail(`Type of snippet info in snippets module {instance} should be a table, got '{snippetInfo}'.`)
			continue
		end
		if type(label) ~= "string" then
			fail(`Type of snippet label in snippets module {instance} should be string, got '{label}'.`)
			continue
		end
		if not snippetInfo.snippet then
			fail(`A snippet info table must have a "snippet" field specified. got {snippetInfo}`)
			continue
		end
		
		local snippet = TextValidator.getIndentNormalized(snippetInfo.snippet)
		
		local item: Editor.AutocompleteItem = {
			label = label,
			detail = snippetInfo.detail or "Snippet",
			kind = snippetInfo.kind or Enum.CompletionItemKind.Snippet,
			tags = snippetInfo.tags,
			documentation = snippetInfo.docstring ~= nil and {
				value = snippetInfo.docstring .. Editor.SnippetDocstringId
			} or {
				value = Editor.SnippetDocstringId
			},
			codeSample = snippet,
			textEdit = {
				newText = snippet,
				replace = replace
			}
		}
		
		table.insert(response.items, item)
	end

	return
end

return {
	Name = script.Name,
	Enabled = false,
	
	Enable = function()
		if not Editor.PluginValues  then return end
		PluginValues = Editor.PluginValues
		
		Editor.registerAutocomplete("snippets", PluginValues.completionPriorities.snippets, snippets)
	end,
	Disable = function()
		Editor.deregisterAutocomplete("snippets")
	end,
} :: Editor.Feature