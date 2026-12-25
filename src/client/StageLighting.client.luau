--!strict

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MANAGED_CLASSES: { [string]: boolean } = {
	Sky = true,
	Atmosphere = true,
	BloomEffect = true,
	ColorCorrectionEffect = true,
}

local localPlayer = Players.LocalPlayer
local stageLightingFolder = ReplicatedStorage:WaitForChild("StageLighting")

local function applyClockTime(presetFolder: Instance)
	local clockTimeChild = presetFolder:FindFirstChild("ClockTime")
	if clockTimeChild and (clockTimeChild:IsA("NumberValue") or clockTimeChild:IsA("IntValue")) then
		Lighting.ClockTime = clockTimeChild.Value
		return
	end

	local clockTimeAttr = presetFolder:GetAttribute("ClockTime")
	if type(clockTimeAttr) == "number" then
		Lighting.ClockTime = clockTimeAttr
	end
end

local function applyStageLighting(stageNumber: number)
	local targetName = "Stage" .. tostring(math.max(1, math.floor(stageNumber)))
	local presetFolder = stageLightingFolder:FindFirstChild(targetName)
		or stageLightingFolder:FindFirstChild("Stage1")

	if not presetFolder then
		warn(string.format(
			"[StageLighting] No se encontró el preset '%s' ni el fallback 'Stage1' en ReplicatedStorage.StageLighting.",
			targetName
		))
		return
	end

	-- Elimina los efectos gestionados actuales de Lighting
	for _, child in ipairs(Lighting:GetChildren()) do
		if MANAGED_CLASSES[child.ClassName] then
			child:Destroy()
		end
	end

	-- Clona los efectos del preset del stage hacia Lighting
	for _, child in ipairs(presetFolder:GetChildren()) do
		if MANAGED_CLASSES[child.ClassName] then
			child:Clone().Parent = Lighting
		end
	end

	applyClockTime(presetFolder)
end

local leaderstats = localPlayer:WaitForChild("leaderstats")
local stageValue = leaderstats:WaitForChild("Stage")

if stageValue:IsA("IntValue") then
	applyStageLighting(stageValue.Value)
	stageValue.Changed:Connect(applyStageLighting)
end
