local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputManager")
local VirtualInputManager = game:GetService("VirtualInputManager")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local CONFIG = {
	WarpDelay = 0.45,
	ClickDelay = 0.14,
	MaxWaitPerStage = 45,
	ToggleKey = Enum.KeyCode.RightControl,
}

local isRunning = false
local farmThread = nil

local function getRootPart()
	local char = player.Character or player.CharacterAdded:Wait()
	return char:WaitForChild("HumanoidRootPart")
end

local function clickGuiCenter(guiObj)
	if not guiObj or not guiObj:IsA("GuiObject") then return false end
	local pos = guiObj.AbsolutePosition
	local size = guiObj.AbsoluteSize
	if size.X <= 0 or size.Y <= 0 then return false end

	local x = pos.X + (size.X * 0.5)
	local y = pos.Y + (size.Y * 0.5)
	VirtualInputManager:SendMouseButtonEvent(x, y, 0, true, game, 1)
	task.wait(0.04)
	VirtualInputManager:SendMouseButtonEvent(x, y, 0, false, game, 1)
	return true
end

local function pressSpace()
	VirtualInputManager:SendKeyEvent(true, Enum.KeyCode.Space, false, game)
	task.wait(0.05)
	VirtualInputManager:SendKeyEvent(false, Enum.KeyCode.Space, false, game)
end

local function handleRewardModal()
	local modalGui = playerGui:FindFirstChild("SianModalUI")
	local root = modalGui and modalGui:FindFirstChild("Root")
	if not root or not root.Visible then return false end

	for _, desc in ipairs(root:GetDescendants()) do
		if desc:IsA("GuiButton") and desc.Visible then
			local textChild = desc:FindFirstChildWhichIsA("TextLabel", true)
			local labelText = (desc:IsA("TextButton") and desc.Text) or (textChild and textChild.Text) or ""
			if labelText:find("ตกลง") or desc.Name == "Button" then
				clickGuiCenter(desc)
				task.wait(0.35)
				return true
			end
		end
	end
	return false
end

local function solveLockbox()
	local lockGui = playerGui:FindFirstChild("LockboxGui")
	local root = lockGui and lockGui:FindFirstChild("Root")
	if not root then return end

	local startTime = os.clock()
	while isRunning and root.Visible and (os.clock() - startTime) < CONFIG.MaxWaitPerStage do
		if handleRewardModal() then break end

		local zoneObj, markerObj
		for _, obj in ipairs(root:GetDescendants()) do
			if obj:IsA("GuiObject") and obj.Visible then
				local n = obj.Name:lower()
				if not markerObj and (n:find("marker") or n:find("pin") or n:find("needle") or n:find("bar") or n:find("line")) then
					markerObj = obj
				elseif not zoneObj and (n:find("zone") or n:find("gold") or n:find("target") or n:find("sweet")) then
					zoneObj = obj
				end
			end
		end

		if markerObj and zoneObj then
			local mCenterX = markerObj.AbsolutePosition.X + (markerObj.AbsoluteSize.X * 0.5)
			local zLeft = zoneObj.AbsolutePosition.X
			local zRight = zLeft + zoneObj.AbsoluteSize.X

			local mCenterY = markerObj.AbsolutePosition.Y + (markerObj.AbsoluteSize.Y * 0.5)
			local zTop = zoneObj.AbsolutePosition.Y
			local zBot = zTop + zoneObj.AbsoluteSize.Y

			if (mCenterX >= zLeft and mCenterX <= zRight) or (mCenterY >= zTop and mCenterY <= zBot) then
				pressSpace()
				task.wait(0.25)
			end
		end
		task.wait(0.02)
	end
end

local function getDigTiles()
	local digGui = playerGui:FindFirstChild("DigHuntGui")
	local root = digGui and digGui:FindFirstChild("Root")
	if not root or not root.Visible then return {} end

	local tiles = {}
	for _, obj in ipairs(root:GetDescendants()) do
		if (obj:IsA("TextButton") or obj:IsA("ImageButton")) and obj.Visible and obj.Active then
			local sz = obj.AbsoluteSize
			if sz.X >= 35 and sz.X <= 160 and sz.Y >= 35 and sz.Y <= 160 then
				table.insert(tiles, obj)
			end
		end
	end

	table.sort(tiles, function(a, b)
		if math.abs(a.AbsolutePosition.Y - b.AbsolutePosition.Y) > 10 then
			return a.AbsolutePosition.Y < b.AbsolutePosition.Y
		end
		return a.AbsolutePosition.X < b.AbsolutePosition.X
	end)
	return tiles
end

local function solveDigHunt()
	local digGui = playerGui:FindFirstChild("DigHuntGui")
	local root = digGui and digGui:FindFirstChild("Root")
	if not root then return end

	local startTime = os.clock()
	while isRunning and root.Visible and (os.clock() - startTime) < CONFIG.MaxWaitPerStage do
		if handleRewardModal() then
			return true
		end

		local tiles = getDigTiles()
		for _, tile in ipairs(tiles) do
			if not isRunning or not root.Visible or handleRewardModal() then
				return true
			end
			if tile.Parent and tile.Visible and tile.Active then
				clickGuiCenter(tile)
				task.wait(CONFIG.ClickDelay)
			end
		end
		task.wait(0.15)
	end

	return handleRewardModal()
end

local function farmSpot(spot)
	if not isRunning then return end
	local hrp = getRootPart()
	local targetPart = spot:IsA("BasePart") and spot or spot:FindFirstChildWhichIsA("BasePart", true)
	if not targetPart then return end

	hrp.CFrame = targetPart.CFrame * CFrame.new(0, 3, -3)
	task.wait(CONFIG.WarpDelay)
	if not isRunning then return end

	local prompt = spot:FindFirstChildWhichIsA("ProximityPrompt", true)
	if prompt then
		fireproximityprompt(prompt)
	end

	task.wait(0.6)
	solveLockbox()
	task.wait(0.4)
	solveDigHunt()
end

local function farmLoop()
	while isRunning do
		local spotsFolder = workspace:FindFirstChild("JungleSpots")
		if not spotsFolder then
			warn("ไม่พบ Workspace.JungleSpots")
			task.wait(2)
		else
			for _, spot in ipairs(spotsFolder:GetChildren()) do
				if not isRunning then break end
				if spot.Parent then
					farmSpot(spot)
					task.wait(0.5)
				end
			end
		end
		task.wait(0.5)
	end
end

-- [[ สร้างปุ่มเปิด/ปิด ลากย้ายได้ ]]
local screenGui = Instance.new("ScreenGui")
screenGui.Name = "AutoGrubToggleGui"
screenGui.ResetOnSpawn = false
screenGui.Parent = playerGui

local panel = Instance.new("Frame")
panel.Size = UDim2.fromOffset(180, 52)
panel.Position = UDim2.new(0.5, -90, 0.08, 0)
panel.BackgroundColor3 = Color3.fromRGB(24, 24, 28)
panel.BorderSizePixel = 0
panel.Active = true
panel.Draggable = true
panel.Parent = screenGui

local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(0, 10)
corner.Parent = panel

local toggleBtn = Instance.new("TextButton")
toggleBtn.Size = UDim2.new(1, -12, 1, -12)
toggleBtn.Position = UDim2.fromOffset(6, 6)
toggleBtn.BackgroundColor3 = Color3.fromRGB(185, 55, 55)
toggleBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
toggleBtn.Font = Enum.Font.GothamBold
toggleBtn.TextSize = 14
toggleBtn.Text = "ออโต้กรุ: ปิด"
toggleBtn.Parent = panel

local btnCorner = Instance.new("UICorner")
btnCorner.CornerRadius = UDim.new(0, 8)
btnCorner.Parent = toggleBtn

local function updateToggleState(state)
	isRunning = state
	if isRunning then
		toggleBtn.Text = "ออโต้กรุ: เปิด"
		toggleBtn.BackgroundColor3 = Color3.fromRGB(45, 165, 95)
		if not farmThread or coroutine.status(farmThread) == "dead" then
			farmThread = task.spawn(farmLoop)
		end
	else
		toggleBtn.Text = "ออโต้กรุ: ปิด"
		toggleBtn.BackgroundColor3 = Color3.fromRGB(185, 55, 55)
	end
end

toggleBtn.MouseButton1Click:Connect(function()
	updateToggleState(not isRunning)
end)

UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if not gameProcessed and input.KeyCode == CONFIG.ToggleKey then
		updateToggleState(not isRunning)
	end
end)
