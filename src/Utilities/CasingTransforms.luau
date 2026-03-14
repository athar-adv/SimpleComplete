return {
	CamelCase = function(str)
		return string.lower(string.sub(str, 1, 1)) .. string.sub(str, 2)
	end,
	PascalCase = function(str)
		return string.upper(string.sub(str, 1, 1)) .. string.sub(str, 2)
	end,
	SnakeCase = function(str)
		return string.lower(string.gsub(str, "(%l)(%u)", "%1_%2"))
	end,
	KebabCase = function(str)
		return string.lower(string.gsub(str, "(%l)(%u)", "%1-%2"))
	end,
	LoudSnakeCase = function(str)
		return string.upper(string.gsub(str, "(%l)(%u)", "%1_%2"))
	end,
	FlatCase = string.lower,
	UpperCase = string.upper
}