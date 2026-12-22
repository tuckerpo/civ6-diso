-- Compares calculated adjacency with the engine's own values and logs the result.
DISO_Validator = {}

local MAX_LOGGED_PER_CITY = 15
local m_rulesSeen = {}

local function TypeName(tableName, key, index)
	local info = index >= 0 and GameInfo[tableName][index]
	return info and info[key] or "-"
end

local function DescribeTile(tile)
	return table.concat({
		TypeName("Terrains", "TerrainType", tile.terrain),
		TypeName("Features", "FeatureType", tile.feature),
		TypeName("Improvements", "ImprovementType", tile.improvement),
		TypeName("Districts", "DistrictType", tile.district),
		tile.resourceClass or "-",
	}, "/")
end

-- Returns whether the plot's district is complete and whether it is pillaged; nil without a district.
local function GetDistrictStatus(plot)
	local districtType = plot:GetDistrictType()
	local owner = districtType >= 0 and Cities.GetPlotPurchaseCity(plot)
	if not owner then return end

	local districts, index = owner:GetDistricts(), plot:GetIndex()
	return districts:IsComplete(districtType, index), districts:IsPillaged(districtType, index)
end

-- The engine ignores unfinished districts and anything pillaged; the plan assumes all of it will be finished and repaired.
local function IsInactive(plot)
	if plot:IsImprovementPillaged() then return true end
	local complete, pillaged = GetDistrictStatus(plot)
	return complete == false or pillaged == true
end

local function CountInactive(plots)
	local count = 0
	for _, plot in ipairs(plots) do
		if IsInactive(plot) then count = count + 1 end
	end
	return count
end

local function LogMismatch(case)
	print(string.format("MISMATCH %s %s at (%d,%d): ours %s, engine %s, placeable %s, hidden neighbors %d, inactive neighbors %d, river %s",
		case.district.DistrictType, case.yield.YieldType, case.plot:GetX(), case.plot:GetY(),
		tostring(case.ours), tostring(case.engine), tostring(case.placeable), case.hidden, case.inactive, tostring(case.tile.river)))
	for _, contribution in ipairs(case.contributions) do
		print(string.format("    rule %s = %s", contribution.rule.id, tostring(contribution.bonus)))
	end
	for _, neighbor in ipairs(case.neighbors) do print("    next to " .. DescribeTile(neighbor)) end
end

-- Includes the districts of other players.
local function LogDistricts(city, view)
	for _, plot in ipairs(view:GetCityPlots(city)) do
		local complete, pillaged = GetDistrictStatus(plot)
		if complete ~= nil then
			print(string.format("DISTRICT near %s: %s at (%d,%d), owner %d, complete %s, pillaged %s", Locale.Lookup(city:GetName()),
				GameInfo.Districts[plot:GetDistrictType()].DistrictType, plot:GetX(), plot:GetY(),
				plot:GetOwner(), tostring(complete), tostring(pillaged)))
		end
	end
end

local DIRECTIONS = { [0] = "NE", "E", "SE", "SW", "W", "NW" }
local m_cityCenter = GameInfo.Districts["DISTRICT_CITY_CENTER"].Index

-- Rivers by edge, and where the city centers are, for rules that depend on direction.
local function DescribeSides(view, plot)
	local rivers, centers = {}, {}
	for _, direction in ipairs(DISO_Map.GetRiverEdges(plot)) do table.insert(rivers, DIRECTIONS[direction]) end
	for direction = 0, 5 do
		local neighbor = Map.GetAdjacentPlot(plot:GetX(), plot:GetY(), direction)
		if neighbor and view:GetTile(neighbor).district == m_cityCenter then table.insert(centers, DIRECTIONS[direction]) end
	end
	local function List(names) return #names > 0 and table.concat(names, " ") or "none" end
	return string.format("rivers %s, floodplain river on %d sides, city center %s", List(rivers), view:CountFloodplainRiverSides(plot), List(centers))
end

local function DescribeSurroundings(view, plot)
	local tiles = {}
	for _, neighbor in ipairs((view:GetNeighborTiles(plot))) do table.insert(tiles, DescribeTile(neighbor)) end
	return string.format("(%d,%d) %s, %s, next to %s", plot:GetX(), plot:GetY(), DescribeTile(view:GetTile(plot)),
		DescribeSides(view, plot), table.concat(tiles, " "))
end

local function LogExamples(label, plots, view)
	for i = 1, math.min(3, #plots) do print("    " .. label .. " " .. DescribeSurroundings(view, plots[i])) end
end

-- ours, engine: functions of a plot
local function ComparePlacement(view, city, typeName, ours, engine)
	local agreed, onlyOurs, onlyEngine = 0, {}, {}
	for _, plot in ipairs(view:GetCityPlots(city)) do
		local fits = ours(plot)
		if fits == engine(plot) then
			agreed = agreed + 1
		else
			table.insert(fits and onlyOurs or onlyEngine, plot)
		end
	end
	print(string.format("PLACEMENT %s %s: %d agree, %d only ours, %d only engine", Locale.Lookup(city:GetName()),
		typeName, agreed, #onlyOurs, #onlyEngine))
	LogExamples("only ours", onlyOurs, view)
	LogExamples("only engine", onlyEngine, view)
end

-- Disagreements are expected for districts that are not unlocked yet.
local function CheckPlacement(player, city, view)
	for _, district in ipairs(DISO_Rules.GetDistricts(player, city)) do
		ComparePlacement(view, city, district.info.DistrictType,
			function(plot) return DISO_Placement.CanPlace(view, district, plot, city) end,
			function(plot) return plot:CanHaveDistrict(district.info.Index, player:GetID(), city:GetID()) end)
	end
end

-- Official interface scripts do not use this check, so it may be missing.
local function CheckImprovements(player, city, view)
	local canHave = ImprovementBuilder and ImprovementBuilder.CanHaveImprovement
	for _, improvement in ipairs(DISO_Rules.GetImprovements(player)) do
		local function Fits(plot) return DISO_Placement.CanImprove(view, improvement, plot, city) end
		if canHave then
			ComparePlacement(view, city, improvement.info.ImprovementType, Fits,
				function(plot) return canHave(plot, improvement.info.Index, player:GetTeam()) end)
		else
			local tiles = {}
			for _, plot in ipairs(view:GetCityPlots(city)) do
				if Fits(plot) then table.insert(tiles, plot) end
			end
			print(string.format("PLACEMENT %s %s: %d ours, the engine cannot be asked", Locale.Lookup(city:GetName()),
				improvement.info.ImprovementType, #tiles))
			LogExamples("ours", tiles, view)
		end
	end
end

-- Which neighbors should give a tile its appeal, to find the one that does not.
local function LogAppeal(view, plot, beyond)
	local givers = {}
	for _, neighbor in ipairs((view:GetRevealedNeighbors(plot))) do
		local tile = view:GetTile(neighbor)
		if tile.appealGiven ~= 0 then
			table.insert(givers, string.format("(%d,%d) %s%s %+d", neighbor:GetX(), neighbor:GetY(), DescribeTile(tile),
				IsInactive(neighbor) and " inactive" or "", tile.appealGiven))
		end
	end
	local tile = view:GetTile(plot)
	print(string.format("    odd (%d,%d) %s: appeal %d, %+d beyond %s", plot:GetX(), plot:GetY(), DescribeTile(tile), tile.appeal, beyond,
		#givers > 0 and table.concat(givers, ", ") or "nothing"))
end

-- The plan starts from the game's appeal and adds up what neighbors give. Whatever they do not explain, such as
-- rivers and wonders, should be the same before and after building: few distinct values mean the sums are right.
local function CheckAppeal(city, view)
	local counts, order, odd = {}, {}, {}
	for _, plot in ipairs(view:GetCityPlots(city)) do
		local neighbors, hidden = view:GetNeighborTiles(plot)
		if hidden == 0 then
			local tile, given = view:GetTile(plot), 0
			for _, neighbor in ipairs(neighbors) do given = given + neighbor.appealGiven end
			local key = string.format("%+d%s", tile.appeal - given, tile.river and " by a river" or "")
			if not counts[key] then table.insert(order, key) end
			counts[key] = (counts[key] or 0) + 1
			if tile.appeal - given ~= (tile.river and 1 or 0) then table.insert(odd, { plot = plot, beyond = tile.appeal - given }) end
		end
	end
	table.sort(order)
	for i, key in ipairs(order) do order[i] = key .. " on " .. counts[key] end
	print(string.format("APPEAL %s: beyond what neighbors give, %s", Locale.Lookup(city:GetName()), table.concat(order, ", ")))
	for _, entry in ipairs(odd) do LogAppeal(view, entry.plot, entry.beyond) end
end

local function CheckCity(player, city, view)
	local playerID, cityID = player:GetID(), city:GetID()
	local stats = { compared = 0, nonzero = 0, mismatched = 0, placeable = 0, hidden = 0, inactive = 0, unexplained = 0 }
	local districts = DISO_Rules.GetDistricts(player, city)
	local plots = view:GetCityPlots(city)

	for _, plot in ipairs(plots) do
		local tile = view:GetTile(plot)
		local neighbors, hidden = view:GetNeighborTiles(plot)
		local inactive = CountInactive((view:GetRevealedNeighbors(plot)))

		for _, district in ipairs(districts) do
			local yields, contributions = DISO_Adjacency.Calculate(district.rules, tile, neighbors)
			for _, contribution in ipairs(contributions) do m_rulesSeen[contribution.rule.id] = true end

			local appeal = {} -- Not adjacency to the engine.
			for _, contribution in ipairs(contributions) do
				local rule = contribution.rule
				if rule.source == "appeal" then appeal[rule.yield] = (appeal[rule.yield] or 0) + contribution.bonus end
			end

			for yield in GameInfo.Yields() do
				local ours = (yields[yield.Index] or 0) - (appeal[yield.Index] or 0)
				local engine = plot:GetAdjacencyYield(playerID, cityID, district.info.Index, yield.Index)

				stats.compared = stats.compared + 1
				if ours ~= 0 or engine ~= 0 then stats.nonzero = stats.nonzero + 1 end
				if ours ~= engine then
					local placeable = plot:CanHaveDistrict(district.info.Index, playerID, cityID)
					stats.mismatched = stats.mismatched + 1
					if placeable then stats.placeable = stats.placeable + 1 end
					if hidden > 0 then
						stats.hidden = stats.hidden + 1
					elseif inactive > 0 then
						stats.inactive = stats.inactive + 1
					else
						stats.unexplained = stats.unexplained + 1
					end
					if hidden == 0 and stats.inactive + stats.unexplained <= MAX_LOGGED_PER_CITY then
						LogMismatch({
							district = district.info, yield = yield, plot = plot, tile = tile,
							ours = ours, engine = engine, placeable = placeable,
							hidden = hidden, inactive = inactive, neighbors = neighbors, contributions = contributions,
						})
					end
				end
			end
		end
	end

	print(string.format("CHECK turn %d %s: %d districts, %d plots, %d compared, %d nonzero, %d mismatched (%d placeable, %d near hidden plots, %d near inactive tiles, %d unexplained)",
		Game.GetCurrentGameTurn(), Locale.Lookup(city:GetName()), #districts, #plots,
		stats.compared, stats.nonzero, stats.mismatched, stats.placeable, stats.hidden, stats.inactive, stats.unexplained))
end

local function TouchesArtifact(neighbors)
	for _, neighbor in ipairs(neighbors) do
		if neighbor.resourceClass == "RESOURCECLASS_ARTIFACT" then return true end
	end
	return false
end

-- Asks the engine about districts this player cannot build, skipping tiles with known differences.
local function CheckOtherUniques(player, view)
	for _, district in ipairs(DISO_Rules.GetOtherUniques(player)) do
		local compared, nonzero, mismatched, artifacts, examples = 0, 0, 0, 0, {}
		for _, city in player:GetCities():Members() do
			for _, plot in ipairs(view:GetCityPlots(city)) do
				local neighbors, hidden = view:GetNeighborTiles(plot)
				if hidden == 0 and CountInactive((view:GetRevealedNeighbors(plot))) == 0 then
					local yields = DISO_Adjacency.Calculate(district.rules, view:GetTile(plot), neighbors)
					if TouchesArtifact(neighbors) then artifacts = artifacts + 1 end
					for yield in GameInfo.Yields() do
						local ours = yields[yield.Index] or 0
						local engine = plot:GetAdjacencyYield(player:GetID(), city:GetID(), district.info.Index, yield.Index)
						compared = compared + 1
						if engine ~= 0 then nonzero = nonzero + 1 end
						if ours ~= engine then
							mismatched = mismatched + 1
							if #examples < 3 then
								table.insert(examples, string.format("    %s ours %s, engine %s at %s", yield.YieldType,
									tostring(ours), tostring(engine), DescribeSurroundings(view, plot)))
							end
						end
					end
				end
			end
		end
		print(string.format("UNIQUE %s: %d compared, %d nonzero, %d mismatched, %d tiles near artifacts",
			district.info.DistrictType, compared, nonzero, mismatched, artifacts))
		for _, example in ipairs(examples) do print(example) end
	end
end

function DISO_Validator.Run(player, view)
	print("DISTRICT owners: we are player " .. player:GetID())
	for _, city in player:GetCities():Members() do
		LogDistricts(city, view)
		CheckCity(player, city, view)
		CheckAppeal(city, view)
		CheckPlacement(player, city, view)
		CheckImprovements(player, city, view)
	end

	CheckOtherUniques(player, view)

	local seen = {}
	for id in pairs(m_rulesSeen) do table.insert(seen, id) end
	table.sort(seen)
	print("RULES exercised: " .. table.concat(seen, ", "))
end
