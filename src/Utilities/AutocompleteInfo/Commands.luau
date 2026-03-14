return {
	{
		label = "setglobal",
		detail = "--sc setglobal: NAME; VALUE",
		doc = "Set a setting named 'NAME' to 'VALUE', saved globally.",
		replace = "--sc setglobal: "
	},
	{
		label = "setlocal",
		detail = "--sc setlocal: NAME; VALUE",
		doc = "Set a setting named 'NAME' to 'VALUE', new setting changes only apply for the current opened place.",
		replace = "--sc setlocal: "
	},
	{
		label = "getglobal",
		detail = "--sc getglobal: NAME",
		doc = "Prints the value of the global setting named 'NAME' to the output.",
		replace = "--sc getglobal: "
	},
	{
		label = "getlocal",
		detail = "--sc getlocal: NAME",
		doc = "Prints the value of the local setting named 'NAME' to the output.",
		replace = "--sc getlocal: "
	},
	{
		label = "reset",
		detail = "--sc reset: (global | local)",
		doc = "If the 2nd operand is 'local', the local settings are reset and you will be using the global settings. Otherwise, the global settings are reset to the default values.",
		replace = "--sc reset: global"
	},
	{
		label = "getsettings",
		detail = "--sc getsettings: (global | local)",
		doc = "Prints all global/local settings to the output.",
		replace = "--sc getsettings: global"
	},
	{
		label = "exportsettings",
		detail = "--sc exportsettings:",
		doc = "Returns an executable SimpleComplete command which will set your global/local settings to your current global/local settings.",
		replace = "--sc exportsettings: global"
	},
	{
		label = "disable",
		detail = "--sc disable:",
		doc = "Disables all currently enabled SimpleComplete features. Saves on session end",
		replace = "--sc disable:"
	},
	{
		label = "enable",
		detail = "--sc enable:",
		doc = "Enables/reenables all SimpleComplete features. Saves on session end",
		replace = "--sc enable:"
	},
	{
		label = "toggle",
		detail = "--sc toggle: NAME; (true | false)",
		doc = "Toggles a specific SimpleComplete feature (by name) to either be enabled or disabled.",
		replace = "--sc toggle: "
	},
	{
		label = "isenabled",
		detail = "--sc isenabled: NAME",
		doc = "Prints if a specific SimpleComplete feature (by name) is enabled or not.",
		replace = "--sc isenabled: _"
	},
	{
		label = "getenabled",
		detail = "--sc getenabled:",
		doc = "Prints all SimpleComplete features and wether or not they're enabled.",
		replace = "--sc getenabled:"
	},
	{
		label = "terminate",
		detail = "--sc terminate:",
		doc = "Terminates this plugin, makes it unable to run until rebooted.",
		replace = "--sc terminate:"
	}
}