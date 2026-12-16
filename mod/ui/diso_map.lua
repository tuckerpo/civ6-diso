-- Reads map state as the given player knows it.
DISO_Map = {}

local WORKABLE_RANGE = 3

local function GetNeighborPlots(plot)
	local neighbors = {}
	for direction = 0, DirectionTypes.NUM_DIRECTION_TYPES - 1 do
		local neighbor = Map.GetAdjacentPlot(plot:GetX(), plot:GetY(), direction)
		if neighbor then table.insert(neighbors, neighbor) end
	end
	return neighbors
end

local function ReadTile(plot, resources)
	local resourceType = plot:GetResourceType()
	local resource = resourceType >= 0 and GameInfo.Resources[resourceType] or nil
	local hasResource = resource ~= nil and resources:IsResourceVisible(resource.Hash)
	local district = plot:GetDistrictType()

	return {
		terrain       = plot:GetTerrainType(),
		feature       = plot:GetFeatureType(),
		improvement   = plot:GetImprovementType(),
		district      = district,
		anyDistrict   = district >= 0,
		wonder        = plot:GetWonderType() >= 0 and plot:IsWonderComplete(),
		naturalWonder = plot:IsNaturalWonder(),
		river         = plot:IsRiver(),
		water         = plot:IsWater(),
		lake          = plot:IsLake(),
		mountain      = plot:IsMountain(),
		appeal        = plot:GetAppeal(),
		anyResource   = hasResource,
		seaResource   = hasResource and plot:IsWater(),
		resourceClass = hasResource and resource.ResourceClassType or nil,
	}
end

-- A view caches tiles; create a new one whenever the map may have changed.
function DISO_Map.CreateView(player)
	local view = { tiles = {} }
	local resources = player:GetResources()
	local visibility = PlayersVisibility[player:GetID()]

	function view:IsRevealed(plot)
		return visibility:IsRevealed(plot:GetX(), plot:GetY())
	end

	function view:GetTile(plot)
		local index = plot:GetIndex()
		self.tiles[index] = self.tiles[index] or ReadTile(plot, resources)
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

	function view:GetCityPlots(city)
		local center = Map.GetPlot(city:GetX(), city:GetY())
		local seen, plots, frontier = { [center:GetIndex()] = true }, {}, { center }

		for _ = 1, WORKABLE_RANGE do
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

	return view
end
