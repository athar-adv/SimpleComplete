--!optimize 2
--!strict
--?no-lint {}

--[[
	SimpleComplete <REWRITE>
	This plugin is distributed under the MIT license.
	
	Author: athar_adv
]]

local VERSION = "v.24"

local RunService = game:GetService("RunService")
local LogService = game:GetService('LogService')

local utilities = script.Utilities
local features = script.Features

local SimpleSignal = require(utilities.SimpleSignal)
local Editor = require(script.Editor)

local fail = Editor.fail
local success = Editor.success

-- Map old setting names to new ones
local SettingMigrations: {[string]: string} = {
	ModuleTagGroups				= "ImportTagGroups"
}

local DefaultSettings: {[string]: string} = {
	ImportShorthand 			= "!",
	ImportSort 					= "off",
	ModuleSearchMode 			= "children",
	
	FindShortestPath			= "true",
	FindSharedPath				= "true",
	FindScriptRelativePath		= "true",
	
	UseStringRequires			= "true_noparens",
	UseSharedPathVars			= "false",
	
	DefineAllPathSegments		= "true",
	
	ImportTransformModule 		= "PascalCase",
	ImportTransformService		= "PascalCase",
	ImportTransformSelection	= "CamelCase",
	SharedPathVarTransform		= "CamelCase",
	AnonymousParamTransform		= "CamelCase",
	
	SnippetsModulePath			= "",
	SnippetShorthand			= "\\",
	
	SelectionImportShorthand	= "??",
	
	PrintCompletionTime			= "false",
	
	ModuleAncestors 			= "",
	ImportTagGroups				= "Server, Client, Ignore",
	AppliedTagGroups			= "",
	
	TagExcludeBehaviour 		= "otherGroups",
	StartupMessageEnabled		= "true",
	
	AncestorIncludeTags			= "SC_Ancestor, SC_Modules",
	ModuleRefreshRate			= "1",
	
	ReplaceImportWithBlank		= "false",
	NoLint						= "UnusedVariables",
	
	CompletionPriorities		= "autoImports: -500, snippets: -500, anonFunc: 1"
}

local PluginFeatures: {[string]: Editor.Feature} = {
	AutoImports				= require(features.AutoImports),
	Docstrings				= require(features.Docstrings),
	Directives				= require(features.Directives),
	Snippets				= require(features.Snippets),
	SelectionImport			= require(features.SelectionImport),
	AnonFuncCompletion		= require(features.AnonFuncCompletion),
	ScriptLinter			= require(features.ScriptLinter),
	FuncContainerCompletion	= require(features.FuncContainerCompletion),
	DynamicRequires			= require(features.DynamicRequires)
}

local BOOLEAN = {
	["true"] = true, ["false"] = true
}
local CASING = require(utilities.CasingTransforms)
local ANY = "any"

local PossibleValues: {[string]: string | {[string]: any}} = {
	ImportShorthand	= ANY,
	ImportSort = {
		off = true, descending = true, ascending = true,
		descending_length = true, ascending_length = true
	},
	ModuleSearchMode = {
		children = true, descendants = true
	},
	
	FindShortestPath = BOOLEAN,
	FindSharedPath = BOOLEAN,
	FindScriptRelativePath = BOOLEAN,
	
	UseStringRequires = {
		["true"] = true, ["true_noparens"] = true, ["false"] = true
	},
	UseSharedPathVars = BOOLEAN,
	
	DefineAllPathSegments = BOOLEAN,
	
	ImportTransformModule = CASING,
	ImportTransformService = CASING,
	ImportTransformSelection = CASING,
	SharedPathVarTransform = CASING,
	AnonymousParamTransform = CASING,
	
	SnippetsModulePath = ANY,
	SnippetShorthand = ANY,
	
	SelectionImportShorthand = ANY,
	
	PrintCompletionTime = BOOLEAN,
	
	ModuleAncestors = ANY,
	ImportTagGroups = ANY,
	AppliedTagGroups = ANY,
	
	TagExcludeBehaviour = {
		otherGroups = true, all = true, none = true
	},
	StartupMessageEnabled = BOOLEAN,
	
	AncestorIncludeTags	= ANY,
	ModuleRefreshRate = ANY,
	
	ReplaceImportWithBlank = BOOLEAN,
	NoLint = ANY,
	
	CompletionPriorities = ANY
}

for k in DefaultSettings do
	if PossibleValues[k] then continue end
	Editor.internfail(`Settings mismatch error for '{k}', please contact maintainer.`)
end

local function getGlobalSetting(name: string)
	return plugin:GetSetting(name)
end

local function setGlobalSetting(name: string, value: any)
	plugin:SetSetting(name, value)
end

local function getLocalSetting(name: string)
	return plugin:GetSetting(`{game.PlaceId}|{name}`)
end

local function setLocalSetting(name: string, value: any)
	plugin:SetSetting(`{game.PlaceId}|{name}`, value)
end

local function getFeatureEnabled(name: string): string
	return plugin:GetSetting(`F_{name}`)
end

local function setFeatureEnabled(name: string, enabled: string)
	plugin:SetSetting(`F_{name}`, enabled)
end

local PluginSettings: Editor.PluginSettings = {}
local PlacePluginSettings: Editor.PluginSettings = {}

for name, defaultValue in DefaultSettings do
	PluginSettings[name] = getGlobalSetting(name) or defaultValue
end
for name in DefaultSettings do
	PlacePluginSettings[name] = getLocalSetting(name)
end
for oldName, newName in SettingMigrations do
	local oldGlobalValue = getGlobalSetting(oldName)
	local oldLocalValue = getLocalSetting(oldName)
	
	if oldGlobalValue then
		setGlobalSetting(oldName, nil)
		setGlobalSetting(newName, oldGlobalValue)
		PluginSettings[newName] = oldGlobalValue
	end
	if oldLocalValue then
		setLocalSetting(oldName, nil)
		setLocalSetting(newName, oldLocalValue)
		PlacePluginSettings[newName] = oldLocalValue
	end
end

local PluginValues: Editor.PluginValues = {
	tracker = {
		connections = {},
		threads = {},
		items = {}
	},
	transforms = {},
	constants = {
		moduleId = "\0",
		serviceId = "\0\0",
	},
	features = PluginFeatures,
	completionPriorities = {
		autoImports = -500,
		anonFunc = 1,
		snippets = -500,
	},
	commandListeners = {
		set = {}
	},
	changedCooldown = 1/30,
	eventListeners = {}
}

local function onClose()
	for name, feature in PluginFeatures do
		if not feature.Enabled then continue end
		feature.Disable()
		feature.Enabled = false
	end
	Editor.cleanAll()
	
	script:Destroy()
end

local function getUnionStrFromMap(tbl)
	local t = {}
	for name in tbl do
		table.insert(t, name)
	end
	return table.concat(t, " | ")
end

local pluginFeatureNames = getUnionStrFromMap(PluginFeatures)

local Commands: {[string]: (command: string) -> ()} = {
	set = function()
		fail("'set:' has been deprecated, use 'setlocal:' or 'setglobal:' instead to set plugin settings for the place or global scope.")
	end,
	setglobal = function(command)
		local settingName, value = string.match(command, "%s*(.-)%s*;%s*(.+)")
		if not value or not settingName then return end
		
		if not settingName or not PluginSettings[settingName] then
			fail(`Expected valid setting name, got '{settingName}'`)
			return
		end
		
		local possible = PossibleValues[settingName] :: any
		if value ~= "void" and possible ~= "any" then
			if not possible[value] then
				fail(`{value} is not a possible value for {settingName}`)
				return
			end
		end
		
		if not value or value == "void" then
			value = DefaultSettings[settingName]
		end
		
		local event = PluginValues.commandListeners.set[settingName]
		if event then
			event:Fire(value)
		end
		
		success(`{settingName} successfully set to '{value}'!`)
		
		setGlobalSetting(settingName, value)
		PluginSettings[settingName] = value
	end,
	setlocal = function(command)
		local settingName, value = string.match(command, "%s*(.-)%s*;%s*(.+)")
		if not value or not settingName then return end

		if not settingName or not PluginSettings[settingName] then
			fail(`Expected valid setting name, got '{settingName}'`)
			return
		end
		
		local possible = PossibleValues[settingName] :: any
		if value ~= "void" and possible ~= "any" then
			if not possible[value] then
				fail(`{value} is not a possible value for {settingName}`)
				return
			end
		end
		
		if not value or value == "void" then
			value = nil
		end
		
		local event = PluginValues.commandListeners.set[settingName]
		if event then
			event:Fire(value)
		end
		
		success(`{settingName} successfully set to '{value == nil and "" or value}'!`)
		
		setLocalSetting(settingName, value)
		PlacePluginSettings[settingName] = value
	end,
	get = function()
		fail("'get:' has been deprecated, use 'getlocal:' or 'getglobal:' instead to set plugin settings for the place or global scope.")
	end,
	getglobal = function(command)
		local settingName = string.match(command, "%s*(.-);")
		if not settingName or not PluginSettings[settingName] then
			fail(`Expected valid setting name, got '{settingName}'`)
			return
		end
		
		success(`[{settingName}]: '{PluginSettings[settingName]}'`)
	end,
	getlocal = function(command)
		local settingName = string.match(command, "%s*(.-);")
		if not settingName or not PluginSettings[settingName] then
			fail(`Expected valid setting name, got '{settingName}'`)
			return
		end

		success(`[{settingName}]: '{PlacePluginSettings[settingName]}'`)
	end,
	reset = function(command)
		local scope = string.match(command, "%s*(.+)")
		if not scope or (scope ~= "local" and scope ~= "global") then
			fail(`Expected valid scope ('local' | 'global'), got '{scope}'`)
			return
		end
		local sttings = scope == "global" and PluginSettings or PlacePluginSettings
		local default = scope == "global" and DefaultSettings or PluginSettings
		
		local new = {}
		for name in sttings do
			if scope == "local" then
				setLocalSetting(name, nil)
				new[name] = ""
			else
				setGlobalSetting(name, default[name])
				new[name] = default[name]
			end
			
			local event = PluginValues.commandListeners.set[name]
			if event then
				event:Fire(default[name])
			end
		end
		for name, value in new do
			sttings[name] = value
		end
		if scope == "local" then
			success("Local settings reset to global!")
		else
			success("Global settings reset to default!")
		end
	end,
	getsettings = function(command)
		local scope = string.match(command, "%s*(.+)")
		if not scope or (scope ~= "local" and scope ~= "global") then
			fail(`Expected valid scope ('local' | 'global'), got '{scope}'`)
			return
		end
		local msg = {
			"User Settings:",
			"{"
		}
		for name, value in scope == "local" and PlacePluginSettings or PluginSettings do
			table.insert(msg, `	[{name}]: '{value}'`)
		end
		table.insert(msg, "}")
		
		success(table.concat(msg, "\n"))
	end,
	exportsettings = function(command)
		local scope = string.match(command, "%s*(.+)")
		if not scope or (scope ~= "local" and scope ~= "global") then
			fail(`Expected valid scope ('local' | 'global'), got '{scope}'`)
			return
		end
		local command = {
			`--sc set{scope}: `
		}
		for name, value in scope == "local" and PlacePluginSettings or PluginSettings do
			table.insert(command, `({name}; {value})`)
		end
		success(table.concat(command, "\n"))
	end,
	disable = function()
		for name, feature in PluginFeatures do
			if not feature.Enabled then continue end
			feature.Disable()
			feature.Enabled = false
			setFeatureEnabled(name, "false")
		end
		success("All features disabled")
	end,
	enable = function()
		for name, feature in PluginFeatures do
			if feature.Enabled then
				feature.Disable()
			end
			feature.Enable()
			feature.Enabled = true
			setFeatureEnabled(name, "true")
		end
		success("All features enabled")
	end,
	toggle = function(command)
		local featureName, value = string.match(command, "%s*(.-)%s*;%s*(.+)")
		if not featureName or not PluginFeatures[featureName] then
			fail(`Expected '{pluginFeatureNames}', got '{featureName}'`)
			return
		end

		if value ~= "true" and value ~= "false" then
			fail(`Expected 'true' or 'false' for toggle value, got '{value}'`)
			return
		end

		success(`'{featureName}' successfully toggled to, '{value}'!`)

		setFeatureEnabled(featureName, value)
		
		local feature = PluginFeatures[featureName]
		if value == "true" then
			if feature.Enabled then
				feature.Disable()
			end
			feature.Enable()
			feature.Enabled = true
		else
			if not feature.Enabled then return end
			feature.Disable()
		end
	end,
	getenabled = function(command)
		local str = {}
		for name, feature in PluginFeatures do
			table.insert(str, `[{name}]: enabled({feature.Enabled})`)
		end
		success(table.concat(str, "\n"))
	end,
	isenabled = function(command)
		local featureName = string.match(command, "%s*(.+)")
		if not featureName or not PluginFeatures[featureName] then
			fail(`Expected '{pluginFeatureNames}', got '{featureName}'`)
			return
		end
		
		success(`[{featureName}]: enabled({PluginFeatures[featureName].Enabled})`)
	end,
	terminate = function()
		onClose()
		success("Plugin terminated, please reboot the plugin to restart")
	end,
}

local commandNames = getUnionStrFromMap(Commands)

for name in PluginSettings do
	PluginValues.commandListeners.set[name] = SimpleSignal.new()
end

for name in PlacePluginSettings do
	PluginValues.commandListeners.set[name] = SimpleSignal.new()
end

Editor.init(PluginSettings, PlacePluginSettings, PluginValues)

Editor.track("connections", plugin.Unloading:Once(onClose))
Editor.track("connections", script.Destroying:Once(onClose))
Editor.track("connections", plugin.Destroying:Once(onClose))

for name, feature in PluginFeatures do
	if not getFeatureEnabled(name) then
		feature.Enable()
		feature.Enabled = true
		continue
	end
	
	if getFeatureEnabled(name) == "true" then
		feature.Enable()
		feature.Enabled = true
	end
end

Editor.track("connections", LogService.MessageOut:Connect(function(message)
	message = message:sub(3, #message)
	if string.sub(message, 1, 4) ~= "--sc" then return end

	local text = string.match(message, "%-%-sc%s+(.+)")
	if not text then return end
	
	local _, nameEnd, commandName = string.find(text, "^(.-):")
	if not commandName or not nameEnd then
		fail(`Expected command name, got '{commandName}'`)
		return
	end

	local commandFn = Commands[commandName]
	if not commandFn then
		fail(`Expected '{commandNames}', got '{commandName}'`)
		return
	end

	local argsText = string.gsub(string.sub(text, nameEnd + 1), "%s", "")
	local argsList = {}

	if string.sub(argsText, 1, 1) == "(" then
		for argGroup in argsText:gmatch("%b()") do
			local inner = string.sub(argGroup, 2, #argGroup - 1)
			table.insert(argsList, inner)
		end
	else
		table.insert(argsList, argsText)
	end
	
	for _, args in argsList do
		commandFn(args)
	end
end))

if Editor.getSetting(nil, "StartupMessageEnabled") == "true" and RunService:IsEdit() then
	warn(`[SimpleComplete <{VERSION}>] Use the command bar to interact with the plugin.`)
end
