--!strict

-- Crea la carpeta leaderstats visible al jugador (Stage y Wins).
-- El Checkpoint se maneja internamente mediante atributos del jugador y DataManager.server.luau.

local Players = game:GetService("Players")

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

local function ensureLeaderstats(player: Player)
	local existingFolder = player:FindFirstChild("leaderstats")
	local leaderstats: Folder
	if existingFolder and existingFolder:IsA("Folder") then
		leaderstats = existingFolder
	else
		leaderstats = Instance.new("Folder")
		leaderstats.Name = "leaderstats"
		leaderstats.Parent = player
	end

	findOrCreateIntValue(leaderstats, "Stage", 1)
	findOrCreateIntValue(leaderstats, "Wins", 0)

	if player:GetAttribute("Checkpoint") == nil then
		player:SetAttribute("Checkpoint", 0)
	end
end

Players.PlayerAdded:Connect(ensureLeaderstats)

for _, player in ipairs(Players:GetPlayers()) do
	ensureLeaderstats(player)
end
