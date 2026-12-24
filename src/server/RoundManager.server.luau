--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config") :: ModuleScript)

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
local warnedMissingHazard = false

local function getHazardPart(): BasePart?
	local found = Workspace:FindFirstChild(HAZARD_NAME)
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
		warn(string.format("[RoundManager] No se encontró una BasePart llamada '%s' en Workspace.", HAZARD_NAME))
	end

	return nil
end

local function resetHazard()
	local hazard = getHazardPart()
	if not hazard then
		return
	end

	local currentPos = hazard.Position
	hazard.CFrame = CFrame.new(currentPos.X, Config.LAVA_START_Y, currentPos.Z) * hazard.CFrame.Rotation
end

local function raiseHazardStep()
	local hazard = getHazardPart()
	if not hazard then
		return
	end

	hazard.CFrame = hazard.CFrame + Vector3.new(0, Config.LAVA_SPEED, 0)
end

local function runRoundLoop()
	while true do
		resetHazard()
		timeRemainingValue.Value = Config.ROUND_TIME

		if Config.ROUND_GRACE_PERIOD > 0 then
			task.wait(Config.ROUND_GRACE_PERIOD)
		end

		for remaining = Config.ROUND_TIME, 1, -1 do
			timeRemainingValue.Value = remaining
			task.wait(1)
			raiseHazardStep()
		end

		timeRemainingValue.Value = 0
		resetHazard()
		task.wait(1)
	end
end

task.spawn(runRoundLoop)
