--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config") :: ModuleScript)

local CURRENT_MAP_NAME = "CurrentMap"
local CHECKPOINTS_FOLDER_NAME = "Checkpoints"
local HAZARD_NAME = "RisingHazard"
local STATIC_HAZARD_ATTRIBUTE = "StaticHazard"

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

local function getOrCreateRoundActive(): BoolValue
	local existing = ReplicatedStorage:FindFirstChild("RoundActive")
	if existing and existing:IsA("BoolValue") then
		return existing
	end

	local created = Instance.new("BoolValue")
	created.Name = "RoundActive"
	created.Value = false
	created.Parent = ReplicatedStorage
	return created
end

local timeRemainingValue: IntValue = getOrCreateTimeRemaining()
local roundActiveValue: BoolValue = getOrCreateRoundActive()

local connectedHazards: { [BasePart]: boolean } = {}
local warnedMissingMap = false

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

local function isStaticHazard(hazard: BasePart): boolean
	return hazard:GetAttribute(STATIC_HAZARD_ATTRIBUTE) == true
end

local function getHazardPart(mapInstance: Instance?): BasePart?
	local targetMap = mapInstance or getCurrentMap()
	if not targetMap then
		return nil
	end

	local found = targetMap:FindFirstChild(HAZARD_NAME)
	if found and found:IsA("BasePart") then
		found.CanTouch = true

		if not connectedHazards[found] then
			connectedHazards[found] = true
			found.Touched:Connect(function(hit: BasePart)
				local character = hit:FindFirstAncestorOfClass("Model")
				if not character then
					return
				end

				local humanoid = character:FindFirstChildOfClass("Humanoid")
				if humanoid and humanoid.Health > 0 then
					print("Muerto por:", found:GetFullName(), "en Y:", found.Position.Y)
					humanoid.Health = 0
				end
			end)
			found.Destroying:Connect(function()
				connectedHazards[found] = nil
			end)
		end

		return found
	end

	return nil
end

local function setHazardHeight(mapInstance: Instance?, targetY: number)
	local hazard = getHazardPart(mapInstance)
	if not hazard or isStaticHazard(hazard) then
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
		local hazard = if activeMap then getHazardPart(activeMap) else nil

		if not activeMap or not hazard or isStaticHazard(hazard) then
			roundActiveValue.Value = false
			timeRemainingValue.Value = Config.ROUND_TIME
			task.wait(0.5)
			continue
		end

		roundActiveValue.Value = true
		resetHazard(activeMap)

		local summitY = getSummitY(activeMap)
		local lavaSpeed = calculateLavaSpeed(summitY)
		timeRemainingValue.Value = Config.ROUND_TIME

		local roundInterrupted = false

		for elapsed = 1, Config.ROUND_TIME do
			task.wait(1)

			local currentHazard = getHazardPart(activeMap)
			if getCurrentMap() ~= activeMap or currentHazard == nil or isStaticHazard(currentHazard) then
				roundInterrupted = true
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

		if not roundInterrupted then
			timeRemainingValue.Value = 0
			task.wait(1)
			resetHazard(activeMap)
		end
	end
end

Workspace.ChildAdded:Connect(function(child: Instance)
	if child.Name == CURRENT_MAP_NAME then
		getHazardPart(child)
	end
end)

task.spawn(runRoundLoop)
