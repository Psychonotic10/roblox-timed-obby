--!strict

local Players = game:GetService("Players")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local CURRENT_MAP_NAME = "CurrentMap"
local CHECKPOINTS_FOLDER_NAME = "Checkpoints"
local MAPS_FOLDER_NAME = "Maps"
local SPAWN_Y_OFFSET = 4

local activeMap: Instance? = nil
local checkpointsByNumber: { [number]: BasePart } = {}
local highestCheckpointNumber = 0
local mapConnections: { RBXScriptConnection } = {}
local completedCurrentMap: { [number]: boolean } = {}
local processingStageAdvance: { [number]: boolean } = {}

local function clearMapBindings()
	for _, conn in ipairs(mapConnections) do
		conn:Disconnect()
	end
	table.clear(mapConnections)
	table.clear(checkpointsByNumber)
	table.clear(completedCurrentMap)
	highestCheckpointNumber = 0
end

local function recalculateHighestCheckpoint()
	local maxNumber = 0
	for number in pairs(checkpointsByNumber) do
		if number > maxNumber then
			maxNumber = number
		end
	end
	highestCheckpointNumber = maxNumber
end

local function hasNextStageMap(nextStageNumber: number): boolean
	local mapsFolder = ServerStorage:FindFirstChild(MAPS_FOLDER_NAME)
	if not mapsFolder then
		return false
	end

	return mapsFolder:FindFirstChild("Stage" .. tostring(nextStageNumber)) ~= nil
end

local function getPlayerCheckpoint(player: Player): number
	local rawCheckpoint = player:GetAttribute("Checkpoint")
	if type(rawCheckpoint) == "number" then
		return math.max(0, math.floor(rawCheckpoint))
	end
	return 0
end

local function findSpawnPart(): BasePart?
	if activeMap then
		local mapSpawn = activeMap:FindFirstChild("SpawnLocation", true)
		if mapSpawn and mapSpawn:IsA("BasePart") then
			return mapSpawn
		end

		for _, descendant in ipairs(activeMap:GetDescendants()) do
			if descendant:IsA("SpawnLocation") then
				return descendant
			end
		end
	end

	local worldSpawn = Workspace:FindFirstChildOfClass("SpawnLocation")
	if worldSpawn then
		return worldSpawn
	end

	return nil
end

local function teleportPlayerToCheckpoint(player: Player, character: Model)
	-- Espera a que DataManager termine de cargar los datos guardados del jugador
	local waitDeadline = os.clock() + 10
	while player.Parent and player:GetAttribute("DataLoaded") ~= true and os.clock() < waitDeadline do
		task.wait(0.1)
	end

	if not player.Parent or not character.Parent then
		return
	end

	-- Espera brevemente si CurrentMap aún se está clonando
	local mapDeadline = os.clock() + 10
	while not activeMap and os.clock() < mapDeadline do
		task.wait(0.1)
	end

	local currentCheckpoint = getPlayerCheckpoint(player)
	local targetPart: BasePart? = nil

	if currentCheckpoint > 0 then
		targetPart = checkpointsByNumber[currentCheckpoint]
	end

	if not targetPart then
		targetPart = findSpawnPart()
	end

	if not targetPart then
		return
	end

	local rootPart = character:WaitForChild("HumanoidRootPart", 10)
	if not (rootPart and rootPart:IsA("BasePart")) then
		return
	end

	task.defer(function()
		if character.Parent and targetPart and targetPart.Parent then
			local targetCFrame = targetPart.CFrame + Vector3.new(0, (targetPart.Size.Y / 2) + SPAWN_Y_OFFSET, 0)
			character:PivotTo(targetCFrame)
		end
	end)
end

local function handleLastCheckpointReached(player: Player, stageValue: IntValue, winsValue: IntValue?)
	local userId = player.UserId
	if completedCurrentMap[userId] or processingStageAdvance[userId] then
		return
	end

	processingStageAdvance[userId] = true
	completedCurrentMap[userId] = true

	if winsValue then
		winsValue.Value += 1
	end

	local nextStage = stageValue.Value + 1
	if hasNextStageMap(nextStage) then
		print(string.format("[Checkpoints] %s completó Stage%d (+1 Win). Avanzando a Stage%d.", player.Name, stageValue.Value, nextStage))
		player:SetAttribute("Checkpoint", 0)
		stageValue.Value = nextStage
	else
		print(string.format("[Checkpoints] %s completó el último stage disponible (Stage%d, +1 Win). Se mantiene en la meta.", player.Name, stageValue.Value))
	end

	processingStageAdvance[userId] = nil
end

local function registerCheckpoint(instance: Instance)
	if not instance:IsA("BasePart") then
		return
	end

	local checkpointNumber = tonumber(instance.Name)
	if not checkpointNumber or checkpointNumber < 1 or checkpointNumber ~= math.floor(checkpointNumber) then
		return
	end

	checkpointsByNumber[checkpointNumber] = instance
	if checkpointNumber > highestCheckpointNumber then
		highestCheckpointNumber = checkpointNumber
	end

	local conn = instance.Touched:Connect(function(hit: BasePart)
		local character = hit.Parent
		if not character then
			return
		end

		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if not humanoid or humanoid.Health <= 0 then
			return
		end

		local player = Players:GetPlayerFromCharacter(character)
		if not player or player:GetAttribute("DataLoaded") ~= true then
			return
		end

		local leaderstats = player:FindFirstChild("leaderstats")
		if not leaderstats then
			return
		end

		local stageValue = leaderstats:FindFirstChild("Stage")
		local winsValue = leaderstats:FindFirstChild("Wins")

		if not (stageValue and stageValue:IsA("IntValue")) then
			return
		end

		local previousCheckpoint = getPlayerCheckpoint(player)
		if checkpointNumber > previousCheckpoint then
			player:SetAttribute("Checkpoint", checkpointNumber)
		end

		if highestCheckpointNumber > 0
			and checkpointNumber == highestCheckpointNumber
			and (previousCheckpoint < highestCheckpointNumber or highestCheckpointNumber == 1)
		then
			local validWins = if winsValue and winsValue:IsA("IntValue") then winsValue else nil
			handleLastCheckpointReached(player, stageValue, validWins)
		end
	end)

	table.insert(mapConnections, conn)
end

local function bindCheckpointsFolder(folder: Instance)
	for _, child in ipairs(folder:GetChildren()) do
		registerCheckpoint(child)
	end

	table.insert(mapConnections, folder.ChildAdded:Connect(registerCheckpoint))
	table.insert(mapConnections, folder.ChildRemoved:Connect(function(child: Instance)
		local checkpointNumber = tonumber(child.Name)
		if checkpointNumber and checkpointsByNumber[checkpointNumber] == child then
			checkpointsByNumber[checkpointNumber] = nil
			recalculateHighestCheckpoint()
		end
	end))
end

local function bindCurrentMap(mapInstance: Instance)
	clearMapBindings()
	activeMap = mapInstance

	local checkpointsFolder = mapInstance:FindFirstChild(CHECKPOINTS_FOLDER_NAME)
	if checkpointsFolder then
		bindCheckpointsFolder(checkpointsFolder)
	else
		warn(string.format("[Checkpoints] No se encontró '%s' dentro de Workspace.%s.", CHECKPOINTS_FOLDER_NAME, CURRENT_MAP_NAME))
		table.insert(mapConnections, mapInstance.ChildAdded:Connect(function(child: Instance)
			if child.Name == CHECKPOINTS_FOLDER_NAME then
				bindCheckpointsFolder(child)
			end
		end))
	end

	-- Teletransporta a los jugadores ya presentes al checkpoint correspondiente del mapa cargado
	for _, player in ipairs(Players:GetPlayers()) do
		if player.Character then
			task.spawn(teleportPlayerToCheckpoint, player, player.Character)
		end
	end
end

local function onPlayerAdded(player: Player)
	player.CharacterAdded:Connect(function(character: Model)
		teleportPlayerToCheckpoint(player, character)
	end)

	if player.Character then
		task.spawn(teleportPlayerToCheckpoint, player, player.Character)
	end
end

local function onPlayerRemoving(player: Player)
	completedCurrentMap[player.UserId] = nil
	processingStageAdvance[player.UserId] = nil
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

Players.PlayerAdded:Connect(onPlayerAdded)
Players.PlayerRemoving:Connect(onPlayerRemoving)

for _, player in ipairs(Players:GetPlayers()) do
	task.spawn(onPlayerAdded, player)
end
