local SYMBOLS_EXCEPT_UNDERSCORE = "([%!\"%#%$%%%&%'%(%)%*%+%,%-%.%/%:%;%<%=%>%?%@%[\\%]%^%`%{%|%}%~])"

local function invalidToComputed(segment)
	if not string.match(segment, "%s") and not string.match(segment, SYMBOLS_EXCEPT_UNDERSCORE) then return end
	
	local text = segment
	if string.sub(text, 1, 1) == "." then
		text = string.sub(text, 2)
	end
	return `["{text}"]`
end

local function sanitizePath(path: string)
	return string.gsub(path, "%.?([^%.]+)", invalidToComputed)
end

local function invalidNameToValid(name: string)
	return string.gsub(string.gsub(name, SYMBOLS_EXCEPT_UNDERSCORE, ""), "%s+", "_")
end

local function getIndentNormalized(value: string)
	value = value:gsub("<br>", "\n")
	
	if value:find("\n") then
		local lines = {}
		for line in value:gmatch("([^\n]*)\n?") do
			table.insert(lines, line)
		end
		local minIndent = math.huge
		for _, line in lines do
			if line:match("%S") then
				local indent = line:match("^(%s*)")
				if indent then
					minIndent = math.min(minIndent, #indent)
				end
			end
		end
		
		if minIndent == math.huge then
			minIndent = 0
		end

		for i = 1, #lines do
			local line = lines[i]
			if #line > 0 and line:match("^%s") then
				if #line >= minIndent then
					lines[i] = line:sub(minIndent + 1)
				end
			end
		end

		-- Rejoin the lines
		value = table.concat(lines, "\n")
	end
	
	return value:match("^%s*(.-)%s*$")
end

return {
	invalidNameToValid = invalidNameToValid,
	sanitizePath = sanitizePath,
	getIndentNormalized = getIndentNormalized,
	
	SYMBOLS_EXCEPT_UNDERSCORE = SYMBOLS_EXCEPT_UNDERSCORE
}