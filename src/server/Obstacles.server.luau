--!strict

local Workspace = game:GetService("Workspace")

local CURRENT_MAP_NAME = "CurrentMap"
local OBSTACLES_FOLDER_NAME = "Obstacles"
local FAKE_TILES_FOLDER_NAME = "FakeTiles"
local FAKE_TILE_ATTRIBUTE = "FakeTile"

local activeMap: Instance? = nil
local mapConnections: { RBXScriptConnection } = {}

local function clearMapBindings()
	for _, conn in ipairs(mapConnections) do
		conn:Disconnect()
	end
	table.clear(mapConnections)
end

local function isInsideFakeTilesFolder(mapInstance: Instance, instance: Instance): boolean
	local obstacles = mapInstance:FindFirstChild(OBSTACLES_FOLDER_NAME)
	if not obstacles then
		return false
	end

	local fakeTiles = obstacles:FindFirstChild(FAKE_TILES_FOLDER_NAME)
	if not fakeTiles then
		return false
	end

	return instance:IsDescendantOf(fakeTiles)
end

local function isFakeTile(mapInstance: Instance, instance: Instance): boolean
	if not instance:IsA("BasePart") then
		return false
	end

	return instance:GetAttribute(FAKE_TILE_ATTRIBUTE) == true or isInsideFakeTilesFolder(mapInstance, instance)
end

local function configureFakeTile(mapInstance: Instance, instance: Instance)
	if not isFakeTile(mapInstance, instance) then
		return
	end

	local tile = instance :: BasePart
	tile.Anchored = true
	tile.CanCollide = false
end

local function bindCurrentMap(mapInstance: Instance)
	clearMapBindings()
	activeMap = mapInstance

	for _, descendant in ipairs(mapInstance:GetDescendants()) do
		configureFakeTile(mapInstance, descendant)
	end

	table.insert(mapConnections, mapInstance.DescendantAdded:Connect(function(descendant: Instance)
		configureFakeTile(mapInstance, descendant)
	end))
end

local existingMap = Workspace:FindFirstChild(CURRENT_MAP_NAME)
if existingMap then
	bindCurrentMap(existingMap)
end

Workspace.ChildAdded:Connect(function(child: Instance)
	if child.Name == CURRENT_MAP_NAME then
		bindCurrentMap(child)
	end
end)

Workspace.ChildRemoved:Connect(function(child: Instance)
	if child == activeMap then
		clearMapBindings()
		activeMap = nil
	end
end)
