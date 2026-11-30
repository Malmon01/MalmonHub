local Players = game:GetService("Players")
local VirtualInputManager = game:GetService("VirtualInputManager")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local FARM_POS = Vector3.new(-519.288574, 4.99802494, 155.247192)
local FARM_CFRAME = CFrame.new(-519.288574, 4.99802494, 155.247192)

local CONFIG = {
	LoopDelay = 0.03,
	HitCooldown = 0.55,
	ZonePadding = 7,
	CellClickDelay = 1.05,
	MaxClicksPerBoard = 7,
	KeyHold = 0.035,
	HoldEDuration = 0.9,
	ClaimItemWait = 1.0,
	WarpInterval = 1.2,
	ArriveDistance = 6,
}

local isRunning = false
local farmThread = nil
local lastHitTime = 0
local lastWarpTime = 0
local lastHoldETime = 0
local lastStatusLog = 0
local didMinigameInCycle = false

local triedInBoard = {}
local cellTag = {}
local boardClickCount = 0
local lastCellIdx = nil
local anchorWarmIdx = nil

local function log(msg)
	print("[GrubBot] " .. tostring(msg))
end

local function getCharAndHRP()
	local char = player.Character
	if not char or not char.Parent then return nil, nil end
	local hrp = char:FindFirstChild("HumanoidRootPart")
	return char, hrp
end

local function warpToFarmSpot(reason)
	local char, hrp = getCharAndHRP()
	if not char or not hrp then return false end
	if (os.clock() - lastWarpTime) < CONFIG.WarpInterval then return false end

	lastWarpTime = os.clock()
	log(string.format("วาร์ปไปพิกัด (%s) | ก่อนวาร์ป: %.1f, %.1f, %.1f", tostring(reason), hrp.Position.X, hrp.Position.Y, hrp.Position.Z))

	pcall(function()
		local hum = char:FindFirstChildOfClass("Humanoid")
		if hum and hum.Sit then
			hum.Sit = false
		end
		hrp.AssemblyLinearVelocity = Vector3.zero
		hrp.AssemblyAngularVelocity = Vector3.zero
		hrp.CFrame = FARM_CFRAME
		char:PivotTo(FARM_CFRAME)
	end)

	task.wait(0.15)
	local _, newHrp = getCharAndHRP()
	if newHrp then
		local dist = (newHrp.Position - FARM_POS).Magnitude
		log(string.format("หลังวาร์ป: %.1f, %.1f, %.1f (ห่างจุดเป้า %.1f)", newHrp.Position.X, newHrp.Position.Y, newHrp.Position.Z, dist))
	end

	return true
end

local function holdKeyE(duration)
	log(string.format("กด E ค้าง (%.2f วิ)", duration))
	pcall(function()
		VirtualInputManager:SendKeyEvent(true, Enum.KeyCode.E, false, game)
		task.wait(duration)
		VirtualInputManager:SendKeyEvent(false, Enum.KeyCode.E, false, game)
	end)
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

local function getCoords(idx)
	local r = math.floor((idx - 1) / 7) + 1
	local c = ((idx - 1) % 7) + 1
	return r, c
end

local function gridDist(a, b)
	local ra, ca = getCoords(a)
	local rb, cb = getCoords(b)
	return math.max(math.abs(ra - rb), math.abs(ca - cb))
end

local function inspectLastCellResult(digGui, cells)
	if not lastCellIdx then return end
	local btn = cells[lastCellIdx]
	if btn then
		for _, d in ipairs(btn:GetDescendants()) do
			if d:IsA("GuiObject") and isActuallyVisible(d) then
				if d:IsA("TextLabel") then
					local t = d.Text
					if t:find("เย็น", 1, true) then
						cellTag[lastCellIdx] = "COLD"
						return
					elseif t:find("ร้อน", 1, true) or t:find("อุ่น", 1, true) then
						cellTag[lastCellIdx] = "WARM"
						anchorWarmIdx = lastCellIdx
						return
					end
				end
				local col = nil
				if d:IsA("ImageLabel") or d:IsA("ImageButton") then
					col = d.ImageColor3
				elseif d:IsA("Frame") then
					col = d.BackgroundColor3
				end
				if col then
					local r, g, b = col.R * 255, col.G * 255, col.B * 255
					if b >= 145 and r <= 120 then
						cellTag[lastCellIdx] = "COLD"
						return
					elseif r >= 170 and g >= 40 and g <= 215 and b <= 105 and r > b + 55 then
						cellTag[lastCellIdx] = "WARM"
						anchorWarmIdx = lastCellIdx
						return
					end
				end
			end
		end
	end

	for _, d in ipairs(digGui:GetDescendants()) do
		if d:IsA("TextLabel") and isActuallyVisible(d) then
			local t = d.Text
			if #t > 0 and #t <= 90 and not t:find("คำใบ้ความร้อน (ห่างจากพระ)", 1, true) then
				if t:find("เย็นเฉียบ", 1, true) or t:find("เย็นๆ", 1, true) then
					cellTag[lastCellIdx] = "COLD"
				elseif t:find("ร้อนจัด", 1, true) or t:find("อุ่น", 1, true) then
					cellTag[lastCellIdx] = "WARM"
					anchorWarmIdx = lastCellIdx
				end
			end
		end
	end
end

local function findNearestUnvisited(cells, originIdx, avoidColdNeighbors)
	local candidates = {}
	for idx, btn in pairs(cells) do
		if not triedInBoard[idx] then
			local d = originIdx and gridDist(idx, originIdx) or 99
			local coldPen = 0
			if avoidColdNeighbors then
				for cIdx, tag in pairs(cellTag) do
					if tag == "COLD" and gridDist(idx, cIdx) == 1 then
						coldPen += 0.4
					end
				end
			end
			table.insert(candidates, { idx = idx, btn = btn, dist = d, score = d + coldPen })
		end
	end

	table.sort(candidates, function(a, b)
		if a.score ~= b.score then
			return a.score < b.score
		end
		return a.idx < b.idx
	end)

	return candidates[1]
end

local function pickNearbyCell(digGui, cells)
	if boardClickCount >= CONFIG.MaxClicksPerBoard then
		return nil, nil, nil
	end

	inspectLastCellResult(digGui, cells)

	if not lastCellIdx and cells[18] and not triedInBoard[18] then
		return 18, cells[18], "เริ่มกลางกระดาน"
	end

	if anchorWarmIdx then
		local nearWarm = findNearestUnvisited(cells, anchorWarmIdx, true)
		if nearWarm then
			return nearWarm.idx, nearWarm.btn, string.format("ใกล้จุดอุ่น Cell%d (ระยะ %d)", anchorWarmIdx, nearWarm.dist)
		end
	end

	if lastCellIdx and cellTag[lastCellIdx] == "COLD" then
		local bestAway = nil
		local bestVal = -math.huge
		for idx, btn in pairs(cells) do
			if not triedInBoard[idx] then
				local dLast = gridDist(idx, lastCellIdx)
				local coldCount = 0
				for cIdx, tag in pairs(cellTag) do
					if tag == "COLD" and gridDist(idx, cIdx) == 1 then
						coldCount += 1
					end
				end
				local distScore = (dLast == 2 or dLast == 3) and 2.0 or (dLast == 1 and 0.5 or -1.0)
				local val = distScore - (coldCount * 1.2)
				if val > bestVal then
					bestVal = val
					bestAway = { idx = idx, btn = btn, dLast = dLast }
				end
			end
		end
		if bestAway then
			return bestAway.idx, bestAway.btn, string.format("ขยับหนีน้ำแข็ง Cell%d (ระยะ %d)", lastCellIdx, bestAway.dLast)
		end
	end

	local nearest = findNearestUnvisited(cells, lastCellIdx, true)
	if nearest then
		return nearest.idx, nearest.btn, string.format("ไล่ใกล้ Cell%d (ระยะ %d)", lastCellIdx or 0, nearest.dist)
	end

	return nil, nil, nil
end

local function resetBoardState()
	triedInBoard = {}
	cellTag = {}
	boardClickCount = 0
	lastCellIdx = nil
	anchorWarmIdx = nil
end

local function hasVisibleCellButton(gui)
	for _, d in ipairs(gui:GetDescendants()) do
		if d:IsA("GuiButton") and isActuallyVisible(d) and d.Name:match("^Cell%d+$") then
			return true
		end
	end
	return false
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
		resetBoardState()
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
				resetBoardState()
				triggerClick(d, "เริ่มขุด")
				task.wait(0.6)
				return true
			elseif txt:find("ขุดต่อ", 1, true) then
				resetBoardState()
				triggerClick(d, "ขุดต่อ!")
				task.wait(0.6)
				return true
			elseif txt:find("ตกลง", 1, true) or txt:find("เข้าใจแล้ว", 1, true) then
				triggerClick(d, txt)
				didMinigameInCycle = true
				task.wait(0.45)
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
		local idx, btn, reason = pickNearbyCell(gui, cells)
		if btn then
			triedInBoard[idx] = true
			boardClickCount += 1
			lastCellIdx = idx
			log(string.format("จิ้ม Cell%d (%d/%d) [%s]", idx, boardClickCount, CONFIG.MaxClicksPerBoard, tostring(reason)))
			triggerClick(btn, "Cell" .. tostring(idx))
			task.wait(CONFIG.CellClickDelay)
			return true
		else
			didMinigameInCycle = true
			task.wait(0.35)
			return true
		end
	end

	return false
end

local function isAnyMinigameActive()
	local searchGui = playerGui:FindFirstChild("SearchMinigameGui")
	if searchGui and searchGui.Enabled then
		return true
	end
	local digGui = playerGui:FindFirstChild("DigHuntGui")
	if digGui and digGui.Enabled then
		if findActivePryButton(digGui) or hasVisibleCellButton(digGui) then
			return true
		end
	end
	return false
end

local function runLoop()
	log("เริ่มทำงานโหมดออโต้วนลูปเต็มรูปแบบ")
	didMinigameInCycle = false

	while isRunning do
		local activeMinigame = isAnyMinigameActive()

		if activeMinigame then
			didMinigameInCycle = true
			stepDigHunt()
			stepSearchMinigame()
		else
			local _, hrp = getCharAndHRP()
			if hrp then
				if didMinigameInCycle then
					didMinigameInCycle = false
					warpToFarmSpot("จบมินิเกม -> กลับรับของ")
					log("รอ " .. tostring(CONFIG.ClaimItemWait) .. " วิ ให้ของเข้าตัว...")
					task.wait(CONFIG.ClaimItemWait)
				elseif (hrp.Position - FARM_POS).Magnitude > CONFIG.ArriveDistance then
					warpToFarmSpot("ไปจุดฟาร์ม")
				end

				if isRunning and not isAnyMinigameActive() and (os.clock() - lastHoldETime) >= 1.3 then
					lastHoldETime = os.clock()
					holdKeyE(CONFIG.HoldEDuration)
				elseif (os.clock() - lastStatusLog) >= 2.5 then
					lastStatusLog = os.clock()
					local dist = (hrp.Position - FARM_POS).Magnitude
					log(string.format("กำลังรอเข้ามินิเกม | ตำแหน่ง: %.1f, %.1f, %.1f | ห่างจุดเป้า: %.1f", hrp.Position.X, hrp.Position.Y, hrp.Position.Z, dist))
				end
			else
				task.wait(0.3)
			end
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
