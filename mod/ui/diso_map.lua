-- Reads map state as the given player knows it.
DISO_Map = {}

local WORKABLE_RANGE = 3
local WONDER = GameInfo.Districts["DISTRICT_WONDER"].Index

local function GetNeighborPlots(plot)
	local neighbors = {}
	for direction = 0, DirectionTypes.NUM_DIRECTION_TYPES - 1 do
		local neighbor = Map.GetAdjacentPlot(plot:GetX(), plot:GetY(), direction)
		if neighbor then table.insert(neighbors, neighbor) end
	end
	return neighbors
end

-- Clockwise, so directions three apart are opposite.
local RING = {
	DirectionTypes.DIRECTION_NORTHEAST, DirectionTypes.DIRECTION_EAST, DirectionTypes.DIRECTION_SOUTHEAST,
	DirectionTypes.DIRECTION_SOUTHWEST, DirectionTypes.DIRECTION_WEST, DirectionTypes.DIRECTION_NORTHWEST,
}

-- The directions of the plot's edges that a river runs along.
-- Rivers are stored on one of the two plots they separate: west of a river means it runs along the east edge.
function DISO_Map.GetRiverEdges(plot)
	local edges = {}
	if not (plot.IsWOfRiver and plot.IsNWOfRiver and plot.IsNEOfRiver) then return edges end

	local D = DirectionTypes
	local function Neighbor(direction) return Map.GetAdjacentPlot(plot:GetX(), plot:GetY(), direction) end
	local west, northwest, northeast = Neighbor(D.DIRECTION_WEST), Neighbor(D.DIRECTION_NORTHWEST), Neighbor(D.DIRECTION_NORTHEAST)
	if northeast and northeast:IsNEOfRiver() then table.insert(edges, D.DIRECTION_NORTHEAST) end
	if plot:IsWOfRiver() then table.insert(edges, D.DIRECTION_EAST) end
	if plot:IsNWOfRiver() then table.insert(edges, D.DIRECTION_SOUTHEAST) end
	if plot:IsNEOfRiver() then table.insert(edges, D.DIRECTION_SOUTHWEST) end
	if west and west:IsWOfRiver() then table.insert(edges, D.DIRECTION_WEST) end
	if northwest and northwest:IsNWOfRiver() then table.insert(edges, D.DIRECTION_NORTHWEST) end
	return edges
end

-- continent: the one of the player's capital, or nil without a capital
local function ReadTile(plot, playerID, resources, continent)
	local resourceType = plot:GetResourceType()
	local resource = resourceType >= 0 and GameInfo.Resources[resourceType] or nil
	local hasResource = resource ~= nil and resources:IsResourceVisible(resource.Hash)
	local countsAsResource = hasResource and resource.ResourceClassType ~= "RESOURCECLASS_ARTIFACT" -- Antiquity sites and shipwrecks do not.
	local district = plot:GetDistrictType()

	return {
		terrain       = plot:GetTerrainType(),
		feature       = plot:GetFeatureType(),
		improvement   = plot:GetImprovementType(),
		district      = district,
		occupied      = district >= 0,
		anyDistrict   = district >= 0 and district ~= WONDER and plot:GetOwner() == playerID, -- Wonders and foreign districts do not count.
		wonder        = plot:GetWonderType() >= 0 and plot:IsWonderComplete(),
		naturalWonder = plot:IsNaturalWonder(),
		river         = plot:IsRiver(),
		freshWater    = plot:IsRiver() or plot.IsFreshWater ~= nil and plot:IsFreshWater(),
		homeContinent = continent == nil or plot:GetContinentType() == continent,
		water         = plot:IsWater(),
		lake          = plot:IsLake(),
		mountain      = plot:IsMountain(),
		appeal        = plot:GetAppeal(),
		anyResource   = countsAsResource,
		seaResource   = countsAsResource and plot:IsWater(),
		resource      = hasResource and resource.ResourceType or nil,
		resourceClass = hasResource and resource.ResourceClassType or nil,
	}
end

-- The number of each river, keyed by the plots of its floodplain.
local function ReadFloodplains()
	local rivers = {}
	if not (RiverManager and RiverManager.GetRiverByIndex) then return rivers end
	for river = 0, RiverManager.GetNumRivers() - 1 do
		local info = RiverManager.GetRiverByIndex(river, "floodplain")
		for _, index in ipairs(info and info.Floodplain or {}) do rivers[index] = river end
	end
	return rivers
end

-- A view caches tiles; create a new one whenever the map may have changed.
function DISO_Map.CreateView(player)
	local view = { tiles = {} }
	local resources = player:GetResources()
	local visibility = PlayersVisibility[player:GetID()]
	local capital = player:GetCities():GetCapitalCity()
	local continent = capital and Map.GetPlot(capital:GetX(), capital:GetY()):GetContinentType()

	function view:IsRevealed(plot)
		return visibility:IsRevealed(plot:GetX(), plot:GetY())
	end

	function view:GetTile(plot)
		local index = plot:GetIndex()
		self.tiles[index] = self.tiles[index] or ReadTile(plot, player:GetID(), resources, continent)
		return self.tiles[index]
	end

	function view:GetRevealedNeighbors(plot)
		local revealed, hidden = {}, 0
		for _, neighbor in ipairs(GetNeighborPlots(plot)) do
			if self:IsRevealed(neighbor) then
				table.insert(revealed, neighbor)
			else
				hidden = hidden + 1
			end
		end
		return revealed, hidden
	end

	-- Returns revealed neighbor tiles and the number of unrevealed ones.
	function view:GetNeighborTiles(plot)
		local plots, hidden = self:GetRevealedNeighbors(plot)
		local tiles = {}
		for i, neighbor in ipairs(plots) do tiles[i] = self:GetTile(neighbor) end
		return tiles, hidden
	end

	-- The six surrounding tiles in clockwise order, or nil if any is unknown.
	function view:GetRing(plot)
		local ring = {}
		for i, direction in ipairs(RING) do
			local neighbor = Map.GetAdjacentPlot(plot:GetX(), plot:GetY(), direction)
			if not neighbor or not self:IsRevealed(neighbor) then return nil end
			ring[i] = self:GetTile(neighbor)
		end
		return ring
	end

	-- The river whose floodplain this is, and whether a one-per-river district already stands on it.
	function view:GetFloodplainRiver(plot, districtIndex)
		local river = RiverManager.GetRiverForFloodplain(plot:GetX(), plot:GetY())
		if river < 0 then return nil, false end

		for _, index in ipairs(RiverManager.GetFloodplainPlots(river)) do
			local other = Map.GetPlotByIndex(index)
			if self:IsRevealed(other) and other:GetDistrictType() == districtIndex then return river, true end
		end
		return river, false
	end

	-- How many sides of the plot its floodplain's river runs along. Other rivers that meet it there do not count.
	function view:CountFloodplainRiverSides(plot)
		self.floodplains = self.floodplains or ReadFloodplains()
		local index = plot:GetIndex()
		local river = self.floodplains[index]
		if not river then return 0 end

		local count, seen = 0, {}
		local info = RiverManager.GetRiverByIndex(river, "edges")
		for _, edge in ipairs(info and info.Edges or {}) do -- An edge is the two plots it separates.
			local across = edge[1] == index and edge[2] or edge[2] == index and edge[1]
			if across and not seen[across] then
				seen[across] = true
				count = count + 1
			end
		end
		return count
	end

	-- Shows a city center on the plot, as if a city had been founded there.
	function view:FoundCity(plot, districtIndex)
		local tile = self:GetTile(plot)
		tile.district, tile.occupied, tile.anyDistrict = districtIndex, true, true
		tile.feature, tile.improvement = -1, -1
	end

	-- Revealed plots within the range, nearest first, without the center itself.
	function view:GetPlotsInRange(center, range)
		local seen, plots, frontier = { [center:GetIndex()] = true }, {}, { center }

		for _ = 1, range do
			local ring = {}
			for _, plot in ipairs(frontier) do
				for _, neighbor in ipairs(GetNeighborPlots(plot)) do
					if not seen[neighbor:GetIndex()] then
						seen[neighbor:GetIndex()] = true
						table.insert(ring, neighbor)
						if self:IsRevealed(neighbor) then table.insert(plots, neighbor) end
					end
				end
			end
			frontier = ring
		end
		return plots
	end

	function view:GetCityPlots(city)
		return self:GetPlotsInRange(Map.GetPlot(city:GetX(), city:GetY()), WORKABLE_RANGE)
	end

	return view
end
