local Players = game:GetService("Players")
local VirtualInputManager = game:GetService("VirtualInputManager")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local isRunning = false
local farmThread = nil
local dumpedLockbox = false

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
	if okPivot and typeof(cfPivot) == "CFrame" then return cfPivot end

	local part = spot:IsA("BasePart") and spot or spot:FindFirstChildWhichIsA("BasePart", true)
	if part then return part.CFrame end

	local okPos, pos = pcall(function() return spot.Position or spot.WorldPosition end)
	if okPos and typeof(pos) == "Vector3" then return CFrame.new(pos) end
	return nil
end

local function dumpLockboxTree(lockGui)
	if dumpedLockbox or not lockGui then return end
	dumpedLockbox = true
	log("=== โครงสร้าง LockboxGui ===")
	local idx = 0
	for _, d in ipairs(lockGui:GetDescendants()) do
		if d:IsA("GuiObject") then
			idx += 1
			if idx <= 80 then
				local txt = ""
				pcall(function()
					if d:IsA("TextLabel") or d:IsA("TextButton") then
						txt = " Text='" .. tostring(d.Text) .. "'"
					end
				end)
				log(string.format("#%d %s (%s) Vis=%s Size=%.0fx%.0f%s",
					idx, d.Name, d.ClassName, tostring(d.Visible), d.AbsoluteSize.X, d.AbsoluteSize.Y, txt))
			end
		end
	end
	log("=== รวม GuiObject ใน LockboxGui: " .. tostring(idx) .. " ===")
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

local function clickAnyButtonWithText(keywords)
	for _, gui in ipairs(playerGui:GetChildren()) do
		if gui:IsA("ScreenGui") and gui.Enabled and gui.Name ~= "GrubBotGui" then
			for _, desc in ipairs(gui:GetDescendants()) do
				if desc:IsA("GuiObject") and desc.Visible then
					local txt = ""
					pcall(function()
						if desc:IsA("TextButton") or desc:IsA("TextLabel") then
							txt = desc.Text
						end
					end)
					if txt ~= "" then
						for _, kw in ipairs(keywords) do
							if txt:find(kw, 1, true) then
								local targetBtn = desc:IsA("GuiButton") and desc or desc:FindFirstAncestorWhichIsA("GuiButton") or desc
								log("เจอข้อความ '" .. txt .. "' -> คลิกที่ " .. targetBtn.Name .. " (" .. targetBtn.ClassName .. ")")
								clickGui(targetBtn)
								task.wait(0.25)
								return true
							end
						end
					end
				end
			end
		end
	end
	return false
end

local function mainLoop()
	log("เริ่มลูปทำงาน")
	while isRunning do
		clickAnyButtonWithText({ "เข้าใจแล้ว", "ลุยต่อ", "เริ่มลุย", "ตกลง" })

		local lockGui = playerGui:FindFirstChild("LockboxGui")
		local lockRoot = lockGui and lockGui:FindFirstChild("Root")
		if lockRoot and lockRoot.Visible then
			dumpLockboxTree(lockGui)
			clickAnyButtonWithText({ "ดันสลัก" })
			task.wait(0.25)
		else
			local spots = workspace:FindFirstChild("JungleSpots")
			if spots then
				for i, spot in ipairs(spots:GetChildren()) do
					if not isRunning then break end
					local cf = getSpotCFrame(spot)
					if cf then
						local hrp = getRootPart()
						log("วาร์ปไปจุดที่ " .. i .. " (" .. spot.Name .. ") พิกัด: " .. tostring(cf.Position))
						hrp.CFrame = cf * CFrame.new(0, 2.5, -2.5)
						task.wait(0.35)
						log("ตำแหน่งตัวละครหลังวาร์ป: " .. tostring(hrp.Position))

						local prompt = spot:FindFirstChildWhichIsA("ProximityPrompt", true)
						if prompt and typeof(fireproximityprompt) == "function" then
							pcall(function() fireproximityprompt(prompt) end)
						end
						task.wait(1.0)
						if lockRoot and lockRoot.Visible then break end
					end
				end
			end
		end
		task.wait(0.3)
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
