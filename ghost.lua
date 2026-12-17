local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local VirtualInputManager = game:GetService("VirtualInputManager")
local CoreGui = game:GetService("CoreGui")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

-- พิกัดบ้าน / จุด Spawn Point
local homeCFrame = CFrame.new(
	3193.302, 169.384811, 83.7012634,
	-0.612910867, -5.48622214e-09, 0.790152073,
	-3.07335957e-09, 1, 4.55928273e-09,
	-0.790152073, 3.07335957e-09, -0.612910867
)

-- ชื่ออาวุธช่อง 1 (ถ้าไม่รู้ชื่อ กดปุ่ม "Lock Held Tool" บน UI ได้เลย)
local LOCKED_TOOL_NAME = ""

-- คำต้องห้ามกันเผลอหยิบของกิน/ของดรอป/ปืน
local IGNORED_TOOL_KEYWORDS = {
	"meat", "raw", "roast", "cooked", "food", "berry", "apple",
	"wood", "log", "stone", "rock", "ore", "coin", "key",
	"gun", "pistol", "rifle", "shotgun", "ammo", "bullet",
	"flintlock", "blunderbuss", "musket", "revolver"
}

local ATTACK_DELAY = 0.22
local TP_COOLDOWN = 0.35
local OFFSET_STUD = 4.5
local DEFAULT_WALK_SPEED = 16

local autoFarmEnabled = false
local farmCategory = "Animals" -- "Animals" หรือ "GhostsNormal"
local selectedAnimal = "All"
local lastTpTime = 0
local savedSlotOneTool = nil

local defaultAnimalList = {
	"All", "Boar", "Deer", "Eagle", "Owl",
	"Peacock", "Rabbit", "Rooster", "Songbird"
}

local function getRootPart()
	local char = player.Character
	return char and char:FindFirstChild("HumanoidRootPart")
end

local function clearVelocity(rootPart)
	if rootPart then
		rootPart.AssemblyLinearVelocity = Vector3.zero
		rootPart.AssemblyAngularVelocity = Vector3.zero
	end
end

local function restoreMovement()
	local char = player.Character
	if not char then return end

	local humanoid = char:FindFirstChildOfClass("Humanoid")
	local rootPart = char:FindFirstChild("HumanoidRootPart")

	if rootPart and rootPart.Anchored then
		rootPart.Anchored = false
	end

	if humanoid then
		humanoid.PlatformStand = false
		humanoid.Sit = false
		if humanoid.WalkSpeed <= 1 then
			humanoid.WalkSpeed = DEFAULT_WALK_SPEED
		end
		pcall(function()
			humanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
			task.wait(0.05)
			humanoid:ChangeState(Enum.HumanoidStateType.Running)
		end)
	end
end

local function warpToCFrame(cf)
	local rootPart = getRootPart()
	if not rootPart or not cf then return end
	clearVelocity(rootPart)
	rootPart.CFrame = cf
	task.wait(0.05)
	restoreMovement()
end

local function warpHome()
	warpToCFrame(homeCFrame + Vector3.new(0, 2.5, 0))
end

local function getDigSiteCFrame(obj)
	if obj:IsA("BasePart") then
		return obj.CFrame + Vector3.new(0, 3, 0)
	elseif obj:IsA("Model") then
		return obj:GetPivot() + Vector3.new(0, 3, 0)
	elseif obj:IsA("Folder") then
		local part = obj:FindFirstChildWhichIsA("BasePart", true)
		if part then
			return part.CFrame + Vector3.new(0, 3, 0)
		end
	end
	return nil
end

local function randomWarpDigSite()
	local sites = {}
	for _, desc in ipairs(Workspace:GetDescendants()) do
		if desc.Name == "DigSite" then
			local cf = getDigSiteCFrame(desc)
			if cf then
				table.insert(sites, cf)
			end
		end
	end

	if #sites == 0 then
		warn("[AutoFarm] ไม่พบ DigSite ใน Workspace")
		return
	end

	warpToCFrame(sites[math.random(1, #sites)])
end

local function findAnimalsFolder()
	return Workspace:FindFirstChild("Animals", true)
end

local function findGhostsNormalFolder()
	local ghosts = Workspace:FindFirstChild("Ghosts", true)
	return ghosts and ghosts:FindFirstChild("Normal") or nil
end

local function getAvailableAnimalTypes()
	local names, seen = {}, {}
	for _, name in ipairs(defaultAnimalList) do
		table.insert(names, name)
		seen[name] = true
	end

	local folder = findAnimalsFolder()
	if folder then
		for _, child in ipairs(folder:GetChildren()) do
			if not seen[child.Name] then
				seen[child.Name] = true
				table.insert(names, child.Name)
			end
		end
	end
	return names
end

local function getValidTargetPart(item)
	if item:IsA("Model") then
		local hum = item:FindFirstChildOfClass("Humanoid")
		if hum and hum.Health <= 0 then return nil end
		return item:FindFirstChild("HumanoidRootPart")
			or item.PrimaryPart
			or item:FindFirstChildWhichIsA("BasePart", true)
	elseif item:IsA("BasePart") then
		return item
	end
	return nil
end

local function getNearestTarget()
	local myRoot = getRootPart()
	if not myRoot then return nil, nil end

	local folder = (farmCategory == "Animals") and findAnimalsFolder() or findGhostsNormalFolder()
	if not folder then return nil, nil end

	local bestItem, bestPart = nil, nil
	local bestDist = math.huge

	for _, child in ipairs(folder:GetChildren()) do
		local ok = true
		if farmCategory == "Animals" and selectedAnimal ~= "All" then
			ok = (child.Name == selectedAnimal)
		end

		if ok then
			local part = getValidTargetPart(child)
			if part then
				local d = (myRoot.Position - part.Position).Magnitude
				if d < bestDist then
					bestDist = d
					bestItem = child
					bestPart = part
				end
			end
		end
	end
	return bestItem, bestPart
end

local function isIgnoredItem(tool)
	if LOCKED_TOOL_NAME ~= "" and tool.Name == LOCKED_TOOL_NAME then
		return false
	end
	local lower = string.lower(tool.Name)
	for _, kw in ipairs(IGNORED_TOOL_KEYWORDS) do
		if string.find(lower, kw, 1, true) then
			return true
		end
	end
	return false
end

local function getSlotOneTool(char, backpack)
	-- 1. เช็กจากชื่อที่ล็อกไว้ก่อนเสมอ (แม่นยำ 100%)
	if LOCKED_TOOL_NAME ~= "" then
		if char then
			local t = char:FindFirstChild(LOCKED_TOOL_NAME)
			if t and t:IsA("Tool") then return t end
		end
		if backpack then
			local t = backpack:FindFirstChild(LOCKED_TOOL_NAME)
			if t and t:IsA("Tool") then return t end
		end
	end

	-- 2. เช็กจาก Tool ที่จำไว้
	if savedSlotOneTool and savedSlotOneTool.Parent and (savedSlotOneTool.Parent == char or savedSlotOneTool.Parent == backpack) then
		if not isIgnoredItem(savedSlotOneTool) then
			return savedSlotOneTool
		end
	end

	-- 3. หาอาวุธชิ้นแรกที่ไม่ติดคำต้องห้าม (ไม่เอาปืน/เนื้อ/ของดรอป)
	if char then
		for _, item in ipairs(char:GetChildren()) do
			if item:IsA("Tool") and not isIgnoredItem(item) then
				savedSlotOneTool = item
				return item
			end
		end
	end

	if backpack then
		for _, item in ipairs(backpack:GetChildren()) do
			if item:IsA("Tool") and not isIgnoredItem(item) then
				savedSlotOneTool = item
				return item
			end
		end
	end

	return nil
end

local function ensureSlotOneEquipped()
	local char = player.Character
	local backpack = player:FindFirstChild("Backpack")
	if not char then return nil end

	local targetTool = getSlotOneTool(char, backpack)
	local currentTool = char:FindFirstChildOfClass("Tool")

	-- ถ้าถือของอื่นที่ไม่ใช่ Tool ที่ล็อกไว้ ให้เก็บกลับกระเป๋า
	if currentTool and targetTool and currentTool ~= targetTool and backpack then
		currentTool.Parent = backpack
		currentTool = nil
	end

	-- ถ้าเจอเป้าหมายและยังไม่ได้ถือ ให้หยิบมาถือ
	if targetTool and targetTool.Parent ~= char then
		local hum = char:FindFirstChildOfClass("Humanoid")
		if hum then
			pcall(function() hum:EquipTool(targetTool) end)
		end
		if targetTool.Parent ~= char then
			targetTool.Parent = char
		end
		currentTool = targetTool
	end

	return currentTool
end

local function findRemote(name)
	local r = ReplicatedStorage:FindFirstChild(name, true)
	if r and r:IsA("RemoteEvent") then return r end
	local char = player.Character
	if char then
		local cr = char:FindFirstChild(name, true)
		if cr and cr:IsA("RemoteEvent") then return cr end
	end
	return nil
end

local function attackTarget(tool, targetModel, targetPart)
	if tool and isIgnoredItem(tool) then return end

	local swingRemote = findRemote("SwordSwing")
	local hitRemote = findRemote("SwordHit")

	if swingRemote then
		pcall(function() swingRemote:FireServer(1) end)
	end
	if hitRemote and targetModel then
		pcall(function() hitRemote:FireServer(targetModel, targetPart) end)
	end
	if tool then
		pcall(function() tool:Activate() end)
	end
end

local function nukeOldUIs()
	local names = {
		"AutoFarmController",
		"AutoFarmController_V2",
		"AutoFarmController_V3",
		"AutoFarmController_V4",
		"AnimalFarmHub"
	}
	for _, n in ipairs(names) do
		local g1 = playerGui:FindFirstChild(n)
		if g1 then g1:Destroy() end
		pcall(function()
			local g2 = CoreGui:FindFirstChild(n)
			if g2 then g2:Destroy() end
		end)
	end
end

local function makeButton(parent, yPos, height, bgColor, textColor, text, fontSize)
	local btn = Instance.new("TextButton")
	btn.Size = UDim2.new(1, -16, 0, height)
	btn.Position = UDim2.new(0, 8, 0, yPos)
	btn.BackgroundColor3 = bgColor
	btn.TextColor3 = textColor
	btn.Text = text
	btn.Font = Enum.Font.GothamBold
	btn.TextSize = fontSize or 12
	btn.BorderSizePixel = 0
	btn.Parent = parent

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = btn
	return btn
end

local function createUI()
	nukeOldUIs()

	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "AutoFarmController_V4"
	screenGui.ResetOnSpawn = false
	screenGui.Parent = playerGui

	local frame = Instance.new("Frame")
	frame.Name = "MainFrame"
	frame.Size = UDim2.new(0, 260, 0, 320)
	frame.Position = UDim2.new(0.03, 0, 0.25, 0)
	frame.BackgroundColor3 = Color3.fromRGB(22, 23, 28)
	frame.BorderSizePixel = 0
	frame.Active = true
	frame.Draggable = true
	frame.Parent = screenGui

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = frame

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, -16, 0, 26)
	title.Position = UDim2.new(0, 8, 0, 4)
	title.BackgroundTransparency = 1
	title.Text = "AUTO FARM & WARP"
	title.TextColor3 = Color3.fromRGB(242, 244, 248)
	title.Font = Enum.Font.GothamBold
	title.TextSize = 14
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Parent = frame

	local toggleBtn = makeButton(frame, 34, 34, Color3.fromRGB(185, 55, 55), Color3.fromRGB(255, 255, 255), "Auto Attack: OFF", 12)
	local modeBtn = makeButton(frame, 74, 32, Color3.fromRGB(45, 48, 58), Color3.fromRGB(130, 220, 255), "Mode: Animals", 12)
	local targetBtn = makeButton(frame, 112, 32, Color3.fromRGB(38, 40, 48), Color3.fromRGB(255, 215, 105), "Animal Target: " .. selectedAnimal, 12)
	local lockToolBtn = makeButton(frame, 150, 30, Color3.fromRGB(120, 75, 165), Color3.fromRGB(255, 255, 255), "Lock Held Tool (Set Slot 1)", 11)
	local homeBtn = makeButton(frame, 186, 34, Color3.fromRGB(52, 120, 246), Color3.fromRGB(255, 255, 255), "Warp Home (Spawn Point)", 12)
	local digBtn = makeButton(frame, 226, 30, Color3.fromRGB(145, 95, 45), Color3.fromRGB(255, 245, 220), "Random Warp: DigSite", 12)
	local fixBtn = makeButton(frame, 262, 28, Color3.fromRGB(70, 76, 92), Color3.fromRGB(225, 245, 235), "Fix Walk (Unlock Move)", 11)

	local footer = Instance.new("TextLabel")
	footer.Size = UDim2.new(1, -16, 0, 18)
	footer.Position = UDim2.new(0, 8, 0, 294)
	footer.BackgroundTransparency = 1
	footer.Text = "Weapon: Auto Detect (Not Gun)"
	footer.TextColor3 = Color3.fromRGB(155, 160, 172)
	footer.Font = Enum.Font.Gotham
	footer.TextSize = 10
	footer.TextXAlignment = Enum.TextXAlignment.Left
	footer.Parent = frame

	toggleBtn.MouseButton1Click:Connect(function()
		autoFarmEnabled = not autoFarmEnabled
		if autoFarmEnabled then
			toggleBtn.Text = "Auto Attack: ON"
			toggleBtn.BackgroundColor3 = Color3.fromRGB(46, 160, 85)
		else
			toggleBtn.Text = "Auto Attack: OFF"
			toggleBtn.BackgroundColor3 = Color3.fromRGB(185, 55, 55)
			restoreMovement()
		end
	end)

	modeBtn.MouseButton1Click:Connect(function()
		if farmCategory == "Animals" then
			farmCategory = "GhostsNormal"
			modeBtn.Text = "Mode: Ghosts (Normal)"
			modeBtn.TextColor3 = Color3.fromRGB(225, 145, 255)
			targetBtn.Text = "Animal Target: (Ghosts Normal)"
		else
			farmCategory = "Animals"
			modeBtn.Text = "Mode: Animals"
			modeBtn.TextColor3 = Color3.fromRGB(130, 220, 255)
			targetBtn.Text = "Animal Target: " .. selectedAnimal
		end
	end)

	local choices = getAvailableAnimalTypes()
	local idx = 1
	targetBtn.MouseButton1Click:Connect(function()
		if farmCategory ~= "Animals" then return end
		choices = getAvailableAnimalTypes()
		idx = (idx % #choices) + 1
		selectedAnimal = choices[idx]
		targetBtn.Text = "Animal Target: " .. selectedAnimal
	end)

	lockToolBtn.MouseButton1Click:Connect(function()
		local char = player.Character
		local held = char and char:FindFirstChildOfClass("Tool")
		if held then
			LOCKED_TOOL_NAME = held.Name
			savedSlotOneTool = held
			footer.Text = "Locked Weapon: " .. held.Name
			lockToolBtn.Text = "Locked: " .. held.Name
			lockToolBtn.BackgroundColor3 = Color3.fromRGB(46, 160, 85)
		else
			footer.Text = "Please hold your Slot 1 weapon first!"
		end
	end)

	homeBtn.MouseButton1Click:Connect(warpHome)
	digBtn.MouseButton1Click:Connect(randomWarpDigSite)
	fixBtn.MouseButton1Click:Connect(restoreMovement)
end

createUI()

task.spawn(function()
	while true do
		if autoFarmEnabled then
			local targetModel, targetPart = getNearestTarget()
			local myRoot = getRootPart()

			if targetModel and targetPart and myRoot then
				local tool = ensureSlotOneEquipped()

				local now = os.clock()
				local dist = (myRoot.Position - targetPart.Position).Magnitude
				if (now - lastTpTime) >= TP_COOLDOWN or dist > (OFFSET_STUD + 4) then
					lastTpTime = now
					local behindPos = targetPart.Position - (targetPart.CFrame.LookVector * OFFSET_STUD) + Vector3.new(0, 1, 0)
					clearVelocity(myRoot)
					myRoot.CFrame = CFrame.lookAt(behindPos, targetPart.Position)
				end

				attackTarget(tool, targetModel, targetPart)
			end
		end
		task.wait(ATTACK_DELAY)
	end
end)
