local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local VirtualInputManager = game:GetService("VirtualInputManager")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local CONFIG = {
	LoopDelay = 0.02,
	HitCooldown = 0.55,
	ZonePadding = 7,
	KeyHold = 0.035,
	HoldEDuration = 1.25,
	ClaimItemWait = 1.0,

	-- ต้องไปให้ถึง Crypt ก่อน ค่อยกด E ค้าง
	UnderOffsetY = -4.5,
	MoveSpeed = 135,
	ArriveDistance = 6.5,
	HoldECooldown = 1.4,
}

local isRunning = false
local runToken = 0

local lastHitTime = 0
local lastHoldETime = 0
local lastStatusLog = 0
local sawLockpickThisRound = false
local justFinishedLockpick = false

local function log(msg)
	print("[LockpickBot] " .. tostring(msg))
end

local function getCharAndHRP()
	local char = player.Character
	if not char or not char.Parent then return nil, nil end
	local hrp = char:FindFirstChild("HumanoidRootPart")
	if not hrp or not hrp:IsA("BasePart") then return char, nil end
	return char, hrp
end

local function getInstPos(inst)
	if not inst then return nil end
	if inst:IsA("BasePart") then
		return inst.Position
	elseif inst:IsA("Attachment") then
		return inst.WorldPosition
	elseif inst:IsA("Model") then
		if inst.PrimaryPart then
			return inst.PrimaryPart.Position
		end
		local ok, cf = pcall(function()
			return inst:GetPivot()
		end)
		if ok and cf then
			return cf.Position
		end
	end
	local part = inst:FindFirstChildWhichIsA("BasePart", true)
	if part then
		return part.Position
	end
	return nil
end

local function findCryptTargetPos(currentPos)
	local jungleSpots = workspace:FindFirstChild("JungleSpots")
	if not jungleSpots then
		return nil, "ไม่พบ workspace.JungleSpots"
	end

	local bestPos = nil
	local bestName = nil
	local bestDist = math.huge

	for _, spot in ipairs(jungleSpots:GetChildren()) do
		local cryptObj = spot:FindFirstChild("Crypt")
		if cryptObj then
			local basePos = getInstPos(cryptObj)
				or getInstPos(spot:FindFirstChild("Part"))
				or getInstPos(spot)
			if basePos then
				local candidate = basePos + Vector3.new(0, CONFIG.UnderOffsetY, 0)
				local d = currentPos and (currentPos - candidate).Magnitude or 0
				if d < bestDist then
					bestDist = d
					bestPos = candidate
					bestName = spot.Name .. ".Crypt"
				end
			end
		end
	end

	if not bestPos then
		for _, desc in ipairs(jungleSpots:GetDescendants()) do
			if desc.Name == "Crypt" then
				local basePos = getInstPos(desc)
					or getInstPos(desc.Parent and desc.Parent:FindFirstChild("Part"))
					or getInstPos(desc.Parent)
				if basePos then
					local candidate = basePos + Vector3.new(0, CONFIG.UnderOffsetY, 0)
					local d = currentPos and (currentPos - candidate).Magnitude or 0
					if d < bestDist then
						bestDist = d
						bestPos = candidate
						bestName = desc:GetFullName()
					end
				end
			end
		end
	end

	if not bestPos then
		return nil, "ไม่พบ Crypt ใน JungleSpots"
	end

	return bestPos, bestName
end

local function setCharNoClip(char, enabled)
	if not char then return end
	for _, d in ipairs(char:GetDescendants()) do
		if d:IsA("BasePart") then
			pcall(function()
				d.CanCollide = not enabled
			end)
		end
	end
end

local function isAtCrypt(hrp)
	if not hrp then return false, nil, nil, nil end
	local targetPos, label = findCryptTargetPos(hrp.Position)
	if not targetPos then
		return false, nil, label, nil
	end
	local dist = (hrp.Position - targetPos).Magnitude
	return dist <= CONFIG.ArriveDistance, targetPos, label, dist
end

local function travelToCryptFirst(reason, token)
	local char, hrp = getCharAndHRP()
	if not char or not hrp then return false end

	local reached, targetPos, label, dist = isAtCrypt(hrp)
	if not targetPos then
		if (os.clock() - lastStatusLog) >= 2.0 then
			lastStatusLog = os.clock()
			log("รอจุด Crypt: " .. tostring(label))
		end
		return false
	end

	if reached then
		return true
	end

	if (os.clock() - lastStatusLog) >= 0.7 then
		lastStatusLog = os.clock()
		log(string.format("ไปหา %s (%s) ก่อน ห่าง %.1f", tostring(label), tostring(reason), dist))
	end

	pcall(function()
		local hum = char:FindFirstChildOfClass("Humanoid")
		if hum then
			hum.Sit = false
			hum.PlatformStand = false
		end
		hrp.Anchored = false
	end)

	setCharNoClip(char, true)

	local maxTravelTime = 0.85
	local spent = 0
	while isRunning and token == runToken and spent < maxTravelTime do
		local _, curHrp = getCharAndHRP()
		if not curHrp then break end

		local nowReached, curTarget, _, curDist = isAtCrypt(curHrp)
		if not curTarget or nowReached then
			break
		end

		local dt = RunService.Heartbeat:Wait()
		spent += dt
		local stepLen = math.min(curDist, CONFIG.MoveSpeed * dt)
		local nextPos = curHrp.Position + ((curTarget - curHrp.Position).Unit * stepLen)

		pcall(function()
			curHrp.AssemblyLinearVelocity = Vector3.zero
			curHrp.AssemblyAngularVelocity = Vector3.zero
			curHrp.CFrame = CFrame.lookAt(nextPos, nextPos + Vector3.new(0, 1, 0))
		end)
	end

	setCharNoClip(char, false)

	local _, afterHrp = getCharAndHRP()
	if afterHrp then
		local doneNow, _, afterLabel, afterDist = isAtCrypt(afterHrp)
		if doneNow then
			log(string.format("ถึง %s แล้ว (ระยะ %.1f) -> พร้อมกด E ค้าง", tostring(afterLabel), afterDist))
			return true
		end
	end

	return false
end

local function triggerHoldE(duration, token)
	if not isRunning or token ~= runToken then return end
	local _, hrp = getCharAndHRP()
	local canPress, _, label, dist = isAtCrypt(hrp)
	if not canPress then
		log(string.format("ยังไม่ถึง %s (ระยะ %.1f) ยังไม่กด E", tostring(label), dist or -1))
		return
	end

	log(string.format("ถึง %s แล้ว กด E ค้าง %.2f วิ", tostring(label), duration))
	pcall(function()
		VirtualInputManager:SendKeyEvent(true, Enum.KeyCode.E, false, game)
	end)

	local t0 = os.clock()
	while isRunning and token == runToken and (os.clock() - t0) < duration do
		task.wait(0.05)
	end

	pcall(function()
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
	log("สะเดาะกุญแจ: กด ดันสลัก! + Space")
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
		VirtualInputManager:SendMouseButtonEvent(
