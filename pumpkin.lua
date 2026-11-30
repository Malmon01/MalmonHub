local Players = game:GetService("Players")
local VirtualInputManager = game:GetService("VirtualInputManager")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local CONFIG = {
	LoopDelay = 0.25,
	LockPickDelay = 1.05, -- ปรับเพิ่ม/ลดตามความเร็วเข็ม (แนะนำ 0.9 - 1.3)
	CellClickDelay = 0.45,
	KeyHold = 0.04,
}

local isRunning = false
local farmThread = nil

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
			firesignal(btn.MouseButton1Down)
			firesignal(btn.MouseButton1Up)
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

local function scanDigHuntChildren()
	local digGui = playerGui:FindFirstChild("DigHuntGui")
	if not digGui then
		log("ไม่พบ DigHuntGui")
		return
	end
	log("=== สแกน DigHuntGui (Enabled=" .. tostring(digGui.Enabled) .. ") ===")
	for i, d in ipairs(digGui:GetDescendants()) do
		if d:IsA("GuiObject") and i <= 90 then
			local txt = ""
			if d:IsA("TextLabel") or d:IsA("TextButton") or d:IsA("TextBox") then
				txt = " Txt='" .. tostring(d.Text):gsub("\n", " ") .. "'"
			end
			log(string.format("  %s [%s] Vis=%s Pos=%.0f,%.0f Sz=%.0fx%.0f%s",
				d.Name, d.ClassName, tostring(isActuallyVisible(d)),
				d.AbsolutePosition.X, d.AbsolutePosition.Y,
				d.AbsoluteSize.X, d.AbsoluteSize.Y, txt))
		end
	end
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

	local pryBtn = findPryButton(gui)
	if pryBtn then
		triggerClick(pryBtn, "ดันสลัก!")
		pressKey(Enum.KeyCode.Space, "Space")
		task.wait(CONFIG.LockPickDelay)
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
	log("เริ่มทำงาน (LockPickDelay=" .. tostring(CONFIG.LockPickDelay) .. " วิ)")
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
panel.Size = UDim2.fromOffset(186, 84)
panel.Position = UDim2.new(0.5, -93, 0.06, 0)
panel.BackgroundColor3 = Color3.fromRGB(25, 25, 30)
panel.BorderSizePixel = 0
panel.Active = true
panel.Draggable = true
panel.Parent = sg

local btn = Instance.new("TextButton")
btn.Size = UDim2.new(1, -10, 0, 36)
btn.Position = UDim2.fromOffset(5, 5)
btn.BackgroundColor3 = Color3.fromRGB(200, 55, 55)
btn.TextColor3 = Color3.new(1, 1, 1)
btn.Font = Enum.Font.GothamBold
btn.TextSize = 14
btn.Text = "ออโต้กรุ: ปิด"
btn.Parent = panel

local scanBtn = Instance.new("TextButton")
scanBtn.Size = UDim2.new(1, -10, 0, 32)
scanBtn.Position = UDim2.fromOffset(5, 46)
scanBtn.BackgroundColor3 = Color3.fromRGB(55, 105, 185)
scanBtn.TextColor3 = Color3.new(1, 1, 1)
scanBtn.Font = Enum.Font.GothamBold
scanBtn.TextSize = 12
scanBtn.Text = "สแกน DigHuntGui"
scanBtn.Parent = panel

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

scanBtn.MouseButton1Click:Connect(scanDigHuntChildren)

log("พร้อมใช้งาน กด ออโต้กรุ: เปิด หรือกด สแกน DigHuntGui ตอนเปิดหน้าไขกุญแจ")
