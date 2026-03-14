--!strict

local Parent = script.Parent

local Cursor = require(Parent.Cursor)

local RAW_PATH_PATTERNS: {
	{
		pattern: string,
		handler: (variableMap: {[string]: string}, varToPathMap: {[string]: string}, varName: string, ...string) -> ()
	}
} = {
	-- game:GetService("Name")
	{
		pattern = [[local%s+([%w_]+)%s*=%s*game%s*:%s*GetService%s*%(%s*["'`]([%w_]+)["'`]%)%s*]],
		handler = function(variableMap, varToPathMap, varName, serviceName)
			local fullPath = "game." .. serviceName
			
			variableMap[fullPath] = varName
			varToPathMap[varName] = fullPath
		end,
	},
	
	-- obj:WaitForChild("Name")
	{
		pattern = [[local%s+([%w_]+)%s*=%s*([%w_]+):WaitForChild%s*%(%s*["'`]([%w_]+)["'`]%)%s*]],
		handler = function(variableMap, varToPathMap, varName, parentVar, child)
			local base = varToPathMap[parentVar]
			if base then
				local fullPath = base .. "." .. child
				variableMap[fullPath] = varName
				varToPathMap[varName] = fullPath
			end
		end,
	},

	-- obj:FindFirstChild("Name")
	{
		pattern = [[local%s+([%w_]+)%s*=%s*([%w_]+):FindFirstChild%s*%(%s*["'`]([%w_]+)["'`]%)%s*]],
		handler = function(variableMap, varToPathMap, varName, parentVar, child)
			local base = varToPathMap[parentVar]
			if base then
				local fullPath = base .. "." .. child
				variableMap[fullPath] = varName
				varToPathMap[varName] = fullPath
				return true
			end
		end,
	},
	
	-- local a = script.Parent["Foo"]Foo.Bar...
	{
		pattern = [[local%s+([%w_]+)%s*=%s*([%w_]-[%.%[][%w_%.%[%]'\"`]+)]],
		handler = function(variableMap, varToPathMap, varName, fullExpr)
			if variableMap[fullExpr] then return end
			local fullExpr = fullExpr
				:gsub("(%[['\"`])", ".")
				:gsub("['\"`]%]", "")
			
			local baseVar = fullExpr:match("^[%w_]+")
			if not baseVar then return end
			
			local basePath = varToPathMap[baseVar]
			
			if not basePath and baseVar == "script" then
				basePath = "script"
			elseif not basePath then
				return false
			end
			
			local suffix = fullExpr:sub(#baseVar + 1)
			local fullPath = basePath .. suffix
			
			if variableMap[fullPath] then return end
			
			variableMap[fullPath] = varName
			varToPathMap[varName] = fullPath
		end,
	},
}

local function getInstanceFromPath(path: string, relativeTo: Instance): Instance?
	local path: any = string.gsub(path, "game.", "")
	local curr = game
	if string.match(path, "^script%.") then
		path = string.gsub(path, "script.", "")
		curr = relativeTo
	end
	
	if path == "game" then
		path = nil
	end
	if path == "script" then
		path = nil
		curr = relativeTo
	end

	if path then
		local split = string.split(path, ".")
		for _, v in split do
			local success, result = pcall(function() return curr[v] end)
			if not success then
				return
			end
			curr = result
		end
	end

	return curr
end

local function findScriptRelativePath(ancestorPath: string, target: Instance, relativeTo: Instance): string
	local name = target.Name
	if target.Parent == relativeTo then
		return "script." .. name
	elseif target.Parent == relativeTo.Parent then
		return "script.Parent." .. name
	else
		local pathUp = "script"
		local current = relativeTo :: Instance

		while current.Parent and not target:IsDescendantOf(current.Parent) do
			current = current.Parent
			pathUp = pathUp .. ".Parent"
		end

		local downwardPath = {}
		local traverse = target.Parent
		while traverse and traverse ~= current.Parent do
			table.insert(downwardPath, 1, traverse.Name)
			traverse = traverse.Parent
		end

		local downwardStr = table.concat(downwardPath, ".")
		local path
		if downwardStr ~= "" then
			downwardStr = "Parent." .. downwardStr
			path = pathUp .. "." .. downwardStr .. "." .. name
		else
			path = pathUp .. "." .. name
		end
		return path
	end
end

local function findSharedPath(sourceText: string, path: string): string?
	local path = path:match("^%s*(.-)%s*$")
	if not path then return end
	
	local root = path:match("([^.]+)")
	if root ~= "game" and root ~= "script" then
		path = "game."..path
	end
	local variableMap = {
		game = "game",
		script = "script"
	}
	local varToPathMap = {
		game = "game",
		script = "script"
	}

	for _, entry in RAW_PATH_PATTERNS do
		for a, b, c, d in string.gmatch(sourceText, entry.pattern) do
			entry.handler(variableMap, varToPathMap, a, b, c, d)
		end
	end
	
	-- Try to find the longest matching prefix from variableMap
	local bestMatch, bestVar = "", ""
	for fullPath, varName in variableMap do
		if path:sub(1, #fullPath) == fullPath and #fullPath > #bestMatch then
			bestMatch = fullPath
			bestVar = varName
		end
	end

	if bestMatch ~= "" then
		local suffix = path:sub(#bestMatch + 1)
		-- Clean up leading dot if present
		if suffix:sub(1, 1) == "." then
			suffix = suffix:sub(2)
		end
		return suffix ~= "" and (bestVar .. "." .. suffix) or bestVar
	end

	return
end

local blacklist = {
	memberaccess = true, 
	var = true, 
	typeset = true, 
	assignment = true
}

local function simplifyPath(obscuredPath: string)
	local path = obscuredPath:gsub('game:GetService%("([^"]+)"%)', function(service)
		return "game".."."..service
	end)
	
	path = path:gsub('%[["\'`]([^"\'`]+)["\'`]%]', function(index)
		return "." .. index
	end)
	
	path = path:gsub(':FindFirstChild%("([^"]+)"%)', function(arg)
		return "." .. arg
	end)
	
	path = path:gsub(':WaitForChild%("([^"]+)"%)', function(arg)
		return "." .. arg
	end)
	
	path = path:gsub('(%.%.)', '.')

	return path
end

local function findRawPath(lines: {string}, line: number, char: number, sharedPath: string, prefix: string?, suffix: string?): string
	local s, e, f = string.find(sharedPath,"([^%.]+)")
	-- Fast path: path isn't shared
	if f == "game" or f == "script" or not e or not f then
		return sharedPath
	end
	
	local l,c = Cursor.linecharclamp_lines(lines, line, char)
	
	local currentPath, currentVar = string.sub(sharedPath, e + 1), f
	-- Slow path: traverse the tree of variables until raw path is found
	for l = line, 1, -1 do
		local ltext = lines[l]
		if not ltext then continue end
		
		local pat = `()local%s+{currentVar}%s*=%s*{prefix or ""}{suffix ~= nil and "(.-)" or "(.+)"}{suffix or ""}`
		local strt, obscuredPath = string.match(ltext, pat)
		
		if not obscuredPath or not strt then continue end
		
		local path = simplifyPath(obscuredPath)
		
		local s, r = Cursor.isInNonImportContext(lines, l, strt :: any, nil, blacklist)
		if s then continue end
		
		local s, e, v = string.find(path,"([^%.]+)")
		if not e or not v then continue end
		
		currentPath = string.sub(path, e + 1)..currentPath
		currentVar = v
	end
	if currentVar == "game" or currentVar == "script" then
		currentPath = currentVar..currentPath
	end
	
	if currentVar == f then
		return ""
	end
	return currentPath
		:gsub("%[[\"'`]", ".")
		:gsub("[\"'`]%]%.", ".")
		:gsub("[\"'`]%]", "")
end

local function findCommonPaths(sourceText: string, moduleNameToPath: {[string]: string}, transform: any): ({[string]: string}, {[string]: string})
	--[[
		-- Raw paths
		{
			Module1 = game.Workspace.ReplicatedStorage.Modules.Module1
			Module2 = game.Workspace.ReplicatedStorage.Module2
		}
		->
		-- Shared paths + raw paths (if shared path not found)
		{
			Module1 = ReplicatedStorage.Modules.Module1,
			Module2 = ReplicatedStorage.Module2
		},
		-- The variables to define
		{
			ReplicatedStorage = game.Workspace.ReplicatedStorage
		}
	]]
	
	local varsToDefine = {}
	local sharedPaths = {}
	
	for moduleName1, rawPath1 in moduleNameToPath do
		for moduleName2, rawPath2 in moduleNameToPath do
			if rawPath1 == rawPath2 then continue end
			
			local split1 = string.split(rawPath1, ".")
			local split2 = string.split(rawPath2, ".")
			local sharedPath = {}
			
			for i, v in split1 do
				if v ~= split2[i] then continue end
				table.insert(sharedPath, v)
			end
			if #sharedPath == 0 or #sharedPath == 1 then continue end
			
			local sharedString = table.concat(sharedPath, ".")
			local last = sharedPath[#sharedPath]
			
			if last == "script" or last == "game" then continue end
			if transform then
				last = transform(last)
			end
			varsToDefine[last] = sharedString
			
			sharedPaths[moduleName1] = last .. "." .. table.concat(split1, ".", #sharedPath + 1)
			sharedPaths[moduleName2] = last .. "." .. table.concat(split2, ".", #sharedPath + 1)
		end
	end
	
	return varsToDefine, sharedPaths
end

local function tryIntoStringRequirePath(path: string): string
	local parts = string.split(path, ".")
	if parts[1] == "game" then return path end

	local firstSegment
	if parts[1] == "script" and parts[2] == "Parent" then
		table.remove(parts, 1) -- Remove "script"
		local parentCount = 0
		while parts[1] == "Parent" do
			table.remove(parts, 1)
			parentCount = parentCount + 1
		end
		if parentCount == 1 then
			firstSegment = "."
		elseif parentCount == 2 then
			firstSegment = ".."
		elseif parentCount == 3 then
			firstSegment = "../."
		else
			local upLevels = parentCount - 2
			firstSegment = string.rep("../", upLevels):sub(1, -2)
		end
	elseif parts[1] == "script" then
		table.remove(parts, 1)
		firstSegment = "@self"
	end

	if not firstSegment then return path end
	
	table.insert(parts, 1, firstSegment)

	return table.concat(parts, "/")
end

return {
	getInstanceFromPath = getInstanceFromPath,
	findScriptRelativePath = findScriptRelativePath,
	findSharedPath = findSharedPath,
	findRawPath = findRawPath,
	findCommonPaths = findCommonPaths,
	
	tryIntoStringRequirePath = tryIntoStringRequirePath
}