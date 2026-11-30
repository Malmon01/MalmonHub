local Players = game:GetService("Players")
local VirtualInputManager = game:GetService("VirtualInputManager")

local player = Players.LocalPlayer

local CONFIG = {
	WarpDelay = 0.45,
	ClickDelay = 0.16,
	MaxWaitPerStage = 45,
}

local isRunning = false
local farmThread = nil

local function getUiParent()
	local target = nil
	pcall(function()
		if typeof(gethui) == "function" then
			target = gethui()
		end
	end)
	return target or player:WaitForChild("PlayerGui")
end

local function getRootPart()
	local char = player.Character or player.CharacterAdded:Wait()
	return char:WaitForChild("HumanoidRootPart")
end

local function clickCenter(guiObj)
	if not guiObj or not guiObj:IsA("GuiObject") or not guiObj.Visible then return false end
	local pos = guiObj.AbsolutePosition
	local size = guiObj.AbsoluteSize
	if size.X <= 0 or size.Y <= 0 then return false end

	local x = pos.X + (size.X * 0.5)
	local y = pos.Y + (size.Y * 0.5)

	local fired = false
	pcall(function()
		if typeof(firesignal) == "function" and (guiObj:IsA("TextButton") or guiObj:IsA("ImageButton")) then
			firesignal(guiObj.MouseButton1Click)
			fired = true
		end
	end)

	pcall(function()
		VirtualInputManager:SendMouseButtonEvent(x, y, 0, true, game, 1)
		task.wait(0.04)
		VirtualInputManager:SendMouseButtonEvent(x, y, 0, false, game, 1)
		fired = true
	end)

	if not fired and typeof(mouse1click) == "function" then
		pcall(function()
			mousemoveabs(x, y)
			task.wait(0.02)
			mouse1click()
		end)
	end
	return true
end

-- ค้นหาปุ่มที่มองเห็นได้ตามข้อความที่ต้องการ เช่น "ดันสลัก", "ลุยต่อ", "เริ่มลุย", "ตกลง"
local function clickButtonByText(keywords)
	local pGui = player:FindFirstChild("PlayerGui")
	if not pGui then return false end

	for _, gui in ipairs(pGui:GetChildren()) do
		if gui:IsA("ScreenGui") and gui.Enabled and gui.Name ~= "AutoGrubToggleGui" then
			for _, desc in ipairs(gui:GetDescendants()) do
				if desc:IsA("GuiButton") and desc.Visible then
					local txt = (desc:IsA("TextButton") and desc.Text) or ""
					if txt == "" then
						local lbl = desc:FindFirstChildWhichIsA("TextLabel", true)
						if lbl then txt = lbl.Text end
					end
					for _, key in ipairs(keywords) do
						if txt:find(key, 1, true) then
							clickCenter(desc)
							task.wait(0.25)
							return true
						end
					end
				end
			end
		end
	end
	return false
end

-- ตรวจจับและกดปุ่มคั่นกลางระหว่างด่าน / ป๊อปอัปตอนได้ของ
local function handlePopups()
	local clicked = false
	if clickButtonByText({ "ลุยต่อ", "เริ่มลุย", "ตกลง" }) then
		clicked = true
	end
	return clicked
end

-- ด่าน 1: ไขกุญแจ (กด "ดันสลัก!")
local function solveLockbox()
	local pGui = player:FindFirstChild("PlayerGui")
	local lockGui = pGui and pGui:FindFirstChild("LockboxGui")
	local root = lockGui and lockGui:FindFirstChild("Root")
	if not root then return end

	local startTime = os.clock()
	while isRunning and root.Visible and (os.clock() - startTime) < CONFIG.MaxWaitPerStage do
		if clickButtonByText({ "ลุยต่อ" }) then break end
		clickButtonByText({ "ดันสลัก" })
		task.wait(0.22)
	end
end

-- ดึงช่อง 5x7 จาก DigHuntGui
local function getGridTiles()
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

-- ด่าน 2: ขุดหาพระในตาราง 5x7 จนได้ของ
local function solveDigHunt()
	local pGui = player:FindFirstChild("PlayerGui")
	local digGui = pGui and pGui:FindFirstChild("DigHuntGui")
	local root = digGui and digGui:FindFirstChild("Root")
	if not root then return end

	local startTime = os.clock()
	while isRunning and (os.clock() - startTime) < CONFIG.MaxWaitPerStage do
		if clickButtonByText({ "ตกลง" }) then
			return true
		end

		if root.Visible then
			clickButtonByText({ "เริ่มลุย" })
			local tiles = getGridTiles()
			for _, tile in ipairs(tiles) do
				if not isRunning or clickButtonByText({ "ตกลง" }) then
					return true
				end
				if tile.Parent and tile.Visible and tile.Active then
					clickCenter(tile)
					task.wait(CONFIG.ClickDelay)
				end
			end
		end
		task.wait(0.15)
	end
	return false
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
		handlePopups()
		local spotsFolder = workspace:FindFirstChild("JungleSpots")
		if spotsFolder then
			for _, spot in ipairs(spotsFolder:GetChildren()) do
				if not isRunning then break end
				if spot.Parent then
					farmSpot(spot)
					task.wait(0.5)
				end
			end
		end
		task.wait(0.4)
	end
end

-- [[ สร้างปุ่มเปิด/ปิด ]]
local uiParent = getUiParent()
local oldGui = uiParent:FindFirstChild("AutoGrubToggleGui")
if oldGui then oldGui:Destroy() end

local screenGui = Instance.new("ScreenGui")
screenGui.Name = "AutoGrubToggleGui"
screenGui.ResetOnSpawn = false
screenGui.DisplayOrder = 9999
screenGui.Parent = uiParent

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

local function setState(state)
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
	setState(not isRunning)
end)
