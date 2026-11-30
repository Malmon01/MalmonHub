local Players = game:GetService("Players")
local VirtualInputManager = game:GetService("VirtualInputManager")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local CONFIG = {
	LoopDelay = 0.03,
	HitCooldown = 0.45,
	CellClickDelay = 0.45,
	KeyHold = 0.04,
}

local isRunning = false
local farmThread = nil
local lastHitTime = 0
local lastDebugLog = 0

local function log(msg)
	print("[GrubBot] " .. tostring(msg))
end

local function isActuallyVisible(guiObj)
	if not guiObj or not guiObj:IsA("GuiObject") then return false end
	if guiObj.AbsoluteSize.X <= 4 or guiObj.AbsoluteSize.Y <= 4 then return false end

	-- กรองออบเจกต์ที่หลุดออกนอกจอ (1280x720)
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

-- เช็กเฉพาะว่าหน้าไขกุญแจกำลังเปิดอยู่จริงหรือไม่ (ดูจากปุ่ม ดันสลัก! ที่มองเห็นบนจอ)
local function findActivePryButton(digGui)
	for _, d in ipairs(digGui:GetDescendants()) do
		if d:IsA("TextButton") and d.Text:find("ดันสลัก", 1, true) and isActuallyVisible(d) then
			return d
		end
	end
	return nil
end

-- ค้นหาแถบสีขาว (เส้นขีดบาง) และโซนเป้าหมาย (แถบหนาในกรอบเกม)
local function checkAlignment(digGui)
	local candidates = {}
	for _, d in ipairs(digGui:GetDescendants()) do
		if d:IsA("GuiObject") and not d:IsA("TextLabel") and not d:IsA("TextButton") and isActuallyVisible(d) then
			local px, py = d.AbsolutePosition.X, d.AbsolutePosition.Y
			local sx, sy = d.AbsoluteSize.X, d.AbsoluteSize.Y
			-- อยู่บริเวณกึ่งกลางจอโซนมินิเกมไขกุญแจ
			if px >= 300 and px <= 950 and py >= 180 and py <= 460 and sx >= 50 and sx <= 200 then
				table.insert(candidates, { obj = d, x = px, y = py, w = sx, h = sy })
			end
		end
	end

	local thinBar = nil
	local zoneBar = nil

	for _, c in ipairs(candidates) do
		if c.h <= 14 then
			-- ถ้ามีเส้นบางหลายอัน ให้เลือกอันที่เปลี่ยนตำแหน่งแกน Y (เส้นขีดวิ่ง)
			if not thinBar or c.h < thinBar.h then
				thinBar = c
			end
		elseif c.h > 14 and c.h <= 140 then
			if not zoneBar or c.h < zoneBar.h then
				zoneBar = c
			end
		end
	end

	if os.clock() - lastDebugLog >= 0.6 then
		lastDebugLog = os.clock()
		local tInfo = thinBar and string.format("ขีด(%.0f,%.0f %.0fx%.0f)", thinBar.x, thinBar.y, thinBar.w, thinBar.h) or "ขีด=nil"
		local zInfo = zoneBar and string.format("โซน(%.0f,%.0f %.0fx%.0f)", zoneBar.x, zoneBar.y, zoneBar.w, zoneBar.h) or "โซน=nil"
		log(tInfo .. " | " .. zInfo)
	end

	if thinBar and zoneBar then
		local barCenterY = thinBar.y + (thinBar.h * 0.5)
		local topY = zoneBar.y - 4
		local botY = zoneBar.y + zoneBar.h + 4
		if barCenterY >= topY and barCenterY <= botY then
			return true, string.format("ขีดY=%.0f อยู่ในโซน [%.0f..%.0f]", barCenterY, topY, botY)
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

	local pryBtn = findActivePryButton(gui)
	if pryBtn then
		if (os.clock() - lastHitTime) >= CONFIG.HitCooldown then
			local hit, detail = checkAlignment(gui)
			if hit then
				lastHitTime = os.clock()
				log("ตรงโซน! " .. tostring(detail))
				triggerClick(pryBtn, "ดันสลัก!")
				pressKey(Enum.KeyCode.Space, "Space")
			end
		end
		return true
	end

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
