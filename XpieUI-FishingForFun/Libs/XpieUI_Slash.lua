-- XpieUI shared slash command: /xui <addon><command> [args], for every XpieUI addon.
--
-- Copy this file unchanged into each XpieUI addon. The game keeps one handler per slash command,
-- so the addons share one /xui: the first copy to load creates it, later copies only upgrade the
-- methods if they're newer (bump VERSION when this file changes), and each addon registers its
-- short name:
--   XpieUI_Slash:Register("fff", "Fishing For Fun", function(msg) ... end)
-- Typing:
--   /xui                   lists the XpieUI addons and their names
--   /xui fff               calls fff's handler with ""
--   /xui fffJournal arg    calls it with "journal arg" (same as /xui fff journal arg)
-- Names match case-insensitively; the longest registered name that starts the word wins.
local VERSION = 1

local lib = _G.XpieUI_Slash
if lib and (lib.version or 0) >= VERSION then
	return
end
lib = lib or { modules = {} }
_G.XpieUI_Slash = lib
lib.version = VERSION

function lib:Register(name, title, handler)
	self.modules[name:lower()] = { name = name:lower(), title = title, handler = handler }
end

function lib:List()
	print("|cff66e0ffXpieUI|r: /xui <addon><command>")
	local names = {}
	for name in pairs(self.modules) do
		names[#names + 1] = name
	end
	table.sort(names)
	for _, name in ipairs(names) do
		print(("  /xui %s - %s"):format(name, self.modules[name].title))
	end
end

function lib:Run(msg)
	local word, rest = (msg or ""):match("^%s*(%S*)%s*(.-)%s*$")
	local lower = word:lower()
	local found
	for name, module in pairs(self.modules) do
		if lower:sub(1, #name) == name and (not found or #name > #found.name) then
			found = module
		end
	end
	if not found then
		self:List()
		return
	end
	local command = lower:sub(#found.name + 1)
	found.handler(command ~= "" and (rest ~= "" and command .. " " .. rest or command) or rest)
end

SLASH_XPIEUI1 = "/xui"
SlashCmdList.XPIEUI = function(msg)
	_G.XpieUI_Slash:Run(msg)
end
