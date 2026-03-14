local VALUEDET = "value" -- value detail
local CASING = {
	{
		label = "PascalCase",
		detail = VALUEDET,
		doc = "Use PascalCase for the casing."
	},
	{
		label = "CamelCase",
		detail = VALUEDET,
		doc = "Use camelCase for the casing."
	},
	{
		label = "LoudSnakeCase",
		detail = VALUEDET,
		doc = "Use LOUD_SNAKE_CASE for the casing."
	},
	{
		label = "SnakeCase",
		detail = VALUEDET,
		doc = "Use snake_case for the casing."
	},
	{
		label = "FlatCase",
		detail = VALUEDET,
		doc = "Use flatcase for the casing."
	},
	{
		label = "UpperCase",
		detail = VALUEDET,
		doc = "Use UPPERCASE for the casing."
	},
}
return {
	ImportShorthand = {
		detail = "any",
		doc = "The shorthand you use to access auto imports.",
		replace = "ImportShorthand; ",
		possible = {}
	},
	ImportSort = {
		detail = "off | ascending | descending | ascending_length | descending_length",
		doc = "How auto import definitions will be sorted.",
		replace = "ImportSort; ",
		possible = {
			{
				label = "off",
				detail = VALUEDET,
				doc = "Import sort is turned off."
			},
			{
				label = "ascending",
				detail = VALUEDET,
				doc = "Imports will be sorted by ascending alphabetically."
			},
			{
				label = "descending",
				detail = VALUEDET,
				doc = "Imports will be sorted by descending alphabetically."
			},
			{
				label = "ascending_length",
				detail = VALUEDET,
				doc = "Imports will be sorted by ascending length."
			},
			{
				label = "descending_length",
				detail = VALUEDET,
				doc = "Imports will be sorted by descending length."
			},
		}
	},

	ModuleSearchMode = {
		detail = "children | descendants",
		doc = "How modules will be searched within the specified ancestors.",
		replace = "ModuleSearchMode; ",
		possible = {
			{
				label = "children",
				detail = VALUEDET,
				doc = "Only direct children of ancestors will be searched."
			},
			{
				label = "descendants",
				detail = VALUEDET,
				doc = "All descendants of ancestors will be searched recursively."
			}
		}
	},

	FindShortestPath = {
		detail = "true | false",
		doc = "Whether to find the shortest path for imports.",
		replace = "FindShortestPath; ",
		possible = {
			{
				label = "true",
				detail = VALUEDET,
				doc = "Find the shortest path for imports."
			},
			{
				label = "false",
				detail = VALUEDET,
				doc = "Do not find the shortest path for imports."
			}
		}
	},

	FindSharedPath = {
		detail = "true | false",
		doc = "Whether to find shared paths for imports.",
		replace = "FindSharedPath; ",
		possible = {
			{
				label = "true",
				detail = VALUEDET,
				doc = "Find shared paths for imports."
			},
			{
				label = "false",
				detail = VALUEDET,
				doc = "Do not find shared paths for imports."
			}
		}
	},

	FindScriptRelativePath = {
		detail = "true | false",
		doc = "Whether to find script relative paths for imports.",
		replace = "FindScriptRelativePath; ",
		possible = {
			{
				label = "true",
				detail = VALUEDET,
				doc = "Find script relative paths for imports."
			},
			{
				label = "false",
				detail = VALUEDET,
				doc = "Do not find script relative paths for imports."
			}
		}
	},

	UseStringRequires = {
		detail = "true | true_noparens | false",
		doc = "Wether or not string requires will be used for module auto imports (if applicable)",
		replace = "UseStringRequires; ",
		possible = {
			{
				label = "true",
				detail = VALUEDET,
				doc = "Use string requires whenever possible."
			},
			{
				label = "false",
				detail = VALUEDET,
				doc = "Never use string requires."
			},
			{
				label = "true_noparens",
				detail = VALUEDET,
				doc = "Use string requires whenever possible but use implicit parentheses (see code example)",
				code = [[
	local Module = require "./implicit/parentheses"
				]]
			}
		}
	},
	UseSharedPathVars = {
		detail = "true | false",
		doc = "Whether to use shared path variables in imports.",
		replace = "UseSharedPathVars; ",
		possible = {
			{
				label = "true",
				detail = VALUEDET,
				doc = "Use shared path variables in imports."
			},
			{
				label = "false",
				detail = VALUEDET,
				doc = "Do not use shared path variables in imports."
			}
		}
	},

	ImportTransformModule = {
		detail = "casing transform",
		doc = "Casing transformation to apply to module imports.",
		replace = "ImportTransformModule; ",
		possible = CASING
	},

	ImportTransformService = {
		detail = "casing transform",
		doc = "Casing transformation to apply to service imports.",
		replace = "ImportTransformService; ",
		possible = CASING
	},

	ImportTransformSelection = {
		detail = "casing transform",
		doc = "Casing transformation to apply to selection imports.",
		replace = "ImportTransformSelection; ",
		possible = CASING
	},

	SharedPathVarTransform = {
		detail = "casing transform",
		doc = "Casing transformation to apply to shared path variables.",
		replace = "SharedPathVarTransform; ",
		possible = CASING
	},

	AnonymousParamTransform = {
		detail = "casing transform",
		doc = "Casing transformation to apply to anonymous parameters.",
		replace = "AnonymousParamTransform; ",
		possible = CASING
	},

	SnippetsModulePath = {
		detail = "any",
		doc = "Path to the module containing code snippets.",
		replace = "SnippetsModulePath; ",
		possible = {}
	},

	SnippetShorthand = {
		detail = "any",
		doc = "Shorthand used to access code snippets.",
		replace = "SnippetShorthand; ",
		possible = {}
	},

	SelectionImportShorthand = {
		detail = "any",
		doc = "Shorthand used for selection-based imports.",
		replace = "SelectionImportShorthand; ",
		possible = {}
	},

	PrintCompletionTime = {
		detail = "true | false",
		doc = "Whether to print completion time information.",
		replace = "PrintCompletionTime; ",
		possible = {
			{
				label = "true",
				detail = VALUEDET,
				doc = "Print completion time information."
			},
			{
				label = "false",
				detail = VALUEDET,
				doc = "Do not print completion time information."
			}
		}
	},

	ModuleAncestors = {
		detail = "any",
		doc = "A tuple of Instance paths that will be searched for modules to import.",
		replace = "ModuleAncestors; ",
		possible = {}
	},

	ImportTagGroups = {
		detail = "any",
		doc = "Groups of tags for organizing imports.",
		replace = "ImportTagGroups; ",
		possible = {}
	},

	AppliedTagGroups = {
		detail = "any",
		doc = "Tag groups that are currently applied.",
		replace = "AppliedTagGroups; ",
		possible = {}
	},

	TagExcludeBehaviour = {
		detail = "otherGroups | all | none",
		doc = "Behavior for excluding tags from completion.",
		replace = "TagExcludeBehaviour; ",
		possible = {
			{
				label = "otherGroups",
				detail = VALUEDET,
				doc = "Exclude tags from other groups."
			},
			{
				label = "all",
				detail = VALUEDET,
				doc = "Exclude all tags."
			},
			{
				label = "none",
				detail = VALUEDET,
				doc = "Do not exclude any tags."
			}
		}
	},

	StartupMessageEnabled = {
		detail = "true | false",
		doc = "Whether to show startup messages.",
		replace = "StartupMessageEnabled; ",
		possible = {
			{
				label = "true",
				detail = VALUEDET,
				doc = "Show startup messages."
			},
			{
				label = "false",
				detail = VALUEDET,
				doc = "Do not show startup messages."
			}
		}
	},

	AncestorIncludeTags = {
		detail = "any",
		doc = "Tags to include when searching ancestors.",
		replace = "AncestorIncludeTags; ",
		possible = {}
	},

	ModuleRefreshRate = {
		detail = "any",
		doc = "Rate at which modules are refreshed.",
		replace = "ModuleRefreshRate; ",
		possible = {}
	},

	ReplaceImportWithBlank = {
		detail = "true | false",
		doc = "Whether to replace imports with blank lines.",
		replace = "ReplaceImportWithBlank; ",
		possible = {
			{
				label = "true",
				detail = VALUEDET,
				doc = "Replace imports with blank lines."
			},
			{
				label = "false",
				detail = VALUEDET,
				doc = "Do not replace imports with blank lines."
			}
		}
	},

	NoLint = {
		detail = "any",
		doc = "Configuration for disabling linting.",
		replace = "NoLint; ",
		possible = {}
	},

	CompletionPriorities = {
		detail = "any",
		doc = "Priority settings for completion suggestions.",
		replace = "CompletionPriorities; ",
		possible = {}
	}
} :: {
	[string]: {
		detail: string,
		doc: string,
		replace: string,
		possible: {
			{
				label: string,
				detail: string,
				doc: string,
				codeSample: string?,
				replace: string
			}
		}
	}
}