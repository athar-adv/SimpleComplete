--!strict

--[[
	Cursor String Utility
]]

local main = script.Parent.Parent
local utilities = main.Utilities

type CursorPosition = {
	line: number,
	character: number
}

type Blacklist = {
	string: boolean?,
	typeset: boolean?,
	memberaccess: boolean?,
	assignment: boolean?,
	parameter: boolean?,
	funcname: boolean?,
	var: boolean?,
	forloop: boolean?,
	comment: boolean?
}

type ContextResult =
|	"string"
|	"typeset"
|	"memberaccess"
|	"assignment"
|	"parameter"
|	"funcname"
|	"var"
|	"forloop"
|	"comment"
|	"nil"

local function lineclamp_lines(lines: {string}, line: number)
	local l = line
	local lc = #lines
	if l <= 0 then
		l = 1
	elseif l > lc then
		l = lc
	end
	return l
end

local function charclamp_lines(lines: {string}, line: number, char: number)
	local line = lineclamp_lines(lines, line)
	
	local c = char
	local l = #lines[line]
	if c == 0 then
		c = 1
	elseif c > l then
		c = l + 1
	end
	return c
end

local function lineclamp(doc: ScriptDocument, line: number)
	local l = line
	local lc = doc:GetLineCount()
	if l <= 0 then
		l = 1
	elseif l > lc then
		l = lc
	end
	return l
end

local function charclamp(doc: ScriptDocument, line: number, char: number)
	local line = lineclamp(doc, line)

	local c = char
	local l = #doc:GetLine(line)
	if c == 0 then
		c = 1
	elseif c > l then
		c = l + 1
	end
	return c
end

local function linecharclamp_lines(lines: {string}, line: number, char: number): (number, number)
	return lineclamp_lines(lines, line), charclamp_lines(lines, line, char)
end

local function linecharclamp(doc: ScriptDocument, line: number, char: number): (number, number)
	return lineclamp(doc, line), charclamp(doc, line, char)
end

local function insertStringTuple(tbl: {any}, str: string)
	for ancestorPath in string.gmatch(str, "([^,]+)") do
		local ancestorPath = ancestorPath:match("^%s*(.-)%s*$")
		if ancestorPath and ancestorPath ~= "" then
			table.insert(tbl, ancestorPath)
		end
	end
end

local function setStringTuple(tbl: {[any]: any}, str: string)
	for ancestorPath in string.gmatch(str, "([^,]+)") do
		local ancestorPath = ancestorPath:match("^%s*(.-)%s*$")
		if ancestorPath and ancestorPath ~= "" then
			tbl[ancestorPath] = true
		end
	end
end

local function setNamedStringTuple(tbl: {[any]: any}, str: string)
	local split = string.split(str, ",")
	for _, pair in split do
		local k, v = string.match(pair, "%s*([%w%p]+)%s*:%s*([%w%p]+)")
		if not k or not v then continue end
		tbl[k] = v
	end
end

local function getText(lines: {string}, al: number, ac: number, bl: number, bc: number)
	local first = lines[al]
	first = first:sub(ac)
	local second = lines[bl]
	second = second:sub(bc)

	local sublines = {
		first
	}

	for i = al + 1, bl - 1 do
		table.insert(sublines, lines[i])
	end
	table.insert(sublines, second)
	return table.concat(sublines, "\n")
end

local function lineCharacterToFileCharacter(doc: ScriptDocument, line: number, char: number): number
	return #doc:GetText(1, 1, line, char)
end

local function lineCharacterToFileCharacter_lines(lines: {string}, line: number, char: number): number
	return #getText(lines, 1, 1, line, char)
end

local function getSourceLines(doc: ScriptDocument, pos: CursorPosition?, calculateLines: boolean?): (string, {string})
	if calculateLines == nil then
		calculateLines = true
	end
	local s: string, l: {string}
	
	if pos then
		local line, c = linecharclamp(doc, pos.line, pos.character)
		
		local source = doc:GetText(1, 1, line, c)
		if calculateLines then
			s, l = source, string.split(source, "\n")
		else
			s, l = source, {}
		end
	else
		local source = doc:GetText()
		if calculateLines then
			s, l = source, string.split(source, "\n")
		else
			s, l = source, {}
		end
	end
	
	return s, l
end

local function getPrefix(doc: ScriptDocument, pos: CursorPosition, symbol: string?, isnotautocomplete: boolean?): string?
	if isnotautocomplete then
		local l = lineclamp(doc, pos.line)
		if pos.character == #doc:GetLine(l) then
			pos.character += 1
		end
	end
	
	local l, c = linecharclamp(doc, pos.line, pos.character)
	local line = doc:GetText(l, 1, l, c)
	
	local reversed = line:reverse()
	local prefix: string? = ""

	if symbol then
		prefix = nil
		local pattern = `([%w_]*%p+)`
		local match = reversed:match(pattern)
		prefix = match
	else
		local match = reversed:match("([%w_]+)")
		if match then prefix = match end
		if not match then return prefix end
	end
	
	if not prefix then return end
	
	local normal = prefix:reverse()
	if symbol then
		local s, e, actualSymbol = string.find(normal, `({string.gsub(symbol, "(%p)", "%%%1")})`)
		if s then
			normal = string.sub(normal, s)
		end
	end

	return normal
end

local function checkShorthand(doc: ScriptDocument, pos: CursorPosition, shorthand: string, isnotautocomplete: boolean?): string?
	local symbol = if shorthand == "nil" or shorthand == "" then nil else shorthand
	
	local prefix = getPrefix(doc, pos, symbol, isnotautocomplete)
	if not prefix then return end

	if shorthand and shorthand ~= "" and shorthand ~= "nil" and not shorthand:match("%s") then
		local used = string.match(prefix, "(%p+)")
		if not used then return end
		
		local found = false
		local builtShorthand = ""
		for i = 1, #used do
			local char = string.sub(used, i, i)
			builtShorthand ..= char
			if builtShorthand == shorthand then
				found = true
				break
			end
		end
		
		if not found then return end
	end

	return prefix
end

local function clearOtherItems(Editor: any, response: any)
	local newItems = {}
	for i, item in response.items do
		if not item.documentation then continue end
		local docstring = item.documentation.value
		if 
			not string.match(docstring, Editor.SnippetDocstringId) 
			and not string.match(docstring, Editor.ImportDocstringId) 
		then continue end

		table.insert(newItems, item)
	end
	response.items = newItems
end

local function buildNewlineIndex(src: string)
	local newlineIndex = {
		[1] = 1
	}

	local l = 2
	for pos in string.gmatch(src, "\n()") do
		table.insert(newlineIndex, pos)
		l += 1
	end
	
	return newlineIndex
end

-- Binary search for line index
local function findLineIndex(newlineIndex: {number}, pos: number)
	local left, right = 1, #newlineIndex
	local resultLineIndex = 1
	local resultCharPos = 1

	while left <= right do
		local mid = (left + right) // 2
		local charpos, lineIndex = newlineIndex[mid], mid

		if charpos <= pos then
			resultLineIndex = lineIndex
			resultCharPos = charpos

			left = mid + 1
		else
			right = mid - 1
		end
	end

	return resultLineIndex, resultCharPos
end

local function matchAll(newLineIndex: {number}, lines: {string}, source: string, pattern: string, matchFn: (line: string, matchStart: number, lineIndex: number, lineCharPos: number, ...any) -> boolean)
	local p = "()"..pattern
	for pos, a, b, c, d, e, f, g, h, i, j, k, l in string.gmatch(source, p) do
		if not pos then continue end
		local lineIndex, lineCharPos = findLineIndex(newLineIndex, pos::any)
		local doContinue = matchFn(lines[lineIndex], pos::any, lineIndex, lineCharPos, a,b,c,d,e,f,g,h,i,j,k,l)
		if not doContinue then break end
	end
end

-- Scans the document and returns the boundaries of each section
local function scanSections(sourcec: {string} | ScriptDocument, maxLine: number)
	local sections = {
		lastDirective = 0,
		lastComment = 0,
		lastService = 0,
		lastSharedVar = 0,
		lastModule = 0,
	}
	local isTable = type(sourcec) == "table"
	local inSharedVarBlock = false
	local inMultilineComment = false
	local multilineCommentDepth = 0
	local serviceBlockEnded = false
	local moduleBlockStarted = false -- NEW: Track if we've seen any modules yet
	local braceDepth = 0

	for i = 1, maxLine do
		local line = isTable and (sourcec::any)[i] or (sourcec::any):GetLine(i)

		-- Track brace depth to detect table declarations
		for char in line:gmatch("[{}]") do
			if char == "{" then
				braceDepth = braceDepth + 1
			elseif char == "}" then
				braceDepth = math.max(0, braceDepth - 1)
			end
		end

		-- Handle multiline comment state
		if not inMultilineComment then
			local openBrackets = line:match("%-%-(%[=*%[)")
			if openBrackets then
				inMultilineComment = true
				multilineCommentDepth = #openBrackets - 2
				if not serviceBlockEnded then
					sections.lastComment = i
				end

				local closeBrackets = ("%]" .. string.rep("=", multilineCommentDepth) .. "%]")
				if line:match(closeBrackets) then
					inMultilineComment = false
				end
				continue
			end
		else
			if not serviceBlockEnded then
				sections.lastComment = i
			end
			local closeBrackets = ("%]" .. string.rep("=", multilineCommentDepth) .. "%]")
			if line:match(closeBrackets) then
				inMultilineComment = false
			end
			continue
		end

		-- Skip lines if we're inside a table declaration
		if braceDepth > 0 then
			continue
		end

		-- Empty line ends shared var block
		if line:match("^%s*$") then
			inSharedVarBlock = false
			continue
		end

		-- Check line type in order
		local isDirective = line:find("^%s*%-%-[?!].-$")
		local isRegularComment = line:find("^%s*%-%-") and not isDirective

		local isService = false
		if not isRegularComment then
			isService = line:match("^%s*local%s+[%w_]+%s*=%s*game:GetService%s*%(%s*['\"].-['\"]%s*%)%s*$") ~= nil
		end

		local isModule = false
		if not isRegularComment then
			isModule = line:match("^%s*local%s+[%w_]+%s*=%s*require%s*%b()%s*$")
				or line:match('^%s*local%s+[%w_]+%s*=%s*require%s*%b""%s*$')
				or line:match("^%s*local%s+[%w_]+%s*=%s*require%s*%b''%s*$")
		end

		-- CRITICAL: Only count local vars as "shared" if we haven't seen modules yet
		local isLocalVar = not moduleBlockStarted 
			and line:match("^%s*local%s+[%w_]+%s*=") 
			and not isService 
			and not isModule

		if isDirective then
			sections.lastDirective = i
			inSharedVarBlock = false
		elseif isRegularComment then
			-- Only track comments in the header section
			if not serviceBlockEnded then
				sections.lastComment = i
			end
			inSharedVarBlock = false
		elseif isService then
			sections.lastService = i
			inSharedVarBlock = false
		elseif isModule then
			sections.lastModule = i
			inSharedVarBlock = false
			moduleBlockStarted = true -- Mark that we've entered module territory
			-- Modules come after services, so service block has ended
			if sections.lastService > 0 then
				serviceBlockEnded = true
			end
		elseif isLocalVar then
			-- Shared variable (only counted BEFORE first module)
			sections.lastSharedVar = i
			inSharedVarBlock = true
			-- If we have services and now have other local vars, service block ended
			if sections.lastService > 0 then
				serviceBlockEnded = true
			end
		else
			-- Non-empty, non-comment/variable line = service block definitely ended
			if sections.lastService > 0 then
				serviceBlockEnded = true
			end
			inSharedVarBlock = false
		end
	end

	return sections
end

local function findModuleImportPosition(sourcec: {string} | ScriptDocument, pos: CursorPosition)
	local sections = scanSections(sourcec, pos.line)

	-- Module imports go after shared vars, services, comments, or directives (in that priority)
	local insertLine = math.max(
		sections.lastModule + 1,
		sections.lastSharedVar + (sections.lastSharedVar > 0 and 2 or 0),
		sections.lastService + 2,
		sections.lastComment + 2,
		sections.lastDirective + 2,
		1
	)

	if type(sourcec) == "table" then
		return lineclamp_lines(sourcec, insertLine), 1
	else
		return lineclamp(sourcec, insertLine), 1
	end
end

local function findServiceImportPosition(sourcec: {string} | ScriptDocument, pos: CursorPosition)
	local sections = scanSections(sourcec, pos.line)

	-- Services go after comments, directives, or other services
	local insertLine = math.max(
		sections.lastService + 1,
		sections.lastComment + 2,
		sections.lastDirective + 2,
		1
	)

	if type(sourcec) == "table" then
		return lineclamp_lines(sourcec, insertLine), 1
	else
		return lineclamp(sourcec, insertLine), 1
	end
end

local function findSharedVarImportPosition(sourcec: {string} | ScriptDocument, pos: CursorPosition)
	local sections = scanSections(sourcec, pos.line)

	-- Shared vars go after services, comments, or directives
	local insertLine = math.max(
		sections.lastSharedVar + 1,
		sections.lastService + 2,
		sections.lastComment + 2,
		sections.lastDirective + 2,
		1
	)

	if type(sourcec) == "table" then
		return lineclamp_lines(sourcec, insertLine), 1
	else
		return lineclamp(sourcec, insertLine), 1
	end
end

local function findVariableImportPosition(sourcec: {string} | ScriptDocument, pos: CursorPosition)
	return findSharedVarImportPosition(sourcec, pos)
end

function isInString(sourcec: {string} | ScriptDocument, posLine: number, posChar: number)
	local len, cursorLine, lineText
	
	if typeof(sourcec) == "table" then
		posLine = lineclamp_lines(sourcec, posLine)
		posChar = charclamp_lines(sourcec, posLine, posChar)

		cursorLine = sourcec[posLine]:sub(1, posChar)
		lineText = sourcec[posLine]
		len = #sourcec
	else
		posLine = lineclamp(sourcec, posLine)
		posChar = charclamp(sourcec, posLine, posChar)

		cursorLine = sourcec:GetText(posLine, 1, posLine, posChar)
		lineText = sourcec:GetLine(posLine)
		len = sourcec:GetLineCount()
	end
	
	-- Single line string
	local start = string.match(cursorLine:reverse(), "()['\"`]")
	if start and posChar >= start then
		local closing = string.match(lineText, "['\"`]()", #cursorLine - start + 2)
		
		if closing and posChar <= closing then
			return true
		end
	end
	
	-- Multiline strings (and by extension multiline comments as both have the same syntax)
	local closedStart, closed, closedEnd = string.match(lineText, "%[%[()(.-)()%]%]")
	if closedStart and closed and closedEnd and posChar >= closedStart and posChar <= closedEnd then
		return true
	end

	local start = posLine - 30
	local target = posLine + 30
	if typeof(sourcec) == "table" then
		start = lineclamp_lines(sourcec, start)
		target = lineclamp_lines(sourcec, target)
	else
		start = lineclamp(sourcec, start)
		target = lineclamp(sourcec, target)
	end
	
	local openLine, openChar
	local closeLine, closeChar
	
	local isinstring = false
	local lineNum = start
	
	local lines
	if typeof(sourcec) == "table" then
		lines = sourcec
	else
		local clampedc = charclamp(sourcec, target, #sourcec:GetLine(target))
		lines = sourcec:GetText(start, 1, target, clampedc):split("\n")
	end
	
	for _, line in lines do
		if lineNum >= target then
			break
		end
		if openLine and openChar and closeLine and closeChar then
			if (posLine >= openLine and posLine <= closeLine) then
				if posLine == openLine then
					if posChar < openChar then
						isinstring = false
						break
					end
				elseif posLine == closeLine then
					if posChar > closeChar then
						isinstring = false
						break
					end
				end
				isinstring = true
				break
			end
		end
		
		local close = string.match(line, "()%][=]-%]")
		if close then
			closeLine, closeChar = lineNum, close
			lineNum += 1
			continue
		end
		
		local open = string.match(line, "%[[=]-%[()")
		if not open then lineNum += 1 continue end

		openLine, openChar = lineNum, open
		lineNum += 1
	end
	
	return isinstring
end

local function isInNonImportContext(sourcec: {string} | ScriptDocument, line: number, char: number, whitelistedSymbol: string?, checkBlacklist: Blacklist?): (boolean, ContextResult)
	local cursorLine, lineText
	if type(sourcec) == "table" then
		local sourcec= sourcec::{string}
		local c = charclamp_lines(sourcec, line, char)
		local l = lineclamp_lines(sourcec, line)

		cursorLine = sourcec[l]:sub(1, c)
		lineText = sourcec[l]
	else
		local sourcec = sourcec::ScriptDocument
		
		local c = charclamp(sourcec, line, char)
		local l = lineclamp(sourcec, line)

		cursorLine = sourcec:GetText(l, 1, l, c)
		lineText = sourcec:GetLine(l)
	end
	local rcursline = cursorLine:reverse()
	
	if not checkBlacklist or (checkBlacklist and not checkBlacklist.string) then
		if isInString(sourcec, line, char) then
			return true, "string"
		end
	end
	
	if not checkBlacklist or (checkBlacklist and not checkBlacklist.memberaccess and not checkBlacklist.typeset) then
		-- Check for dot access (. or :)
		local multisymbol = string.match(rcursline, '([%p]+)')
		local _, e, symbol = string.find(rcursline, '(%p)')

		if symbol and e and multisymbol then
			-- Fast path for typecast since it's unambiguous
			if multisymbol == "::" then
				return true, "typeset"
			end
			
			local _, identEnd, ident = string.find(rcursline, "([%w]+)", e)
			local isAfterFnCall = string.match(multisymbol, "([:.]%s-[)%]])")
			
			if isAfterFnCall then
				return true, "memberaccess"
			end
			if ident and identEnd then
				if symbol == ":" then
					local keyword = string.match(rcursline, "(%w+)", identEnd + 1)
					
					if keyword == "lacol" or keyword == "rof" or keyword == "noitcnuf" then
						return true, "typeset"
					end
				end
				
				if symbol and (symbol == ":" or symbol == ".") then
					return true, "memberaccess"
				end
			end
		end
	end
	
	if not checkBlacklist or (checkBlacklist and not checkBlacklist.assignment) then
		local equals = string.match(lineText, '(%p)', char)
		if equals and equals == "=" then
			if equals ~= whitelistedSymbol then
				return true, "assignment"
			end
		end
	end
	
	if not checkBlacklist or (checkBlacklist and not checkBlacklist.parameter) then
		-- Check if inside a function parameter list
		local _, funcParenStart = string.find(lineText, "%f[%w]function%w-%(")
		if funcParenStart and char > funcParenStart then
			local closingParen = string.find(lineText, "%)()", funcParenStart)
			if not closingParen or (closingParen and char <= closingParen) then
				return true, "parameter"
			end
		end
	end
	if not checkBlacklist or (checkBlacklist and not checkBlacklist.funcname) then
		-- Check for local function (named or anonymous)
		local fnNameStart = string.find(cursorLine, "%f[%w]function()")
		if fnNameStart and char > fnNameStart then
			local paren = string.find(cursorLine, "%f[%w]function%w-%(()")
			if not paren or (paren and char < paren) then
				return true, "funcname"
			end
		end
	end
	if not checkBlacklist or (checkBlacklist and not checkBlacklist.var) then
		local localStart = string.find(cursorLine:reverse(), "(%f[%w]lacol%f[^%w])")
		if localStart and char > localStart then
			local equals = string.find(cursorLine, "=", #cursorLine - localStart + 1)
			
			if not equals then
				return true, "var"
			end
			if equals and char < equals then
				return true, "var"
			end
		end
	end
	if not checkBlacklist or (checkBlacklist and not checkBlacklist.forloop) then
		local forStart = string.find(cursorLine, "%f[%w]for%f[^%w]")
		if forStart and char > forStart then
			local inStart = string.find(lineText, "%f[%w]in%f[^%w]", forStart)
			local equals = string.find(lineText, "=", forStart)
			if not equals and not inStart then
				return true, "forloop"
			end
			if equals and char < equals then
				return true, "forloop"
			end
			if inStart and char < inStart then
				return true, "forloop"
			end
		end
	end
	-- Single line comment
	if not checkBlacklist or (checkBlacklist and not checkBlacklist.comment) then
		local commentPos = string.find(cursorLine, "%-%-")
		if commentPos and char > commentPos then
			return true, "comment"
		end
	end
	
	return false, "nil"
end

local function getDirectiveValue(sourcec: {string} | ScriptDocument, pattern: string): string?
	local p = "()"..pattern

	local len
	if typeof(sourcec) == "table" then
		len = #sourcec
	else
		len = sourcec:GetLineCount()
	end

	for lineNum = 1, math.min(30, len) do
		local line
		if typeof(sourcec) == "table" then
			line = sourcec[lineNum]
		else
			line = sourcec:GetLine(lineNum)
		end

		local pos, value = string.match(line, p)

		if not value or not pos then continue end

		local isinstring = isInString(sourcec, lineNum, pos :: any)
		if isinstring then continue end

		if value == "nil" then
			value = ""
		end
		return value
	end
	return
end

return {
	lineclamp_lines = lineclamp_lines,
	charclamp_lines = charclamp_lines,
	linecharclamp_lines = linecharclamp_lines,
	
	lineclamp = lineclamp,
	charclamp = charclamp,
	linecharclamp = linecharclamp,
	
	getSourceLines = getSourceLines,
	getPrefix = getPrefix,
	
	isInString = isInString,
	isInNonImportContext = isInNonImportContext,
	
	findModuleImportPosition = findModuleImportPosition,
	findServiceImportPosition = findServiceImportPosition,
	findVariableImportPosition = findVariableImportPosition,
	findSharedVarImportPosition = findSharedVarImportPosition,
	
	findLineIndex = findLineIndex,
	
	checkShorthand = checkShorthand,
	matchAll = matchAll,
	buildNewlineIndex = buildNewlineIndex,
	
	setStringTuple = setStringTuple,
	insertStringTuple = insertStringTuple,
	setNamedStringTuple = setNamedStringTuple,
	
	clearOtherItems = clearOtherItems,
	lineCharacterToFileCharacter = lineCharacterToFileCharacter,
	lineCharacterToFileCharacter_lines = lineCharacterToFileCharacter_lines,
	
	getDirectiveValue = getDirectiveValue,
	getText = getText
}

