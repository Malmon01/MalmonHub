local Players = game:GetService("Players")
local player = Players.LocalPlayer

local CONFIG = {
	WarpDelay = 0.45,
	ClickDelay = 0.14,
	MaxWaitPerStage = 45,
}

local isRunning = false
local farmThread = nil

local function getParentTarget()
	local target = nil
	pcall(function()
		if typeof(gethui) == "function" then
			target = gethui()
		end
	end)
	if not target then
		target = player:WaitForChild("PlayerGui")
	end
	return target
end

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

	local ok = pcall(function()
		local vim = game:GetService("VirtualInputManager")
		vim:SendMouseButtonEvent(x, y, 0, true, game, 1)
		task.wait(0.04)
		vim:SendMouseButtonEvent(x, y, 0, false, game, 1)
	end)

	if not ok and typeof(mouse1click) == "function" then
		pcall(function()
			mousemoveabs(x, y)
			task.wait(0.02)
			mouse1click()
		end)
	end
	return true
end

local function pressSpace()
	local ok = pcall(function()
		local vim = game:GetService("VirtualInputManager")
		vim:SendKeyEvent(true, Enum.KeyCode.Space, false, game)
		task.wait(0.05)
		vim:SendKeyEvent(false, Enum.KeyCode.Space, false, game)
	end)

	if not ok and typeof(keytap) == "function" then
		pcall(function() keytap(0x20) end)
	end
end

local function handleRewardModal()
	local pGui = player:FindFirstChild("PlayerGui")
	local modalGui = pGui and pGui:FindFirstChild("SianModalUI")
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
	local pGui = player:FindFirstChild("PlayerGui")
	local lockGui = pGui and pGui:FindFirstChild("LockboxGui")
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
	local pGui = player:FindFirstChild("PlayerGui")
	local digGui = pGui and pGui:FindFirstChild("DigHuntGui")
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
	local pGui = player:FindFirstChild("PlayerGui")
	local digGui = pGui and pGui:FindFirstChild("DigHuntGui")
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
	if prompt and typeof(fireproximityprompt) == "function" then
		pcall(function() fireproximityprompt(prompt) end)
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

local parentTarget = getParentTarget()
local oldGui = parentTarget:FindFirstChild("AutoGrubToggleGui")
if oldGui then oldGui:Destroy() end

local screenGui = Instance.new("ScreenGui")
screenGui.Name = "AutoGrubToggleGui"
screenGui.ResetOnSpawn = false
screenGui.DisplayOrder = 9999
screenGui.Parent = parentTarget

local panel = Instance.new("Frame")
panel.Size = UDim2.fromOffset(180, 48)
panel.Position = UDim2.new(0.5, -90, 0.1, 0)
panel.BackgroundColor3 = Color3.fromRGB(24, 24, 28)
panel.BorderSizePixel = 0
panel.Active = true
panel.Draggable = true
panel.Parent = screenGui

local toggleBtn = Instance.new("TextButton")
toggleBtn.Size = UDim2.new(1, -10, 1, -10)
toggleBtn.Position = UDim2.fromOffset(5, 5)
toggleBtn.BackgroundColor3 = Color3.fromRGB(200, 50, 50)
toggleBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
toggleBtn.Font = Enum.Font.GothamBold
toggleBtn.TextSize = 14
toggleBtn.Text = "ออโต้กรุ: ปิด"
toggleBtn.Parent = panel

local function updateToggleState(state)
	isRunning = state
	if isRunning then
		toggleBtn.Text = "ออโต้กรุ: เปิด"
		toggleBtn.BackgroundColor3 = Color3.fromRGB(40, 170, 90)
		if not farmThread or coroutine.status(farmThread) == "dead" then
			farmThread = task.spawn(farmLoop)
		end
	else
		toggleBtn.Text = "ออโต้กรุ: ปิด"
		toggleBtn.BackgroundColor3 = Color3.fromRGB(200, 50, 50)
	end
end

toggleBtn.MouseButton1Click:Connect(function()
	updateToggleState(not isRunning)
end)
