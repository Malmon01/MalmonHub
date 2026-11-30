local Players = game:GetService("Players")
local VirtualInputManager = game:GetService("VirtualInputManager")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local CONFIG = {
	LoopDelay = 0.04,        -- เช็กถี่พอสมควรเพื่อจับจังหวะเส้นขีดผ่านแถบเป้าหมาย
	HitCooldown = 0.45,      -- หลังกดติด 1 ครั้ง ให้รอก่อนกดรอบถัดไปกันกดเบิ้ลช่องเดิม
	CellClickDelay = 0.45,
	KeyHold = 0.04,
}

local isRunning = false
local farmThread = nil
local lastHitTime = 0

local function log(msg)
	print("[GrubBot] " .. tostring(msg))
end

local function isActuallyVisible(guiObj)
	if not guiObj or not guiObj:IsA("GuiObject") then return false end
	if guiObj.AbsoluteSize.X <= 0 or guiObj.AbsoluteSize.Y <= 0 then return false end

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

local function pressKey(keyCode, label)
	log("ส่งคีย์: " .. tostring(label))
	pcall(function()
		VirtualInputManager:SendKeyEvent(true, keyCode, false, game)
		task.wait(CONFIG.KeyHold)
		VirtualInputManager:SendKeyEvent(false, keyCode, false, game)
	end)
end

local function triggerClick(btn, label)
	if not isActuallyVisible(btn) then return false end
	log("กดปุ่ม: " .. tostring(label) .. " (" .. btn.Name .. ")")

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

local function findPryButton(gui)
	for _, d in ipairs(gui:GetDescendants()) do
		if d:IsA("GuiButton") and isActuallyVisible(d) and d:IsA("TextButton") then
			if d.Text:find("ดันสลัก", 1, true) then
				return d
			end
		end
	end
	return nil
end

-- ค้นหาคอลัมน์ช่อง 1-5 (ขนาดราว 110x250) ที่กำลังมีแถบเป้าหมายและเส้นขีด Visible อยู่ข้างใน
local function isNeedleAlignedInActiveColumn(gui)
	local columns = {}
	for _, d in ipairs(gui:GetDescendants()) do
		if d:IsA("Frame") and isActuallyVisible(d) then
			local sx, sy = d.AbsoluteSize.X, d.AbsoluteSize.Y
			if sx >= 95 and sx <= 130 and sy >= 200 and sy <= 290 then
				table.insert(columns, d)
			end
		end
	end

	-- เรียงคอลัมน์จากซ้ายไปขวา
	table.sort(columns, function(a, b)
		return a.AbsolutePosition.X < b.AbsolutePosition.X
	end)

	for _, col in ipairs(columns) do
		local colMinX = col.AbsolutePosition.X - 4
		local colMaxX = col.AbsolutePosition.X + col.AbsoluteSize.X + 4

		local targetZone = nil
		local needleBar = nil

		for _, child in ipairs(col:GetDescendants()) do
			if child:IsA("GuiObject") and isActuallyVisible(child) then
				local px = child.AbsolutePosition.X
				local sx, sy = child.AbsoluteSize.X, child.AbsoluteSize.Y
				if px >= colMinX and px <= colMaxX and sx >= 50 then
					-- เส้นขีดมักบางมาก (sy <= 12) ส่วนแถบเป้าหมายหนากว่า (sy > 12)
					if sy <= 12 then
						needleBar = child
					elseif sy > 12 and sy < 120 then
						targetZone = child
					end
				end
			end
		end

		if targetZone and needleBar then
			local nCenterY = needleBar.AbsolutePosition.Y + (needleBar.AbsoluteSize.Y * 0.5)
			local zTop = targetZone.AbsolutePosition.Y - 3
			local zBot = targetZone.AbsolutePosition.Y + targetZone.AbsoluteSize.Y + 3
			if nCenterY >= zTop and nCenterY <= zBot then
				return true, string.format("เส้น Y=%.0f ตรงแถบ [%.0f..%.0f]", nCenterY, zTop, zBot)
			end
		end
	end

	return false, nil
end

local function stepSearchMinigame()
	local gui = playerGui:FindFirstChild("SearchMinigameGui")
	if not gui or not gui.Enabled then return false end

	for _, d in ipairs(gui:GetDescendants()) do
		if d:IsA("GuiButton") and isActuallyVisible(d) then
			local txt = (d:IsA("TextButton") and d.Text) or ""
			if d.Name == "Dig" or txt:find("ขุด", 1, true) then
				triggerClick(d, "ขุด!")
				pressKey(Enum.KeyCode.F, "F")
				task.wait(0.6)
				return true
			end
		end
	end
	return false
end

local function stepDigHunt()
	local gui = playerGui:FindFirstChild("DigHuntGui")
	if not gui or not gui.Enabled then return false end

	-- 1. หน้าไขกุญแจ: รอจนเส้นขีดอยู่ตรงแถบเป้าหมายก่อนค่อยกด
	local pryBtn = findPryButton(gui)
	if pryBtn then
		if (os.clock() - lastHitTime) >= CONFIG.HitCooldown then
			local aligned, info = isNeedleAlignedInActiveColumn(gui)
			if aligned then
				lastHitTime = os.clock()
				log("ตรงจังหวะ! (" .. tostring(info) .. ")")
				triggerClick(pryBtn, "ดันสลัก!")
				pressKey(Enum.KeyCode.Space, "Space")
			end
		end
		return true
	end

	-- 2. ปุ่มดำเนินการต่อ / เริ่มขุด / ตกลง
	for _, d in ipairs(gui:GetDescendants()) do
		if d:IsA("GuiButton") and isActuallyVisible(d) then
			local txt = (d:IsA("TextButton") and d.Text) or ""
			if txt:find("เริ่มขุด", 1, true) then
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

	-- 3. กระดาน Cell1 - Cell35
	local foundCells = {}
	for _, d in ipairs(gui:GetDescendants()) do
		if d:IsA("GuiButton") and isActuallyVisible(d) then
			local num = tonumber(d.Name:match("^Cell(%d+)$"))
			if num then
				table.insert(foundCells, { idx = num, btn = d })
			end
		end
	end

	if #foundCells > 0 then
		table.sort(foundCells, function(a, b) return a.idx < b.idx end)
		local pick = foundCells[1]
		triggerClick(pick.btn, "Cell" .. tostring(pick.idx))
		task.wait(CONFIG.CellClickDelay)
		return true
	end

	return false
end

local function runLoop()
	log("เริ่มทำงาน (โหมดจับจังหวะแถบเป้าหมาย)")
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
