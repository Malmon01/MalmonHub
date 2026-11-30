local Players = game:GetService("Players")
local VirtualInputManager = game:GetService("VirtualInputManager")

local player = Players.LocalPlayer

local CONFIG = {
	WarpDelay = 0.6,
	ClickDelay = 0.16,
	MaxWaitPerStage = 40,
	DebugLog = true,
}

local isRunning = false
local farmThread = nil

local function logMsg(msg)
	if CONFIG.DebugLog then
		print("[AutoGrub] " .. tostring(msg))
	end
end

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

	pcall(function()
		if typeof(firesignal) == "function" and (guiObj:IsA("TextButton") or guiObj:IsA("ImageButton")) then
			firesignal(guiObj.MouseButton1Click)
		end
	end)

	pcall(function()
		VirtualInputManager:SendMouseButtonEvent(x, y, 0, true, game, 1)
		task.wait(0.04)
		VirtualInputManager:SendMouseButtonEvent(x, y, 0, false, game, 1)
	end)
	return true
end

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
							logMsg("กดปุ่ม: " .. txt)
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

local function isMinigameOpen()
	local pGui = player:FindFirstChild("PlayerGui")
	if not pGui then return false end
	for _, name in ipairs({ "LockboxGui", "DigHuntGui" }) do
		local g = pGui:FindFirstChild(name)
		local r = g and g:FindFirstChild("Root")
		if r and r.Visible then
			return true, name
		end
	end
	return false
end

local function solveLockbox()
	local pGui = player:FindFirstChild("PlayerGui")
	local lockGui = pGui and pGui:FindFirstChild("LockboxGui")
	local root = lockGui and lockGui:FindFirstChild("Root")
	if not root or not root.Visible then return end

	logMsg("เริ่มด่าน 1: LockboxGui")
	local startTime = os.clock()
	while isRunning and root.Visible and (os.clock() - startTime) < CONFIG.MaxWaitPerStage do
		if clickButtonByText({ "ลุยต่อ", "ออกจาก", "ตกลง" }) then break end
		clickButtonByText({ "ดันสลัก" })
		task.wait(0.22)
	end
end

local function getGridTiles()
	local pGui = player:FindFirstChild("PlayerGui")
	local digGui = pGui and pGui:FindFirstChild("DigHuntGui")
	local root = digGui and digGui:FindFirstChild("Root")
	if not root or not root.Visible then return {} end

	local tiles = {}
	for _, obj in ipairs(root:GetDescendants()) do
		if (obj:IsA("TextButton") or obj:IsA("ImageButton")) and obj.Visible and obj.Active then
			local sz = obj.AbsoluteSize
			if sz.X >= 30 and sz.X <= 180 and sz.Y >= 30 and sz.Y <= 180 then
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
	if not root or not root.Visible then return end

	logMsg("เริ่มด่าน 2: DigHuntGui")
	local startTime = os.clock()
	while isRunning and (os.clock() - startTime) < CONFIG.MaxWaitPerStage do
		if clickButtonByText({ "ตกลง", "เข้าใจแล้ว" }) then
			logMsg("ได้ของ / ปิดป๊อปอัปเรียบร้อย")
			return true
		end

		if root.Visible then
			clickButtonByText({ "เริ่มลุย" })
			local tiles = getGridTiles()
			logMsg("จำนวนช่องที่เจอใน DigHuntGui: " .. tostring(#tiles))
			for _, tile in ipairs(tiles) do
				if not isRunning or clickButtonByText({ "ตกลง", "เข้าใจแล้ว" }) then
					return true
				end
				if tile.Parent and tile.Visible and tile.Active then
					clickCenter(tile)
					task.wait(CONFIG.ClickDelay)
				end
			end
		end
		task.wait(0.2)
	end
	return false
end

local function farmSpot(spot, index)
	if not isRunning then return end
	local hrp = getRootPart()
	local targetPart = spot:IsA("BasePart") and spot or spot:FindFirstChildWhichIsA("BasePart", true)
	if not targetPart then
		logMsg("จุดที่ " .. index .. " ไม่มี BasePart")
		return
	end

	logMsg("วาร์ปไปจุดที่ " .. index .. " (" .. spot.Name .. ")")
	hrp.CFrame = targetPart.CFrame * CFrame.new(0, 2.5, -2.5)
	task.wait(CONFIG.WarpDelay)
	if not isRunning then return end

	local prompt = spot:FindFirstChildWhichIsA("ProximityPrompt", true)
	if prompt then
		logMsg("สั่งเปิด ProximityPrompt: " .. prompt.Name)
		pcall(function()
			if typeof(fireproximityprompt) == "function" then
				fireproximityprompt(prompt)
			end
		end)
	else
		logMsg("จุดที่ " .. index .. " ไม่มี ProximityPrompt")
	end

	task.wait(0.8)
	solveLockbox()
	task.wait(0.5)
	solveDigHunt()
end

local function farmLoop()
	logMsg("เริ่มลูปออโต้กรุ")
	while isRunning do
		clickButtonByText({ "ลุยต่อ", "เริ่มลุย", "ตกลง", "เข้าใจแล้ว", "ออกจาก" })

		local opened, openName = isMinigameOpen()
		if opened then
			logMsg("พบมินิเกมเปิดอยู่: " .. tostring(openName))
			solveLockbox()
			solveDigHunt()
		else
			local spotsFolder = workspace:FindFirstChild("JungleSpots")
			if not spotsFolder then
				logMsg("ไม่พบ workspace.JungleSpots")
				task.wait(2)
			else
				local list = spotsFolder:GetChildren()
				logMsg("พบ JungleSpots จำนวน: " .. tostring(#list))
				for i, spot in ipairs(list) do
					if not isRunning then break end
					if spot.Parent then
						farmSpot(spot, i)
						task.wait(0.5)
					end
				end
			end
		end
		task.wait(0.5)
	end
	logMsg("หยุดลูปออโต้กรุ")
end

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
