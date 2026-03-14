return {
	sc = {
		{
			label = "import-shorthand",
			detail = "--?import-shorthand (any)",
			doc = "Set a custom symbol for accessing auto-import suggestions.\n If is 'nil', it means auto imports appear without any prefix.",
			replace = "--?import-shorthand !"
		},
		{
			label = "import-sort",
			detail = "--?import-sort (off | ascending | descending | ascending_length | descending_length)",
			doc = "Determines how imports will be arranged alphabetically (seperately for modules and services.)",
			replace = "--?import-sort descending"
		},
		{
			label = "module-search-mode",
			detail = "--?module-search-mode (children | descendants)",
			doc = "Determines if module searching through ancestors will be done deeply (descendants) or shallowly (children)",
			replace = "--?module-search-mode children"
		},
		------------------------------------------------------------------------------------------------------------------------------------------
		{
			label = "find-shortest-path",
			detail = "--?find-shortest-path (true | false)",
			doc = "Determines if the plugin will attempt to find the shortest path (e.g via script relative) instead of always the path from the DataModel.",
			replace = "--?find-shortest-path true"
		},
		{
			label = "find-shared-path",
			detail = "--?find-shared-path (true | false)",
			doc = "Determines if the path used for module imports will consider using pre-existing variables which define sections of the path or not.",
			replace = "--?find-shared-path true"
		},
		{
			label = "find-script-relative-path",
			detail = "--?find-script-relative-path (true | false)",
			doc = "Determines if the path used for module imports will consider using script relative paths (starts with <code>script</code> instead of <code>game</code>).",
			replace = "--?find-script-relative-path true"
		},
		------------------------------------------------------------------------------------------------------------------------------------------
		{
			label = "use-string-requires",
			detail = "--?use-string-requires (true | true_noparen | false)",
			doc = "Determines if module auto imports will use string requires if applicable. true_noparen means any string requires will have parentheses omitted, opting for implicit parentheses.",
			replace = "--?use-string-requires true_noparen"
		},
		{
			label = "use-shared-path-vars",
			detail = "--?use-shared-path-vars (true | false)",
			doc = "Determines if new shared variables will be defined if multiple module imports share common segments in their path.",
			replace = "--?use-shared-path-vars true"
		},
		------------------------------------------------------------------------------------------------------------------------------------------
		{
			label = "import-transform-module",
			detail = "--?import-transform-module (CasingType)",
			doc = "Determines what case the variables are when a module import is defined.",
			replace = "--?import-transform-module PascalCase"
		},
		{
			label = "import-transform-service",
			detail = "--?import-transform-service (CasingType)",
			doc = "Determines what case the variables are when a service import is defined.",
			replace = "--?import-transform-service PascalCase"
		},
		{
			label = "import-transform-selection",
			detail = "--?import-transform-selection (CasingType)",
			doc = "Determines what case the variables are when a selection import instance (not service/module) is defined.",
			replace = "--?import-transform-selection CamelCase"
		},
		{
			label = "shared-path-var-transform",
			detail = "--?shared-path-var-transform (CasingType)",
			doc = "Determines what case the variables are when a selection import is defined.",
			replace = "--?shared-path-var-transform CamelCase"
		},
		{
			label = "anonymous-param-transform",
			detail = "--?anonymous-param-transform (CasingType)",
			doc = "Determines what case the parameters are when an anonymous function autofill option is defined.",
			replace = "--?anonymous-param-transform CamelCase"
		},
		------------------------------------------------------------------------------------------------------------------------------------------
		{
			label = "snippets-module-path",
			detail = "--?snippets-module-path (Instance-Path)",
			doc = "Determines the path for your module which contains all your snippets.",
			replace = "--?snippets-module-path game.ReplicatedStorage.Snippets"
		},
		{
			label = "snippet-shorthand",
			detail = "--?snippet-shorthand (any)",
			doc = "Set a custom symbol for accessing snippet suggestions.\n If is 'nil', it means snippets appear without any prefix.",
			replace = "--?snippet-shorthand \\"
		},
		------------------------------------------------------------------------------------------------------------------------------------------
		{
			label = "selection-import-shorthand",
			detail = "--?selection-import-shorthand (any)",
			doc = "Set a custom symbol for accessing selection import suggestions.\n If is 'nil', it means snippets appear without any prefix.",
			replace = "--?selection-import-shorthand ??"
		},
		------------------------------------------------------------------------------------------------------------------------------------------
		{
			label = "print-completion-time",
			detail = "--?print-completion-time (true | false)",
			doc = "Determines wether or not the time it took all autocomplete callbacks to finish will be printed to console.",
			replace = "--?print-completion-time true"
		},
		------------------------------------------------------------------------------------------------------------------------------------------
		{
			label = "module-ancestors",
			detail = "--?module-ancestors {...Instance-Path}",
			doc = "Specify paths to ancestor instances containing ModuleScripts for autocompletion.",
			replace = "--?module-ancestors {game.ReplicatedStorage}"
		},
		{
			label = "import-tag-groups",
			detail = "--?import-tag-groups {...any}",
			doc = "Determines all tags which will be interpreted as an import group.",
			replace = "--?import-tag-groups {Server, Client, Ignore}"
		},
		{
			label = "applied-tag-groups",
			detail = "--?applied-tag-groups {...any}",
			doc = "Determines all tags applied to this script document, identical to applying these tags to the script instance itself.",
			replace = "--?applied-tag-groups {Server, Client}"
		},
		------------------------------------------------------------------------------------------------------------------------------------------
		{
			label = "tag-exclude-behaviour",
			detail = "--?tag-exclude-behaviour (none | all | otherGroups)",
			doc = "Determines how LuaSourceContainers with tags considered to be module groups will treat other LuaSourceContainers.",
			replace = "--?tag-exclude-behaviour otherGroups"
		},
		{
			label = "ancestor-include-tags",
			detail = "--?ancestor-include-tags {...any}",
			doc = "Similar to ModuleAncestors, but instead it searches through all ancestors with the given tags.",
			replace = "--?ancestor-include-tags {SC_Ancestor, SC_Modules}"
		},
		------------------------------------------------------------------------------------------------------------------------------------------
		{
			label = "module-refresh-rate",
			detail = "--?module-refresh-rate (number)",
			doc = "Controls how often module imports are refreshed everytime a files source changes.",
			replace = "--?module-refresh-rate 1"
		},
		------------------------------------------------------------------------------------------------------------------------------------------
		{
			label = "replace-import-with-blank",
			detail = "--?replace-import-with-blank (true | false)",
			doc = "Determines if the place you defined an auto import will be replaced with blank or kept as the original variable.",
			replace = "--?replace-import-with-blank true"
		},
		------------------------------------------------------------------------------------------------------------------------------------------
		{
			label = "no-lint",
			detail = "--?no-lint {...any}",
			doc = "Determines all linter features to be disabled in this script document. (Currently only 'UnusedVariables' and 'InvalidDirectives')",
			replace = "--?no-lint {}"
		},
	},
	native = {
		{
			label = "native",
			detail = "--!native",
			doc = "Compiles this file into native machine code instead of bytecode which the Lua VM interprets.",
			replace = "--!native"
		},
		{
			label = "nocheck",
			detail = "--!nocheck",
			doc = "Disables type correction for this file.",
			replace = "--!nocheck"
		},
		{
			label = "nonstrict",
			detail = "--!nonstrict",
			doc = "Enables a less strict type correction linter on this file.",
			replace = "--!nonstrict"
		},
		{
			label = "strict",
			detail = "--!strict",
			doc = "Enables the most strict type correction linter on this file.",
			replace = "--!strict"
		},
		{
			label = "optimize",
			detail = "--!optimize (0 | 1 | 2)",
			doc = "Sets compiler optimizations for this file such as constant folding, function inlining and loop unrolling.",
			replace = "--!optimize 2"
		},
	}
}