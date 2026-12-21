-- Localization table. Keys are the English strings; a missing translation
-- falls back to the key itself, so enUS needs no entries of its own.
local _, ns = ...

ns.L = setmetatable({}, {
	__index = function(t, key)
		rawset(t, key, key)
		return key
	end,
})
