-- AutoFish v2 : ใช้ปุ่ม EXECUTE CLIPBOARD ใน Delta
-- หยุด: getgenv().AutoFishConfig.Enabled = false
-- ตัวสคริปต์หา UI จาก "ข้อความบนจอ" แทน Path จึงไม่ต้องรู้ชื่อ Frame

if getgenv().AutoFishRunning then getgenv().AutoFishConfig.Enabled = false task.wait(1) end

local Config = {
    Enabled  = true,
    MinPrice = 300,
    Debug    = true,          -- print ทุกขั้นตอนลง Console
    HoldMovesRight = true,    -- กดค้างแล้วแถบเขียวเลื่อนไปทางขวา? ถ้ากลับด้านให้เป็น false
    Text = {
        Cast    = { "ตีเบ็ด", "เหวี่ยง" },
        Hold    = { "กดค้าง" },
        MiniHint= { "เขียวทับ" },
        Bucket  = { "ดูถัง" },
        SellNow = { "ขายตอนนี้" },
        Discard = { "ทิ้ง" },
        Confirm = { "ยืนยัน", "ตกลง" },
        Close   = { "✕", "×", "X" },
        Tie     = { "ผูก" },
        Keep    = { "เก็บ" },
        Release = { "ปล่อย" },
        Price   = { "ขาย", "ราคา" },
    },
    BoatReleasePrompt = "ปล่อย",  -- ActionText ของปุ่มบนเรือที่ปล่อยปลาที่ผูกไว้
}
getgenv().AutoFishConfig = Config
getgenv().AutoFishRunning = true

local Players = game:GetService("Players")
local VIM     = game:GetService("VirtualInputManager")
local GuiSvc  = game:GetService("GuiService")
local LP      = Players.LocalPlayer
local PGui    = LP:WaitForChild("PlayerGui")

local State = { TiedPrice = nil, Holding = false }

local function log(...) if Config.Debug then print("[AutoFish]", ...) end end

------------------------------------------------------------------ UI helpers
local function shown(g)
    if not g or not g.Parent then return false end
    local p = g
    while p and p ~= PGui do
        if p:IsA("GuiObject") and not p.Visible then return false end
        if p:IsA("LayerCollector") and not p.Enabled then return false end
        p = p.Parent
    end
    return p == PGui
end

local function hasAny(text, list)
    for _, w in ipairs(list) do
        if string.find(text, w, 1, true) then return true end
    end
    return false
end

-- หา TextLabel/TextButton ที่มองเห็นและมีข้อความตรงกับ list
-- short = true : เอาเฉพาะข้อความสั้น ๆ (ป้ายปุ่ม) กันไปเจอประโยคยาวที่มีคำเดียวกัน
local function findText(list, root, exact, short)
    for _, d in ipairs((root or PGui):GetDescendants()) do
        if (d:IsA("TextLabel") or d:IsA("TextButton")) and d.Text ~= "" then
            local t = d.Text
            local ok = exact and table.find(list, t) or (not exact and hasAny(t, list))
            if ok and short and (utf8.len(t) or #t) > 12 then ok = false end
            if ok and shown(d) then return d end
        end
    end
end

-- จาก label ไปหาปุ่มจริง (ตัวเอง / พ่อ / พี่น้อง)
local function toButton(g)
    if not g then return nil end
    if g:IsA("GuiButton") then return g end
    local p = g.Parent
    for _ = 1, 3 do
        if not p or p == PGui then break end
        if p:IsA("GuiButton") then return p end
        for _, s in ipairs(p:GetChildren()) do
            if s:IsA("GuiButton") and shown(s) then return s end
        end
        p = p.Parent
    end
    return g -- ไม่เจอปุ่ม ใช้ตำแหน่งของ label แทน
end

local function center(g)
    local inset = GuiSvc:GetGuiInset()
    local sg = g:FindFirstAncestorWhichIsA("ScreenGui")
    local off = (sg and sg.IgnoreGuiInset) and Vector2.zero or inset
    local c = g.AbsolutePosition + g.AbsoluteSize / 2 + off
    return c.X, c.Y
end

local function mouse(g, down)
    local x, y = center(g)
    VIM:SendMouseButtonEvent(x, y, 0, down, game, 0)
end

local function click(g)
    if not g then return false end
    mouse(g, true) task.wait(0.05) mouse(g, false)
    return true
end

local function clickText(list, exact)
    local b = toButton(findText(list, nil, exact, true))
    if b then click(b) return true end
    return false
end

local function num(text)
    local s = string.gsub(text or "", ",", "")
    return tonumber(string.match(s, "%d+%.?%d*"))
end

-- อ่านตัวเลขที่อยู่ "ข้าง ๆ" label (แถวเดียวกัน)
local function numberNear(label)
    if not label then return nil end
    local own = num(label.Text)
    if own and not string.find(label.Text, "ขายตอนนี้", 1, true) then return own end
    for _, root in ipairs({ label.Parent, label.Parent and label.Parent.Parent }) do
        if root then
            local best, bestDy
            local ly = label.AbsolutePosition.Y
            for _, d in ipairs(root:GetDescendants()) do
                if d ~= label and d:IsA("TextLabel") and shown(d) then
                    local n = num(d.Text)
                    local dy = math.abs(d.AbsolutePosition.Y - ly)
                    if n and dy < 20 and (not bestDy or dy < bestDy) then best, bestDy = n, dy end
                end
            end
            if best then return best end
        end
    end
end

------------------------------------------------------------------ เบ็ด
local function equipRod()
    local char = LP.Character
    if not char then return end
    for _, t in ipairs(char:GetChildren()) do
        if t:IsA("Tool") and string.find(t.Name, "เบ็ด", 1, true) then return end
    end
    for _, t in ipairs(LP.Backpack:GetChildren()) do
        if t:IsA("Tool") and string.find(t.Name, "เบ็ด", 1, true) then
            char:FindFirstChildOfClass("Humanoid"):EquipTool(t)
            task.wait(0.5)
            return
        end
    end
end

------------------------------------------------------------------ มินิเกม กดค้าง
local function isGreen(f)
    if not f:IsA("Frame") and not f:IsA("ImageLabel") then return false end
    local c = f:IsA("ImageLabel") and f.ImageColor3 or f.BackgroundColor3
    local tr = f:IsA("ImageLabel") and f.ImageTransparency or f.BackgroundTransparency
    return tr < 0.9 and c.G > 0.45 and c.G > c.R + 0.15 and c.G > c.B + 0.1
end

local function locateBar(root)
    local green, fish
    for _, d in ipairs(root:GetDescendants()) do
        if shown(d) and d:IsA("GuiObject") then
            if isGreen(d) and d.AbsoluteSize.X > 10 then
                if not green or d.AbsoluteSize.X < green.AbsoluteSize.X then green = d end
            elseif d:IsA("ImageLabel") and d.Image ~= "" and d.AbsoluteSize.X < 80 then
                fish = fish or d
            end
        end
    end
    return green, fish
end

local function setHold(btn, want)
    if want == State.Holding then return end
    mouse(btn, want)
    State.Holding = want
end

local function playMinigame()
    local hint = findText(Config.Text.MiniHint)
    if not hint then return false end
    local btn = toButton(findText(Config.Text.Hold, nil, false, true))
    if not btn then log("ไม่เจอปุ่มกดค้าง") return false end
    local root = hint.Parent and hint.Parent.Parent or hint.Parent
    log("เริ่มมินิเกม")
    local t0, pulse = os.clock(), false
    while Config.Enabled and shown(hint) and os.clock() - t0 < 60 do
        local green, fish = locateBar(root)
        local want
        if green and fish then
            local gc = green.AbsolutePosition.X + green.AbsoluteSize.X / 2
            local fc = fish.AbsolutePosition.X + fish.AbsoluteSize.X / 2
            want = (fc > gc) == Config.HoldMovesRight
        else
            pulse = not pulse  -- หาแถบไม่เจอ: กดสลับปล่อยถี่ ๆ
            want = pulse
        end
        setHold(btn, want)
        task.wait(0.03)
    end
    setHold(btn, false)
    log("มินิเกมจบ")
    return true
end

------------------------------------------------------------------ ปลาพิเศษ (ทอง / รุ้ง / ตัวใหญ่)
local function boatPrompt(text)
    local v = workspace:FindFirstChild("Vehicles")
    local char = LP.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if not v or not hrp then return nil end
    local best, bestD
    for _, d in ipairs(v:GetDescendants()) do
        if d:IsA("ProximityPrompt") and d.Enabled and string.find(d.ActionText, text, 1, true) then
            local part = d.Parent:IsA("BasePart") and d.Parent or d.Parent:FindFirstChildWhichIsA("BasePart", true)
            local dist = part and (part.Position - hrp.Position).Magnitude or math.huge
            if not bestD or dist < bestD then best, bestD = d, dist end
        end
    end
    return best
end

local function handleSpecial()
    local tieL     = findText(Config.Text.Tie, nil, false, true)
    local keepL    = findText(Config.Text.Keep, nil, false, true)
    local releaseL = findText(Config.Text.Release, nil, false, true)
    if not (tieL or keepL or releaseL) then return false end

    local any = tieL or keepL or releaseL
    local popup = any:FindFirstAncestorWhichIsA("ScreenGui") or PGui
    local price = numberNear(findText(Config.Text.Price, popup))
    log("ปลาพิเศษ ราคา =", price, "ผูกได้ =", tieL ~= nil, "ตัวที่ผูกอยู่ =", State.TiedPrice)

    if not price or price < Config.MinPrice then
        click(toButton(releaseL)) return true
    end
    if not tieL then
        click(toButton(keepL or releaseL)) return true
    end
    if State.TiedPrice == nil then
        click(toButton(tieL)); State.TiedPrice = price
    elseif price > State.TiedPrice then
        local p = boatPrompt(Config.BoatReleasePrompt)
        if p and fireproximityprompt then
            fireproximityprompt(p)
            State.TiedPrice = nil
            task.wait(0.4)
            click(toButton(findText(Config.Text.Tie, nil, false, true) or tieL))
            State.TiedPrice = price
            log("เปลี่ยนตัวผูกเป็นราคา", price)
        else
            log("ไม่เจอปุ่มปล่อยปลาบนเรือ -> ปล่อยตัวใหม่แทน")
            click(toButton(releaseL))
        end
    else
        click(toButton(releaseL))
    end
    return true
end

------------------------------------------------------------------ เช็กถังปลา (ปลาธรรมดา)
local function checkBucket()
    if not clickText(Config.Text.Bucket) then log("ไม่เจอปุ่มดูถัง") return end
    local label
    for _ = 1, 20 do
        label = findText(Config.Text.SellNow)
        if label then break end
        task.wait(0.1)
    end
    if not label then log("ไม่เจอหน้าต่างถังปลา") return end
    task.wait(0.2)
    local price = numberNear(label)
    log("ปลาในถัง ราคาขายตอนนี้ =", price)
    if price and price < Config.MinPrice then
        clickText(Config.Text.Discard, true)
        task.wait(0.3)
        clickText(Config.Text.Confirm)
        log("ทิ้งปลาราคา", price)
        task.wait(0.3)
    end
    if not clickText(Config.Text.Close, true) then
        -- ปุ่มปิดเป็นรูปภาพ: หา ImageButton ชื่อ Close ในหน้าต่างเดียวกัน
        local sg = label:FindFirstAncestorWhichIsA("ScreenGui")
        for _, d in ipairs(sg and sg:GetDescendants() or {}) do
            if d:IsA("GuiButton") and shown(d) and string.find(string.lower(d.Name), "close", 1, true) then
                click(d) break
            end
        end
    end
    task.wait(0.3)
end

------------------------------------------------------------------ ลูปหลัก
task.spawn(function()
    log("เริ่มทำงาน MinPrice =", Config.MinPrice)
    while getgenv().AutoFishConfig == Config do
        if Config.Enabled then
            local ok, err = pcall(function()
                equipRod()
                if handleSpecial() then task.wait(1) return end
                if playMinigame() then
                    task.wait(1.5)
                    if not handleSpecial() then checkBucket() end
                    return
                end
                if clickText(Config.Text.Cast) then
                    log("เหวี่ยงเบ็ด")
                    task.wait(2)
                end
            end)
            if not ok then warn("[AutoFish] error:", err) end
        end
        task.wait(0.3)
    end
end)
