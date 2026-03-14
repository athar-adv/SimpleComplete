local ANALYSIS = "Feature: Analysis"
local COMPLETION = "Feature: Autocomplete"

return {
	{
		label = "DynamicRequires",
		detail = COMPLETION,
		doc = "Handles dynamic modification of requires when required module is changed.",
		replace = "DynamicRequires; "
	},
	{
		label = "AutoImports",
		detail = COMPLETION,
		doc = "Handles service & module auto imports.",
		replace = "AutoImports; "
	},
	{
		label = "Docstrings",
		detail = COMPLETION,
		doc = "Handles identifier docstrings & docstring attribute & tag parsing",
		replace = "Docstrings; "
	},
	{
		label = "Directives",
		detail = COMPLETION,
		doc = "Handles command & directive autocompletion.",
		replace = "Directives; "
	},
	{
		label = "Snippets",
		detail = COMPLETION,
		doc = "Handles management and autocompletion of snippets.",
		replace = "Snippets; "
	},
	{
		label = "SelectionImport",
		detail = COMPLETION,
		doc = "Handles import and management of selected Instances.",
		replace = "SelectionImport; "
	},
	{
		label = "AnonFuncCompletion",
		detail = COMPLETION,
		doc = "Handles better autocompletion of anonymous function suggestions.",
		replace = "AnonFuncCompletion; "
	},
	{
		label = "ScriptLinter",
		detail = ANALYSIS,
		doc = "Handles linting of coding mistakes such as dead code & unused variables.",
		replace = "ScriptLinter; "
	},
	{
		label = "FuncContainerCompletion",
		detail = COMPLETION,
		doc = "Handles autocompletion of tables in function declarations, like seen in the code sample.",
		code = [[
	local myTable = {
		Inner = {}
	}
	
	function myTable.Inn| -- autocompletes to Inner
		]],
		replace = "; "
	},
}