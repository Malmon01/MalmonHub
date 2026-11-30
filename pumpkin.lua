local Players = game:GetService("Players")
local VirtualInputManager = game:GetService("VirtualInputManager")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local CONFIG = {
	ClickDelay = 0.22,
	KeyHold = 0.04,
	AutoDigAfterLock = true, -- true = กด "ขุดต่อ! (ลุ้นพระดี)" / false = กด "เก็บของ กลับบ้าน"
}

local isRunning = false
local farmThread = nil

local function log(msg)
	print("[GrubBot] " .. tostring(msg))
end

local function pressKey(keyCode)
	pcall(function()
		VirtualInputManager:SendKeyEvent(true, keyCode, false, game)
		task.wait(CONFIG.KeyHold)
		VirtualInputManager:SendKeyEvent(false, keyCode, false, game)
	end)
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

local function getCellIndex(cellName)
	local num = tonumber(cellName:match("^Cell(%d+)$"))
	return num
end

local function getNeighbors(idx, radius)
	-- กระดาน 7 คอลัมน์ x 5 แถว (1..35)
	local r = math.floor((idx - 1) / 7) + 1
	local c = ((idx - 1) % 7) + 1
	local list = {}

	for nr = 1, 5 do
		for nc = 1, 7 do
			local dist = math.max(math.abs(nr - r), math.abs(nc - c))
			if dist > 0 and dist <= radius then
				local nIdx = (nr - 1) * 7 + nc
				table.insert(list, nIdx)
			end
		end
	end
	return list
end

local function readHeatHint(digGui)
	local bestText = ""
	for _, d in ipairs(digGui:GetDescendants()) do
		if d:IsA("TextLabel") and d.Visible then
			local t = d.Text
			-- ข้ามส่วนคำอธิบายกติกาที่ยาวๆ โดยดูข้อความสั้นหรือข้อความสถานะล่าสุด
			if #t > 0 and #t <= 90 and not t:find("คำใบ้ความร้อน (ห่างจากพระ)", 1, true) then
				if t:find("ร้อนจัด", 1, true) or t:find("อุ่น", 1, true) or t:find("เย็นๆ", 1, true) or t:find("เย็นเฉียบ", 1, true) then
					bestText = t
				end
			end
		end
	end
	return bestText
end

local function collectCells(digGui)
	local map = {}
	for _, d in ipairs(digGui:GetDescendants()) do
		if d:IsA("GuiButton") and d.Visible then
			local idx = getCellIndex(d.Name)
			if idx then
				map[idx] = d
			end
		end
	end
	return map
end

local function pickNextCell(cells, tried)
	-- ลำดับจุดสำรวจกระจายทั่วกระดาน 7x5 ก่อน
	local scoutOrder = { 18, 10, 12, 24, 26, 3, 5, 31, 33, 15, 21, 1, 7, 29, 35 }
	for _, idx in ipairs(scoutOrder) do
		if not tried[idx] and cells[idx] and cells[idx].Visible then
			return idx, cells[idx]
		end
	end

	-- ถ้าสำรวจครบแล้ว ไล่เก็บที่เหลือตามลำดับ 1..35
	for idx = 1, 35 do
		if not tried[idx] and cells[idx] and cells[idx].Visible then
			return idx, cells[idx]
		end
	end
	return nil, nil
end

local function solveDigHuntGui()
	local digGui = playerGui:FindFirstChild("DigHuntGui")
	if not digGui or not digGui.Enabled then return false end

	local tried = {}
	local lastClickedIdx = nil

	for _, d in ipairs(digGui:GetDescendants()) do
		if d:IsA("GuiButton") and d.Visible then
			local txt = (d:IsA("TextButton") and d.Text) or ""

			-- 1. ด่านไขกุญแจ
			if txt:find("ดันสลัก", 1, true) then
				clickGui(d)
				pressKey(Enum.KeyCode.Space)
				return true
			end

			-- 2. ปุ่มเริ่มขุดหน้าวิธีเล่น
			if txt:find("เริ่มขุด", 1, true) then
				log("กด เริ่มขุด")
				clickGui(d)
				return true
			end

			-- 3. หลังเปิดกรุชั้นแรก
			if txt:find("ขุดต่อ", 1, true) and CONFIG.AutoDigAfterLock then
				log("กด ขุดต่อ! (ลุ้นพระดี)")
				clickGui(d)
				return true
			elseif txt:find("เก็บของ กลับบ้าน", 1, true) and not CONFIG.AutoDigAfterLock then
				log("กด เก็บของ กลับบ้าน")
				clickGui(d)
				return true
			end

			-- 4. ปุ่มปิด/ตกลง
			if txt == "X" or txt:find("ตกลง", 1, true) or txt:find("เข้าใจแล้ว", 1, true) then
				if not txt:find("ปักธง", 1, true) then
					clickGui(d)
					return true
				end
			end
		end
	end

	-- 5. ขุดกระดาน Cell1 - Cell35
	local cells = collectCells(digGui)
	local cellCount = 0
	for _ in pairs(cells) do cellCount += 1 end

	if cellCount > 0 then
		local hint = readHeatHint(digGui)
		local targetIdx, targetBtn = nil, nil

		if lastClickedIdx and hint:find("ร้อนจัด", 1, true) then
			for _, nIdx in ipairs(getNeighbors(lastClickedIdx, 1)) do
				if not tried[nIdx] and cells[nIdx] and cells[nIdx].Visible then
					targetIdx, targetBtn = nIdx, cells[nIdx]
					break
				end
			end
		elseif lastClickedIdx and hint:find("อุ่น", 1, true) then
			for _, nIdx in ipairs(getNeighbors(lastClickedIdx, 2)) do
				if not tried[nIdx] and cells[nIdx] and cells[nIdx].Visible then
					targetIdx, targetBtn = nIdx, cells[nIdx]
					break
				end
			end
		end

		if not targetBtn then
			targetIdx, targetBtn = pickNextCell(cells, tried)
		end

		if targetBtn then
			tried[targetIdx] = true
			lastClickedIdx = targetIdx
			log(string.format("จิ้ม Cell%d (คำใบ้: %s)", targetIdx, hint ~= "" and hint or "-"))
			clickGui(targetBtn)
			return true
		end
	end

	return false
end

local function solveSearchMinigameGui()
	local sGui = playerGui:FindFirstChild("SearchMinigameGui")
	if not sGui or not sGui.Enabled then return false end

	for _, d in ipairs(sGui:GetDescendants()) do
		if d:IsA("GuiButton") and d.Visible then
			local txt = (d:IsA("TextButton") and d.Text) or ""
			if d.Name == "Dig" or txt:find("ขุด", 1, true) then
				clickGui(d)
				pressKey(Enum.KeyCode.F)
				return true
			end
		end
	end
	return false
end

local function mainLoop()
	log("เริ่มลูปทำงาน")
	while isRunning do
		local acted = solveDigHuntGui()
		if not acted then
			acted = solveSearchMinigameGui()
		end
		task.wait(CONFIG.ClickDelay)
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
