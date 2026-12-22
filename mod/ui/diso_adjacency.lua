-- Pure calculation: no game access.
-- rule: { id, yield, amount, tilesRequired, source, target }
-- tile: { terrain, feature, river, anyDistrict, ... } keyed by rule source
-- A rule with source "all" counts once if every one of its conditions holds:
-- rule.conditions = { { source, target, inverse }, ... }
-- Appeal is judged by bands: { minimum, maximum, unimproved }
DISO_Adjacency = {}

local APPEAL_REACH = 4 -- How far below a band a tile still counts as getting closer to it.

local OWN_FACTS = { river = true, freshWater = true, homeContinent = true }

local function IsWithin(band, appeal) return appeal >= band.minimum and appeal <= band.maximum end

-- The neighbors a citizen could work whose appeal is within the band, and how close all of them are to reaching it.
local function CountAppealing(band, neighbors)
	local count, closeness = 0, 0
	local minimum, maximum, unimproved = band.minimum, band.maximum, band.unimproved
	for i = 1, #neighbors do
		local tile = neighbors[i]
		if tile.workable and not (unimproved and tile.improvement >= 0) then
			local missing = minimum - tile.appeal
			if missing <= 0 then
				closeness = closeness + 1
				if tile.appeal <= maximum then count = count + 1 end
			elseif missing < APPEAL_REACH then
				closeness = closeness + 1 - missing / APPEAL_REACH
			end
		end
	end
	return count, closeness
end

-- Returns the matches, and for some sources a finer measure of how close the tile is to more of them.
local CountMatches
function CountMatches(rule, tile, neighbors)
	local source, target = rule.source, rule.target
	if source == "self" then return 1 end
	if OWN_FACTS[source] then return tile[source] and 1 or 0 end
	if source == "appeal" then return tile.appeal >= target and 1 or 0 end
	if source == "appealPercent" then return math.max(0, math.floor(tile.appeal * target / 100)) end
	if source == "appealBand" then return IsWithin(target, tile.appeal) and 1 or 0 end
	if source == "surroundingAppeal" then return CountAppealing(target, neighbors) end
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

-- Changes what stands on a tile, and with it the appeal of the tiles around it.
-- tiles: { [index] = tile }, neighbors: { [index] = list of adjacent indices }
function DISO_Adjacency.Develop(tiles, neighbors, index, tile)
	local old = tiles[index]
	local change = (tile.appealGiven or 0) - (old.appealGiven or 0)
	tiles[index], tile.appeal = tile, old.appeal
	if change == 0 then return end
	for _, neighbor in ipairs(neighbors[index]) do
		local around = tiles[neighbor]
		if not around.fixedAppeal then around.appeal = around.appeal + change end
	end
end

-- Returns the total bonus, and the same total before rounding half bonuses down.
-- weights: optional { [yield] = factor }
function DISO_Adjacency.Score(rules, tile, neighbors, weights)
	local total, unrounded = 0, 0
	for i = 1, #rules do
		local rule = rules[i]
		local count, closeness = CountMatches(rule, tile, neighbors)
		local amount = rule.amount * (weights and weights[rule.yield] or 1)
		total = total + math.floor(count / rule.tilesRequired) * amount
		unrounded = unrounded + (closeness or count) / rule.tilesRequired * amount
	end
	return total, unrounded
end
