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

-- ตั้งค่าอาวุธช่อง 1 (ใส่ชื่ออาวุธหลักตรงๆ ได้เลย หรือปล่อยว่าง "" เพื่อให้จำอาวุธชิ้นแรกตอนเริ่ม)
local PREFERRED_SLOT_ONE_NAME = ""

-- คำที่บ่งบอกว่าเป็นของกิน/ของดรอป/ปืน ไม่ให้หยิบสุ่มขึ้นมาถือแทนอาวุธช่อง 1
local IGNORED_TOOL_KEYWORDS = {
	"meat", "raw", "roast", "cooked", "food", "berry", "apple",
	"wood", "log", "stone", "rock", "ore", "coin", "key",
	"gun", "pistol", "rifle", "shotgun", "ammo", "bullet"
}

-- ตั้งค่าการฟาร์ม
local ATTACK_DELAY = 0.22
local TP_COOLDOWN = 0.35
local OFFSET_STUD = 4.5
local DEFAULT_WALK_SPEED = 16

local autoFarmEnabled = false
local farmCategory = "Animals" -- "Animals" หรือ "GhostsNormal"
local selectedAnimal = "All"
local lastTpTime = 0
local lastKeyPressTime = 0
local savedSlotOneTool = nil

local defaultAnimalList = {
	"All",
	"Boar",
	"Deer",
	"Eagle",
	"Owl",
	"Peacock",
	"Rabbit",
	"Rooster",
	"Songbird"
}

local function getRootPart(character)
	return character and character:FindFirstChild("HumanoidRootPart")
end

local function clearVelocity(rootPart)
	if rootPart then
		rootPart.AssemblyLinearVelocity = Vector3.zero
		rootPart.AssemblyAngularVelocity = Vector3.zero
	end
end

local function restoreMovement()
	local character = player.Character
	if not character then return end

	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local rootPart = getRootPart(character)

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

local function warpHome()
	local rootPart = getRootPart(player.Character)
	if rootPart then
		clearVelocity(rootPart)
		rootPart.CFrame = homeCFrame + Vector3.new(0, 2.5, 0)
		task.wait(0.05)
		restoreMovement()
	end
end

-- ดึง CFrame ของ DigSite ไม่ว่าจะเป็น Model, BasePart หรือ Folder
local function getDigSiteCFrame(obj)
	if obj:IsA("BasePart") then
		return obj.CFrame + Vector3.new(0, 3, 0)
	elseif obj:IsA("Model") then
		if obj.PrimaryPart then
			return obj.PrimaryPart.CFrame + Vector3.new(0, 3, 0)
		end
		local part = obj:FindFirstChildWhichIsA("BasePart", true)
		if part then
			return part.CFrame + Vector3.new(0, 3, 0)
		end
	elseif obj:IsA("Folder") then
		local part = obj:FindFirstChildWhichIsA("BasePart", true)
		if part then
			return part.CFrame + Vector3.new(0, 3, 0)
		end
	end
	return nil
end

local function getAllDigSiteCFrames()
	local list = {}
	for _, desc in ipairs(Workspace:GetDescendants()) do
		if desc.Name == "DigSite" then
			local cf = getDigSiteCFrame(desc)
			if cf then
				list[#list + 1] = cf
			end
		end
	end
	return list
end

local function randomWarpDigSite()
	local sites = getAllDigSiteCFrames()
	if #sites == 0 then
		warn("ไม่พบจุด DigSite ใน Workspace")
		return
	end

	local chosenCFrame = sites[math.random(1, #sites)]
	local rootPart = getRootPart(player.Character)
	if rootPart then
		clearVelocity(rootPart)
		rootPart.CFrame = chosenCFrame
		task.wait(0.05)
		restoreMovement()
	end
end

local function findAnimalsFolder()
	return Workspace:FindFirstChild("Animals", true)
end

local function findGhostsNormalFolder()
	local ghostsFolder = Workspace:FindFirstChild("Ghosts", true)
	if ghostsFolder then
		return ghostsFolder:FindFirstChild("Normal")
	end
	return nil
end

local function getAvailableAnimalTypes()
	local names = {}
	local seen = {}

	for _, name in ipairs(defaultAnimalList) do
		names[#names + 1] = name
		seen[name] = true
	end

	local animalsFolder = findAnimalsFolder()
	if animalsFolder then
		for _, child in ipairs(animalsFolder:GetChildren()) do
			if not seen[child.Name] then
				seen[child.Name] = true
				names[#names + 1] = child.Name
			end
		end
	end

	return names
end

local function getValidTargetPart(item)
	if item:IsA("Model") then
		local humanoid = item:FindFirstChildOfClass("Humanoid")
		if humanoid and humanoid.Health <= 0 then
			return nil
		end
		local part = item:FindFirstChild("HumanoidRootPart")
			or item.PrimaryPart
			or item:FindFirstChildWhichIsA("BasePart", true)
		return part
	elseif item:IsA("BasePart") then
		return item
	end
	return nil
end

local function getNearestTarget()
	local myRoot = getRootPart(player.Character)
	if not myRoot then return nil, nil end

	local folder = nil
	if farmCategory == "Animals" then
		folder = findAnimalsFolder()
	elseif farmCategory == "GhostsNormal" then
		folder = findGhostsNormalFolder()
	end

	if not folder then return nil, nil end

	local nearestItem = nil
	local nearestPart = nil
	local shortestDist = math.huge

	for _, child in ipairs(folder:GetChildren()) do
		local matchesFilter = true
		if farmCategory == "Animals" and selectedAnimal ~= "All" then
			matchesFilter = (child.Name == selectedAnimal)
		end

		if matchesFilter then
			local part = getValidTargetPart(child)
			if part then
				local dist = (myRoot.Position - part.Position).Magnitude
				if dist < shortestDist then
					shortestDist = dist
					nearestItem = child
					nearestPart = part
				end
			end
		end
	end

	return nearestItem, nearestPart
end

local function isIgnoredItem(tool)
	local lowerName = string.lower(tool.Name)
	for _, kw in ipairs(IGNORED_TOOL_KEYWORDS) do
		if string.find(lowerName, kw, 1, true) then
			return true
		end
	end
	return false
end

local function getLockedSlotOneTool(character, backpack)
	if PREFERRED_SLOT_ONE_NAME ~= "" then
		if backpack then
			local exactPack = backpack:FindFirstChild(PREFERRED_SLOT_ONE_NAME)
			if exactPack and exactPack:IsA("Tool") then
				return exactPack
			end
		end
		if character then
			local exactChar = character:FindFirstChild(PREFERRED_SLOT_ONE_NAME)
			if exactChar and exactChar:IsA("Tool") then
				return exactChar
			end
		end
	end

	if savedSlotOneTool and savedSlotOneTool.Parent and (savedSlotOneTool.Parent == character or savedSlotOneTool.Parent == backpack) then
		return savedSlotOneTool
	end

	if character then
		for _, item in ipairs(character:GetChildren()) do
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
	local character = player.Character
	local backpack = player:FindFirstChild("Backpack")
	if not character then return nil end

	local targetTool = getLockedSlotOneTool(character, backpack)
	local currentTool = character:FindFirstChildOfClass("Tool")

	if currentTool and targetTool and currentTool ~= targetTool and backpack then
		currentTool.Parent = backpack
		currentTool = nil
	end

	if targetTool and targetTool.Parent ~= character then
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			pcall(function()
				humanoid:EquipTool(targetTool)
			end)
		end
		if targetTool.Parent ~= character then
			targetTool.Parent = character
		end
		currentTool = targetTool
	elseif not targetTool and not currentTool then
		local now = os.clock()
		if (now - lastKeyPressTime) >= 0.5 then
			lastKeyPressTime = now
			pcall(function()
				VirtualInputManager:SendKeyEvent(true, Enum.KeyCode.One, false, game)
				task.wait(0.02)
				VirtualInputManager:SendKeyEvent(false, Enum.KeyCode.One, false, game)
			end)
		end
		currentTool = character:FindFirstChildOfClass("Tool")
		if currentTool and not isIgnoredItem(currentTool) then
			savedSlotOneTool = currentTool
		end
	end

	return currentTool
end

local function findRemoteByName(remoteName)
	local found = ReplicatedStorage:FindFirstChild(remoteName, true)
	if found and found:IsA("RemoteEvent") then
		return found
	end

	local character = player.Character
	if character then
		local charFound = character:FindFirstChild(remoteName, true)
		if charFound and charFound:IsA("RemoteEvent") then
			return charFound
		end
	end

	return nil
end

local function swingWithSlotOne(tool, targetModel, targetPart)
	if tool and isIgnoredItem(tool) then
		return
	end

	local swingRemote = findRemoteByName("SwordSwing")
	local hitRemote = findRemoteByName("SwordHit")

	if swingRemote then
		pcall(function()
			swingRemote:FireServer(1)
		end)
	end

	if hitRemote and targetModel then
		pcall(function()
			hitRemote:FireServer(targetModel, targetPart)
		end)
	end

	if tool then
		pcall(function()
			tool:Activate()
		end)
	end
end

local function cleanupOldUIs()
	local oldNames = {
		"AutoFarmController",
		"AutoFarmController_V2",
		"AnimalFarmHub"
	}

	for _, name in ipairs(oldNames) do
		local g1 = playerGui:FindFirstChild(name)
		if g1 then
			g1:Destroy()
		end
		pcall(function()
			local g2 = CoreGui:FindFirstChild(name)
			if g2 then
				g2:Destroy()
			end
		end)
	end
end

local function createUI()
	cleanupOldUIs()

	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "AutoFarmController_V2"
	screenGui.ResetOnSpawn = false
	screenGui.Parent = playerGui

	local mainFrame = Instance.new("Frame")
	mainFrame.Name = "MainFrame"
	mainFrame.Size = UDim2.new(0, 260, 0, 284)
	mainFrame.Position = UDim2.new(0.03, 0, 0.25, 0)
	mainFrame.BackgroundColor3 = Color3.fromRGB(22, 23, 28)
	mainFrame.BorderSizePixel = 0
	mainFrame.Active = true
	mainFrame.Draggable = true
	mainFrame.Parent = screenGui

	local mainCorner = Instance.new("UICorner")
	mainCorner.CornerRadius = UDim.new(0, 8)
	mainCorner.Parent = mainFrame

	local titleLabel = Instance.new("TextLabel")
	titleLabel.Size = UDim2.new(1, -16, 0, 26)
	titleLabel.Position = UDim2.new(0, 8, 0, 4)
	titleLabel.BackgroundTransparency = 1
	titleLabel.Text = "AUTO FARM & WARP"
	titleLabel.TextColor3 = Color3.fromRGB(242, 244, 248)
	titleLabel.Font = Enum.Font.GothamBold
	titleLabel.TextSize = 14
	titleLabel.TextXAlignment = Enum.TextXAlignment.Left
	titleLabel.Parent = mainFrame

	local toggleBtn = Instance.new("TextButton")
	toggleBtn.Size = UDim2.new(1, -16, 0, 34)
	toggleBtn.Position = UDim2.new(0, 8, 0, 34)
	toggleBtn.BackgroundColor3 = Color3.fromRGB(185, 55, 55)
	toggleBtn.Text = "Auto Attack: OFF"
	toggleBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	toggleBtn.Font = Enum.Font.GothamBold
	toggleBtn.TextSize = 12
	toggleBtn.Parent = mainFrame

	local toggleCorner = Instance.new("UICorner")
	toggleCorner.CornerRadius = UDim.new(0, 6)
	toggleCorner.Parent = toggleBtn

	local categoryBtn = Instance.new("TextButton")
	categoryBtn.Size = UDim2.new(1, -16, 0, 32)
	categoryBtn.Position = UDim2.new(0, 8, 0, 74)
	categoryBtn.BackgroundColor3 = Color3.fromRGB(45, 48, 58)
	categoryBtn.Text = "Mode: Animals"
	categoryBtn.TextColor3 = Color3.fromRGB(130, 220, 255)
	categoryBtn.Font = Enum.Font.GothamBold
	categoryBtn.TextSize = 12
	categoryBtn.Parent = mainFrame

	local catCorner = Instance.new("UICorner")
	catCorner.CornerRadius = UDim.new(0, 6)
	catCorner.Parent = categoryBtn

	local animalSelectBtn = Instance.new("TextButton")
	animalSelectBtn.Size = UDim2.new(1, -16, 0, 32)
	animalSelectBtn.Position = UDim2.new(0, 8, 0, 112)
	animalSelectBtn.BackgroundColor3 = Color3.fromRGB(38, 40, 48)
	animalSelectBtn.Text = "Animal Target: " .. selectedAnimal
	animalSelectBtn.TextColor3 = Color3.fromRGB(255, 215, 105)
	animalSelectBtn.Font = Enum.Font.GothamBold
	animalSelectBtn.TextSize = 12
	animalSelectBtn.Parent = mainFrame

	local animalCorner = Instance.new("UICorner")
	animalCorner.CornerRadius = UDim.new(0, 6)
	animalCorner.Parent = animalSelectBtn

	local homeBtn = Instance.new("TextButton")
	homeBtn.Size = UDim2.new(1, -16, 0, 34)
	homeBtn.Position = UDim2.new(0, 8, 0, 150)
	homeBtn.BackgroundColor3 = Color3.fromRGB(52, 120, 246)
	homeBtn.Text = "Warp Home (Spawn Point)"
	homeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	homeBtn.Font = Enum.Font.GothamBold
	homeBtn.TextSize = 12
	homeBtn.Parent = mainFrame

	local homeCorner = Instance.new("UICorner")
	homeCorner.CornerRadius = UDim.new(0, 6)
	homeCorner.Parent = homeBtn

	local digSiteBtn = Instance.new("TextButton")
	digSiteBtn.Size = UDim2.new(1, -16, 0, 30)
	digSiteBtn.Position = UDim2.new(0, 8, 0, 190)
	digSiteBtn.BackgroundColor3 = Color3.fromRGB(145, 95, 45)
	digSiteBtn.Text = "Random Warp: DigSite"
	digSiteBtn.TextColor3 = Color3.fromRGB(255, 245, 220)
	digSiteBtn.Font = Enum.Font.GothamBold
	digSiteBtn.TextSize = 12
	digSiteBtn.Parent = mainFrame

	local digCorner = Instance.new("UICorner")
	digCorner.CornerRadius = UDim.new(0, 6)
	digCorner.Parent = digSiteBtn

	local fixWalkBtn = Instance.new("TextButton")
	fixWalkBtn.Size = UDim2.new(1, -16, 0, 28)
	fixWalkBtn.Position = UDim2.new(0, 8, 0, 226)
	fixWalkBtn.BackgroundColor3 = Color3.fromRGB(70, 76, 92)
	fixWalkBtn.Text = "Fix Walk (Unlock Move)"
	fixWalkBtn.TextColor3 = Color3.fromRGB(225, 245, 235)
	fixWalkBtn.Font = Enum.Font.GothamSemibold
	fixWalkBtn.TextSize = 11
	fixWalkBtn.Parent = mainFrame

	local fixCorner = Instance.new("UICorner")
	fixCorner.CornerRadius = UDim.new(0, 6)
	fixCorner.Parent = fixWalkBtn

	local statusLabel = Instance.new("TextLabel")
	statusLabel.Size = UDim2.new(1, -16, 0, 18)
	statusLabel.Position = UDim2.new(0, 8, 0, 260)
	statusLabel.BackgroundTransparency = 1
	statusLabel.Text = "DigSite Random TP + Slot 1 Attack"
	statusLabel.TextColor3 = Color3.fromRGB(155, 160, 172)
	statusLabel.Font = Enum.Font.Gotham
	statusLabel.TextSize = 10
	statusLabel.TextXAlignment = Enum.TextXAlignment.Left
	statusLabel.Parent = mainFrame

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

	categoryBtn.MouseButton1Click:Connect(function()
		if farmCategory == "Animals" then
			farmCategory = "GhostsNormal"
			categoryBtn.Text = "Mode: Ghosts (Normal)"
			categoryBtn.TextColor3 = Color3.fromRGB(225, 145, 255)
			animalSelectBtn.Text = "Animal Target: (Ghosts Normal)"
		else
			farmCategory = "Animals"
			categoryBtn.Text = "Mode: Animals"
			categoryBtn.TextColor3 = Color3.fromRGB(130, 220, 255)
			animalSelectBtn.Text = "Animal Target: " .. selectedAnimal
		end
	end)

	local animalChoices = getAvailableAnimalTypes()
	local currentIndex = 1

	animalSelectBtn.MouseButton1Click:Connect(function()
		if farmCategory ~= "Animals" then return end
		animalChoices = getAvailableAnimalTypes()
		currentIndex = (currentIndex % #animalChoices) + 1
		selectedAnimal = animalChoices[currentIndex]
		animalSelectBtn.Text = "Animal Target: " .. selectedAnimal
	end)

	homeBtn.MouseButton1Click:Connect(function()
		warpHome()
	end)

	digSiteBtn.MouseButton1Click:Connect(function()
		randomWarpDigSite()
	end)

	fixWalkBtn.MouseButton1Click:Connect(function()
		restoreMovement()
	end)
end

createUI()

-- ลูป Auto ตีต่อเนื่อง
task.spawn(function()
	while true do
		if autoFarmEnabled then
			local targetModel, targetPart = getNearestTarget()
			local myRoot = getRootPart(player.Character)

			if targetModel and targetPart and myRoot then
				local tool = ensureSlotOneEquipped()

				local now = os.clock()
				local distFromTarget = (myRoot.Position - targetPart.Position).Magnitude
				if (now - lastTpTime) >= TP_COOLDOWN or distFromTarget > (OFFSET_STUD + 4) then
					lastTpTime = now
					local behindPos = targetPart.Position - (targetPart.CFrame.LookVector * OFFSET_STUD) + Vector3.new(0, 1, 0)
					clearVelocity(myRoot)
					myRoot.CFrame = CFrame.lookAt(behindPos, targetPart.Position)
				end

				swingWithSlotOne(tool, targetModel, targetPart)
			end
		end
		task.wait(ATTACK_DELAY)
	end
end)
