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

local function All(...) return { { id = "All", yield = 1, amount = 2, tilesRequired = 1, source = "all", conditions = { ... } } } end
local byMountain, dry = { source = "terrain", target = 2 }, { source = "freshWater", inverse = true }
Check("a condition counts once", 2, All(byMountain), {}, { mountain, mountain })
Check("a condition that fails", 0, All(byMountain), {}, { jungle })
Check("every condition must hold", 0, All(byMountain, dry), { freshWater = true }, { mountain })
Check("an inverse condition", 2, All(byMountain, dry), {}, { mountain })
Check("a feature on the tile itself", 2, All({ source = "ownFeature", target = { [5] = true } }), jungle, {})
Check("a share of the appeal", 3, { Rule("Appeal", 1, 1, "appealPercent", 75) }, { appeal = 5 }, {})
Check("no yield from bad appeal", 0, { Rule("Appeal", 1, 1, "appealPercent", 75) }, { appeal = -3 }, {})
print("OK: adjacency tests passed")
