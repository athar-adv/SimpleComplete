--!optimize 2
--!strict

--[[
	Directive Autocompletion

	NOTES:
		[*]: I should probably add some kinda warning system to warn when the directives here don't match up with the available
		default settings,,,
]]

local main = script.Parent.Parent
local utilities = main.Utilities

local Editor = require(main.Editor)

local Cursor = require(utilities.Cursor)

local info = utilities.AutocompleteInfo
local Directives = require(info.Directives)
local Commands = require(info.Commands)
local SettingInfo = require(info.SettingInfo)
local FeatureInfo = require(info.FeatureInfo)

local settingNames = {}
for name, v in SettingInfo do
	table.insert(settingNames, {
		label = name,
		detail = v.detail,
		doc = v.doc,
		replace = v.replace
	})
	
	for _, v in v.possible do
		v.replace = v.label
	end
	table.insert(v.possible, {
		label = "void",
		detail = "void",
		doc = "Void this setting value.",
		replace = "void"
	})
end

local blacklist = {
	comment = true,
	memberaccess = true
}

local function directives(request: Editor.AutocompleteRequest, response: Editor.AutocompleteResponse)
	local doc = request.textDocument.document
	if not doc then return end
	
	local pos = request.position
	
	local l, c = Cursor.linecharclamp(doc, pos.line, pos.character)
	
	local rCursorLine = string.reverse(doc:GetText(l, 1, l, c))
	
	local symb = string.match(rCursorLine, "(%p)")
	local cmdsymb = string.match(rCursorLine, ".-%s*cs%-%-")
	
	if symb ~= "!" and symb ~= "?" and not cmdsymb then
		return
	end
	
	local directives: any = Directives.native
	local text = string.match(rCursorLine, "(%w-!%-%-)")
	if not text then
		text = string.match(rCursorLine, "(%w-%?%-%-)")
		directives = Directives.sc
	end
	
	if not text and doc:IsCommandBar() then
		local t, value, name, cmd = string.match(rCursorLine, "(([^%s]-)%s*[;]-%s*(%w-)%s*[:]-%s*(%w-)%s*cs%-%-)")
		if name then
			name = name:reverse()
		end
		if cmd then
			cmd = cmd:reverse()
		end
		if name and t and (cmd == "setglobal" or cmd == "setlocal" or cmd == "getlocal" or cmd == "getglobal") then
			if name and value and value:match("[^%s]") then
				text = value
				directives = SettingInfo[name].possible
			elseif name and name:match("%w") then
				text = name
				directives = settingNames
			end
		elseif name and t and (cmd == "toggle") then
			if name and value and value:match("[^%s]") then
				text = value
				directives = {
					{
						label = "true",
						detail = "value",
						doc = "Enable this feature.",
						replace = "true"
					},
					{
						label = "false",
						detail = "value",
						doc = "Disable this feature.",
						replace = "false"
					}
				}
			elseif name and name:match("%w") then
				text = name
				directives = FeatureInfo
			end
		elseif name and t then
			text = t
			directives = Commands
		end
	end
	
	if not text then return end
	
	if Cursor.isInNonImportContext(doc, pos.line, pos.character, nil, blacklist) then return end
	
	local replace = {
		start = {
			line = pos.line,
			character = pos.character - #text
		},
		["end"] = pos
	}
	
	for _, directive in directives do
		local item: Editor.AutocompleteItem = {
			label = directive.label,
			kind = Enum.CompletionItemKind.Snippet,
			detail = directive.detail,
			documentation = {
				value = directive.doc
			},
			codeSample = directive.code,
			textEdit = {
				newText = directive.replace,
				replace = replace
			}
		}
		
		table.insert(response.items, item)
	end
end

return {
	Name = script.Name,
	Enabled = false,
	
	Enable = function()
		Editor.registerAutocomplete("directives", 1, directives)
	end,
	Disable = function()
		Editor.deregisterAutocomplete("directives")
	end,
} :: Editor.Feature