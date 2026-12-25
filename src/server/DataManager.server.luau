--!strict

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

-- Bandera temporal para pruebas en Studio: fuerza iniciar siempre en Stage 1.
local DEBUG_RESET_PROGRESS = false

local DATASTORE_NAME = "SubeOCae_Progress_v3"
local MAPS_FOLDER_NAME = "Maps"
local CURRENT_MAP_NAME = "CurrentMap"
local SAVE_COOLDOWN_SECONDS = 6
local BATCH_DELAY_SECONDS = 0.25

type ProgressData = {
	CurrentStage: number,
	Checkpoint: number,
	Wins: number,
}

local progressStore: DataStore? = nil
do
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(DATASTORE_NAME)
	end)

	if ok then
		progressStore = result
	else
		warn(string.format("[DataManager] No se pudo obtener DataStore '%s': %s", DATASTORE_NAME, tostring(result)))
	end
end

local canSavePlayer: { [number]: boolean } = {}
local lastSaveTimestamp: { [number]: number } = {}
local pendingSaveTasks: { [number]: thread } = {}
local pendingSavePriority: { [number]: boolean } = {}

local function getDataKey(userId: number): string
	return "Player_" .. tostring(userId)
end

local function findOrCreateIntValue(parent: Instance, name: string, defaultValue: number): IntValue
	local existing = parent:FindFirstChild(name)
	if existing and existing:IsA("IntValue") then
		return existing
	end

	local created = Instance.new("IntValue")
	created.Name = name
	created.Value = defaultValue
	created.Parent = parent
	return created
end

local function getOrCreateLeaderstats(player: Player): (Folder, IntValue, IntValue)
	local existingFolder = player:FindFirstChild("leaderstats")
	local leaderstats: Folder
	if existingFolder and existingFolder:IsA("Folder") then
		leaderstats = existingFolder
	else
		leaderstats = Instance.new("Folder")
		leaderstats.Name = "leaderstats"
		leaderstats.Parent = player
	end

	local stageValue = findOrCreateIntValue(leaderstats, "Stage", 1)
	local winsValue = findOrCreateIntValue(leaderstats, "Wins", 0)

	return leaderstats, stageValue, winsValue
end

local function getPlayerCheckpoint(player: Player): number
	local rawCheckpoint = player:GetAttribute("Checkpoint")
	if type(rawCheckpoint) == "number" then
		return math.max(1, math.floor(rawCheckpoint))
	end
	return 1
end

local function loadStageMap(stageNumber: number): boolean
	local mapsFolder = ServerStorage:FindFirstChild(MAPS_FOLDER_NAME)
	if not mapsFolder then
		warn(string.format("[DataManager] No se encontró la carpeta '%s' en ServerStorage.", MAPS_FOLDER_NAME))
		return false
	end

	local targetStage = math.max(1, math.floor(stageNumber))
	local mapName = "Stage" .. tostring(targetStage)
	local template = mapsFolder:FindFirstChild(mapName)

	if not template and targetStage > 1 then
		warn(string.format("[DataManager] No existe '%s' en ServerStorage.%s; intentando cargar Stage1.", mapName, MAPS_FOLDER_NAME))
		targetStage = 1
		mapName = "Stage1"
		template = mapsFolder:FindFirstChild(mapName)
	end

	if not template then
		warn(string.format("[DataManager] No se encontró '%s' en ServerStorage.%s.", mapName, MAPS_FOLDER_NAME))
		return false
	end

	local existingMap = Workspace:FindFirstChild(CURRENT_MAP_NAME)
	if existingMap then
		if existingMap:GetAttribute("StageNumber") == targetStage then
			return true
		end
		existingMap:Destroy()
	end

	local clonedMap = template:Clone()
	clonedMap.Name = CURRENT_MAP_NAME
	clonedMap:SetAttribute("StageNumber", targetStage)
	clonedMap.Parent = Workspace

	print(string.format("[DataManager] Mapa cargado: %s -> Workspace.%s", mapName, CURRENT_MAP_NAME))
	return true
end

local function loadPlayerData(player: Player): (ProgressData, boolean)
	local defaultData: ProgressData = {
		CurrentStage = 1,
		Checkpoint = 1,
		Wins = 0,
	}

	if DEBUG_RESET_PROGRESS and RunService:IsStudio() then
		print(string.format(
			"[DataManager] DEBUG_RESET_PROGRESS activo: iniciando %s (%d) desde Stage=1, Checkpoint=1, Wins=0",
			player.Name,
			player.UserId
		))
		return defaultData, true
	end

	if not progressStore then
		return defaultData, false
	end

	local key = getDataKey(player.UserId)
	local ok, rawData = pcall(function()
		return (progressStore :: DataStore):GetAsync(key)
	end)

	if not ok then
		warn(string.format("[DataManager] Error cargando datos de %s (%d): %s", player.Name, player.UserId, tostring(rawData)))
		return defaultData, false
	end

	local loaded: ProgressData = defaultData
	if type(rawData) == "table" then
		loaded = {
			CurrentStage = if type(rawData.CurrentStage) == "number" then math.max(1, math.floor(rawData.CurrentStage)) else 1,
			Checkpoint = if type(rawData.Checkpoint) == "number" then math.max(1, math.floor(rawData.Checkpoint)) else 1,
			Wins = if type(rawData.Wins) == "number" then math.max(0, math.floor(rawData.Wins)) else 0,
		}
	end

	print(string.format(
		"[DataManager] Datos cargados para %s (%d): CurrentStage=%d, Checkpoint=%d, Wins=%d",
		player.Name,
		player.UserId,
		loaded.CurrentStage,
		loaded.Checkpoint,
		loaded.Wins
	))

	return loaded, true
end

local function savePlayerDataNow(player: Player, reason: string)
	local userId = player.UserId

	local pendingTask = pendingSaveTasks[userId]
	if pendingTask then
		if coroutine.running() ~= pendingTask then
			task.cancel(pendingTask)
		end
		pendingSaveTasks[userId] = nil
		pendingSavePriority[userId] = nil
	end

	if not progressStore or not canSavePlayer[userId] then
		return
	end

	local leaderstats = player:FindFirstChild("leaderstats")
	if not leaderstats then
		return
	end

	local stageValue = leaderstats:FindFirstChild("Stage")
	local winsValue = leaderstats:FindFirstChild("Wins")

	if not (stageValue and stageValue:IsA("IntValue") and winsValue and winsValue:IsA("IntValue")) then
		return
	end

	local payload: ProgressData = {
		CurrentStage = math.max(1, stageValue.Value),
		Checkpoint = getPlayerCheckpoint(player),
		Wins = math.max(0, winsValue.Value),
	}

	local key = getDataKey(userId)
	local ok, err = pcall(function()
		(progressStore :: DataStore):SetAsync(key, payload)
	end)

	if ok then
		lastSaveTimestamp[userId] = os.clock()
		print(string.format(
			"[DataManager] Datos guardados (%s) para %s (%d): CurrentStage=%d, Checkpoint=%d, Wins=%d",
			reason,
			player.Name,
			userId,
			payload.CurrentStage,
			payload.Checkpoint,
			payload.Wins
		))
	else
		warn(string.format(
			"[DataManager] Error guardando datos (%s) para %s (%d): %s",
			reason,
			player.Name,
			userId,
			tostring(err)
		))
	end
end

local function scheduleSave(player: Player, reason: string, isPriority: boolean)
	local userId = player.UserId
	if not canSavePlayer[userId] then
		return
	end

	local existingTask = pendingSaveTasks[userId]
	if existingTask then
		if isPriority and not pendingSavePriority[userId] then
			task.cancel(existingTask)
			pendingSaveTasks[userId] = nil
		else
			return
		end
	end

	local elapsed = os.clock() - (lastSaveTimestamp[userId] or 0)
	local remainingCooldown = math.max(0, SAVE_COOLDOWN_SECONDS - elapsed)
	local waitTime = if isPriority then math.max(BATCH_DELAY_SECONDS, remainingCooldown) else math.max(SAVE_COOLDOWN_SECONDS, remainingCooldown)

	pendingSavePriority[userId] = isPriority
	pendingSaveTasks[userId] = task.delay(waitTime, function()
		pendingSaveTasks[userId] = nil
		pendingSavePriority[userId] = nil
		if player.Parent then
			savePlayerDataNow(player, reason)
		end
	end)
end

local function syncPlayerAttributes(player: Player, stageValue: IntValue, checkpoint: number, winsValue: IntValue)
	player:SetAttribute("CurrentStage", stageValue.Value)
	player:SetAttribute("Checkpoint", math.max(1, math.floor(checkpoint)))
	player:SetAttribute("Wins", winsValue.Value)
end

local function onPlayerAdded(player: Player)
	player:SetAttribute("DataLoaded", false)

	local _, stageValue, winsValue = getOrCreateLeaderstats(player)
	local data, loadSucceeded = loadPlayerData(player)

	if not player.Parent then
		return
	end

	canSavePlayer[player.UserId] = loadSucceeded
	stageValue.Value = data.CurrentStage
	winsValue.Value = data.Wins
	syncPlayerAttributes(player, stageValue, data.Checkpoint, winsValue)

	loadStageMap(data.CurrentStage)
	player:SetAttribute("DataLoaded", true)

	stageValue.Changed:Connect(function(newStage: number)
		player:SetAttribute("CurrentStage", newStage)
		loadStageMap(newStage)
		scheduleSave(player, "cambio de stage", true)
	end)

	player:GetAttributeChangedSignal("Checkpoint"):Connect(function()
		scheduleSave(player, "cambio de checkpoint", false)
	end)

	winsValue.Changed:Connect(function(newWins: number)
		player:SetAttribute("Wins", newWins)
		scheduleSave(player, "victoria", true)
	end)
end

local function onPlayerRemoving(player: Player)
	savePlayerDataNow(player, "PlayerRemoving")
	canSavePlayer[player.UserId] = nil
	lastSaveTimestamp[player.UserId] = nil
	pendingSaveTasks[player.UserId] = nil
	pendingSavePriority[player.UserId] = nil
end

Players.PlayerAdded:Connect(onPlayerAdded)
Players.PlayerRemoving:Connect(onPlayerRemoving)

for _, player in ipairs(Players:GetPlayers()) do
	task.spawn(onPlayerAdded, player)
end

game:BindToClose(function()
	for _, player in ipairs(Players:GetPlayers()) do
		savePlayerDataNow(player, "BindToClose")
	end
end)
