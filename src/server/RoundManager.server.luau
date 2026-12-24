--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config") :: ModuleScript)

local CURRENT_MAP_NAME = "CurrentMap"
local CHECKPOINTS_FOLDER_NAME = "Checkpoints"
local HAZARD_NAME = "RisingHazard"

local function getOrCreateTimeRemaining(): IntValue
	local existing = ReplicatedStorage:FindFirstChild("TimeRemaining")
	if existing and existing:IsA("IntValue") then
		return existing
	end

	local created = Instance.new("IntValue")
	created.Name = "TimeRemaining"
	created.Value = Config.ROUND_TIME
	created.Parent = ReplicatedStorage
	return created
end

local timeRemainingValue: IntValue = getOrCreateTimeRemaining()

local connectedHazards: { [BasePart]: boolean } = {}
local warnedMissingMap = false
local warnedMissingHazard = false

local function getCurrentMap(): Instance?
	local mapInstance = Workspace:FindFirstChild(CURRENT_MAP_NAME)
	if mapInstance then
		warnedMissingMap = false
		return mapInstance
	end

	if not warnedMissingMap then
		warnedMissingMap = true
		warn(string.format("[RoundManager] Esperando a que exista Workspace.%s...", CURRENT_MAP_NAME))
	end

	return nil
end

local function getHazardPart(mapInstance: Instance?): BasePart?
	local targetMap = mapInstance or getCurrentMap()
	if not targetMap then
		return nil
	end

	local found = targetMap:FindFirstChild(HAZARD_NAME)
	if found and found:IsA("BasePart") then
		warnedMissingHazard = false

		if not connectedHazards[found] then
			connectedHazards[found] = true
			found.Touched:Connect(function(hit: BasePart)
				local character = hit.Parent
				if not character then
					return
				end

				local humanoid = character:FindFirstChildOfClass("Humanoid")
				if humanoid and humanoid.Health > 0 then
					humanoid.Health = 0
				end
			end)
			found.Destroying:Connect(function()
				connectedHazards[found] = nil
			end)
		end

		return found
	end

	if not warnedMissingHazard then
		warnedMissingHazard = true
		warn(string.format("[RoundManager] No se encontró una BasePart llamada '%s' dentro de Workspace.%s.", HAZARD_NAME, CURRENT_MAP_NAME))
	end

	return nil
end

local function setHazardHeight(mapInstance: Instance?, targetY: number)
	local hazard = getHazardPart(mapInstance)
	if not hazard then
		return
	end

	local currentPos = hazard.Position
	hazard.CFrame = CFrame.new(currentPos.X, targetY, currentPos.Z) * hazard.CFrame.Rotation
end

local function resetHazard(mapInstance: Instance?)
	setHazardHeight(mapInstance, Config.LAVA_START_Y)
end

local function getSummitY(mapInstance: Instance?): number?
	local targetMap = mapInstance or getCurrentMap()
	if not targetMap then
		return nil
	end

	local checkpoints = targetMap:FindFirstChild(CHECKPOINTS_FOLDER_NAME)
	if not checkpoints then
		return nil
	end

	local highestNumber = 0
	local highestPart: BasePart? = nil

	for _, child in ipairs(checkpoints:GetChildren()) do
		if child:IsA("BasePart") then
			local num = tonumber(child.Name)
			if num and num >= 1 and num == math.floor(num) and num > highestNumber then
				highestNumber = num
				highestPart = child
			end
		end
	end

	if highestPart then
		return highestPart.Position.Y
	end

	return nil
end

local function calculateLavaSpeed(summitY: number?): number
	local riseDuration = math.max(1, Config.ROUND_TIME - Config.ROUND_GRACE_PERIOD)
	if summitY and summitY > Config.LAVA_START_Y then
		return (summitY - Config.LAVA_START_Y) / riseDuration
	end

	return Config.LAVA_SPEED
end

local function runRoundLoop()
	while true do
		local activeMap = getCurrentMap()
		if not activeMap then
			timeRemainingValue.Value = Config.ROUND_TIME
			task.wait(0.5)
			continue
		end

		resetHazard(activeMap)

		local summitY = getSummitY(activeMap)
		local lavaSpeed = calculateLavaSpeed(summitY)
		timeRemainingValue.Value = Config.ROUND_TIME

		local mapChanged = false

		for elapsed = 1, Config.ROUND_TIME do
			task.wait(1)

			if getCurrentMap() ~= activeMap then
				mapChanged = true
				break
			end

			timeRemainingValue.Value = Config.ROUND_TIME - elapsed

			if elapsed == Config.ROUND_GRACE_PERIOD and not summitY then
				summitY = getSummitY(activeMap)
				lavaSpeed = calculateLavaSpeed(summitY)
			end

			if elapsed > Config.ROUND_GRACE_PERIOD then
				local riseSteps = elapsed - Config.ROUND_GRACE_PERIOD
				local targetY = Config.LAVA_START_Y + (lavaSpeed * riseSteps)

				if summitY then
					targetY = math.min(targetY, summitY)
				end

				setHazardHeight(activeMap, targetY)

				if summitY and targetY >= summitY and elapsed < Config.ROUND_TIME then
					break
				end
			end
		end

		if not mapChanged then
			timeRemainingValue.Value = 0
			task.wait(1)
			resetHazard(activeMap)
		end
	end
end

task.spawn(runRoundLoop)
