local Players = game:GetService("Players")
local VirtualInputManager = game:GetService("VirtualInputManager")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local CONFIG = {
	WarpDelay = 0.45,
	ClickDelay = 0.14,
	MaxWaitPerStage = 45,
}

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

-- เช็กและกดปุ่ม "ตกลง" ใน SianModalUI เมื่อได้ของ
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

-- มินิเกมขั้นที่ 1: LockboxGui
local function solveLockbox()
	local lockGui = playerGui:FindFirstChild("LockboxGui")
	local root = lockGui and lockGui:FindFirstChild("Root")
	if not root then return end

	local startTime = os.clock()
	while root.Visible and (os.clock() - startTime) < CONFIG.MaxWaitPerStage do
		if handleRewardModal() then break end

		-- ค้นหาแถบโซนและขีดที่กำลังเคลื่อนที่ภายใน LockboxGui.Root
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
			local mCenter = markerObj.AbsolutePosition.X + (markerObj.AbsoluteSize.X * 0.5)
			local zLeft = zoneObj.AbsolutePosition.X
			local zRight = zLeft + zoneObj.AbsoluteSize.X

			-- รองรับทั้งแนวนอนและแนวตั้ง
			local mCenterY = markerObj.AbsolutePosition.Y + (markerObj.AbsoluteSize.Y * 0.5)
			local zTop = zoneObj.AbsolutePosition.Y
			local zBot = zTop + zoneObj.AbsoluteSize.Y

			if (mCenter >= zLeft and mCenter <= zRight) or (mCenterY >= zTop and mCenterY <= zBot) then
				pressSpace()
				task.wait(0.25)
			end
		end
		task.wait(0.02)
	end
end

-- ดึงรายการช่องดิน (35 ช่อง) จาก DigHuntGui
local function getDigTiles()
	local digGui = playerGui:FindFirstChild("DigHuntGui")
	local root = digGui and digGui:FindFirstChild("Root")
	if not root or not root.Visible then return {} end

	local tiles = {}
	for _, obj in ipairs(root:GetDescendants()) do
		if (obj:IsA("TextButton") or obj:IsA("ImageButton")) and obj.Visible and obj.Active then
			-- กรองเอาเฉพาะปุ่มขนาดใกล้เคียงช่องตาราง (ไม่เอาปุ่มปิด X หรือปุ่มปักธง)
			local sz = obj.AbsoluteSize
			if sz.X >= 35 and sz.X <= 160 and sz.Y >= 35 and sz.Y <= 160 then
				table.insert(tiles, obj)
			end
		end
	end

	-- เรียงจากบนลงล่าง ซ้ายไปขวา
	table.sort(tiles, function(a, b)
		if math.abs(a.AbsolutePosition.Y - b.AbsolutePosition.Y) > 10 then
			return a.AbsolutePosition.Y < b.AbsolutePosition.Y
		end
		return a.AbsolutePosition.X < b.AbsolutePosition.X
	end)
	return tiles
end

-- มินิเกมขั้นที่ 2: DigHuntGui ไล่จิ้มจนได้ของ
local function solveDigHunt()
	local digGui = playerGui:FindFirstChild("DigHuntGui")
	local root = digGui and digGui:FindFirstChild("Root")
	if not root then return end

	local startTime = os.clock()
	while root.Visible and (os.clock() - startTime) < CONFIG.MaxWaitPerStage do
		if handleRewardModal() then
			return true
		end

		local tiles = getDigTiles()
		for _, tile in ipairs(tiles) do
			if not root.Visible or handleRewardModal() then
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

-- วาร์ปไปจุดขุดและเล่นมินิเกมจนได้ของ
local function farmSpot(spot)
	local hrp = getRootPart()
	local targetPart = spot:IsA("BasePart") and spot or spot:FindFirstChildWhichIsA("BasePart", true)
	if not targetPart then return end

	hrp.CFrame = targetPart.CFrame * CFrame.new(0, 3, -3)
	task.wait(CONFIG.WarpDelay)

	local prompt = spot:FindFirstChildWhichIsA("ProximityPrompt", true)
	if prompt then
		fireproximityprompt(prompt)
	end

	task.wait(0.6)
	solveLockbox()
	task.wait(0.4)
	solveDigHunt()
end

local function startAutoFarm()
	local spotsFolder = workspace:FindFirstChild("JungleSpots")
	if not spotsFolder then
		warn("ไม่พบ Workspace.JungleSpots")
		return
	end

	for _, spot in ipairs(spotsFolder:GetChildren()) do
		if spot.Parent then
			farmSpot(spot)
			task.wait(0.5)
		end
	end
end

-- startAutoFarm() -- เรียกใช้งานเมื่อพร้อมทดสอบ
