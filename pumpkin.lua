local Players = game:GetService("Players")
local VirtualInputManager = game:GetService("VirtualInputManager")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local CONFIG = {
	LoopDelay = 0.02,
	HitCooldown = 0.55,
	ZonePadding = 7,
	CellClickDelay = 0.55,
	KeyHold = 0.035,
}

local isRunning = false
local farmThread = nil
local lastHitTime = 0
local clickedCells = {}
local lastCellIdx = nil
local lastGuiSignature = ""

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

local function getNeighborsAtDistance(idx, minDist, maxDist)
	local r = math.floor((idx - 1) / 7) + 1
	local c = ((idx - 1) % 7) + 1
	local list = {}

	for nr = 1, 5 do
		for nc = 1, 7 do
			local dist = math.max(math.abs(nr - r), math.abs(nc - c))
			if dist >= minDist and dist <= maxDist then
				table.insert(list, (nr - 1) * 7 + nc)
			end
		end
	end
	return list
end

local function readHeatStatus(digGui)
	for _, d in ipairs(digGui:GetDescendants()) do
		if d:IsA("TextLabel") and isActuallyVisible(d) then
			local t = d.Text
			if #t > 0 and #t <= 80 and not t:find("คำใบ้ความร้อน (ห่างจากพระ)", 1, true) then
				if t:find("ร้อนจัด", 1, true) then return "HOT" end
				if t:find("อุ่น", 1, true) then return "WARM" end
				if t:find("เย็นๆ", 1, true) then return "COOL" end
				if t:find("เย็นเฉียบ", 1, true) then return "COLD" end
			end
		end
	end
	return nil
end

local function pickBoardCell(digGui, cells)
	local heat = readHeatStatus(digGui)

	if lastCellIdx and heat == "HOT" then
		for _, nIdx in ipairs(getNeighborsAtDistance(lastCellIdx, 1, 1)) do
			if not clickedCells[nIdx] and cells[nIdx] then
				return nIdx, cells[nIdx], "ติดกัน (ร้อนจัด)"
			end
		end
	elseif lastCellIdx and heat == "WARM" then
		for _, nIdx in ipairs(getNeighborsAtDistance(lastCellIdx, 2, 2)) do
			if not clickedCells[nIdx] and cells[nIdx] then
				return nIdx, cells[nIdx], "ห่าง 2 ช่อง (อุ่น)"
			end
		end
	end

	local scout = { 18, 10, 12, 24, 26, 3, 5, 31, 33, 15, 21, 8, 14, 22, 28 }
	for _, idx in ipairs(scout) do
		if not clickedCells[idx] and cells[idx] then
			return idx, cells[idx], "สำรวจกระจาย"
		end
	end

	for idx = 1, 35 do
		if not clickedCells[idx] and cells[idx] then
			return idx, cells[idx], "ไล่ช่องที่เหลือ"
		end
	end

	return nil, nil, nil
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
		lastGuiSignature = ""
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
				-- เริ่มกระดานใหม่ ให้รีเซ็ตช่องที่เคยจิ้มของรอบก่อนหน้า
				clickedCells = {}
				lastCellIdx = nil
				triggerClick(d, "เริ่มขุด")
				task.wait(0.6)
				return true
			elseif txt:find("ขุดต่อ", 1, true) then
				triggerClick(d, "ขุดต่อ!")
				task.wait(0.6)
				return true
			elseif txt:find("เข้าใจแล้ว", 1, true) or txt:find("ตกลง", 1, true) then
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
		local sig = tostring(count)
		if sig ~= lastGuiSignature then
			lastGuiSignature = sig
			clickedCells = {}
			lastCellIdx = nil
		end

		local idx, btn, reason = pickBoardCell(gui, cells)
		if btn then
			clickedCells[idx] = true
			lastCellIdx = idx
			log(string.format("จิ้ม Cell%d (%s)", idx, tostring(reason)))
			triggerClick(btn, "Cell" .. tostring(idx))
			task.wait(CONFIG.CellClickDelay)
			return true
		end
	end

	return false
end

local function runLoop()
	log("เริ่มทำงาน")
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
