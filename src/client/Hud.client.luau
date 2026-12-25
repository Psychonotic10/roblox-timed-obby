--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config") :: ModuleScript)

local localPlayer = Players.LocalPlayer
local playerGui = localPlayer:WaitForChild("PlayerGui")

local function formatTime(totalSeconds: number): string
	local clamped = math.max(0, math.floor(totalSeconds))
	local minutes = math.floor(clamped / 60)
	local seconds = clamped % 60
	return string.format("%02d:%02d", minutes, seconds)
end

local screenGui = Instance.new("ScreenGui")
screenGui.Name = "SubeOCaeHud"
screenGui.ResetOnSpawn = false
screenGui.IgnoreGuiInset = false
screenGui.Parent = playerGui

local container = Instance.new("Frame")
container.Name = "HudContainer"
container.AnchorPoint = Vector2.new(0.5, 0)
container.Position = UDim2.new(0.5, 0, 0, 16)
container.Size = UDim2.fromOffset(220, 42)
container.BackgroundColor3 = Color3.fromRGB(20, 22, 30)
container.BackgroundTransparency = 0.2
container.BorderSizePixel = 0
container.Parent = screenGui

local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(0, 10)
corner.Parent = container

local stroke = Instance.new("UIStroke")
stroke.Color = Color3.fromRGB(255, 255, 255)
stroke.Transparency = 0.8
stroke.Thickness = 1.5
stroke.Parent = container

local padding = Instance.new("UIPadding")
padding.PaddingTop = UDim.new(0, 8)
padding.PaddingBottom = UDim.new(0, 8)
padding.PaddingLeft = UDim.new(0, 14)
padding.PaddingRight = UDim.new(0, 14)
padding.Parent = container

local layout = Instance.new("UIListLayout")
layout.FillDirection = Enum.FillDirection.Vertical
layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
layout.VerticalAlignment = Enum.VerticalAlignment.Center
layout.Padding = UDim.new(0, 4)
layout.Parent = container

local timerLabel = Instance.new("TextLabel")
timerLabel.Name = "TimerLabel"
timerLabel.Size = UDim2.new(1, 0, 0, 26)
timerLabel.BackgroundTransparency = 1
timerLabel.Font = Enum.Font.GothamBold
timerLabel.TextSize = 20
timerLabel.TextColor3 = Color3.fromRGB(255, 215, 90)
timerLabel.Text = "Tiempo: " .. formatTime(Config.ROUND_TIME)
timerLabel.Visible = false
timerLabel.Parent = container

local stageLabel = Instance.new("TextLabel")
stageLabel.Name = "StageLabel"
stageLabel.Size = UDim2.new(1, 0, 0, 22)
stageLabel.BackgroundTransparency = 1
stageLabel.Font = Enum.Font.GothamSemibold
stageLabel.TextSize = 16
stageLabel.TextColor3 = Color3.fromRGB(235, 240, 255)
stageLabel.Text = "Stage: 1"
stageLabel.Parent = container

task.spawn(function()
	local roundActive = ReplicatedStorage:WaitForChild("RoundActive")
	if roundActive:IsA("BoolValue") then
		local function updateTimerVisibility(isActive: boolean)
			timerLabel.Visible = isActive
			container.Size = if isActive then UDim2.fromOffset(300, 72) else UDim2.fromOffset(220, 42)
		end

		updateTimerVisibility(roundActive.Value)
		roundActive.Changed:Connect(updateTimerVisibility)
	end
end)

task.spawn(function()
	local timeRemaining = ReplicatedStorage:WaitForChild("TimeRemaining")
	if timeRemaining:IsA("IntValue") then
		local function updateTimer(newTime: number)
			timerLabel.Text = "Tiempo: " .. formatTime(newTime)
		end

		updateTimer(timeRemaining.Value)
		timeRemaining.Changed:Connect(updateTimer)
	end
end)

task.spawn(function()
	local leaderstats = localPlayer:WaitForChild("leaderstats")
	local stageValue = leaderstats:WaitForChild("Stage")

	if stageValue:IsA("IntValue") then
		local function updateStage(newStage: number)
			stageLabel.Text = string.format("Stage: %d", newStage)
		end

		updateStage(stageValue.Value)
		stageValue.Changed:Connect(updateStage)
	end
end)
