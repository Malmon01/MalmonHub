local Players = game:GetService("Players")
local VirtualInputManager = game:GetService("VirtualInputManager")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local CONFIG = {
	WarpDelay = 0.5,
	ClickDelay = 0.16,
	MaxWaitPerStage = 40,
}

local isRunning = false
local farmThread = nil

local function log(msg)
	print("[GrubBot] " .. tostring(msg))
end

local function getRootPart()
	local char = player.Character or player.CharacterAdded:Wait()
	return char:WaitForChild("HumanoidRootPart")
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
		end
	end)

	pcall(function()
		VirtualInputManager:SendMouseButtonEvent(x, y, 0, true, game, 1)
		task.wait(0.04)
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
							log("กดปุ่ม: " .. txt .. " (" .. desc:GetFullName() .. ")")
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

local function solveLockbox()
	local lockGui = playerGui:FindFirstChild("LockboxGui")
	local root = lockGui and lockGui:FindFirstChild("Root")
	if not root or not root.Visible then return end

	log("เข้าด่าน 1 (LockboxGui)")
	local t0 = os.clock()
	while isRunning and root.Visible and (os.clock() - t0) < CONFIG.MaxWaitPerStage do
		if clickTextButton({ "ลุยต่อ", "ตกลง", "ออกจาก" }) then break end
		clickTextButton({ "ดันสลัก" })
		task.wait(0.22)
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
			if sz.X >= 25 and sz.X <= 200 and sz.Y >= 25 and sz.Y <= 200 then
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
	if not root or not root.Visible then return end

	log("เข้าด่าน 2 (DigHuntGui)")
	local t0 = os.clock()
	while isRunning and (os.clock() - t0) < CONFIG.MaxWaitPerStage do
		if clickTextButton({ "ตกลง", "เข้าใจแล้ว" }) then
			log("จบด่าน 2 สำเร็จ")
			return true
		end

		if root.Visible then
			clickTextButton({ "เริ่มลุย" })
			local tiles = getDigTiles()
			log("เจอปุ่มช่องขุด: " .. tostring(#tiles))
			for _, tile in ipairs(tiles) do
				if not isRunning or clickTextButton({ "ตกลง", "เข้าใจแล้ว" }) then
					return true
				end
				if tile.Parent and tile.Visible and tile.Active then
					clickGui(tile)
					task.wait(CONFIG.ClickDelay)
				end
			end
		end
		task.wait(0.2)
	end
	return false
end

local function visitSpot(spot, idx)
	if not isRunning then return end
	local hrp = getRootPart()
	local part = spot:IsA("BasePart") and spot or spot:FindFirstChildWhichIsA("BasePart", true)
	if not part then
		log("จุดที่ " .. idx .. " ไม่มี BasePart")
		return
	end

	log("วาร์ปไปจุดที่ " .. idx .. ": " .. spot.Name)
	hrp.CFrame = part.CFrame * CFrame.new(0, 2.5, -2.5)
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
	else
		log("จุดที่ " .. idx .. " ไม่มี ProximityPrompt")
	end

	task.wait(0.8)
	solveLockbox()
	task.wait(0.5)
	solveDigHunt()
end

local function mainLoop()
	log("เริ่มลูปทำงาน")
	while isRunning do
		clickTextButton({ "ลุยต่อ", "เริ่มลุย", "ตกลง", "เข้าใจแล้ว", "ออกจาก" })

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

-- สร้างปุ่มเปิด/ปิดใน PlayerGui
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
