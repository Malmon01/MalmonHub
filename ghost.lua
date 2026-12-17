local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local CoreGui = game:GetService("CoreGui")

-- อัปเดต Token ข้ามทั้ง getgenv, _G และ shared เพื่อหยุดลูปเก่าที่อาจค้างอยู่
local runToken = tostring(os.clock()) .. "_" .. tostring(math.random(1, 999999))
if getgenv then
	getgenv()._AutoFarmActiveToken = runToken
end
_G._AutoFarmActiveToken = runToken
shared._AutoFarmActiveToken = runToken

local function isCurrentRun()
	if getgenv and getgenv()._AutoFarmActiveToken ~= runToken then
		return false
	end
	if _G._AutoFarmActiveToken ~= runToken or shared._AutoFarmActiveToken ~= runToken then
		return false
	end
	return true
end

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

-- พิกัดบ้าน / จุด Spawn Point
local homeCFrame = CFrame.new(
	3193.302, 169.384811, 83.7012634,
	-0.612910867, -5.48622214e-09, 0.790152073,
	-3.07335957e-09, 1, 4.55928273e-09,
	-0.790152073, 3.07335957e-09, -0.612910867
)

-- ตั้งค่า Tween และระยะโจมตี (ปรับความเร็วให้เหมาะกับ Anti-Cheat ของเกม)
local TWEEN_SPEED = 75 -- ความเร็วในการเลื่อน (studs/วินาที)
local ATTACK_DELAY = 0.24
local MOVE_RECHECK_INTERVAL = 0.25
local OFFSET_STUD = 4.5
local DEFAULT_WALK_SPEED = 16

local autoFarmEnabled = false
local farmCategory = "Animals" -- "Animals" หรือ "GhostsNormal"
local selectedAnimal = "All"
local activeTween = nil
local lastMoveGoalTime = 0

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

local function stopActiveTween()
	if activeTween then
		pcall(function()
			activeTween:Cancel()
		end)
		activeTween = nil
	end
end

local function restoreMovement()
	stopActiveTween()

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

-- เลื่อนตัวละครไปยัง CFrame เป้าหมายด้วย TweenService แทนการวาร์ปกระโดดข้ามระยะ
local function tweenToCFrame(goalCFrame, waitUntilDone)
	local rootPart = getRootPart()
	if not rootPart or not goalCFrame then return end

	stopActiveTween()
	clearVelocity(rootPart)

	local distance = (rootPart.Position - goalCFrame.Position).Magnitude
	if distance < 1.5 then
		rootPart.CFrame = goalCFrame
		return
	end

	local duration = math.clamp(distance / math.max(TWEEN_SPEED, 10), 0.08, 12)
	local info = TweenInfo.new(duration, Enum.EasingStyle.Linear, Enum.EasingDirection.Out)
	local tween = TweenService:Create(rootPart, info, { CFrame = goalCFrame })
	activeTween = tween

	tween:Play()

	if waitUntilDone then
		local finished = false
		tween.Completed:Connect(function()
			finished = true
		end)
		while not finished and isCurrentRun() do
			clearVelocity(rootPart)
			task.wait(0.05)
		end
		activeTween = nil
		clearVelocity(rootPart)
		restoreMovement()
	end
end

local function warpHome()
	task.spawn(function()
		tweenToCFrame(homeCFrame + Vector3.new(0, 2.5, 0), true)
	end)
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

	local pick = sites[math.random(1, #sites)]
	task.spawn(function()
		tweenToCFrame(pick, true)
	end)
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

local function findRemoteByExactOrKeyword(exactName, fallbackKeyword)
	local searchRoots = { ReplicatedStorage, player.Character }
	for _, root in ipairs(searchRoots) do
		if root then
			local exact = root:FindFirstChild(exactName, true)
			if exact and exact:IsA("RemoteEvent") then
				return exact
			end
		end
	end

	if fallbackKeyword then
		local lowerKey = string.lower(fallbackKeyword)
		for _, root in ipairs(searchRoots) do
			if root then
				for _, desc in ipairs(root:GetDescendants()) do
					if desc:IsA("RemoteEvent") and string.find(string.lower(desc.Name), lowerKey, 1, true) then
						return desc
					end
				end
			end
		end
	end

	return nil
end

-- สั่งฟันตามอาวุธที่ถืออยู่โดยไม่เปลี่ยนของบนมือ
local function triggerAttack(targetModel, targetPart)
	local char = player.Character
	local heldTool = char and char:FindFirstChildOfClass("Tool")
	if heldTool then
		pcall(function()
			heldTool:Activate()
		end)
	end

	local swingRemote = findRemoteByExactOrKeyword("SwordSwing", "swing")
	local hitRemote = findRemoteByExactOrKeyword("SwordHit", "hit")

	if swingRemote then
		pcall(function() swingRemote:FireServer(1) end)
		pcall(function() swingRemote:FireServer() end)
	end

	if hitRemote and targetModel then
		pcall(function() hitRemote:FireServer(targetModel, targetPart) end)
		pcall(function() hitRemote:FireServer(targetModel) end)
	end
end

local function nukeOldUIs()
	local names = {
		"AutoFarmController",
		"AutoFarmController_V2",
		"AutoFarmController_V3",
		"AutoFarmController_V4",
		"AutoFarmController_V5",
		"AutoFarmController_V6",
		"AutoFarmController_V7",
		"AutoFarmController_V8",
		"AutoFarmController_Tween",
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
	screenGui.Name = "AutoFarmController_Tween"
	screenGui.ResetOnSpawn = false
	screenGui.Parent = playerGui

	local frame = Instance.new("Frame")
	frame.Name = "MainFrame"
	frame.Size = UDim2.new(0, 260, 0, 282)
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
	title.Text = "AUTO FARM (TWEEN)"
	title.TextColor3 = Color3.fromRGB(242, 244, 248)
	title.Font = Enum.Font.GothamBold
	title.TextSize = 14
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Parent = frame

	local toggleBtn = makeButton(frame, 34, 34, Color3.fromRGB(185, 55, 55), Color3.fromRGB(255, 255, 255), "Auto Attack: OFF", 12)
	local modeBtn = makeButton(frame, 74, 32, Color3.fromRGB(45, 48, 58), Color3.fromRGB(130, 220, 255), "Mode: Animals", 12)
	local targetBtn = makeButton(frame, 112, 32, Color3.fromRGB(38, 40, 48), Color3.fromRGB(255, 215, 105), "Animal Target: " .. selectedAnimal, 12)
	local homeBtn = makeButton(frame, 150, 34, Color3.fromRGB(52, 120, 246), Color3.fromRGB(255, 255, 255), "Tween Home (Spawn Point)", 12)
	local digBtn = makeButton(frame, 190, 30, Color3.fromRGB(145, 95, 45), Color3.fromRGB(255, 245, 220), "Random Tween: DigSite", 12)
	local fixBtn = makeButton(frame, 226, 28, Color3.fromRGB(70, 76, 92), Color3.fromRGB(225, 245, 235), "Fix Walk (Unlock Move)", 11)

	local footer = Instance.new("TextLabel")
	footer.Size = UDim2.new(1, -16, 0, 18)
	footer.Position = UDim2.new(0, 8, 0, 258)
	footer.BackgroundTransparency = 1
	footer.Text = "Tween Move + Manual Equip + Auto Swing"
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

	homeBtn.MouseButton1Click:Connect(warpHome)
	digBtn.MouseButton1Click:Connect(randomWarpDigSite)
	fixBtn.MouseButton1Click:Connect(restoreMovement)
end

createUI()

task.spawn(function()
	while isCurrentRun() do
		if autoFarmEnabled then
			local targetModel, targetPart = getNearestTarget()
			local myRoot = getRootPart()

			if targetModel and targetPart and myRoot then
				local behindPos = targetPart.Position - (targetPart.CFrame.LookVector * OFFSET_STUD) + Vector3.new(0, 1, 0)
				local goalCFrame = CFrame.lookAt(behindPos, targetPart.Position)
				local dist = (myRoot.Position - goalCFrame.Position).Magnitude

				local now = os.clock()
				if dist > (OFFSET_STUD + 2.5) and (now - lastMoveGoalTime) >= MOVE_RECHECK_INTERVAL then
					lastMoveGoalTime = now
					tweenToCFrame(goalCFrame, false)
				end

				-- ยิงโจมตีเมื่อเข้าใกล้ระยะฟัน หรือระหว่างเข้าหาเป้า
				if dist <= (OFFSET_STUD + 8) then
					clearVelocity(myRoot)
					triggerAttack(targetModel, targetPart)
				end
			else
				stopActiveTween()
			end
		else
			stopActiveTween()
		end
		task.wait(ATTACK_DELAY)
	end
end)
