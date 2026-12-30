--[[
    SEA EVENT PC  (Blox Fruits, Sea 3)   by TTK
    Mua thuyền -> ra vùng biển -> tìm Sea Beast / Leviathan / Terrorshark / Piranha / Fish Crew / Ghost
    -> nhân vật ĐỨNG TRÊN NÓC THUYỀN đánh bằng chiêu Z X C V F + đánh thường.

    Phím:  F6 = bật / tắt auto   |   RightShift = ẩn / hiện bảng
    Chỉnh nhanh trước khi chạy:  getgenv().SeaCfg = { Zone = "6", Boat = "Beast Hunter", StandOnRoof = true }
]]

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local VIM = game:GetService("VirtualInputManager")

if not game:IsLoaded() then game.Loaded:Wait() end
local lp = Players.LocalPlayer
if game.PlaceId ~= 7449423635 then
    warn("[SeaEvent] Script này chỉ chạy ở Sea 3 (Third Sea).")
    return
end

local genv = (getgenv and getgenv()) or _G
if genv.SeaEventStop then pcall(genv.SeaEventStop) end

---------------------------------------------------------------- CẤU HÌNH
local DEFAULT = {
    Boat = "Beast Hunter",        -- loại thuyền mua ở bến Tiki
    Zone = "3",                   -- "1".."6" hoặc "inf" (đi thẳng hoài)
    StandOnRoof = true,           -- đứng trên nóc thuyền khi đánh
    Rebuy = true,                 -- thuyền mất / bể thì tự mua lại
    FlySpeed = 250,               -- tốc độ bay ngắn (tới bến, lên thuyền)
    BoatSpeed = 200,              -- tốc độ thuyền
    EngageDist = 260,             -- cách quái bao xa thì dừng thuyền ra đánh
    SkillRange = 700,             -- xa hơn mức này thì chưa xả chiêu
    HitRange = 55,                -- trong tầm này thì xen đánh thường
    Skills = {"Z", "X", "C", "V", "F"},
    Weapons = {"Blox Fruit", "Melee", "Sword"}, -- thứ tự vũ khí xoay vòng
    Hold = 0.12, Gap = 0.08,      -- giữ phím mỗi chiêu / nghỉ giữa 2 chiêu
    FleeHp = 0.3,                 -- máu dưới 30% thì lên ghế chạy xa quái
    Beast = true, Shark = true, Piranha = true, FishCrew = true, Ghost = true,
}
local C = genv.SeaCfg or {}
genv.SeaCfg = C
for k, v in pairs(DEFAULT) do if C[k] == nil then C[k] = v end end

local ZONES = {
    ["1"] = Vector3.new(-21998, 30, -682), ["2"] = Vector3.new(-26780, 30, -822),
    ["3"] = Vector3.new(-31172, 30, -2257), ["4"] = Vector3.new(-34054, 30, -2560),
    ["5"] = Vector3.new(-38887, 30, -2162), ["6"] = Vector3.new(-44541, 30, -1244),
    inf = Vector3.new(-10000000, 31, 37016),
}
local ZONE_ORDER = {"1", "2", "3", "4", "5", "6", "inf"}
local TIKI_DEALER = Vector3.new(-16927.45, 9.08, 433.86)

---------------------------------------------------------------- GAME API
local Remotes = RS:WaitForChild("Remotes")
local CommF = Remotes:WaitForChild("CommF_")
local Net = RS:WaitForChild("Modules"):WaitForChild("Net")
local MouseModule = require(RS:WaitForChild("Mouse"))
local Flags
pcall(function() Flags = require(RS.Modules.Flags) end)
pcall(function() require(RS.Modules.CombatUtil) end)

local ON, token = false, 0
local status = "Đang tắt"
local standConn, driveBV, driveBG, noclipConn
local faceDir = Vector3.new(0, 0, -1)

local function hrp() local c = lp.Character return c and c:FindFirstChild("HumanoidRootPart") end
local function hum() local c = lp.Character return c and c:FindFirstChildOfClass("Humanoid") end
local function alive() return ON and hum() ~= nil and hum().Health > 0 end
local function setStatus(t) status = t end

---------------------------------------------------------------- BAY NGẮN (tới bến, lên ghế)
local function setNoclip(on)
    if noclipConn then noclipConn:Disconnect() noclipConn = nil end
    if on then
        noclipConn = RunService.Stepped:Connect(function()
            local c = lp.Character
            if not c then return end
            for _, p in ipairs(c:GetDescendants()) do
                if p:IsA("BasePart") then p.CanCollide = false end
            end
        end)
    end
end

local function flyTo(getPos, speed, stopIf)
    local r = hrp()
    if not r then return false end
    local hold = Instance.new("BodyVelocity")
    hold.MaxForce, hold.Velocity, hold.Parent = Vector3.one * 1e9, Vector3.zero, r
    setNoclip(true)
    local arrived = false
    while alive() do
        if stopIf and stopIf() then break end
        local dt = math.min(RunService.Heartbeat:Wait(), 1 / 30)
        r = hrp()
        if not r then break end
        local goal = typeof(getPos) == "function" and getPos() or getPos
        local d = goal - r.Position
        if d.Magnitude <= 4 then arrived = true break end
        r.CFrame = r.CFrame.Rotation + (r.Position + d.Unit * math.min(speed * dt, d.Magnitude))
        r.AssemblyLinearVelocity = Vector3.zero
    end
    setNoclip(false)
    hold:Destroy()
    return arrived
end

---------------------------------------------------------------- THUYỀN
local function seatOf(b) return b and b.Parent and b:FindFirstChildWhichIsA("VehicleSeat", true) end

local function ownedBoats()
    local out, boats = {}, workspace:FindFirstChild("Boats")
    for _, b in ipairs(boats and boats:GetChildren() or {}) do
        local o = b:FindFirstChild("Owner")
        if o and (o.Value == lp or tostring(o.Value) == lp.Name) and seatOf(b) then out[#out + 1] = b end
    end
    return out
end

local function myBoat()
    local r = hrp()
    local best, bd = nil, math.huge
    for _, b in ipairs(ownedBoats()) do
        local d = r and (b:GetPivot().Position - r.Position).Magnitude or 0
        if d < bd then best, bd = b, d end
    end
    return best
end

local function buyBoat()
    local r = hrp()
    if not r then return nil end
    if (r.Position - TIKI_DEALER).Magnitude > 100 then
        setStatus("Bay tới ông bán thuyền...")
        if not flyTo(TIKI_DEALER + Vector3.new(0, 3, 4), C.FlySpeed) then return nil end
    end
    local known = {}
    for _, b in ipairs(ownedBoats()) do known[b] = true end
    setStatus("Mua thuyền " .. tostring(C.Boat))
    pcall(function() CommF:InvokeServer("BuyBoat", C.Boat) end)
    for _ = 1, 16 do
        task.wait(0.25)
        for _, b in ipairs(ownedBoats()) do if not known[b] then return b end end
    end
    return myBoat()
end

local function driveStop()
    if driveBV then driveBV:Destroy() driveBV = nil end
    if driveBG then driveBG:Destroy() driveBG = nil end
end

local function drive(seat, vel, look)
    if not (driveBV and driveBV.Parent == seat) then
        driveStop()
        driveBV = Instance.new("BodyVelocity")
        driveBV.MaxForce = Vector3.new(1e8, 0, 1e8)
        driveBV.Parent = seat
        driveBG = Instance.new("BodyGyro")
        driveBG.MaxTorque, driveBG.P, driveBG.D = Vector3.new(0, 1e8, 0), 1e4, 500
        driveBG.Parent = seat
    end
    driveBV.Velocity = vel
    if look and look.Magnitude > 0.1 then
        driveBG.CFrame = CFrame.lookAt(seat.Position, seat.Position + Vector3.new(look.X, 0, look.Z))
    end
end

local function standStop()
    if standConn then standConn:Disconnect() standConn = nil end
end

-- ngồi vào ghế lái (lúc cần chạy thuyền)
local function sit(boat)
    standStop()
    local seat = seatOf(boat)
    local h = hum()
    if not (seat and h) then return false end
    if h.SeatPart == seat then return true end
    pcall(function() seat.Disabled = false end)
    for _ = 1, 3 do
        setStatus("Lên ghế lái thuyền...")
        flyTo(function() return seat.Position + Vector3.new(0, 3, 0) end, C.FlySpeed, function()
            local r = hrp()
            return r ~= nil and (r.Position - seat.Position).Magnitude < 5
        end)
        h = hum()
        if not h then return false end
        pcall(function() seat:Sit(h) end)
        task.wait(0.5)
        if h.SeatPart == seat then return true end
    end
    return false
end

-- đứng trên NÓC thuyền: bắn tia từ trên xuống lấy điểm cao nhất của thuyền, rồi ghim người vào đó theo thuyền
local function roofOffset(boat)
    local cf, size = boat:GetBoundingBox()
    local rp = RaycastParams.new()
    rp.FilterType = Enum.RaycastFilterType.Include
    rp.FilterDescendantsInstances = {boat}
    local origin = cf.Position + Vector3.new(0, size.Y + 40, 0)
    local hit = workspace:Raycast(origin, Vector3.new(0, -(size.Y + 80), 0), rp)
    local top = hit and hit.Position or (cf.Position + Vector3.new(0, size.Y / 2, 0))
    return boat:GetPivot():ToObjectSpace(CFrame.new(top + Vector3.new(0, 3.2, 0)))
end

local function standOnRoof(boat)
    standStop()
    local seat = seatOf(boat)
    local h = hum()
    if not (seat and h) then return false end
    if h.SeatPart then
        pcall(function() seat.Disabled = true end)
        h.Sit = false
        h.Jump = true
        task.wait(0.25)
    end
    local off = roofOffset(boat)
    standConn = RunService.Heartbeat:Connect(function()
        local r = hrp()
        if not (r and boat.Parent) then return end
        local pos = (boat:GetPivot() * off).Position
        r.CFrame = CFrame.lookAt(pos, pos + faceDir)
        r.AssemblyLinearVelocity = Vector3.zero
    end)
    return true
end

---------------------------------------------------------------- QUÁI BIỂN
local KINDS = {
    {key = "Beast", words = {"seabeast", "sea beast", "leviathan", "kitsune"}},
    {key = "Shark", words = {"terrorshark", "shark"}},
    {key = "Piranha", words = {"piranha"}},
    {key = "FishCrew", words = {"fish crew", "fishcrew", "fishboat", "fish boat"}},
    {key = "Ghost", words = {"ghost", "haunted"}},
}
local function kindOf(name)
    local n = name:lower()
    for _, k in ipairs(KINDS) do
        if C[k.key] then
            for _, w in ipairs(k.words) do if n:find(w, 1, true) then return k.key end end
        end
    end
end

local function partOf(m)
    return m:FindFirstChild("HumanoidRootPart") or m.PrimaryPart or m:FindFirstChildWhichIsA("BasePart", true)
end

local function findTargets(from)
    local list = {}
    local function scan(folder, forceBeast)
        for _, m in ipairs(folder and folder:GetChildren() or {}) do
            if m:IsA("Model") then
                local kind = forceBeast and "Beast" or kindOf(m.Name)
                local h = m:FindFirstChildOfClass("Humanoid")
                local p = partOf(m)
                if kind and p and (not h or h.Health > 0) and p.Position.Y < 120 then
                    local d = (p.Position - from).Magnitude
                    if d < 2500 then list[#list + 1] = {m = m, p = p, d = d, kind = kind} end
                end
            end
        end
    end
    scan(workspace:FindFirstChild("SeaBeasts"), true)
    scan(workspace:FindFirstChild("Enemies"), false)
    table.sort(list, function(a, b) return a.d < b.d end)
    return list
end

---------------------------------------------------------------- ĐÁNH
local function equip(tip)
    local c, h = lp.Character, hum()
    if not (c and h) then return false end
    local cur = c:FindFirstChildOfClass("Tool")
    if cur and cur.ToolTip == tip then return true end
    for _, t in ipairs(lp.Backpack:GetChildren()) do
        if t:IsA("Tool") and t.ToolTip == tip then
            h:EquipTool(t)
            task.wait(0.12)
            return true
        end
    end
    return false
end

local function skillReady(key)
    local ok, res = pcall(function()
        local list = lp.PlayerGui.Main.SkillsLayer:FindFirstChild("SkillList", true)
        local s = list and list:FindFirstChild(key)
        return s ~= nil and s.Title.TextColor3 == Color3.new(1, 1, 1) and s.Cooldown.Size.X.Scale <= 0
    end)
    return ok and res
end

-- xả chiêu nhắm đúng vào quái (ghi đè Mouse.Hit trong lúc bấm phím)
local function cast(key, part)
    local mt = getmetatable(MouseModule)
    if not mt then return end
    local origIndex, origHit = mt.__index, rawget(MouseModule, "Hit")
    rawset(MouseModule, "Hit", nil)
    mt.__index = function(self, k)
        if k ~= "Hit" then return origIndex(self, k) end
        return part.CFrame
    end
    mt.__newindex = function(self, k, v)
        if k ~= "Hit" then rawset(self, k, v) return end
        origHit = v
    end
    VIM:SendKeyEvent(true, Enum.KeyCode[key], false, game)
    task.wait(C.Hold)
    VIM:SendKeyEvent(false, Enum.KeyCode[key], false, game)
    task.wait(C.Gap)
    mt.__index, mt.__newindex = origIndex, nil
    rawset(MouseModule, "Hit", origHit)
end

local function hit(part)
    pcall(function()
        Net["RE/RegisterAttack"]:FireServer(0)
        if Flags and Flags.COMBAT_REMOTE_THREAD then
            getsenv(Net)._G.SendHitsToServer(part, {})
        else
            Net["RE/RegisterHit"]:FireServer(part, {})
        end
    end)
end

local weaponIdx = 1
local function attack(t)
    local r = hrp()
    if not r then return end
    local flat = t.p.Position - r.Position
    if Vector3.new(flat.X, 0, flat.Z).Magnitude > 1 then faceDir = Vector3.new(flat.X, 0, flat.Z).Unit end
    for _ = 1, #C.Weapons do
        local tip = C.Weapons[weaponIdx]
        weaponIdx = weaponIdx % #C.Weapons + 1
        if equip(tip) then
            if t.d <= C.HitRange then hit(t.p) end
            if t.d <= C.SkillRange then
                for _, key in ipairs(C.Skills) do
                    if not (alive() and t.m.Parent) then return end
                    if skillReady(key) then cast(key, t.p) end
                end
            end
            return
        end
    end
end

---------------------------------------------------------------- VÒNG LẶP CHÍNH
local function sailTo(boat, goal, stopFn, label)
    if not sit(boat) then return false end
    local seat = seatOf(boat)
    while alive() and seat and seat.Parent do
        local h = hum()
        if h and h.SeatPart ~= seat then pcall(function() seat:Sit(h) end) end
        if stopFn and stopFn() then break end
        local d = Vector3.new(goal.X - seat.Position.X, 0, goal.Z - seat.Position.Z)
        if d.Magnitude < 120 then break end
        setStatus(string.format("%s (%d studs)", label, math.floor(d.Magnitude)))
        drive(seat, d.Unit * C.BoatSpeed, d)
        task.wait(0.1)
    end
    if seat then drive(seat, Vector3.zero) end
    return true
end

local function mainLoop(myToken)
    local boat
    local fleeing = false
    while ON and token == myToken do
        task.wait(0.15)
        local h, r = hum(), hrp()
        if not (h and r and h.Health > 0) then
            setStatus("Đã chết, chờ hồi sinh...")
            standStop() driveStop()
            task.wait(2)
            boat = nil
            continue
        end

        if not (boat and boat.Parent and seatOf(boat)) then
            standStop() driveStop()
            local hadBoat = boat ~= nil
            boat = myBoat()
            if not boat then
                if hadBoat and not C.Rebuy then
                    setStatus("Thuyền mất, đã tắt tự mua lại")
                    task.wait(1)
                    continue
                end
                boat = buyBoat()
                if not boat then task.wait(1) continue end
            end
        end
        local seat = seatOf(boat)
        local bpos = boat:GetPivot().Position
        local targets = findTargets(bpos)
        local t = targets[1]

        if h.Health < h.MaxHealth * C.FleeHp and t then
            fleeing = true
        elseif fleeing and h.Health > h.MaxHealth * 0.7 then
            fleeing = false
        end

        if fleeing then
            local away = (bpos - t.p.Position)
            sailTo(boat, bpos + Vector3.new(away.X, 0, away.Z).Unit * 900, function() return not ON or h.Health > h.MaxHealth * 0.7 end, "Máu thấp, chạy khỏi quái")
        elseif t then
            if t.d > C.EngageDist and t.d < 2500 then
                -- quái còn xa: ngồi lái thuyền lại gần
                sailTo(boat, t.p.Position, function()
                    local nt = findTargets(seat.Position)[1]
                    return not nt or nt.d <= C.EngageDist
                end, "Chạy tới " .. t.kind)
            else
                setStatus(string.format("Đánh %s (%d studs)%s", t.kind, math.floor(t.d), C.StandOnRoof and " - đứng trên nóc" or ""))
                if C.StandOnRoof then
                    if not standConn then standOnRoof(boat) end
                else
                    standStop()
                    sit(boat)
                end
                if seat then drive(seat, Vector3.zero) end
                attack(t)
            end
        else
            -- không có quái: ra đúng vùng biển, đi tuần tới khi có quái xuất hiện
            standStop()
            local zone = ZONES[tostring(C.Zone)] or ZONES["3"]
            local d = Vector3.new(zone.X - bpos.X, 0, zone.Z - bpos.Z).Magnitude
            if tostring(C.Zone) == "inf" or d > 200 then
                sailTo(boat, zone, function()
                    return not ON or findTargets(seat.Position)[1] ~= nil
                end, "Ra vùng biển " .. tostring(C.Zone))
            else
                setStatus("Đang chờ sự kiện biển ở vùng " .. tostring(C.Zone))
                if C.StandOnRoof then
                    if not standConn then standOnRoof(boat) end
                else
                    sit(boat)
                end
                task.wait(0.5)
            end
        end
    end
    standStop() driveStop() setNoclip(false)
end

local function setOn(v)
    if ON == v then return end
    ON = v
    token += 1
    if v then
        setStatus("Bắt đầu...")
        task.spawn(mainLoop, token)
    else
        standStop() driveStop() setNoclip(false)
        setStatus("Đang tắt")
    end
end

---------------------------------------------------------------- BẢNG ĐIỀU KHIỂN (PC)
local parent = (gethui and gethui()) or game:GetService("CoreGui")
if not pcall(function() Instance.new("Folder", parent):Destroy() end) then parent = lp:WaitForChild("PlayerGui") end
local gui = Instance.new("ScreenGui")
gui.Name, gui.ResetOnSpawn, gui.DisplayOrder = "SeaEventPC", false, 9999
gui.Parent = parent

local RGB = Color3.fromRGB
local panel = Instance.new("Frame")
panel.Size, panel.Position = UDim2.fromOffset(250, 236), UDim2.fromOffset(20, 120)
panel.BackgroundColor3, panel.BorderSizePixel, panel.Active = RGB(18, 22, 34), 0, true
panel.Parent = gui
Instance.new("UICorner", panel).CornerRadius = UDim.new(0, 12)
local st = Instance.new("UIStroke", panel)
st.Color, st.Thickness = RGB(56, 189, 248), 1.4

local function text(parentF, str, size, pos, sz, font, col)
    local l = Instance.new("TextLabel")
    l.BackgroundTransparency, l.Text, l.TextSize, l.Position, l.Size = 1, str, size, pos, sz
    l.Font, l.TextColor3, l.TextXAlignment = font or Enum.Font.GothamMedium, col or RGB(235, 240, 250), Enum.TextXAlignment.Left
    l.Parent = parentF
    return l
end

text(panel, "SEA EVENT PC  •  TTK", 14, UDim2.fromOffset(12, 8), UDim2.fromOffset(226, 20), Enum.Font.GothamBold)
local stLbl = text(panel, "Đang tắt", 11, UDim2.fromOffset(12, 30), UDim2.fromOffset(226, 30), nil, RGB(150, 160, 185))
stLbl.TextWrapped, stLbl.TextYAlignment = true, Enum.TextYAlignment.Top

local function button(y, label, cb)
    local b = Instance.new("TextButton")
    b.Position, b.Size = UDim2.fromOffset(12, y), UDim2.fromOffset(226, 30)
    b.BackgroundColor3, b.AutoButtonColor, b.BorderSizePixel = RGB(34, 42, 64), false, 0
    b.Font, b.TextSize, b.TextColor3, b.Text = Enum.Font.GothamBold, 12, RGB(235, 240, 250), label
    b.Parent = panel
    Instance.new("UICorner", b).CornerRadius = UDim.new(0, 8)
    b.MouseButton1Click:Connect(function() cb(b) end)
    return b
end

local function flagText(name, on) return name .. ": " .. (on and "BẬT" or "TẮT") end
local bMain = button(66, "▶  BẬT AUTO SEA EVENT  (F6)", function() setOn(not ON) end)
local bRoof = button(102, flagText("Đứng trên nóc thuyền", C.StandOnRoof), function(b)
    C.StandOnRoof = not C.StandOnRoof
    b.Text = flagText("Đứng trên nóc thuyền", C.StandOnRoof)
    standStop()
end)
local bZone = button(138, "Vùng biển: " .. tostring(C.Zone), function(b)
    local idx = table.find(ZONE_ORDER, tostring(C.Zone)) or 3
    C.Zone = ZONE_ORDER[idx % #ZONE_ORDER + 1]
    b.Text = "Vùng biển: " .. tostring(C.Zone) .. (C.Zone == "inf" and "  (đi thẳng hoài)" or "")
end)
local bRebuy = button(174, flagText("Tự mua lại thuyền", C.Rebuy), function(b)
    C.Rebuy = not C.Rebuy
    b.Text = flagText("Tự mua lại thuyền", C.Rebuy)
end)
text(panel, "Quái: Sea Beast, Leviathan, Terrorshark, Piranha, Fish Crew, Ghost", 10, UDim2.fromOffset(12, 208), UDim2.fromOffset(226, 24), nil, RGB(120, 130, 155)).TextWrapped = true

task.spawn(function()
    while gui.Parent do
        stLbl.Text = status
        bMain.Text = ON and "■  TẮT AUTO SEA EVENT  (F6)" or "▶  BẬT AUTO SEA EVENT  (F6)"
        bMain.BackgroundColor3 = ON and RGB(150, 40, 60) or RGB(34, 42, 64)
        task.wait(0.4)
    end
end)

-- kéo bảng bằng chuột
do
    local dragging, startPos, startInput
    panel.InputBegan:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 then dragging, startPos, startInput = true, panel.Position, i.Position end
    end)
    UIS.InputChanged:Connect(function(i)
        if dragging and i.UserInputType == Enum.UserInputType.MouseMovement then
            local d = i.Position - startInput
            panel.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
        end
    end)
    UIS.InputEnded:Connect(function(i) if i.UserInputType == Enum.UserInputType.MouseButton1 then dragging = false end end)
end

local keyConn = UIS.InputBegan:Connect(function(i, gp)
    if gp then return end
    if i.KeyCode == Enum.KeyCode.F6 then setOn(not ON)
    elseif i.KeyCode == Enum.KeyCode.RightShift then panel.Visible = not panel.Visible end
end)

genv.SeaEventStop = function()
    setOn(false)
    keyConn:Disconnect()
    gui:Destroy()
end
