-- Pure calculation: no game access.
-- rule: { id, yield, amount, tilesRequired, source, target }
-- tile: { terrain, feature, river, anyDistrict, ... } keyed by rule source
-- A rule with source "all" counts once if every one of its conditions holds:
-- rule.conditions = { { source, target, inverse }, ... }
DISO_Adjacency = {}

local OWN_FACTS = { river = true, freshWater = true, homeContinent = true }

local CountMatches
function CountMatches(rule, tile, neighbors)
	local source, target = rule.source, rule.target
	if source == "self" then return 1 end
	if OWN_FACTS[source] then return tile[source] and 1 or 0 end
	if source == "appeal" then return tile.appeal >= target and 1 or 0 end
	if source == "appealPercent" then return math.max(0, math.floor(tile.appeal * target / 100)) end
	if source == "ownFeature" then return target[tile.feature] and 1 or 0 end
	if source == "all" then
		for _, condition in ipairs(rule.conditions) do
			if (CountMatches(condition, tile, neighbors) > 0) == (condition.inverse == true) then return 0 end
		end
		return 1
	end

	local count = 0
	for i = 1, #neighbors do
		if neighbors[i][source] == target then count = count + 1 end
	end
	return count
end

-- Returns { [yield] = total } and the contributing rules as { { rule, bonus }, ... }
function DISO_Adjacency.Calculate(rules, tile, neighbors)
	local yields, contributions = {}, {}

	for _, rule in ipairs(rules) do
		local bonus = math.floor(CountMatches(rule, tile, neighbors) / rule.tilesRequired) * rule.amount
		if bonus ~= 0 then
			yields[rule.yield] = (yields[rule.yield] or 0) + bonus
			table.insert(contributions, { rule = rule, bonus = bonus })
		end
	end
	return yields, contributions
end

-- Returns the total bonus, and the same total before rounding half bonuses down.
-- weights: optional { [yield] = factor }
function DISO_Adjacency.Score(rules, tile, neighbors, weights)
	local total, unrounded = 0, 0
	for i = 1, #rules do
		local rule = rules[i]
		local groups = CountMatches(rule, tile, neighbors) / rule.tilesRequired
		local amount = rule.amount * (weights and weights[rule.yield] or 1)
		total = total + math.floor(groups) * amount
		unrounded = unrounded + groups * amount
	end
	return total, unrounded
end
