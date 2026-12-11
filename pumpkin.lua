--[[ สแกนเรือ + UI ป๊อปอัปปลา + Remote ที่เกี่ยวกับการตกปลา
     รันใน Executor แล้วดูผลใน Console (F9 / Dev Console)
     ตอน "ได้ปลา" ให้รันซ้ำอีกรอบ (ป๊อปอัปจะยังไม่มีจนกว่าจะได้ปลา) ]]

local Players = game:GetService("Players")
local RS      = game:GetService("ReplicatedStorage")
local LP      = Players.LocalPlayer
local PGui    = LP:WaitForChild("PlayerGui")

local KEYWORDS = { "fish","catch","reel","cast","bite","hook","rod","keep","release",
                   "sell","tie","moor","attach","tow","boat","price","weight","ปลา","เก็บ","ปล่อย","ผูก" }

local function hasKeyword(s)
    s = string.lower(s)
    for _, k in ipairs(KEYWORDS) do
        if string.find(s, k, 1, true) then return true end
    end
    return false
end

local function line(...) print(table.concat({...}, " ")) end

---------------------------------------------------------------- 1) ProximityPrompt บนเรือ
line("====== ProximityPrompt ใน Workspace.Vehicles ======")
local Vehicles = workspace:FindFirstChild("Vehicles")
if Vehicles then
    for _, boat in ipairs(Vehicles:GetChildren()) do
        -- เรือของเราน่าจะมี UserId หรือ attribute Owner = ชื่อเรา
        local owner = boat:GetAttribute("Owner") or boat:GetAttribute("OwnerId")
        local mine  = string.find(boat.Name, tostring(LP.UserId), 1, true) ~= nil
                      or owner == LP.Name or owner == LP.UserId
        for _, d in ipairs(boat:GetDescendants()) do
            if d:IsA("ProximityPrompt") then
                line(mine and "[MY BOAT]" or "         ", d:GetFullName(),
                     "| ActionText =", d.ActionText,
                     "| ObjectText =", d.ObjectText,
                     "| Enabled =", tostring(d.Enabled),
                     "| HoldDuration =", tostring(d.HoldDuration))
            end
        end
    end
else
    line("ไม่พบ workspace.Vehicles")
end

---------------------------------------------------------------- 2) Remote ที่เกี่ยวข้อง
line("====== RemoteEvent / RemoteFunction ที่ชื่อเข้าเค้า ======")
for _, root in ipairs({ RS, workspace, LP, LP.Character }) do
    if root then
        for _, d in ipairs(root:GetDescendants()) do
            if (d:IsA("RemoteEvent") or d:IsA("RemoteFunction") or d:IsA("UnreliableRemoteEvent"))
               and hasKeyword(d:GetFullName()) then
                line(d.ClassName, d:GetFullName())
            end
        end
    end
end

---------------------------------------------------------------- 3) UI ป๊อปอัปได้ปลา
line("====== UI: ราคา / น้ำหนัก / ปุ่มเก็บ-ปล่อย (เฉพาะที่มองเห็น) ======")
local function visibleChain(g)
    local p = g
    while p and p ~= PGui do
        if p:IsA("GuiObject") and not p.Visible then return false end
        if p:IsA("ScreenGui") and not p.Enabled then return false end
        p = p.Parent
    end
    return true
end

for _, d in ipairs(PGui:GetDescendants()) do
    if (d:IsA("TextLabel") or d:IsA("TextButton") or d:IsA("TextBox")) and visibleChain(d) then
        local t = d.Text or ""
        local looksPrice  = t:find("฿") or t:find("บาท") or t:lower():find("price") or t:find("ราคา")
        local looksWeight = t:lower():find("kg") or t:find("กก") or t:find("น้ำหนัก")
        local looksBtn    = d:IsA("TextButton") and (hasKeyword(t) or hasKeyword(d.Name))
        if looksPrice or looksWeight or looksBtn or hasKeyword(d.Name) then
            line(d.ClassName, d:GetFullName(), "| Text =", ("%q"):format(t))
        end
    elseif d:IsA("ImageButton") and visibleChain(d) and hasKeyword(d.Name) then
        line("ImageButton", d:GetFullName())
    end
end

---------------------------------------------------------------- 4) (ทางเลือก) ดักดู Remote ที่ถูกยิงจริง
-- เปิดไว้แล้วลองตกปลา/กดเก็บ/กดปล่อย/ผูกเรือด้วยมือ 1 รอบ จะเห็นชื่อ Remote + arguments
local LOG_REMOTES = true
if LOG_REMOTES and hookmetamethod and getnamecallmethod then
    local old
    old = hookmetamethod(game, "__namecall", newcclosure(function(self, ...)
        local m = getnamecallmethod()
        if (m == "FireServer" or m == "InvokeServer") and typeof(self) == "Instance" then
            local args = { ... }
            task.spawn(function()
                local parts = {}
                for i, a in ipairs(args) do
                    parts[i] = typeof(a) == "Instance" and a:GetFullName() or tostring(a)
                end
                print("[REMOTE]", m, self:GetFullName(), "args:", table.concat(parts, ", "))
            end)
        end
        return old(self, ...)
    end))
    line("== เปิดตัวดัก Remote แล้ว: ลองทำเองด้วยมือ 1 รอบแล้วดู [REMOTE] ใน Console ==")
end
