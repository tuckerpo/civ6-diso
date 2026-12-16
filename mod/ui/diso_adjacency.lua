-- Pure calculation: no game access.
-- rule: { id, yield, amount, tilesRequired, source, target }
-- tile: { terrain, feature, river, anyDistrict, ... } keyed by rule source
DISO_Adjacency = {}

local function CountMatches(rule, tile, neighbors)
	if rule.source == "self" then return 1 end
	if rule.source == "river" then return tile.river and 1 or 0 end

	local count = 0
	for _, neighbor in ipairs(neighbors) do
		if neighbor[rule.source] == rule.target then count = count + 1 end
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
