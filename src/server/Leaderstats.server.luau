--!strict

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")

local DATASTORE_NAME = "SubeOCae_PlayerData_v1"

type PlayerData = {
	Stage: number,
	Wins: number,
}

local playerDataStore: DataStore? = nil
do
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(DATASTORE_NAME)
	end)
	if ok then
		playerDataStore = result
	else
		warn(string.format("[Leaderstats] No se pudo obtener DataStore '%s': %s", DATASTORE_NAME, tostring(result)))
	end
end

local loadedPlayers: { [number]: boolean } = {}

local function getDataKey(userId: number): string
	return "Player_" .. tostring(userId)
end

local function loadPlayerData(player: Player): PlayerData
	local defaultData: PlayerData = {
		Stage = 0,
		Wins = 0,
	}

	if not playerDataStore then
		return defaultData
	end

	local key = getDataKey(player.UserId)
	local ok, data = pcall(function()
		return (playerDataStore :: DataStore):GetAsync(key)
	end)

	if not ok then
		warn(string.format("[Leaderstats] Error cargando datos de %s (%d): %s", player.Name, player.UserId, tostring(data)))
		return defaultData
	end

	if type(data) == "table" then
		return {
			Stage = if type(data.Stage) == "number" then math.floor(data.Stage) else 0,
			Wins = if type(data.Wins) == "number" then math.floor(data.Wins) else 0,
		}
	end

	return defaultData
end

local function savePlayerData(player: Player)
	if not playerDataStore then
		return
	end

	if not loadedPlayers[player.UserId] then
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

	local payload: PlayerData = {
		Stage = stageValue.Value,
		Wins = winsValue.Value,
	}

	local key = getDataKey(player.UserId)
	local ok, err = pcall(function()
		(playerDataStore :: DataStore):SetAsync(key, payload)
	end)

	if not ok then
		warn(string.format("[Leaderstats] Error guardando datos de %s (%d): %s", player.Name, player.UserId, tostring(err)))
	end
end

local function onPlayerAdded(player: Player)
	local leaderstats = Instance.new("Folder")
	leaderstats.Name = "leaderstats"
	leaderstats.Parent = player

	local stage = Instance.new("IntValue")
	stage.Name = "Stage"
	stage.Value = 0
	stage.Parent = leaderstats

	local wins = Instance.new("IntValue")
	wins.Name = "Wins"
	wins.Value = 0
	wins.Parent = leaderstats

	local data = loadPlayerData(player)
	if not player.Parent then
		return
	end

	stage.Value = data.Stage
	wins.Value = data.Wins
	loadedPlayers[player.UserId] = true
end

local function onPlayerRemoving(player: Player)
	savePlayerData(player)
	loadedPlayers[player.UserId] = nil
end

Players.PlayerAdded:Connect(onPlayerAdded)
Players.PlayerRemoving:Connect(onPlayerRemoving)

for _, player in ipairs(Players:GetPlayers()) do
	task.spawn(onPlayerAdded, player)
end

game:BindToClose(function()
	for _, player in ipairs(Players:GetPlayers()) do
		savePlayerData(player)
	end
end)
