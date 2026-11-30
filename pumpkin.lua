local Players = game:GetService("Players")
local VirtualInputManager = game:GetService("VirtualInputManager")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local CONFIG = {
	LoopDelay = 0.02,
	HitCooldown = 0.55,
	ZonePadding = 7,
	CellClickDelay = 1.25,
	MaxClicksPerBoard = 7, -- จำกัดจำนวนครั้งที่จิ้มต่อ 1 กระดาน (ตรงกับแรงขุด 7/7)
	KeyHold = 0.035,
}

local isRunning = false
local farmThread = nil
local lastHitTime = 0
local triedInBoard = {}
local boardClickCount = 0
-- จุดสำรวจแบบตัดโซน (กลางกระดาน -> ซ้าย/ขวา -> บน/ล่าง)
local smartOrder = { 18, 16, 20, 10, 12, 24, 26, 4, 32 }
local smartPointer = 1

local function log(msg)
	print("[GrubBot] " .. tostring(msg))
end

local function isActuallyVisible(guiObj)
	if not guiObj or not guiObj:IsA("GuiObject") then return false end
	if guiObj.AbsoluteSize.X <= 4 or guiObj.AbsoluteSize.Y <= 4 then return false end

	local pos = guiObj.AbsolutePosition
	local sz = guiObj.AbsoluteSize
	if pos.X + sz.X < 0 or pos.X > 1600 or pos.Y + sz.Y < 0 or pos.Y > 1000 then
		return false
	end

	local curr = guiObj
	while curr and curr ~= playerGui do
		if curr:IsA("GuiObject") and not curr.Visible then
			return false
		elseif curr:IsA("ScreenGui") and not curr.Enabled then
			return false
		end
		curr = curr.Parent
	end
	return true
end

local function triggerPryAction(btn)
	log("กดปุ่ม: ดันสลัก! + Space")
	pcall(function()
		VirtualInputManager:SendKeyEvent(true, Enum.KeyCode.Space, false, game)
		task.wait(CONFIG.KeyHold)
		VirtualInputManager:SendKeyEvent(false, Enum.KeyCode.Space, false, game)
	end)

	if btn and isActuallyVisible(btn) then
		local cx = btn.AbsolutePosition.X + (btn.AbsoluteSize.X * 0.5)
		local cy = btn.AbsolutePosition.Y + (btn.AbsoluteSize.Y * 0.5)
		pcall(function()
			if typeof(firesignal) == "function" then
				firesignal(btn.Activated)
			end
		end)
		pcall(function()
			VirtualInputManager:SendMouseButtonEvent(cx, cy, 0, true, game, 1)
			task.wait(0.02)
			VirtualInputManager:SendMouseButtonEvent(cx, cy, 0, false, game, 1)
		end)
	end
end

local function triggerClick(btn, label)
	if not isActuallyVisible(btn) then return false end
	log("กดปุ่ม: " .. tostring(label))

	local cx = btn.AbsolutePosition.X + (btn.AbsoluteSize.X * 0.5)
	local cy = btn.AbsolutePosition.Y + (btn.AbsoluteSize.Y * 0.5)

	pcall(function()
		if typeof(firesignal) == "function" then
			firesignal(btn.MouseButton1Click)
			firesignal(btn.Activated)
		end
	end)

	pcall(function()
		VirtualInputManager:SendMouseButtonEvent(cx, cy, 0, true, game, 1)
		task.wait(0.03)
		VirtualInputManager:SendMouseButtonEvent(cx, cy, 0, false, game, 1)
	end)

	return true
end

local function findActivePryButton(digGui)
	for _, d in ipairs(digGui:GetDescendants()) do
		if d:IsA("TextButton") and d.Text:find("ดันสลัก", 1, true) and isActuallyVisible(d) then
			return d
		end
	end
	return nil
end

local function checkAlignmentSameColumn(digGui)
	local thins = {}
	local zones = {}

	for _, d in ipairs(digGui:GetDescendants()) do
		if d:IsA("GuiObject") and not d:IsA("TextLabel") and not d:IsA("TextButton") and isActuallyVisible(d) then
			local px, py = d.AbsolutePosition.X, d.AbsolutePosition.Y
			local sx, sy = d.AbsoluteSize.X, d.AbsoluteSize.Y
			if px >= 300 and px <= 960 and py >= 180 and py <= 460 and sx >= 50 and sx <= 200 then
				local item = { x = px, y = py, w = sx, h = sy }
				if sy <= 14 then
					table.insert(thins, item)
				elseif sy > 14 and sy <= 125 then
					table.insert(zones, item)
				end
			end
		end
	end

	for _, t in ipairs(thins) do
		local tCenterX = t.x + (t.w * 0.5)
		local tCenterY = t.y + (t.h * 0.5)
		for _, z in ipairs(zones) do
			local zCenterX = z.x + (z.w * 0.5)
			if math.abs(tCenterX - zCenterX) <= 30 then
				local topY = z.y - CONFIG.ZonePadding
				local botY = z.y + z.h + CONFIG.ZonePadding
				if tCenterY >= topY and tCenterY <= botY then
					return true, string.format("X=%.0f ขีดY=%.0f ตรงโซน [%.0f..%.0f]", tCenterX, tCenterY, topY, botY)
				end
			end
		end
	end

	return false, nil
end

local function pickSmartCell(cells)
	if boardClickCount >= CONFIG.MaxClicksPerBoard then
		return nil, nil
	end

	for offset = 0, #smartOrder - 1 do
		local posIdx = ((smartPointer - 1 + offset) % #smartOrder) + 1
		local cellNum = smartOrder[posIdx]
		if not triedInBoard[cellNum] and cells[cellNum] then
			smartPointer = (posIdx % #smartOrder) + 1
			return cellNum, cells[cellNum]
		end
	end

	for idx = 1, 35 do
		if not triedInBoard[idx] and cells[idx] then
			return idx, cells[idx]
		end
	end

	return nil, nil
end

local function stepSearchMinigame()
	local gui = playerGui:FindFirstChild("SearchMinigameGui")
	if not gui or not gui.Enabled then return false end

	for _, d in ipairs(gui:GetDescendants()) do
		if d:IsA("GuiButton") and isActuallyVisible(d) then
			local txt = (d:IsA("TextButton") and d.Text) or ""
			if d.Name == "Dig" or txt:find("ขุด", 1, true) then
				triggerClick(d, "ขุด!")
				task.wait(0.6)
				return true
			end
		end
	end
	return false
end

local function stepDigHunt()
	local gui = playerGui:FindFirstChild("DigHuntGui")
	if not gui or not gui.Enabled then
		triedInBoard = {}
		boardClickCount = 0
		smartPointer = 1
		return false
	end

	local pryBtn = findActivePryButton(gui)
	if pryBtn then
		if (os.clock() - lastHitTime) >= CONFIG.HitCooldown then
			local hit, detail = checkAlignmentSameColumn(gui)
			if hit then
				lastHitTime = os.clock()
				log("ตรงโซน! " .. tostring(detail))
				triggerPryAction(pryBtn)
			end
		end
		return true
	end

	for _, d in ipairs(gui:GetDescendants()) do
		if d:IsA("GuiButton") and isActuallyVisible(d) then
			local txt = (d:IsA("TextButton") and d.Text) or ""
			if txt:find("เริ่มขุด", 1, true) then
				triedInBoard = {}
				boardClickCount = 0
				smartPointer = 1
				triggerClick(d, "เริ่มขุด")
				task.wait(0.6)
				return true
			elseif txt:find("ขุดต่อ", 1, true) then
				triedInBoard = {}
				boardClickCount = 0
				smartPointer = 1
				triggerClick(d, "ขุดต่อ!")
				task.wait(0.6)
				return true
			elseif txt:find("ตกลง", 1, true) or txt:find("เข้าใจแล้ว", 1, true) then
				triggerClick(d, txt)
				task.wait(0.6)
				return true
			end
		end
	end

	local cells = {}
	local count = 0
	for _, d in ipairs(gui:GetDescendants()) do
		if d:IsA("GuiButton") and isActuallyVisible(d) then
			local num = tonumber(d.Name:match("^Cell(%d+)$"))
			if num then
				cells[num] = d
				count += 1
			end
		end
	end

	if count > 0 then
		local idx, btn = pickSmartCell(cells)
		if btn then
			triedInBoard[idx] = true
			boardClickCount += 1
			log(string.format("จิ้ม Cell%d (%d/%d)", idx, boardClickCount, CONFIG.MaxClicksPerBoard))
			triggerClick(btn, "Cell" .. tostring(idx))
			task.wait(CONFIG.CellClickDelay)
			return true
		else
			task.wait(0.4)
			return true
		end
	end

	return false
end

local function runLoop()
	log("เริ่มทำงาน (จำกัดจิ้มต่อกระดาน: " .. tostring(CONFIG.MaxClicksPerBoard) .. " ครั้ง)")
	local lastIdleLog = 0
	while isRunning do
		local acted = stepDigHunt() or stepSearchMinigame()
		if not acted and (os.clock() - lastIdleLog) >= 2 then
			lastIdleLog = os.clock()
			log("รอหน้ามินิเกมที่เปิดอยู่...")
		end
		task.wait(CONFIG.LoopDelay)
	end
	log("หยุดทำงาน")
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
			farmThread = task.spawn(runLoop)
		end
	else
		btn.Text = "ออโต้กรุ: ปิด"
		btn.BackgroundColor3 = Color3.fromRGB(200, 55, 55)
	end
end)

log("พร้อมใช้งาน กดปุ่มเพื่อเปิด/ปิด")
