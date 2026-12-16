dofile((arg[1] or "mod") .. "/ui/diso_adjacency.lua")

local function Rule(id, amount, tilesRequired, source, target)
	return { id = id, yield = 1, amount = amount, tilesRequired = tilesRequired, source = source, target = target }
end

local function Check(name, expected, rules, tile, neighbors)
	local actual = DISO_Adjacency.Calculate(rules, tile, neighbors)[1] or 0
	assert(actual == expected, string.format("%s: expected %s, got %s", name, expected, actual))
end

local jungle, mountain, district = { feature = 5 }, { terrain = 2 }, { anyDistrict = true }
local campus = {
	Rule("Mountain", 1, 1, "terrain", 2),
	Rule("Jungle", 1, 2, "feature", 5),
	Rule("District", 1, 2, "anyDistrict", true),
}
local seowon = { Rule("Base", 4, 1, "self", true), Rule("Negative", -1, 1, "anyDistrict", true) }

Check("empty", 0, campus, {}, {})
Check("mountains count fully", 2, campus, {}, { mountain, mountain })
Check("half bonuses round down", 1, campus, {}, { jungle, jungle, jungle })
Check("half bonuses do not pool across rules", 0, campus, {}, { jungle, district })
Check("river uses own tile once", 2, { Rule("River", 2, 1, "river", true) }, { river = true }, { { river = true } })
Check("neighboring river is ignored", 0, { Rule("River", 2, 1, "river", true) }, {}, { { river = true } })
Check("negative adjacency", 2, seowon, {}, { district, district })
print("OK: adjacency tests passed")
