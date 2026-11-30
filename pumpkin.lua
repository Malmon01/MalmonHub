local Players = game:GetService("Players")
local VirtualInputManager = game:GetService("VirtualInputManager")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local CONFIG = {
	ClickDelay = 0.16,
}

local isRunning = false
local farmThread = nil

local function log(msg)
	print("[GrubBot] " .. tostring(msg))
end

local function showDumpModal(textContent)
	local existing = playerGui:FindFirstChild("GrubDumpModal")
	if existing then existing:Destroy() end

	local modalSg = Instance.new("ScreenGui")
	modalSg.Name = "GrubDumpModal"
	modalSg.ResetOnSpawn = false
	modalSg.DisplayOrder = 1000000
	modalSg.Parent = playerGui

	local boxFrame = Instance.new("Frame")
	boxFrame.Size = UDim2.new(0.75, 0, 0.65, 0)
	boxFrame.Position = UDim2.new(0.125, 0, 0.175, 0)
	boxFrame.BackgroundColor3 = Color3.fromRGB(20, 22, 28)
	boxFrame.BorderSizePixel = 0
	boxFrame.Parent = modalSg

	local closeBtn = Instance.new("TextButton")
	closeBtn.Size = UDim2.fromOffset(90, 32)
	closeBtn.Position = UDim2.new(1, -98, 0, 8)
	closeBtn.BackgroundColor3 = Color3.fromRGB(195, 55, 55)
	closeBtn.TextColor3 = Color3.new(1, 1, 1)
	closeBtn.Font = Enum.Font.GothamBold
	closeBtn.TextSize = 13
	closeBtn.Text = "ปิดหน้าต่าง"
	closeBtn.Parent = boxFrame

	local titleLbl = Instance.new("TextLabel")
	titleLbl.Size = UDim2.new(1, -110, 0, 32)
	titleLbl.Position = UDim2.fromOffset(10, 8)
	titleLbl.BackgroundTransparency = 1
	titleLbl.TextXAlignment = Enum.TextXAlignment.Left
	titleLbl.TextColor3 = Color3.new(1, 1, 1)
	titleLbl.Font = Enum.Font.GothamBold
	titleLbl.TextSize = 13
	titleLbl.Text = "คลุมข้อความด้านล่างแล้วกด Ctrl+C / คัดลอกได้เลย"
	titleLbl.Parent = boxFrame

	local scroll = Instance.new("ScrollingFrame")
	scroll.Size = UDim2.new(1, -20, 1, -52)
	scroll.Position = UDim2.fromOffset(10, 44)
	scroll.BackgroundColor3 = Color3.fromRGB(12, 14, 18)
	scroll.BorderSizePixel = 0
	scroll.CanvasSize = UDim2.new(0, 0, 0, 1800)
	scroll.ScrollBarThickness = 8
	scroll.Parent = boxFrame

	local tb = Instance.new("TextBox")
	tb.Size = UDim2.new(1, -12, 1, 0)
	tb.Position = UDim2.fromOffset(6, 0)
	tb.BackgroundTransparency = 1
	tb.TextColor3 = Color3.fromRGB(220, 235, 255)
	tb.Font = Enum.Font.Code
	tb.TextSize = 12
	tb.TextXAlignment = Enum.TextXAlignment.Left
	tb.TextYAlignment = Enum.TextYAlignment.Top
	tb.MultiLine = true
	tb.ClearTextOnFocus = false
	tb.TextEditable = false
	tb.Text = textContent
	tb.Parent = scroll

	closeBtn.MouseButton1Click:Connect(function()
		modalSg:Destroy()
	end)
end

local function collectVisibleUiReport()
	local lines = { "=== VISIBLE UI REPORT ===" }
	for _, g in ipairs(playerGui:GetChildren()) do
		if g:IsA("ScreenGui") and g.Enabled and g.Name ~= "GrubBotGui" and g.Name ~= "GrubDumpModal" then
			table.insert(lines, "[GUI] " .. g.Name)
			for _, d in ipairs(g:GetDescendants()) do
				if d:IsA("GuiObject") and d.Visible then
					local txt = ""
					pcall(function()
						if d:IsA("TextLabel") or d:IsA("TextButton") or d:IsA("TextBox") then
							txt = tostring(d.Text):gsub("\n", " ")
						end
					end)
					if d:IsA("GuiButton") or txt ~= "" or d.Name:lower():find("slot") or d.Name:lower():find("tile") or d.Name:lower():find("grid") then
						table.insert(lines, string.format("  %s (%s) Sz=%.0fx%.0f Text='%s'",
							d.Name, d.ClassName, d.AbsoluteSize.X, d.AbsoluteSize.Y, txt))
					end
				end
			end
		end
	end
	return table.concat(lines, "\n")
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
		if gui:IsA("ScreenGui") and gui.Enabled and gui.Name ~= "GrubBotGui" and gui.Name ~= "GrubDumpModal" then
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
								task.wait(CONFIG.ClickDelay)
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
		clickText({ "เข้าใจแล้ว", "ลุยต่อ", "เริ่มลุย", "ตกลง", "ดันสลัก", "ขุด" })
		task.wait(0.25)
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

local viewBtn = Instance.new("TextButton")
viewBtn.Size = UDim2.new(1, -10, 0, 32)
viewBtn.Position = UDim2.fromOffset(5, 46)
viewBtn.BackgroundColor3 = Color3.fromRGB(55, 105, 185)
viewBtn.TextColor3 = Color3.new(1, 1, 1)
viewBtn.Font = Enum.Font.GothamBold
viewBtn.TextSize = 12
viewBtn.Text = "สแกนดู UI"
viewBtn.Parent = panel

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

viewBtn.MouseButton1Click:Connect(function()
	showDumpModal(collectVisibleUiReport())
end)

log("พร้อมใช้งาน กด สแกนดู UI เพื่อเปิดหน้าต่างข้อความ")
