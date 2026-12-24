--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config") :: ModuleScript)

local SPAWN_Y_OFFSET = 4

local checkpointsByStage: { [number]: BasePart } = {}

local function registerCheckpoint(instance: Instance)
	if not instance:IsA("BasePart") then
		return
	end

	local stageNumber = tonumber(instance.Name)
	if not stageNumber or stageNumber < 1 or stageNumber ~= math.floor(stageNumber) then
		return
	end

	checkpointsByStage[stageNumber] = instance

	instance.Touched:Connect(function(hit: BasePart)
		local character = hit.Parent
		if not character then
			return
		end

		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if not humanoid or humanoid.Health <= 0 then
			return
		end

		local player = Players:GetPlayerFromCharacter(character)
		if not player then
			return
		end

		local leaderstats = player:FindFirstChild("leaderstats")
		if not leaderstats then
			return
		end

		local stageValue = leaderstats:FindFirstChild("Stage")
		if not (stageValue and stageValue:IsA("IntValue")) then
			return
		end

		if stageNumber > stageValue.Value then
			stageValue.Value = stageNumber

			if stageNumber == Config.TOTAL_STAGES then
				local winsValue = leaderstats:FindFirstChild("Wins")
				if winsValue and winsValue:IsA("IntValue") then
					winsValue.Value += 1
				end
			end
		end
	end)
end

local function setupCheckpointsFolder(folder: Instance)
	for _, child in ipairs(folder:GetChildren()) do
		registerCheckpoint(child)
	end

	folder.ChildAdded:Connect(registerCheckpoint)
	folder.ChildRemoved:Connect(function(child: Instance)
		local stageNumber = tonumber(child.Name)
		if stageNumber and checkpointsByStage[stageNumber] == child then
			checkpointsByStage[stageNumber] = nil
		end
	end)
end

local function teleportToCheckpoint(player: Player, character: Model)
	local leaderstats = player:WaitForChild("leaderstats", 10)
	if not leaderstats then
		return
	end

	local stageValue = leaderstats:WaitForChild("Stage", 10)
	if not (stageValue and stageValue:IsA("IntValue")) then
		return
	end

	local currentStage = stageValue.Value
	if currentStage <= 0 then
		return
	end

	local checkpoint = checkpointsByStage[currentStage]
	if not checkpoint then
		return
	end

	local rootPart = character:WaitForChild("HumanoidRootPart", 10)
	if not (rootPart and rootPart:IsA("BasePart")) then
		return
	end

	-- Espera un frame para que el spawn predeterminado de Roblox no sobrescriba la posición
	task.defer(function()
		if character.Parent and checkpoint.Parent then
			local targetCFrame = checkpoint.CFrame + Vector3.new(0, (checkpoint.Size.Y / 2) + SPAWN_Y_OFFSET, 0)
			character:PivotTo(targetCFrame)
		end
	end)
end

local function onPlayerAdded(player: Player)
	player.CharacterAdded:Connect(function(character: Model)
		teleportToCheckpoint(player, character)
	end)

	if player.Character then
		teleportToCheckpoint(player, player.Character)
	end
end

local existingFolder = Workspace:FindFirstChild("Checkpoints")
if existingFolder then
	setupCheckpointsFolder(existingFolder)
else
	warn("[Checkpoints] No se encontró la carpeta 'Checkpoints' en Workspace. Esperando a que exista...")
	Workspace.ChildAdded:Connect(function(child: Instance)
		if child.Name == "Checkpoints" then
			setupCheckpointsFolder(child)
		end
	end)
end

Players.PlayerAdded:Connect(onPlayerAdded)
for _, player in ipairs(Players:GetPlayers()) do
	task.spawn(onPlayerAdded, player)
end
