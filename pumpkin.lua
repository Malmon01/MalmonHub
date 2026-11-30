local Players = game:GetService("Players")
local VirtualInputManager = game:GetService("VirtualInputManager")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local CONFIG = {
	WarpDelay = 0.5,
	ClickDelay = 0.14,
	MaxWaitPerStage = 45,
}

local isRunning = false
local farmThread = nil
local dumpedDigGui = false

local function log(msg)
	print("[GrubBot] " .. tostring(msg))
end

local function getRootPart()
	local char = player.Character or player.CharacterAdded:Wait()
	return char:WaitForChild("HumanoidRootPart")
end

local function getSpotCFrame(spot)
	local okPivot, cfPivot = pcall(function()
		if typeof(spot.GetPivot) == "function" then
			return spot:GetPivot()
		end
	end)
	if okPivot and typeof(cfPivot) == "CFrame" then
		return cfPivot
	end

	local part = spot:IsA("BasePart") and spot or spot:FindFirstChildWhichIsA("BasePart", true)
	if part then
		return part.CFrame
	end

	local okPos, pos = pcall(function()
		return spot.Position or spot.WorldPosition
	end)
	if okPos and typeof(pos) == "Vector3" then
		return CFrame.new(pos)
	end

	return nil
end

local function clickGui(guiObj)
	if not guiObj or not guiObj:IsA("GuiObject") or not guiObj.Visible then return false end
	local pos = guiObj.AbsolutePosition
	local size = guiObj.AbsoluteSize
	if size.X <= 0 or size.Y <= 0 then return false end

	local x = pos.X + (size.X * 0.5)
	local y = pos.Y + (size.Y * 0.5)

	pcall(function()
		if typeof(firesignal) == "function" and (guiObj:IsA("TextButton") or guiObj:IsA("ImageButton")) then
			firesignal(guiObj.MouseButton1Click)
			firesignal(guiObj.Activated)
		end
	end)

	pcall(function()
		VirtualInputManager:SendMouseButtonEvent(x, y, 0, true, game, 1)
		task.wait(0.03)
		VirtualInputManager:SendMouseButtonEvent(x, y, 0, false, game, 1)
	end)
	return true
end

local function clickTextButton(keywords)
	for _, gui in ipairs(playerGui:GetChildren()) do
		if gui:IsA("ScreenGui") and gui.Enabled and gui.Name ~= "GrubBotGui" then
			for _, desc in ipairs(gui:GetDescendants()) do
				if desc:IsA("GuiButton") and desc.Visible then
					local txt = (desc:IsA("TextButton") and desc.Text) or ""
					if txt == "" then
						local lbl = desc:FindFirstChildWhichIsA("TextLabel", true)
						if lbl then txt = lbl.Text end
					end
					for _, kw in ipairs(keywords) do
						if txt:find(kw, 1, true) then
							log("กดปุ่ม: " .. txt)
							clickGui(desc)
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

local function dumpDigHuntStructure(digGui)
	if dumpedDigGui or not digGui then return end
	dumpedDigGui = true
	log("=== โครงสร้าง DigHuntGui ===")
	local count = 0
	for _, obj in ipairs(digGui:GetDescendants()) do
		if obj:IsA("GuiObject") then
			count += 1
			if count <= 60 then
				local sz = obj.AbsoluteSize
				log(string.format("[%s] %s | Vis=%s | Size=%.0fx%.0f",
					obj.ClassName, obj.Name, tostring(obj.Visible), sz.X, sz.Y))
			end
		end
	end
	log("=== รวม GuiObject ทั้งหมดใน DigHuntGui: " .. tostring(count) .. " ===")
end

local function solveLockbox()
	local lockGui = playerGui:FindFirstChild("LockboxGui")
	local root = lockGui and lockGui:FindFirstChild("Root")
	if not root or not root.Visible then return end

	log("เข้าด่าน 1 (LockboxGui)")
	local t0 = os.clock()
	while isRunning and root.Visible and (os.clock() - t0) < CONFIG.MaxWaitPerStage do
		clickTextButton({ "เข้าใจแล้ว" })
		if clickTextButton({ "ลุยต่อ", "ตกลง", "ออกจาก" }) then break end
		clickTextButton({ "ดันสลัก" })
		task.wait(0.22)
	end
end

local function getDigTiles()
	local digGui = playerGui:FindFirstChild("DigHuntGui")
	if not digGui then return {} end

	dumpDigHuntStructure(digGui)

	local candidates = {}
	local sizeBuckets = {}

	for _, obj in ipairs(digGui:GetDescendants()) do
		if obj:IsA("GuiObject") and obj.Visible then
			local sz = obj.AbsoluteSize
			if sz.X >= 10 and sz.Y >= 10 and sz.X <= 400 and sz.Y <= 400 then
				local key = string.format("%dx%d", math.floor(sz.X + 0.5), math.floor(sz.Y + 0.5))
				sizeBuckets[key] = (sizeBuckets[key] or 0) + 1
				table.insert(candidates, obj)
			end
		end
	end

	local bestKey, bestCount = nil, 0
	for k, cnt in pairs(sizeBuckets) do
		if cnt >= 15 and cnt <= 60 and cnt > bestCount then
			bestKey = k
			bestCount = cnt
		end
	end

	local tiles = {}
	if bestKey then
		for _, obj in ipairs(candidates) do
			local key = string.format("%dx%d", math.floor(obj.AbsoluteSize.X + 0.5), math.floor(obj.AbsoluteSize.Y + 0.5))
			if key == bestKey then
				table.insert(tiles, obj)
			end
		end
	else
		for _, obj in ipairs(candidates) do
			if obj:IsA("GuiButton") then
				table.insert(tiles, obj)
			end
		end
	end

	table.sort(tiles, function(a, b)
		if math.abs(a.AbsolutePosition.Y - b.AbsolutePosition.Y) > 12 then
			return a.AbsolutePosition.Y < b.AbsolutePosition.Y
		end
		return a.AbsolutePosition.X < b.AbsolutePosition.X
	end)

	return tiles
end

local function solveDigHunt()
	local digGui = playerGui:FindFirstChild("DigHuntGui")
	if not digGui then return end

	log("เข้าด่าน 2 (DigHuntGui)")
	local t0 = os.clock()
	local lastZeroLog = 0
	while isRunning and (os.clock() - t0) < CONFIG.MaxWaitPerStage do
		clickTextButton({ "เข้าใจแล้ว" })
		if clickTextButton({ "ตกลง" }) then
			log("จบด่าน 2 สำเร็จ")
			return true
		end

		clickTextButton({ "เริ่มลุย" })
		local tiles = getDigTiles()
		if #tiles > 0 then
			log("เจอช่องขุด: " .. tostring(#tiles))
			for _, tile in ipairs(tiles) do
				if not isRunning or clickTextButton({ "ตกลง", "เข้าใจแล้ว" }) then
					return true
				end
				if tile.Parent and tile.Visible then
					clickGui(tile)
					task.wait(CONFIG.ClickDelay)
				end
			end
		else
			if os.clock() - lastZeroLog >= 2 then
				lastZeroLog = os.clock()
				log("ยังไม่เจอช่องขุดใน DigHuntGui...")
			end
			task.wait(0.25)
		end
	end
	return false
end

local function visitSpot(spot, idx)
	if not isRunning then return end
	clickTextButton({ "เข้าใจแล้ว" })

	local hrp = getRootPart()
	local cf = getSpotCFrame(spot)
	if not cf then
		log("จุดที่ " .. idx .. " (" .. spot.ClassName .. ") หาตำแหน่งไม่ได้")
		return
	end

	log("วาร์ปไปจุดที่ " .. idx .. ": " .. spot.Name)
	hrp.CFrame = cf * CFrame.new(0, 2.5, -2.5)
	task.wait(CONFIG.WarpDelay)
	if not isRunning then return end

	local prompt = spot:FindFirstChildWhichIsA("ProximityPrompt", true)
	if prompt then
		log("สั่งเปิด ProximityPrompt: " .. prompt.Name)
		pcall(function()
			if typeof(fireproximityprompt) == "function" then
				fireproximityprompt(prompt)
			end
		end)
	end

	task.wait(0.8)
	solveLockbox()
	task.wait(0.5)
	solveDigHunt()
end

local function mainLoop()
	log("เริ่มลูปทำงาน")
	while isRunning do
		clickTextButton({ "เข้าใจแล้ว", "ลุยต่อ", "เริ่มลุย", "ตกลง", "ออกจาก" })

		local spots = workspace:FindFirstChild("JungleSpots")
		if not spots then
			log("ไม่พบ workspace.JungleSpots")
			task.wait(2)
		else
			local children = spots:GetChildren()
			log("จำนวน JungleSpots: " .. tostring(#children))
			for i, spot in ipairs(children) do
				if not isRunning then break end
				if spot.Parent then
					visitSpot(spot, i)
					task.wait(0.5)
				end
			end
		end
		task.wait(0.5)
	end
	log("หยุดลูปทำงาน")
end

local old = playerGui:FindFirstChild("GrubBotGui")
if old then old:Destroy() end

local sg = Instance.new("ScreenGui")
sg.Name = "GrubBotGui"
sg.ResetOnSpawn = false
sg.DisplayOrder = 999999
sg.Parent = playerGui

local panel = Instance.new("Frame")
panel.Size = UDim2.fromOffset(180, 46)
panel.Position = UDim2.new(0.5, -90, 0.06, 0)
panel.BackgroundColor3 = Color3.fromRGB(25, 25, 30)
panel.BorderSizePixel = 0
panel.Active = true
panel.Draggable = true
panel.Parent = sg

local btn = Instance.new("TextButton")
btn.Size = UDim2.new(1, -10, 1, -10)
btn.Position = UDim2.fromOffset(5, 5)
btn.BackgroundColor3 = Color3.fromRGB(200, 55, 55)
btn.TextColor3 = Color3.new(1, 1, 1)
btn.Font = Enum.Font.GothamBold
btn.TextSize = 14
btn.Text = "ออโต้กรุ: ปิด"
btn.Parent = panel

btn.MouseButton1Click:Connect(function()
	isRunning = not isRunning
	if isRunning then
		btn.Text = "ออโต้กรุ: เปิด"
		btn.BackgroundColor3 = Color3.fromRGB(45, 170, 90)
		if not farmThread or coroutine.status(farmThread) == "dead" then
			farmThread = task.spawn(mainLoop)
		end
	else
		btn.Text = "ออโต้กรุ: ปิด"
		btn.BackgroundColor3 = Color3.fromRGB(200, 55, 55)
	end
end)

log("พร้อมใช้งาน กดปุ่มเพื่อเปิด/ปิด")
