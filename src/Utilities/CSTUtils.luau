--!optimize 2
--!strict

local main = script.Parent.Parent
local utilities = main.Utilities

local cst = require(utilities.Luaup.cst)

-- Recursive function to find all blocks leading into the block containing fileChar
local function getBlocksToChar(block: cst.Block, fileChar: number, leadingBlocks: {cst.Block})
	local function getDeeperBlock(innerBlock: cst.Block)
		getBlocksToChar(innerBlock, fileChar, leadingBlocks)
	end

	table.insert(leadingBlocks, block)
	for _, stat in block.stats do
		local node = stat.node

		if node.kind == "forin" or node.kind == "numericfor" 
			and (node.do_tok.span.y <= fileChar and node.end_tok.span.x >= fileChar)
		then
			getDeeperBlock(node.block)
			break
		elseif node.kind == "if" then
			local elseBranch = node.else_branch

			if elseBranch and (elseBranch.else_tok.span.y <= fileChar and node.end_tok.span.x >= fileChar) then
				local block = elseBranch.block
				getDeeperBlock(block)
				break
			end
			local found = false
			for _, branch in node.branches do
				if branch.node.then_tok.span.y <= fileChar then
					found = true
					getDeeperBlock(branch.node.block)
					break
				end
			end
			if found then break end
		elseif node.kind == "do"
			and (node.do_tok.span.y <= fileChar and node.end_tok.span.x >= fileChar)
		then
			getDeeperBlock(node.block)
			break
		elseif node.kind == "repeat"
			and (node.repeat_tok.span.y <= fileChar and node.until_tok.span.x >= fileChar)
		then
			getDeeperBlock(node.block)
			break
		elseif node.kind == "while" 
			and (node.do_tok.span.y <= fileChar and node.end_tok.span.x >= fileChar)
		then
			getDeeperBlock(node.block)
			break
		elseif node.kind == "function" or node.kind == "localfunction" or node.kind == "typefunction" then
			local body = node.body
			if (body.parens.close.span.y::number) <= fileChar and body.end_tok.span.x >= fileChar then
				getDeeperBlock(body.block)
				break
			end
		end
	end
end

local function traverseBlocksDeep(root: cst.Block, fn: (currentBlock: cst.Block, lastBlock: cst.Block?, stat: cst.Stat) -> boolean?, _last: cst.Block?)
	for _, v in root.stats do
		local node: cst.Stat = v.node
		if node.kind == "forin" or node.kind == "numericfor" or node.kind == "while" or node.kind == "repeat" or node.kind == "do" then
			traverseBlocksDeep(node.block, fn, root)
			continue
		elseif node.kind == "if" then
			if node.else_branch then
				traverseBlocksDeep(node.else_branch.block, fn, root)
			end
			for _, branch in node.branches do
				traverseBlocksDeep(branch.node.block, fn, root)
			end
			continue
		elseif node.kind == "function" or node.kind == "localfunction" or node.kind == "typefunction" then
			local body = node.body
			traverseBlocksDeep(body.block, fn, root)
			continue
		end
		local result = fn(root, _last, node)
		if result == nil then continue end
		if not result then break end
	end
end

return {
	getBlocksToChar = getBlocksToChar,
	traverseBlocksDeep = traverseBlocksDeep
}