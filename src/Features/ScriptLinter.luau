--!strict
--!optimize 2
--?no-lint {}

--[[
	Script Source Linter
	
	NOTES:
		[*]: Some linting features to add: {
			[O]: Docstring tags & docstring attributes,
			[1/2]: Dead/unused code
		}
]]

local main = script.Parent.Parent
local utilities = main.Utilities

local info = utilities.AutocompleteInfo
local Directives = require(info.Directives)

local Editor = require(main.Editor)
local Cursor = require(utilities.Cursor)

local luaup = utilities.Luaup
local cst = require(luaup.cst)
local parse = require(luaup.parse)

local SC_DIR_NAME_LOOKUP = {}
for _, v in Directives.sc do
	SC_DIR_NAME_LOOKUP[v.label] = true
end

local TESTING_MODE = false
local TESTING_WHITELIST = {
	SC_Test = true,
	--AutoImports = true
}

type table = {[any]: any}

type Scopes = {
	[number]: {
		type: string?,
		startLine: number?,
		endLine: number?,
		depth: number?,
		closer: string?,
		activeScopes: any
	}
}

type PersistentItems = table & {Script: LuaSourceContainer, Lines: {string}, NewLineIndex: {number}, Source: string}

type Linter = {
	pattern: string,
	handler: (persistent: PersistentItems, lineIndex: number, lineCharPos: number, line: string, startPosition: number, ...any) -> Editor.AnalysisItem?
}

type LinterContainer = {
	Filters: {Linter | (diagnostics: {Editor.AnalysisItem}, persistent: PersistentItems) -> ()},
	Persistent: table
}

local function deepvaluecopy(t: table): table
	local copy = {}
	for k, v in t do
		if typeof(v) == "table" then
			copy[k] = deepvaluecopy(v)
		else
			copy[k] = v
		end
	end
	return copy
end

local Filters: {[string]: LinterContainer} = {
	InvalidDirectives = {
		Persistent = {},
		Filters = {
			{
				pattern = "%-%-%?([%w%-]+)()",
				handler = function(persistent, lineIndex, _, line, s, directive, e)
					if not directive or not s or not e then return end
					if SC_DIR_NAME_LOOKUP[directive] then return end
					if Cursor.isInString(persistent.Lines, lineIndex, s) then return end
					
					return {
						code = "InvalidDirectives",
						message = `'{directive}' is not a valid SimpleComplete directive.`,
						severity = Enum.Severity.Warning,
						range = {
							start = {
								line = lineIndex,
								character = s
							},
							["end"] = {
								line = lineIndex,
								character = e + 1
							}
						}
					}
				end,
			}
		}
	},
	UnusedVariables = {
		Persistent = {},
		Filters = {
			function(diagnostics, persistent)
				local root = parse(persistent.Source).cst :: cst.Cst

				local usedVariables = {}
				local varDeclarations = {}
				local blockHierarchy = {}
				
				local processTable, processExpression, processStatement, processBlock
				
				local function markVariableUsed(currentBlock: cst.Block, varName: string, span: cst.Span)
					if usedVariables[currentBlock][varName] then return end
					usedVariables[currentBlock][varName] = span
				end

				local function processType(currentBlock: cst.Block, expr: cst.Type)
					if expr.kind == "table" then
						for _, pair in expr.fields do
							local field = pair.node
							
							processType(currentBlock, field.type)
						end
					elseif expr.kind == "function" then
						for _, pair in expr.params do
							local param = pair.node
							processType(currentBlock, param.type)
						end
						local ret = expr.ret
						if ret.kind == "list" then
							for _, pair in ret.types do
								local t = pair.node
								processType(currentBlock, t)
							end
							if ret.tail then
								local tail = ret.tail
								if tail.kind == "variadic" then
									processType(currentBlock, tail.type)
								end
							end
						else
							processType(currentBlock, ret::any)
						end
					elseif expr.kind == "reference" then
						local prefix = expr.prefix
						if prefix then
							markVariableUsed(currentBlock, prefix.name.text, prefix.name.span)
						end
						if expr.generics then
							for _, pair in expr.generics.types do
								local t = pair.node
								processType(currentBlock, t :: cst.Type)
							end
						end
					elseif expr.kind == "typeof" then
						processExpression(currentBlock, expr.expr)
					end
				end
				
				local function processVariable(currentBlock: cst.Block, var: cst.Var)
					local root = var.root
					if root.kind == "name" then
						markVariableUsed(currentBlock, root.tok.text, root.tok.span)
					end
					
					for _, suffix in var.suffixes do
						if suffix.kind == "exprindex" then
							processExpression(currentBlock, suffix.expr)
						elseif suffix.kind == "call" then
							local arg = suffix.arg
							if arg.kind == "pack" then
								for _, pair in arg.exprs do
									processExpression(currentBlock, pair.node)
								end
							elseif arg.kind == "table" then
								processTable(currentBlock, arg)
							end
						end
					end
				end
				
				local function processIString(currentBlock: cst.Block, istring: cst.IString)
					if istring.kind == "complex" then
						for _, pair in istring.middle do
							processExpression(currentBlock, pair.node)
						end
					end
				end
				
				function processTable(currentBlock: cst.Block, tableExpr: cst.Expr_Table)
					local tbl = tableExpr.table
					for _, pair in tbl.fields do
						local field = pair.node
						if field.kind == "namekey" then
							processExpression(currentBlock, field.value)
						elseif field.kind == "exprkey" then
							processExpression(currentBlock, field.key)
							processExpression(currentBlock, field.value)
						elseif field.kind == "nokey" then
							processExpression(currentBlock, field.value)
						end
					end
				end
				
				local function processBinaryOp(currentBlock: cst.Block, binop: cst.Expr_Binary)
					processExpression(currentBlock, binop.left)
					processExpression(currentBlock, binop.right)
				end
				
				local function processUnaryOp(currentBlock: cst.Block, unop: cst.Expr_Unary)
					processExpression(currentBlock, unop.expr)
				end
				
				local function processCall(currentBlock: cst.Block, call: cst.Var)
					local root = call.root
					if root.kind == "name" then
						markVariableUsed(currentBlock, root.tok.text, root.tok.span)
					elseif root.kind == "paren" then
						processExpression(currentBlock, root.expr)
					end
					
					for _, suffix in call.suffixes do
						if suffix.kind == "exprindex" then
							processExpression(currentBlock, suffix.expr)
						elseif suffix.kind == "call" then
							local arg = suffix.arg
							if arg.kind == "pack" then
								for _, pair in arg.exprs do
									processExpression(currentBlock, pair.node)
								end
							elseif arg.kind == "table" then
								processTable(currentBlock, arg)
							end
						end
					end
				end
				
				function processExpression(currentBlock: cst.Block, expr: cst.Expr)
					if expr.kind == "var" then
						processVariable(currentBlock, expr.var)
					elseif expr.kind == "istring" then
						processIString(currentBlock, expr.istring)
					elseif expr.kind == "table" then
						processTable(currentBlock, expr)
					elseif expr.kind == "binary" then
						processBinaryOp(currentBlock, expr)
					elseif expr.kind == "unary" then
						processUnaryOp(currentBlock, expr)
					elseif expr.kind == "function" then
						processBlock(expr.body.block, currentBlock)
					elseif expr.kind == "assertion" then
						processExpression(currentBlock, expr.expr)
						processType(currentBlock, expr.type)
					end
				end
				
				function processStatement(currentBlock: cst.Block, node: cst.Stat)
					if node.kind == "localvariable" then
						-- Record variable declarations
						for _, pair in node.bindings do
							local binding = pair.node
							-- _ at start is convention for intentionally unused
							if binding.name.text:sub(1, 1) ~= "_" then
								table.insert(varDeclarations[currentBlock], {
									name = binding.name.text,
									span = binding.name.span
								})
							end
							
							local tt = binding.type
							if tt then
								local t = tt.type
								processType(currentBlock, t)
							end
						end
						
						if node.values then
							for _, pair in node.values.exprs do
								processExpression(currentBlock, pair.node)
							end
						end

					elseif node.kind == "call" then
						processCall(currentBlock, node.call)
					elseif node.kind == "assign" then
						--for _, pair in node.left do
						--	local target = pair.node
						--	processVariable(currentBlock, target)
						--end
						for _, pair in node.right do
							processExpression(currentBlock, pair.node)
						end
					elseif node.kind == "repeat" or node.kind == "while" then
						processExpression(currentBlock, node.condition)
						processBlock(node.block, currentBlock)
					elseif node.kind == "if" then
						for _, pair in node.branches do
							local node = pair.node
							processExpression(currentBlock, node.condition)
							processBlock(node.block, currentBlock)
						end
					elseif node.kind == "numericfor" then
						processExpression(currentBlock, node.start_expr)
						processExpression(currentBlock, node.end_expr)
						if node.step then
							processExpression(currentBlock, node.step.expr)
						end
					elseif node.kind == "forin" then
						for _, pair in node.exprs do
							processExpression(currentBlock, pair.node)
						end
						processBlock(node.block, currentBlock)
					elseif node.kind == "localfunction" then
						if node.name.text:sub(1, 1) ~= "_" then
							table.insert(varDeclarations[currentBlock], {
								name = node.name.text,
								span = node.name.span
							})
						end
						for _, pair in node.body.params do
							local param = pair.node
							if not param.type then continue end
							processType(currentBlock, param.type.type)
						end
						if node.body.ret then
							processType(currentBlock, node.body.ret.type :: cst.Type)
						end
						processBlock(node.body.block, currentBlock)
					elseif node.kind == "function" then
						for _, pair in node.body.params do
							local param = pair.node
							if not param.type then continue end
							processType(currentBlock, param.type.type)
						end
						if node.body.ret then
							processType(currentBlock, node.body.ret.type :: cst.Type)
						end
						local rootName = node.names[1]
						if rootName then
							local node = rootName.node
							markVariableUsed(currentBlock, node.text, node.span)
						end
						processBlock(node.body.block, currentBlock)
					end
				end
				
				function processBlock(currentBlock: cst.Block, lastBlock: cst.Block?)
					if not usedVariables[currentBlock] and not varDeclarations[currentBlock] then
						usedVariables[currentBlock] = {}
						varDeclarations[currentBlock] = {}
					end
					
					-- Track block hierarchy
					if lastBlock and not blockHierarchy[lastBlock] then
						blockHierarchy[lastBlock] = {}
					end
					if lastBlock then
						table.insert(blockHierarchy[lastBlock], currentBlock)
					end
					for _, pair in currentBlock.stats do
						local node = pair.node
						processStatement(currentBlock, node)
					end
					local last = currentBlock.last_stat
					if last then
						local stat = last.stat
						if stat.kind ~= "return" then return end
						for _, pair in stat.exprs do
							local expr = pair.node
							processExpression(currentBlock, expr)
						end
					end
				end
				
				processBlock(root.block)

				persistent.VarDeclarations = varDeclarations
				persistent.UsedVariables = usedVariables
				persistent.BlockHierarchy = blockHierarchy
			end,
			function(diagnostics, persistent)
				local usedVariables: {[cst.Block]: {[string]: cst.Span}} = persistent.UsedVariables
				local varDeclarations: {[cst.Block]: {{name: string, span: cst.Span}} } = persistent.VarDeclarations
				local blockHierarchy: {[cst.Block]: {cst.Block}} = persistent.BlockHierarchy
				
				local function isVariableUsedInScope(span: cst.Span, varName: string, block: cst.Block)
					if usedVariables[block] then
						local used = usedVariables[block][varName]
						if used and used.x > span.y then
							return true
						end
					end
					if blockHierarchy[block] then
						for _, childBlock in blockHierarchy[block] do
							if isVariableUsedInScope(span, varName, childBlock) then
								return true
							end
						end
					end

					return false
				end

				for block, tbl in varDeclarations do
					for _, info in tbl do
						if not isVariableUsedInScope(info.span, info.name, block) then
							local line, lineCharPos = Cursor.findLineIndex(persistent.NewLineIndex, info.span.x)
							local diagnostic: Editor.AnalysisItem = {
								code = "UnusedVariables",
								message = `Variable '{info.name}' is never used; consider prefixing this variable with '_' or removing it.`,
								severity = Enum.Severity.Warning,
								range = {
									start = {
										line = line,
										character = info.span.x - lineCharPos + 2,
									},
									["end"] = {
										line = line,
										character = info.span.y - lineCharPos + 2
									}
								}
							}

							table.insert(diagnostics, diagnostic)
						end
					end
				end
			end,
		}
	},
	DeadCode = {
		Persistent = {},
		Filters = {
			
		}
	}
}

local function linter(request: Editor.AnalysisRequest, response: Editor.AnalysisResponse)
	local requestScript = request.script
	if TESTING_MODE and not TESTING_WHITELIST[requestScript.Name] then return end
	
	local src = Editor.getSrc(requestScript)
	local lines = src:split("\n")
	
	local newlineIndex = Cursor.buildNewlineIndex(src)
	
	local disabledLintersSetting = Editor.getSetting(lines, "NoLint", nil, true)
	local disabledLinters = {}
	Cursor.setStringTuple(disabledLinters, disabledLintersSetting)
	
	local linterList = {}
	for name, linter in Filters do
		if disabledLinters[name] then continue end
		linterList[name] = linter
	end
	for linterName, linterItems in linterList do
		local persistent = deepvaluecopy(linterItems.Persistent)
		persistent.Script = requestScript
		persistent.Lines = lines
		persistent.NewLineIndex = newlineIndex
		persistent.Source = src
		
		for _, linter in linterItems.Filters do
			if typeof(linter) == "function" then
				linter(response.diagnostics, persistent)
				continue
			end
			
			Cursor.matchAll(newlineIndex, lines, src, linter.pattern, function(line, start, lineIndex, lineCharPos, ...)
				local item = linter.handler(persistent, lineIndex, lineCharPos, line, start, ...)
				if item then
					table.insert(response.diagnostics, item)
				end
				return true
			end)
		end
	end
	
	return
end

return {
	Name = script.Name,
	Enabled = false,
	
	Enable = function()
		Editor.registerAnalysis("script-linter", 50, linter)
	end,
	
	Disable = function()
		Editor.deregisterAnalysis("script-linter")
	end,
} :: Editor.Feature

