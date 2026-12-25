--!strict

local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local CURRENT_MAP_NAME = "CurrentMap"
local OBSTACLES_FOLDER_NAME = "Obstacles"
local MOVING_PLATFORMS_FOLDER_NAME = "MovingPlatforms"

local DEFAULT_MOVE_DISTANCE = 10
local DEFAULT_MOVE_SPEED = 2
local DEFAULT_MOVE_OFFSET = 0
local DEFAULT_MOVE_AXIS = "X"

local AXIS_VECTORS: { [string]: Vector3 } = {
	X = Vector3.new(1, 0, 0),
	Y = Vector3.new(0, 1, 0),
	Z = Vector3.new(0, 0, 1),
}

type PlatformEntry = {
	Part: BasePart,
	InitialCFrame: CFrame,
	AxisVector: Vector3,
	MoveDistance: number,
	MoveSpeed: number,
	MoveOffset: number,
}

local activeMap: Instance? = nil
local mapConnections: { RBXScriptConnection } = {}
local platforms: { [BasePart]: PlatformEntry } = {}
local elapsedTime = 0

local function readNumericAttribute(instance: Instance, attributeName: string, defaultValue: number): number
	local value = instance:GetAttribute(attributeName)
	if type(value) == "number" then
		return value
	end
	return defaultValue
end

local function readAxisVector(instance: Instance): Vector3
	local rawAxis = instance:GetAttribute("MoveAxis")
	if type(rawAxis) == "string" then
		local normalized = string.upper(rawAxis)
		local axisVector = AXIS_VECTORS[normalized]
		if axisVector then
			return axisVector
		end
	end
	return AXIS_VECTORS[DEFAULT_MOVE_AXIS]
end

local function clearMapBindings()
	for _, conn in ipairs(mapConnections) do
		conn:Disconnect()
	end
	table.clear(mapConnections)
	table.clear(platforms)
end

local function isInsideMovingPlatformsFolder(mapInstance: Instance, instance: Instance): boolean
	local obstacles = mapInstance:FindFirstChild(OBSTACLES_FOLDER_NAME)
	if not obstacles then
		return false
	end

	local movingFolder = obstacles:FindFirstChild(MOVING_PLATFORMS_FOLDER_NAME)
	if not movingFolder then
		return false
	end

	return instance:IsDescendantOf(movingFolder)
end

local function registerPlatform(mapInstance: Instance, instance: Instance)
	if not instance:IsA("BasePart") then
		return
	end

	if platforms[instance] or not isInsideMovingPlatformsFolder(mapInstance, instance) then
		return
	end

	instance.Anchored = true

	local initialCFrame = instance.CFrame
	local axisVector = readAxisVector(instance)
	local moveDistance = readNumericAttribute(instance, "MoveDistance", DEFAULT_MOVE_DISTANCE)
	local moveSpeed = readNumericAttribute(instance, "MoveSpeed", DEFAULT_MOVE_SPEED)
	local moveOffset = readNumericAttribute(instance, "MoveOffset", DEFAULT_MOVE_OFFSET)

	local phase = elapsedTime * moveSpeed + moveOffset
	local initialDisplacement = math.sin(phase) * moveDistance
	instance.CFrame = initialCFrame + (axisVector * initialDisplacement)
	instance.AssemblyLinearVelocity = axisVector * (math.cos(phase) * moveDistance * moveSpeed)
	instance.AssemblyAngularVelocity = Vector3.zero

	local entry: PlatformEntry = {
		Part = instance,
		InitialCFrame = initialCFrame,
		AxisVector = axisVector,
		MoveDistance = moveDistance,
		MoveSpeed = moveSpeed,
		MoveOffset = moveOffset,
	}
	platforms[instance] = entry

	table.insert(mapConnections, instance:GetAttributeChangedSignal("MoveAxis"):Connect(function()
		entry.AxisVector = readAxisVector(instance)
	end))

	table.insert(mapConnections, instance:GetAttributeChangedSignal("MoveDistance"):Connect(function()
		entry.MoveDistance = readNumericAttribute(instance, "MoveDistance", DEFAULT_MOVE_DISTANCE)
	end))

	table.insert(mapConnections, instance:GetAttributeChangedSignal("MoveSpeed"):Connect(function()
		entry.MoveSpeed = readNumericAttribute(instance, "MoveSpeed", DEFAULT_MOVE_SPEED)
	end))

	table.insert(mapConnections, instance:GetAttributeChangedSignal("MoveOffset"):Connect(function()
		entry.MoveOffset = readNumericAttribute(instance, "MoveOffset", DEFAULT_MOVE_OFFSET)
	end))

	table.insert(mapConnections, instance.Destroying:Connect(function()
		platforms[instance] = nil
	end))
end

local function bindCurrentMap(mapInstance: Instance)
	clearMapBindings()
	activeMap = mapInstance
	elapsedTime = 0

	for _, descendant in ipairs(mapInstance:GetDescendants()) do
		registerPlatform(mapInstance, descendant)
	end

	table.insert(mapConnections, mapInstance.DescendantAdded:Connect(function(descendant: Instance)
		registerPlatform(mapInstance, descendant)
	end))

	table.insert(mapConnections, mapInstance.DescendantRemoving:Connect(function(descendant: Instance)
		if descendant:IsA("BasePart") then
			platforms[descendant] = nil
		end
	end))
end

RunService.Heartbeat:Connect(function(dt: number)
	if not activeMap then
		return
	end

	elapsedTime += dt

	for part, entry in pairs(platforms) do
		if not part.Parent then
			platforms[part] = nil
			continue
		end

		local phase = elapsedTime * entry.MoveSpeed + entry.MoveOffset
		local displacement = math.sin(phase) * entry.MoveDistance
		local velocityScalar = math.cos(phase) * entry.MoveDistance * entry.MoveSpeed

		part.CFrame = entry.InitialCFrame + (entry.AxisVector * displacement)
		-- Derivada exacta de la velocidad senoidal para que el jugador herede el movimiento sin resbalarse
		part.AssemblyLinearVelocity = entry.AxisVector * velocityScalar
		part.AssemblyAngularVelocity = Vector3.zero
	end
end)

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
