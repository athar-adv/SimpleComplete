--TODO:CUSTOM_COMMAND_LINE_UI_STUFF_LEGACY

--[[
local messageTempl = script.Message
local mainframe = script.Mainframe
local commandInput = mainframe.CommandInput
local output = commandInput.Output
local overlay = commandInput.Overlay

local PluginButton = require(utilities.PluginButton)
local Transform = require(utilities.Transform)
local createTween = Transform.tween

local COMMAND_SUCCESS_COLOR = Color3.fromRGB(83, 255, 35)
local COMMAND_FAIL_COLOR = Color3.fromRGB(255, 46, 46)

local function tryCall<A..., R...>(method: (A...) -> (R...), ...: A...): (R...)
	local success, result
	for i = 1, 10 do
		success, result = pcall(function(...)
			return {method(...)}
		end, ...)
		if success then break end
		task.wait()
	end
	if not success then
		error(result)
	end

	return unpack(result)
end

local function uid()
	return tostring(os.clock())
end

 local messages = {}

local toolbar = tryCall(plugin.CreateToolbar, plugin, "SimpleComplete <REWRITE>")
local commandToggle = tryCall(PluginButton.new, 
	toolbar, "CommandToggle", "Toggle Command Line", "rbxassetid://16149184217", "Toggle Command Line"
)

local commandLine = PluginGuiService:FindFirstChild("SC_CommandLine") or plugin:CreateDockWidgetPluginGui( 
	"CmdLine", DockWidgetPluginGuiInfo.new(
		Enum.InitialDockState.Right, false, false, 50, 10, 0, 1
	)
)

local cliMenu = plugin:CreatePluginMenu(uid(), "Output Menu", "")

local clearOutput = cliMenu:AddNewAction(uid(), "Clear Output", "rbxassetid://11768945414") :: PluginAction
cliMenu:AddSeparator()

commandLine.Name = "SC_CommandLine"
commandLine.Title = "SimpleComplete Command Line Interface"
mainframe.Parent = commandLine

clearOutput.Triggered:Connect(function()
	for _, v in messages do
		v:Destroy()
	end
end)

commandInput.OutputButton.MouseButton2Click:Connect(function()
	cliMenu:ShowAsync()
end)

if commandLine.HostWidgetWasRestored then
	commandToggle:SetActive(true)
end
commandToggle.OnClick:Connect(function(active)
	commandLine.Enabled = active

	if active then
		commandLine:BindToClose(function()
			commandToggle:SetActive(false)
		end)
		plugin:Activate(false)
	else
		plugin:Deactivate()
	end
end)
]]