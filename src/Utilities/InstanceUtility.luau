local index: (Instance, string) -> any do
	xpcall(
		function()
			return game[""]
		end,
		function()
			index = debug.info(2, "f")
		end
	)
end

local newindex: (Instance, string, any) -> () do
	xpcall(
		function()
			game[""] = nil
		end,
		function()
			newindex = debug.info(2, "f")
		end
	)
end

return {
	set = newindex,
	get = index
}