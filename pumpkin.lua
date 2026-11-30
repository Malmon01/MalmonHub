local Players = game:GetService("Players")
local VirtualInputManager = game:GetService("VirtualInputManager")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local CONFIG = {
	WarpDelay = 0.5,
	ClickDelay = 0.16,
	ScanCooldown = 2.0,
}

local isRunning = false
local farmThread = nil
local lastScanTime = 0

local function log(msg)
	print("[GrubBot] " .. tostring(msg))
end

local function copyToClipboard(text)
	local ok = false
	for _, fnName in ipairs({ "setclipboard", "toclipboard", "set_clipboard" }) do
		local fn = nil
		pcall(function()
			if typeof(getgenv) == "function" and typeof(getgenv()[fnName]) == "function" then
				fn = getgenv()[fnName]
			elseif typeof(_G[fnName]) == "function" then
				fn = _G[fnName]
			end
		end)
		if fn then
			pcall(function()
				fn(text)
				ok = true
			end)
			if ok then break end
		end
	end
	return ok
end

local function dumpAllGuiNow()
	local lines = { "=== FULL GUI DUMP ===" }
	for _, g in ipairs(playerGui:GetChildren()) do
		if g:IsA("ScreenGui") and g.Name ~= "GrubBotGui" then
			table.insert(lines, string.format("[GUI] %s | Enabled=%s | Desc=%d",
				g.Name, tostring(g.Enabled), #g:GetDescendants()))
			local count = 0
			for _, d in ipairs(g:GetDescendants()) do
				if d:IsA("GuiObject") then
					count += 1
					if count <= 120 then
						local txt = ""
						pcall(function()
							if d:IsA("TextLabel") or d:IsA("TextButton") or d:IsA("TextBox") then
								txt = " Text='" .. tostring(d.Text):gsub("\n", " ") .. "'"
							end
						end)
						table.insert(lines, string.format("  - %s (%s) Vis=%s Sz=%.0fx%.0f%s",
							d.Name, d.ClassName, tostring(d.Visible),
							d.AbsoluteSize.X, d.AbsoluteSize.Y, txt))
					end
				end
			end
		end
	end
	table.insert(lines, "=== END DUMP ===")
	local dumpStr = table.concat(lines, "\n")

	if copyToClipboard(dumpStr) then
		log("ก็อปปี้ข้อมูล UI ลงคลิปบอร์ดแล้ว (กด Ctrl+V วางได้เลย)")
	else
		log("ไม่รองรับคลิปบอร์ดอัตโนมัติ พิมพ์ไว้ใน Console แล้ว")
		print(dumpStr)
	end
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
	return nil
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

local function clickText(keywords)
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
								local btn = desc:IsA("GuiButton") and desc or desc:FindFirstAncestorWhichIsA("GuiButton") or desc
								clickGui(btn)
								task.wait(0.18)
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

local function solveSearchMinigame()
	local gui = playerGui:FindFirstChild("SearchMinigameGui")
	if not gui or not gui.Enabled then return false end

	for _, d in ipairs(gui:GetDescendants()) do
		if d:IsA("GuiButton") and d.Visible then
			local txt = (d:IsA("TextButton") and d.Text) or ""
			if txt:find("ขุด", 1, true) or d.Name == "Dig" then
				clickGui(d)
				task.wait(CONFIG.ClickDelay)
				return true
			end
		end
	end
	return false
end

local function mainLoop()
	log("เริ่มลูปทำงาน")
	while isRunning do
		clickText({ "เข้าใจแล้ว", "ลุยต่อ", "เริ่มลุย", "ตกลง" })

		if solveSearchMinigame() then
			-- กำลังเล่นหน้า SearchMinigameGui
		else
			local spots = workspace:FindFirstChild("JungleSpots")
			if spots then
				for _, spot in ipairs(spots:GetChildren()) do
					if not isRunning then break end
					if solveSearchMinigame() then break end

					local cf = getSpotCFrame(spot)
					if cf then
						local hrp = getRootPart()
						hrp.CFrame = cf * CFrame.new(0, 2.5, -2.5)
						task.wait(CONFIG.WarpDelay)

						local prompt = spot:FindFirstChildWhichIsA("ProximityPrompt", true)
						if prompt and typeof(fireproximityprompt) == "function" then
							pcall(function() fireproximityprompt(prompt) end)
						end

						local tWait = os.clock()
						while isRunning and (os.clock() - tWait) < 1.5 do
							if solveSearchMinigame() then break end
							task.wait(0.15)
						end
					end
				end
			end
		end
		task.wait(0.2)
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

local copyBtn = Instance.new("TextButton")
copyBtn.Size = UDim2.new(1, -10, 0, 32)
copyBtn.Position = UDim2.fromOffset(5, 46)
copyBtn.BackgroundColor3 = Color3.fromRGB(55, 105, 185)
copyBtn.TextColor3 = Color3.new(1, 1, 1)
copyBtn.Font = Enum.Font.GothamBold
copyBtn.TextSize = 12
copyBtn.Text = "สแกน & ก็อป UI"
copyBtn.Parent = panel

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

copyBtn.MouseButton1Click:Connect(function()
	if os.clock() - lastScanTime >= CONFIG.ScanCooldown then
		lastScanTime = os.clock()
		dumpAllGuiNow()
	end
end)

log("พร้อมใช้งาน กดปุ่มเพื่อเปิด/ปิด หรือกด สแกน & ก็อป UI ได้ทุกเมื่อ")
