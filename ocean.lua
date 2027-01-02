-- Ocean Floor auto-join + auto-fight for RPG Simulator (Raids place 128090070949482)
-- Reads boss telegraph shapes from workspace.misc, dodges on the fly, and
-- prioritises buff skills before the damage skill.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local VIM = game:GetService("VirtualInputManager")
local RS = game:GetService("ReplicatedStorage")
local env = (typeof(getgenv) == "function" and getgenv()) or _G

if env.OceanAuto and env.OceanAuto.Destroy then
    pcall(env.OceanAuto.Destroy)
end

local LP = Players.LocalPlayer
local boot = env.SIMAutoConfig or {}
local Hardcore = boot.hardcore == true
local Events = RS.Shared.Remotes.Events
local attackRemote = Events:FindFirstChild("attack") or Events.attack

local CFG = {
    FlySpeed = 235,
    SafeHover = 46.0,      -- root height above floor; above boss attack vertical reach
    DiveHover = 16.0,      -- fallback dive height above floor
    SafeOrbitRadius = 14,
    SafeOrbitSpeed = 80,
    DiveRadius = 8,
    VerticalSpeed = 800,
    DiveHold = 0.22,
    DiveSettleMin = 0.18,
    DiveSettleMax = 0.30,
    DiveSettleExtra = 0.12,
    DiveClearPad = 6.0,
    DiveAbortPad = 10.0,
    DiveTimeout = 1.35,
    PreDiveLead = 0.28,
    BuffPreCastLead = 0.75,
    BuffHoldWindow = 1.2,
    BuffCastGap = 0.20,
    BuffRejectBackoff = 0.8,
    SlashInterval = 0.20,
    AttackRadius = 6.0,
    AttackOrbitSpeed = 55,
    AttackHeight = 7.0,
    AttackRangeMargin = 0.8,
    CastFreeze = 0.08,
    AttackRange = 34,
    HazardPad = 18.0,
    HazardLookahead = 0.14,
    LingerTime = 0.35,
    RangePad = 0.5,
    MaxLeash = 68,
    CenterRadius = 105,
    DecisionInterval = 0.035,
    SkillSyncHold = 1.25,
    MinEnragedHp = 0.205,
    EmergencyHp = 0.15,
    EmergencyRecoverHp = 0.24,
    UseEnraged = not (boot and boot.useEnraged == false),
    InstantRetry = true,
    RetryDelay = 0.35,
    FPSCap = 240,
    SuperOptimize = true,
    CleanupInterval = 1.0,
    ShowUI = true,
}

local Auto = {}
local State = {
    running = true,
    active = false,
    mode = "wait",
    hp = 0,
    maxHp = 0,
    bossHp = 0,
    bossMax = 0,
    bossPct = 0,
    targetName = nil,
    hazards = 0,
    deaths = 0,
    hits = {},
    deathLog = {},
    hazardMeta = setmetatable({}, { __mode = "k" }),
    hazardsList = {},
    lingering = {},
    targetRadius = 0,
    dmgRange = nil,
    phase = "safe",
    wantDive = false,
    diveCast = false,
    diveCastAt = 0,
    diveEndAt = 0,
    diveStartAt = 0,
    diveCooldown = 0,
    diveRadius = CFG.DiveRadius,
    diveAngle = 0,
    divePoint = nil,
    divePreHp = 0,
    diveLowAt = nil,
    frozenPos = nil,
    pingSec = 0.08,
    diveSettle = 0.14,
    preDiveLead = CFG.PreDiveLead,
    buffLead = CFG.BuffPreCastLead,
    lastPingSample = 0,
    buffBlockUntil = 0,
    roundStartAt = nil,
    lastClearSeconds = nil,
    clearLog = {},
    enragedUntil = 0,
    calamityUntil = 0,
    selfDrops = 0,
    bossHits = {},
    dropLog = {},
    attempts = 0,
    wins = 0,
    lastWinRound = nil,
    raidRound = 0,
    raidStatus = nil,
    finishReason = nil,
    lastRetryAt = 0,
    retryAttempts = 0,
    retryLog = {},
    retryKey = nil,
    retryKeyAt = 0,
    lastRestartCheck = 0,
    lastRestartClick = 0,
    restartClicks = 0,
    sessionStart = os.clock(),
    rimeValue = nil,
    rimeLast = nil,
    rimeEarned = 0,
    connections = {},
    castConns = {},
    castQueue = {},
    skillDefs = {},
    orbitDir = 1,
    orbitFlipAt = 0,
    lastDecision = 0,
    nextCastAt = 0,
    nextComboAt = 0,
    holdingMouse = false,
    nextMouseAt = 0,
    nextSlashAt = 0,
    lastSkill = nil,
    rejected = 0,
    lastRejected = nil,
    qAttempts = 0,
    qHits = 0,
    qMisses = 0,
    qMissLog = {},
    pendingCast = nil,
    emergency = false,
    emergencyLog = {},
    hoverRoot = nil,
    flyChar = nil,
    stableChar = nil,
    anchoredRoot = nil,
    groundRootY = nil,
    noclip = true,
    originalCollide = setmetatable({}, { __mode = "k" }),
    targetPoint = nil,
    arenaCenter = nil,
    lastError = nil,
    ui = nil,
    uiRefs = nil,
    uiAccum = 0,
    prevHp = nil,
    lastHitAt = 0,
}

local function track(conn)
    State.connections[#State.connections + 1] = conn
    return conn
end

local function serverNow()
    return workspace:GetServerTimeNow()
end

local function readPingSec()
    local ok, value = pcall(function()
        return game:GetService("Stats").Network.ServerStatsItem["Data Ping"]:GetValue()
    end)
    if ok and type(value) == "number" and value > 0 then
        return value / 1000
    end
    return 0.08
end

local function flat(v)
    return Vector3.new(v.X, 0, v.Z)
end

local function dist2D(a, b)
    local dx = a.X - b.X
    local dz = a.Z - b.Z
    return math.sqrt(dx * dx + dz * dz)
end

local function getCharacter()
    local char = LP.Character
    if not char or not char.Parent then
        return nil, nil, nil
    end
    local hum = char:FindFirstChildOfClass("Humanoid")
    local root = char:FindFirstChild("HumanoidRootPart")
    return char, hum, root
end

local function recordWin(round)
    round = tonumber(round) or State.raidRound or 0
    if State.lastWinRound == round then
        return
    end
    State.lastWinRound = round
    State.wins = (State.wins or 0) + 1
end

local function getRimeCoins()
    local stats = LP:FindFirstChild("Stats")
    if not stats then
        return nil
    end
    local v = stats:FindFirstChild("WINTER2026") or stats:FindFirstChild("SnowflakesCollected")
    if v and v:IsA("ValueBase") then
        local n = tonumber(v.Value)
        if n then
            return n
        end
    end
    return nil
end

-- Input helpers (VIM primary, native executor fallbacks for Arceus X) --------

local function nativeMouse(down)
    local ok = false
    pcall(function()
        if down then
            if type(mouse1down) == "function" then
                mouse1down()
                ok = true
            elseif type(mouse1press) == "function" then
                mouse1press()
                ok = true
            end
        else
            if type(mouse1up) == "function" then
                mouse1up()
                ok = true
            elseif type(mouse1release) == "function" then
                mouse1release()
                ok = true
            end
        end
    end)
    return ok
end

local function startMouseHold()
    if State.holdingMouse then
        return
    end
    State.holdingMouse = true
    local mobile = UIS.TouchEnabled and not UIS.KeyboardEnabled
    if mobile and nativeMouse(true) then
        State.nativeMouse = true
        return
    end
    State.nativeMouse = false
    local ok = pcall(function()
        VIM:SendMouseButtonEvent(0, 0, 0, true, game, 0)
    end)
    if not ok then
        State.nativeMouse = nativeMouse(true)
    end
end

local function releaseMouse()
    if not State.holdingMouse then
        return
    end
    State.holdingMouse = false
    if State.nativeMouse then
        nativeMouse(false)
        State.nativeMouse = false
        return
    end
    local ok = pcall(function()
        VIM:SendMouseButtonEvent(0, 0, 0, false, game, 0)
    end)
    if not ok then
        nativeMouse(false)
    end
end

local function ensureMouseHold(now)
    if not State.holdingMouse or now >= (State.nextMouseAt or 0) then
        if State.holdingMouse then
            State.holdingMouse = false
        end
        startMouseHold()
        State.nextMouseAt = now + 2.0
    end
end

local function pressKey(key)
    local mobile = UIS.TouchEnabled and not UIS.KeyboardEnabled
    local nativeKey = false
    if mobile and type(keypress) == "function" then
        nativeKey = pcall(keypress, key)
    elseif mobile and type(keytap) == "function" then
        pcall(keytap, key)
        return
    end
    if not nativeKey then
        local ok = pcall(function()
            VIM:SendKeyEvent(true, key, false, game)
        end)
        if not ok then
            pcall(function()
                if type(keypress) == "function" then
                    nativeKey = keypress(key)
                elseif type(keytap) == "function" then
                    keytap(key)
                end
            end)
        end
    end
    task.delay(0.12, function()
        if nativeKey then
            pcall(function()
                if type(keyrelease) == "function" then
                    keyrelease(key)
                end
            end)
            return
        end
        local okUp = pcall(function()
            VIM:SendKeyEvent(false, key, false, game)
        end)
        if not okUp then
            pcall(function()
                if type(keyrelease) == "function" then
                    keyrelease(key)
                end
            end)
        end
    end)
end

-- Cleanup / FPS -------------------------------------------------------------

local function stripEffects()
    if not CFG.SuperOptimize then
        return
    end
    local misc = workspace:FindFirstChild("misc")
    pcall(function()
        for _, d in ipairs(workspace:GetDescendants()) do
            local cls = d.ClassName
            if cls == "ParticleEmitter" or cls == "Beam" or cls == "Trail" or cls == "Highlight"
                or cls == "Fire" or cls == "Smoke" or cls == "Sparkles" or cls == "SelectionBox" then
                if not (misc and d:IsDescendantOf(misc)) then
                    if d.Enabled then
                        pcall(function()
                            d.Enabled = false
                        end)
                    end
                end
            end
        end
    end)
end

local function applyFPS()
    if setfpscap then
        pcall(setfpscap, CFG.FPSCap)
    end
end

-- HUD -----------------------------------------------------------------------

local function fmtInt(n)
    n = math.floor(tonumber(n) or 0)
    local rev = string.reverse(tostring(math.abs(n)))
    rev = string.gsub(rev, "(%d%d%d)", "%1,")
    local out = string.reverse(rev)
    if out:sub(1, 1) == "," then
        out = out:sub(2)
    end
    if n < 0 then
        out = "-" .. out
    end
    return out
end

local function fmtCompact(n)
    n = tonumber(n) or 0
    local a = math.abs(n)
    if a >= 1e9 then
        return string.format("%.2fB", n / 1e9)
    elseif a >= 1e6 then
        return string.format("%.2fM", n / 1e6)
    elseif a >= 1e3 then
        return string.format("%.1fk", n / 1e3)
    end
    return string.format("%d", math.floor(n + 0.5))
end

local function fmtDuration(sec)
    sec = math.max(0, math.floor(tonumber(sec) or 0))
    local h = math.floor(sec / 3600)
    local m = math.floor((sec % 3600) / 60)
    local s = sec % 60
    if h > 0 then
        return string.format("%d:%02d:%02d", h, m, s)
    end
    return string.format("%02d:%02d", m, s)
end

local function updateUI()
    local refs = State.uiRefs
    if not refs then
        return
    end
    local nowClock = os.clock()
    local uptime = math.max(0, nowClock - (State.sessionStart or nowClock))
    local rime = getRimeCoins()
    if rime then
        if State.rimeLast ~= nil then
            local delta = rime - State.rimeLast
            if delta > 0 then
                State.rimeEarned = (State.rimeEarned or 0) + delta
            end
        end
        State.rimeLast = rime
        State.rimeValue = rime
    end
    local rate = uptime > 0.75 and ((State.rimeEarned or 0) * 3600 / uptime) or 0

    refs.uptime.Text = fmtDuration(uptime)
    refs.attempts.Text = tostring(State.attempts or 0)
    refs.rime.Text = fmtInt(State.rimeValue or 0)
    refs.rate.Text = (rate > 0 and "+" or "") .. fmtCompact(rate) .. "/h"
    refs.wins.Text = tostring(State.wins or 0)
    refs.boss.Text = string.format("%.1f%%", math.clamp(tonumber(State.bossPct) or 0, 0, 100))

    local status, color
    if State.lastError then
        status, color = "ERROR", Color3.fromRGB(255, 95, 115)
    elseif State.finishReason then
        status, color = "RETRY", Color3.fromRGB(255, 196, 87)
    elseif State.raidStatus == "Running" and State.active then
        status, color = "LIVE", Color3.fromRGB(92, 235, 165)
    elseif State.raidStatus == "Running" then
        status, color = "ARMED", Color3.fromRGB(92, 198, 255)
    else
        status, color = tostring(State.raidStatus or "IDLE"):upper():sub(1, 7), Color3.fromRGB(150, 165, 190)
    end
    refs.status.Text = status
    refs.status.TextColor3 = color
    refs.pill.BackgroundColor3 = color
    refs.dot.BackgroundColor3 = color

    local hp = math.max(0, State.hp or 0)
    refs.footer.Text = string.format(
        "ROUND %s  |  HP %s  |  DEATHS %d  |  %s",
        tostring(State.raidRound or 0),
        fmtCompact(hp),
        State.deaths or 0,
        Hardcore and "HARDCORE" or "NORMAL"
    )
end

local function buildUI()
    if not CFG.ShowUI then
        return
    end
    local gui = Instance.new("ScreenGui")
    gui.Name = "OceanAutoUI"
    gui.ResetOnSpawn = false
    gui.IgnoreGuiInset = true
    gui.DisplayOrder = 99998
    gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

    local parent = LP:FindFirstChild("PlayerGui") or LP
    if type(gethui) == "function" then
        local ok, hui = pcall(gethui)
        if ok and typeof(hui) == "Instance" then
            parent = hui
        end
    end
    if type(protect_gui) == "function" then
        pcall(protect_gui, gui)
    elseif syn and type(syn.protect_gui) == "function" then
        pcall(syn.protect_gui, gui)
    end
    local parentOk = pcall(function()
        gui.Parent = parent
    end)
    if not parentOk then
        gui.Parent = LP:FindFirstChild("PlayerGui") or LP
    end

    local frame = Instance.new("Frame")
    frame.Name = "Panel"
    frame.Size = UDim2.fromOffset(310, 226)
    frame.Position = UDim2.fromOffset(14, 54)
    frame.BackgroundColor3 = Color3.fromRGB(13, 18, 30)
    frame.BackgroundTransparency = 0.04
    frame.BorderSizePixel = 0
    frame.ClipsDescendants = false
    frame.Parent = gui

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 14)
    corner.Parent = frame
    local bgGrad = Instance.new("UIGradient")
    bgGrad.Rotation = 90
    bgGrad.Color = ColorSequence.new(Color3.fromRGB(18, 32, 46), Color3.fromRGB(9, 13, 23))
    bgGrad.Parent = frame
    local stroke = Instance.new("UIStroke")
    stroke.Thickness = 1
    stroke.Color = Color3.fromRGB(82, 142, 165)
    stroke.Transparency = 0.62
    stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    stroke.Parent = frame

    local accent = Instance.new("Frame")
    accent.Size = UDim2.new(1, -28, 0, 2)
    accent.Position = UDim2.fromOffset(14, 0)
    accent.BackgroundColor3 = Color3.fromRGB(70, 225, 205)
    accent.BorderSizePixel = 0
    accent.Parent = frame
    local accentCorner = Instance.new("UICorner")
    accentCorner.CornerRadius = UDim.new(0, 1)
    accentCorner.Parent = accent
    local accentGrad = Instance.new("UIGradient")
    accentGrad.Color = ColorSequence.new(Color3.fromRGB(70, 225, 205), Color3.fromRGB(86, 150, 255))
    accentGrad.Parent = accent

    local header = Instance.new("Frame")
    header.Name = "DragHandle"
    header.Active = true
    header.BackgroundTransparency = 1
    header.Size = UDim2.new(1, -94, 0, 44)
    header.Position = UDim2.fromOffset(0, 0)
    header.Parent = frame

    local logo = Instance.new("Frame")
    logo.Size = UDim2.fromOffset(26, 26)
    logo.Position = UDim2.fromOffset(12, 9)
    logo.BackgroundColor3 = Color3.fromRGB(70, 225, 205)
    logo.BorderSizePixel = 0
    logo.Parent = frame
    local logoCorner = Instance.new("UICorner")
    logoCorner.CornerRadius = UDim.new(0, 8)
    logoCorner.Parent = logo
    local logoGrad = Instance.new("UIGradient")
    logoGrad.Rotation = 45
    logoGrad.Color = ColorSequence.new(Color3.fromRGB(70, 225, 205), Color3.fromRGB(86, 150, 255))
    logoGrad.Parent = logo
    local logoText = Instance.new("TextLabel")
    logoText.Size = UDim2.new(1, 0, 1, 0)
    logoText.BackgroundTransparency = 1
    logoText.Font = Enum.Font.GothamBold
    logoText.TextSize = 15
    logoText.TextColor3 = Color3.fromRGB(255, 255, 255)
    logoText.Text = "O"
    logoText.Parent = logo

    local title = Instance.new("TextLabel")
    title.BackgroundTransparency = 1
    title.Position = UDim2.fromOffset(46, 6)
    title.Size = UDim2.fromOffset(150, 18)
    title.Font = Enum.Font.GothamBold
    title.TextSize = 13
    title.TextColor3 = Color3.fromRGB(240, 246, 255)
    title.TextXAlignment = Enum.TextXAlignment.Left
    title.Text = "OCEAN FLOOR"
    title.Parent = frame

    local subtitle = Instance.new("TextLabel")
    subtitle.BackgroundTransparency = 1
    subtitle.Position = UDim2.fromOffset(46, 23)
    subtitle.Size = UDim2.fromOffset(150, 12)
    subtitle.Font = Enum.Font.GothamMedium
    subtitle.TextSize = 8
    subtitle.TextColor3 = Color3.fromRGB(125, 155, 185)
    subtitle.TextXAlignment = Enum.TextXAlignment.Left
    subtitle.Text = Hardcore and "AUTO FARM  /  HARDCORE" or "AUTO FARM  /  NORMAL"
    subtitle.Parent = frame

    local pill = Instance.new("Frame")
    pill.Size = UDim2.fromOffset(58, 20)
    pill.Position = UDim2.new(1, -88, 0, 12)
    pill.BackgroundColor3 = Color3.fromRGB(92, 235, 165)
    pill.BackgroundTransparency = 0.82
    pill.BorderSizePixel = 0
    pill.Parent = frame
    local pillCorner = Instance.new("UICorner")
    pillCorner.CornerRadius = UDim.new(0, 10)
    pillCorner.Parent = pill
    local dot = Instance.new("Frame")
    dot.Size = UDim2.fromOffset(6, 6)
    dot.Position = UDim2.fromOffset(9, 7)
    dot.BackgroundColor3 = Color3.fromRGB(92, 235, 165)
    dot.BorderSizePixel = 0
    dot.Parent = pill
    local dotCorner = Instance.new("UICorner")
    dotCorner.CornerRadius = UDim.new(0, 3)
    dotCorner.Parent = dot
    local status = Instance.new("TextLabel")
    status.BackgroundTransparency = 1
    status.Position = UDim2.fromOffset(19, 0)
    status.Size = UDim2.fromOffset(37, 20)
    status.Font = Enum.Font.GothamBold
    status.TextSize = 9
    status.TextColor3 = Color3.fromRGB(92, 235, 165)
    status.TextXAlignment = Enum.TextXAlignment.Left
    status.Text = "IDLE"
    status.Parent = pill

    local close = Instance.new("TextButton")
    close.Size = UDim2.fromOffset(20, 20)
    close.Position = UDim2.new(1, -27, 0, 12)
    close.BackgroundTransparency = 1
    close.Font = Enum.Font.GothamBold
    close.TextSize = 14
    close.TextColor3 = Color3.fromRGB(135, 155, 185)
    close.Text = "x"
    close.AutoButtonColor = false
    close.ZIndex = 6
    close.Parent = frame
    close.Activated:Connect(function()
        if Auto.Destroy then
            pcall(Auto.Destroy)
        end
    end)

    local function makeCard(x, y, labelText, valueText, accentColor, valueColor)
        local card = Instance.new("Frame")
        card.Size = UDim2.fromOffset(139, 45)
        card.Position = UDim2.fromOffset(x, y)
        card.BackgroundColor3 = Color3.fromRGB(21, 31, 46)
        card.BackgroundTransparency = 0.12
        card.BorderSizePixel = 0
        card.Parent = frame
        local c = Instance.new("UICorner")
        c.CornerRadius = UDim.new(0, 9)
        c.Parent = card
        local st = Instance.new("UIStroke")
        st.Thickness = 1
        st.Color = Color3.fromRGB(70, 105, 130)
        st.Transparency = 0.78
        st.Parent = card
        local bar = Instance.new("Frame")
        bar.Size = UDim2.fromOffset(2, 24)
        bar.Position = UDim2.fromOffset(0, 10)
        bar.BackgroundColor3 = accentColor
        bar.BorderSizePixel = 0
        bar.Parent = card
        local bc = Instance.new("UICorner")
        bc.CornerRadius = UDim.new(0, 1)
        bc.Parent = bar
        local lbl = Instance.new("TextLabel")
        lbl.BackgroundTransparency = 1
        lbl.Position = UDim2.fromOffset(10, 5)
        lbl.Size = UDim2.fromOffset(122, 11)
        lbl.Font = Enum.Font.GothamMedium
        lbl.TextSize = 9
        lbl.TextColor3 = Color3.fromRGB(135, 152, 180)
        lbl.TextXAlignment = Enum.TextXAlignment.Left
        lbl.Text = labelText
        lbl.Parent = card
        local val = Instance.new("TextLabel")
        val.BackgroundTransparency = 1
        val.Position = UDim2.fromOffset(10, 18)
        val.Size = UDim2.fromOffset(119, 21)
        val.Font = Enum.Font.GothamBold
        val.TextSize = 16
        val.TextScaled = true
        val.TextColor3 = valueColor or Color3.fromRGB(242, 247, 255)
        val.TextXAlignment = Enum.TextXAlignment.Left
        val.Text = valueText
        val.Parent = card
        local limit = Instance.new("UITextSizeConstraint")
        limit.MaxTextSize = 16
        limit.MinTextSize = 10
        limit.Parent = val
        return val
    end

    local uptimeValue = makeCard(12, 50, "UPTIME", "00:00", Color3.fromRGB(86, 203, 255))
    local attemptsValue = makeCard(159, 50, "WIN ATTEMPTS", "0", Color3.fromRGB(161, 130, 255))
    local rimeValue = makeCard(12, 102, "RIME COINS", "0", Color3.fromRGB(255, 204, 102), Color3.fromRGB(255, 224, 150))
    local rateValue = makeCard(159, 102, "RIME / HOUR", "0/h", Color3.fromRGB(102, 235, 170), Color3.fromRGB(125, 245, 185))
    local winsValue = makeCard(12, 154, "WINS", "0", Color3.fromRGB(102, 235, 170), Color3.fromRGB(125, 245, 185))
    local bossValue = makeCard(159, 154, "BOSS HP", "100.0%", Color3.fromRGB(255, 130, 120), Color3.fromRGB(255, 170, 160))

    local footer = Instance.new("TextLabel")
    footer.BackgroundTransparency = 1
    footer.Position = UDim2.fromOffset(14, 203)
    footer.Size = UDim2.fromOffset(282, 16)
    footer.Font = Enum.Font.GothamMedium
    footer.TextSize = 9
    footer.TextColor3 = Color3.fromRGB(120, 140, 170)
    footer.TextXAlignment = Enum.TextXAlignment.Left
    footer.Text = "ROUND 0  |  HP 0  |  DEATHS 0  |  NORMAL"
    footer.Parent = frame

    local uiScale = Instance.new("UIScale")
    uiScale.Parent = frame
    local function applyScale()
        local cam = workspace.CurrentCamera
        local vp = cam and cam.ViewportSize or Vector2.new(1280, 720)
        if vp.X < 560 or vp.Y < 400 then
            uiScale.Scale = 0.72
        elseif vp.X < 800 or vp.Y < 560 then
            uiScale.Scale = 0.86
        else
            uiScale.Scale = 1
        end
    end
    applyScale()
    local cam = workspace.CurrentCamera
    if cam then
        track(cam:GetPropertyChangedSignal("ViewportSize"):Connect(applyScale))
    end

    local dragging, dragTouch = false, nil
    local dragStart, startPos = Vector2.zero, Vector2.zero
    local function pointerXY(input)
        if input.UserInputType == Enum.UserInputType.MouseMovement
            or input.UserInputType == Enum.UserInputType.MouseButton1 then
            local m = UIS:GetMouseLocation()
            return m.X, m.Y
        end
        return input.Position.X, input.Position.Y
    end
    local function moveDrag(input)
        local x, y = pointerXY(input)
        local dx, dy = x - dragStart.X, y - dragStart.Y
        local vp = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(1280, 720)
        local abs = frame.AbsoluteSize
        local maxX = math.max(0, vp.X - abs.X)
        local maxY = math.max(0, vp.Y - abs.Y)
        local nx = math.clamp(startPos.X + dx, 0, maxX)
        local ny = math.clamp(startPos.Y + dy, 0, maxY)
        frame.Position = UDim2.fromOffset(math.floor(nx + 0.5), math.floor(ny + 0.5))
    end
    track(header.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
            or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            dragTouch = input.UserInputType == Enum.UserInputType.Touch and input or nil
            local x, y = pointerXY(input)
            dragStart = Vector2.new(x, y)
            startPos = Vector2.new(frame.Position.X.Offset, frame.Position.Y.Offset)
        end
    end))
    track(UIS.InputChanged:Connect(function(input)
        if not dragging then
            return
        end
        if input.UserInputType == Enum.UserInputType.Touch then
            if dragTouch == nil or input == dragTouch then
                moveDrag(input)
            end
        elseif input.UserInputType == Enum.UserInputType.MouseMovement and dragTouch == nil then
            moveDrag(input)
        end
    end))
    track(UIS.InputEnded:Connect(function(input)
        if not dragging then
            return
        end
        if input.UserInputType == Enum.UserInputType.MouseButton1 and dragTouch == nil then
            dragging = false
        elseif input.UserInputType == Enum.UserInputType.Touch and (dragTouch == nil or input == dragTouch) then
            dragging = false
            dragTouch = nil
        end
    end))

    State.ui = gui
    State.uiRefs = {
        uptime = uptimeValue,
        attempts = attemptsValue,
        rime = rimeValue,
        rate = rateValue,
        wins = winsValue,
        boss = bossValue,
        footer = footer,
        status = status,
        pill = pill,
        dot = dot,
    }
    updateUI()
end

-- Skills --------------------------------------------------------------------

local function refreshSkillDefs(force)
    local st = LP:FindFirstChild("Stats")
    if not st then
        return
    end
    for i = 1, 3 do
        local s = st:FindFirstChild("Skill" .. i)
        local name = s and tostring(s.Value) or ""
        local prev = State.skillDefs[i]
        if force or not prev or prev.name ~= name then
            local mod = nil
            local ok, m = pcall(function()
                return RS.Shared.Skills.Basic[name]
            end)
            if ok and m then
                local ok2, mm = pcall(require, m)
                if ok2 and type(mm) == "table" then
                    mod = mm
                end
            end
            local support = mod and mod.Support == true or false
            local kind = "damage"
            if support then
                if mod and tonumber(mod.HPLoss) and tonumber(mod.HPLoss) > 0 then
                    kind = "enraged"
                else
                    kind = "buff"
                end
            end
            if not mod then
                if name == "Enraged Havoc" then
                    support, kind = true, "enraged"
                elseif name == "Calamity Shout" then
                    support, kind = true, "buff"
                elseif name == "Moon Slice" then
                    support, kind = false, "damage"
                end
            end
            State.skillDefs[i] = {
                index = i,
                name = name,
                key = ({ "Q", "E", "R" })[i],
                support = support,
                kind = kind,
                mod = mod,
                baseRange = mod and tonumber(mod.Range) or nil,
                baseCooldown = mod and (tonumber(mod.Cooldown) or tonumber(mod.CD)) or nil,
            }
            if kind == "enraged" then
                State.enragedIndex = i
            end
        end
    end
end

local function skillState(i)
    local st = LP:FindFirstChild("Stats")
    local s = st and st:FindFirstChild("Skill" .. i)
    if not s then
        return false, 999
    end
    local cd = s:FindFirstChild("cooldown")
    local can = s:FindFirstChild("canAttack")
    local cdv = cd and tonumber(cd.Value) or 0
    local ready = cdv <= 0.05 and (not can or can.Value ~= false)
    return ready, cdv
end

local function skillDamageRange(def, targetRadius)
    local base = def.baseRange or CFG.AttackRange
    return base + (targetRadius or 0) + CFG.RangePad
end

local function refreshSkillRanges()
    local targetRadius = State.targetRadius or 0
    local primary = nil
    for i = 1, 3 do
        local def = State.skillDefs[i]
        if def then
            if def.support then
                def.effRange = (def.baseRange or 50) + targetRadius
            else
                local eff = skillDamageRange(def, targetRadius)
                def.effRange = eff
                if not primary or eff < primary then
                    primary = eff
                end
            end
        end
    end
    State.dmgRange = primary
end

-- Direct skill activation through the game's own attack remote. This works on
-- Arceus X / Android where simulated key presses are ignored, and on desktop.
local function castSkillRemote(idx, def)
    local skillName = "Skill" .. idx
    local pred = nil
    pcall(function()
        if not State.abilityConfig then
            State.abilityConfig = require(RS.Shared.AbilityConfig)
        end
        if not State.skillMover then
            State.skillMover = require(RS.Shared.Client.SkillMover)
        end
        if State.abilityConfig and State.skillMover and def then
            local cfg = State.abilityConfig.Resolve(def.name, LP.Stats.Rune.Value)
            if cfg then
                local ok, p = pcall(State.skillMover.Predict, skillName, cfg, 0)
                if ok then
                    pred = p
                end
            end
        end
    end)
    local ok = pcall(function()
        attackRemote:FireServer("Skill", skillName, nil, pred)
    end)
    if not ok then
        if def then
            pressKey(def.key)
        end
        return false
    end
    return true
end

local function castBuffFromQueue(now)
    local q = State.castQueue
    if #q == 0 then
        return false
    end
    if now < (State.nextCastAt or 0) then
        return true
    end
    local idx = q[1]
    local def = State.skillDefs[idx]
    if not def then
        table.remove(q, 1)
        return true
    end
    local ready, cd = skillState(idx)
    if ready then
        table.remove(q, 1)
        castSkillRemote(idx, def)
        State.lastSkill = def.key
        if def.kind == "enraged" then
            local dur = def.mod and tonumber(def.mod.Duration) or 20
            State.enragedUntil = now + dur
        elseif def.kind == "buff" then
            local dur = 10
            if def.mod then
                dur = tonumber(def.mod.Duration) or tonumber(def.mod.CD) or 10
            end
            State.calamityUntil = now + dur
        end
        State.nextCastAt = now + CFG.BuffCastGap
        return true
    elseif cd > 1.2 then
        table.remove(q, 1)
        return true
    end
    return true
end

-- Safe-height skill planner: hold support buffs so they are cast right before
-- the damage skill (maximising boosted Q hits), and start the dive early so
-- the damage remote fires the instant its cooldown reaches zero.
local function updateSkillsSafe(now, dBoss, hpRatio)
    refreshSkillDefs(false)
    refreshSkillRanges()
    State.wantDive = false

    local sa = LP:FindFirstChild("skillAttack")
    if sa and sa.Value == true then
        return
    end
    if castBuffFromQueue(now) then
        return
    end
    if now < (State.nextComboAt or 0) then
        return
    end
    State.nextComboAt = now + 0.06

    local dmgReady = false
    local dmgRemain = 999
    for i = 1, 3 do
        local def = State.skillDefs[i]
        if def and not def.support then
            local ready, cd = skillState(i)
            if ready then
                dmgReady = true
                dmgRemain = 0
            elseif cd < dmgRemain then
                dmgRemain = cd
            end
        end
    end

    local nearDamage = dmgReady or dmgRemain <= (State.buffLead or CFG.BuffPreCastLead)
    if nearDamage then
        local readyBuffs = {}
        local buffBackoff = now < (State.buffBlockUntil or 0)
        local soonBuff = false
        local targetRadius = State.targetRadius or 0
        for i = 1, 3 do
            local def = State.skillDefs[i]
            if def and def.support then
                local ready, cd = skillState(i)
                local allowed = true
                if LP:FindFirstChild("cantSupport") then
                    allowed = false
                end
                if def.kind == "enraged" and (not CFG.UseEnraged or hpRatio < CFG.MinEnragedHp) then
                    allowed = false
                end
                local inBuffRange = dBoss <= ((def.baseRange or 50) + targetRadius)
                if allowed and inBuffRange and not buffBackoff then
                    if ready then
                        readyBuffs[#readyBuffs + 1] = i
                    else
                        local activeUntil = def.kind == "enraged" and State.enragedUntil or State.calamityUntil
                        if now >= (activeUntil or 0) and cd <= CFG.BuffHoldWindow then
                            soonBuff = true
                        end
                    end
                end
            end
        end
        if #readyBuffs > 0 then
            table.sort(readyBuffs, function(a, b)
                local ka, kb = State.skillDefs[a].kind, State.skillDefs[b].kind
                if ka == kb then
                    return a < b
                end
                return ka == "buff"
            end)
            local q = State.castQueue
            for _, idx in ipairs(readyBuffs) do
                q[#q + 1] = idx
            end
            State.nextCastAt = now
            return
        end
        if soonBuff then
            return
        end
    end

    State.wantDive = dmgReady or dmgRemain <= (State.preDiveLead or CFG.PreDiveLead)
end

local function tryDiveDamageCast(now, dBoss, castPos)
    refreshSkillRanges()
    local sa = LP:FindFirstChild("skillAttack")
    if sa and sa.Value == true then
        return false
    end
    if now < (State.nextCastAt or 0) then
        return false
    end
    for i = 1, 3 do
        local def = State.skillDefs[i]
        if def and not def.support then
            local ready, cd = skillState(i)
            if ready and dBoss <= (def.effRange or 0) - 0.25 then
                castSkillRemote(i, def)
                State.lastSkill = def.key
                State.diveCast = true
                State.diveCastAt = now
                State.diveEndAt = now + CFG.DiveHold
                State.frozenPos = castPos
                State.nextCastAt = now + 0.32
                State.qAttempts = (State.qAttempts or 0) + 1
                if State.targetHum and State.targetHum.Parent then
                    State.pendingCast = {
                        hum = State.targetHum,
                        hp = State.targetHum.Health,
                        at = now,
                    }
                end
                return true
            end
        end
    end
    return false
end

-- Hover / noclip ------------------------------------------------------------

local function applyNoclip(char)
    if not State.noclip then
        return
    end
    for _, d in ipairs(char:GetDescendants()) do
        if d:IsA("BasePart") then
            if State.originalCollide[d] == nil then
                State.originalCollide[d] = d.CanCollide
            end
            d.CanCollide = false
        end
    end
end

local function restoreCollide()
    for p, orig in pairs(State.originalCollide) do
        if p.Parent then
            pcall(function()
                p.CanCollide = orig
            end)
        end
    end
    table.clear(State.originalCollide)
end

local function removeHover()
    local root = State.hoverRoot
    if root then
        local hover = root:FindFirstChild("OceanAutoHover")
        if hover then
            hover:Destroy()
        end
        State.hoverRoot = nil
    end
    State.frozenPos = nil
end

local function ensureFacing(char, root)
    local att = root:FindFirstChild("OceanAutoAtt")
    if not att or not att:IsA("Attachment") then
        att = Instance.new("Attachment")
        att.Name = "OceanAutoAtt"
        att.Parent = root
    end
    local ao = root:FindFirstChild("OceanAutoFacing")
    if not ao or not ao:IsA("AlignOrientation") then
        if ao then
            ao:Destroy()
        end
        ao = Instance.new("AlignOrientation")
        ao.Name = "OceanAutoFacing"
        ao.Mode = Enum.OrientationAlignmentMode.OneAttachment
        ao.MaxTorque = 1e9
        ao.MaxAngularVelocity = math.huge
        ao.Responsiveness = 200
        ao.Attachment0 = att
        ao.Parent = root
    end
    return ao
end

local function clearFacing(char)
    if not char then
        return
    end
    for _, name in ipairs({ "OceanAutoFacing", "OceanAutoAtt" }) do
        local d = char:FindFirstChild(name, true)
        if d then
            d:Destroy()
        end
    end
end

local function restoreHumanoidStates()
    local ch = State.stableChar
    if ch then
        local h = ch:FindFirstChildOfClass("Humanoid")
        if h then
            pcall(function()
                h:SetStateEnabled(Enum.HumanoidStateType.Freefall, true)
                h:SetStateEnabled(Enum.HumanoidStateType.Jumping, true)
                h:SetStateEnabled(Enum.HumanoidStateType.FallingDown, true)
                h:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, true)
            end)
        end
        State.stableChar = nil
    end
end

local function raycastGroundRootY(char, root)
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    local exclude = { char }
    local mobs = workspace:FindFirstChild("Mobs")
    if mobs then
        exclude[#exclude + 1] = mobs
    end
    local pets = workspace:FindFirstChild("Pets")
    if pets then
        exclude[#exclude + 1] = pets
    end
    params.FilterDescendantsInstances = exclude
    local origin = Vector3.new(root.Position.X, root.Position.Y + 8, root.Position.Z)
    local hit = workspace:Raycast(origin, Vector3.new(0, -1000, 0), params)
    if hit then
        return hit.Position.Y + 3.0
    end
    return nil
end

-- Target / hazard helpers ---------------------------------------------------

local function getTarget(pos)
    local mobs = workspace:FindFirstChild("Mobs")
    if not mobs then
        return nil
    end
    local levi = nil
    local statue, statueD = nil, math.huge
    for _, m in ipairs(mobs:GetChildren()) do
        if m:IsA("Model") then
            local h = m:FindFirstChildOfClass("Humanoid")
            local r = m:FindFirstChild("HumanoidRootPart")
            if h and r and h.Health > 0 then
                local radius = 0
                local hb = m:FindFirstChild("hitbox")
                if hb and hb:IsA("BasePart") then
                    radius = math.max(hb.Size.X, hb.Size.Z) * 0.5
                end
                if radius <= 0 then
                    radius = math.max(r.Size.X, r.Size.Z) * 0.5
                end
                local entry = { model = m, hum = h, root = r, radius = radius }
                if m.Name == "Leviathan" then
                    levi = entry
                else
                    local d = pos and dist2D(pos, r.Position) or 0
                    if not statue or d < statueD then
                        statue = entry
                        statueD = d
                    end
                end
            end
        end
    end
    return statue or levi
end

local function bindHazardMisc()
    local misc = workspace:FindFirstChild("misc")
    if not misc or State.hazardMisc == misc then
        return
    end
    State.hazardMisc = misc
    local conn = misc.ChildRemoved:Connect(function(p)
        local m = State.hazardMeta[p]
        if m and not m.removed and m.kind then
            m.removed = true
            State.lingering[#State.lingering + 1] = {
                t = m.kind,
                x = m.x,
                z = m.z,
                r = m.r,
                cf = m.cf,
                y = m.y,
                hx = m.hx,
                hz = m.hz,
                expires = serverNow() + CFG.LingerTime,
            }
        end
    end)
    track(conn)
end

local function collectHazards(now)
    bindHazardMisc()
    local misc = workspace:FindFirstChild("misc")
    local list = {}
    if not misc then
        return list
    end
    local meta = State.hazardMeta
    local look = CFG.HazardLookahead
    for _, p in ipairs(misc:GetChildren()) do
        -- tr=0.75 shapes are telegraph previews; tr<=0.5 red Neon shapes are the live
        -- damaging zones. Width filters drop tiny red particles (3x2 etc.) that are
        -- visual debris, not attack fills.
        if p:IsA("BasePart") then
            local s = p.Size
            local isRedNeon = p.Material == Enum.Material.Neon
                and p.Color.R > 0.8 and p.Color.G < 0.2 and p.Color.B < 0.2
            local isCylinder = p:IsA("Part") and p.Shape == Enum.PartType.Cylinder
            local isLane = p:IsA("Part") and p.Shape == Enum.PartType.Block and s.X >= 20
            if isRedNeon and p.Transparency < 0.6 and (isCylinder or isLane)
                and math.max(s.X, s.Y, s.Z) >= 1 then
                local pos = p.Position
                local prev = meta[p]
                local dt = prev and (now - prev.t) or 0
                if isCylinder then
                    local r = math.max(s.Y, s.Z) * 0.5
                    local predR = r
                    if prev and prev.kind == 1 and dt > 0.004 then
                        local rate = math.max(0, (r - prev.r) / dt)
                        predR = r + math.min(rate, 150) * look
                    else
                        predR = r + 5
                    end
                    list[#list + 1] = { t = 1, x = pos.X, z = pos.Z, r = predR }
                    meta[p] = { t = now, kind = 1, x = pos.X, z = pos.Z, r = r }
                else
                    local cf = p.CFrame
                    local hx = s.X * 0.5
                    local hz = s.Z * 0.5
                    local predHz = hz
                    local predPos = pos
                    if prev and prev.kind == 2 and dt > 0.004 then
                        local zRate = math.max(0, (hz - prev.hz) / dt)
                        local vx = (pos.X - prev.cf.Position.X) / dt
                        local vz = (pos.Z - prev.cf.Position.Z) / dt
                        predHz = hz + math.min(zRate, 220) * look
                        predPos = Vector3.new(pos.X + vx * look, pos.Y, pos.Z + vz * look)
                    else
                        predHz = hz + 7
                    end
                    local shift = Vector3.new(predPos.X - pos.X, 0, predPos.Z - pos.Z)
                    local predCf = cf + shift
                    list[#list + 1] = { t = 2, cf = predCf, y = predPos.Y, hx = hx, hz = predHz }
                    meta[p] = { t = now, kind = 2, cf = cf, y = pos.Y, x = pos.X, z = pos.Z, hx = hx, hz = hz }
                end
            end
        end
    end

    -- Keep expired fills dangerous for a short linger window so we do not step
    -- back into a fill whose final damage tick is still being processed.
    local i = 1
    while i <= #State.lingering do
        local h = State.lingering[i]
        if h.expires < now then
            table.remove(State.lingering, i)
        else
            list[#list + 1] = h
            i = i + 1
        end
    end
    return list
end

local function isDanger(x, z, hazards, extra)
    local pad = CFG.HazardPad + (extra or 0)
    for i = 1, #hazards do
        local h = hazards[i]
        if h.t == 1 then
            local dx = x - h.x
            local dz = z - h.z
            local rr = h.r + pad
            if dx * dx + dz * dz < rr * rr then
                return true
            end
        else
            local v = h.cf:PointToObjectSpace(Vector3.new(x, h.y, z))
            if math.abs(v.X) < h.hx + pad and math.abs(v.Z) < h.hz + pad then
                return true
            end
        end
    end
    return false
end

-- Restart handling ----------------------------------------------------------

local function autoClickRestart(now)
    if not CFG.InstantRetry then
        return
    end
    if now - (State.lastRestartCheck or 0) < 0.05 then
        return
    end
    State.lastRestartCheck = now
    local gui = LP:FindFirstChild("PlayerGui")
    local party = gui and gui:FindFirstChild("Partylist")
    local redo = party and party:FindFirstChild("Redo")
    if not redo or not redo:IsA("GuiObject") or not redo.Visible then
        return
    end
    local btn = redo:FindFirstChild("RestartNow")
    if not btn or not btn:IsA("GuiButton") or not btn.Visible then
        return
    end
    if now - (State.lastRestartClick or 0) < 0.25 then
        return
    end
    State.lastRestartClick = now
    local fireSignal = nil
    local okEnv, envRef = pcall(getfenv)
    if okEnv and type(envRef) == "table" then
        fireSignal = rawget(envRef, "firesignal") or envRef.firesignal
    end
    if type(fireSignal) ~= "function" and typeof(getgenv) == "function" then
        local g = getgenv()
        if type(g) == "table" and type(g.firesignal) == "function" then
            fireSignal = g.firesignal
        end
    end
    local fired = false
    local fireErr = nil
    if type(fireSignal) == "function" then
        local ok, err = pcall(fireSignal, btn.Activated)
        fired = ok
        fireErr = err
    end
    State.restartClicks = (State.restartClicks or 0) + 1
    State.retryLog[#State.retryLog + 1] = string.format(
        "%.1f restartBtn fired=%s err=%s", now, tostring(fired), tostring(fireErr)
    )
    if #State.retryLog > 12 then
        table.remove(State.retryLog, 1)
    end
end

local function handleInstantRetry(now)
    if not CFG.InstantRetry or not State.finishReason then
        return
    end
    if now - (State.lastRetryAt or 0) < CFG.RetryDelay then
        return
    end
    State.lastRetryAt = now
    local round = State.raidRound or 0
    local key = tostring(round) .. ":" .. tostring(State.finishReason)
    if State.retryKey == key and now - (State.retryKeyAt or 0) < 3 then
        State.finishReason = nil
        return
    end
    State.retryKey = key
    State.retryKeyAt = now
    local ok, err = pcall(function()
        RS.Shared.Remotes.RaidState:FireServer("RestartNow", round)
    end)
    State.retryAttempts = (State.retryAttempts or 0) + 1
    State.retryLog[#State.retryLog + 1] = string.format(
        "%.1f retry round=%s reason=%s ok=%s",
        now, tostring(round), tostring(State.finishReason), tostring(ok)
    )
    if #State.retryLog > 12 then
        table.remove(State.retryLog, 1)
    end
    if State.retryAttempts >= 6 then
        State.finishReason = nil
        State.retryAttempts = 0
    end
end

-- Raid state listener -------------------------------------------------------

do
    local raidState = RS.Shared.Remotes.RaidState
    local conn = raidState.OnClientEvent:Connect(function(kind, payload, extra)
        local now = serverNow()
        if (kind == "Snapshot" or kind == "State") and type(payload) == "table" then
            if type(payload.round) == "number" then
                State.raidRound = payload.round
            end
            if type(payload.status) == "string" then
                local prev = State.raidStatus
                State.raidStatus = payload.status
                if payload.status == "Running" and prev ~= "Running" then
                    State.attempts = (State.attempts or 0) + 1
                    State.roundStartAt = now
                    State.buffBlockUntil = 0
                    table.clear(State.castQueue)
                    State.lastSkill = nil
                    State.targetPoint = nil
                    State.orbitDir = 1
                    State.enragedUntil = 0
                    State.calamityUntil = 0
                    State.phase = "safe"
                    State.wantDive = false
                    State.diveCast = false
                    State.frozenPos = nil
                    State.diveLowAt = nil
                end
                if payload.status == "Victory" then
                    if prev ~= "Victory" then
                        recordWin(State.raidRound or payload.round)
                        if State.roundStartAt then
                            State.lastClearSeconds = now - State.roundStartAt
                            State.clearLog[#State.clearLog + 1] = string.format(
                                "r%s %.1fs", tostring(State.raidRound), State.lastClearSeconds
                            )
                            if #State.clearLog > 10 then
                                table.remove(State.clearLog, 1)
                            end
                        end
                    end
                    State.finishReason = "Victory"
                elseif payload.status == "Failed" then
                    State.finishReason = "Failed"
                end
                if payload.status == "Countdown" or payload.status == "Running" then
                    State.finishReason = nil
                    State.retryAttempts = 0
                end
            end
        elseif kind == "Present" and payload == "Finished" then
            if type(extra) == "table" and type(extra.round) == "number" then
                State.raidRound = extra.round
            end
            State.finishReason = "Finished"
            recordWin((type(extra) == "table" and extra.round) or State.raidRound)
            if type(extra) == "table" and type(extra.elapsed) == "number" then
                State.lastElapsed = extra.elapsed
            end
        end
    end)
    State.castConns[#State.castConns + 1] = conn
    pcall(function()
        raidState:FireServer("Snapshot")
    end)
    local rej = Events:FindFirstChild("AbilityRejected")
    if rej and rej:IsA("RemoteEvent") then
        local rc = rej.OnClientEvent:Connect(function(name)
            State.rejected = (State.rejected or 0) + 1
            State.lastRejected = name
            local idx = tonumber(string.match(tostring(name or ""), "^Skill(%d)$"))
            if idx then
                local def = State.skillDefs[idx]
                if def then
                    if def.kind == "enraged" then
                        State.enragedUntil = 0
                    elseif def.kind == "buff" then
                        State.calamityUntil = 0
                    end
                    if def.support then
                        State.buffBlockUntil = serverNow() + CFG.BuffRejectBackoff
                    end
                end
            end
        end)
        State.castConns[#State.castConns + 1] = rc
    end
end

-- Main loop -----------------------------------------------------------------

local function mainStep(dt)
    if not State.running then
        return
    end
    local now = serverNow()
    if now - (State.lastPingSample or 0) >= 0.5 then
        State.lastPingSample = now
        State.pingSec = readPingSec()
        State.diveSettle = math.clamp(
            State.pingSec + CFG.DiveSettleExtra,
            CFG.DiveSettleMin,
            CFG.DiveSettleMax
        )
        State.preDiveLead = math.clamp(State.diveSettle + 0.10, 0.18, 0.40)
        State.buffLead = math.clamp(State.preDiveLead + CFG.BuffCastGap + 0.35, 0.60, 1.00)
    end
    autoClickRestart(now)
    handleInstantRetry(now)

    local char, hum, root = getCharacter()
    if not char or not hum or not root or hum.Health <= 0 then
        releaseMouse()
        State.active = false
        State.mode = "wait"
        return
    end

    State.hp = hum.Health
    State.maxHp = hum.MaxHealth
    local hpRatio = hum.Health / math.max(hum.MaxHealth, 1)
    if State.prevHp and State.prevHp - hum.Health > 500000 and now - State.lastHitAt > 0.12 then
        State.lastHitAt = now
        local drop = State.prevHp - hum.Health
        local unit = hum.MaxHealth * 0.02
        local selfDrain = false
        local k = unit > 0 and (drop / unit) or 0
        local enrOn = now < (State.enragedUntil or 0)
        if not enrOn and State.enragedIndex then
            local _, ecd = skillState(State.enragedIndex)
            if ecd > 0.05 then
                enrOn = true
            end
        end
        if enrOn and unit > 0 then
            local kRound = math.floor(k + 0.5)
            if kRound >= 1 and kRound <= 20 and math.abs(drop - kRound * unit) <= unit * 0.035 then
                selfDrain = true
            end
        end
        local p = root.Position
        State.dropLog[#State.dropLog + 1] = string.format(
            "%.1f %.2fM k=%.2f self=%s hp=%.1fM %s y=%.0f hz=%d",
            now, drop / 1e6, k, tostring(selfDrain), hum.Health / 1e6,
            tostring(State.mode), p.Y, State.hazards or 0
        )
        if #State.dropLog > 25 then
            table.remove(State.dropLog, 1)
        end
        if selfDrain then
            State.selfDrops = (State.selfDrops or 0) + 1
        else
            State.hits[#State.hits + 1] = string.format(
                "%.1f dmg=%.1fM pos=%.0f,%.0f mode=%s hz=%d hp=%.1fM",
                now, drop / 1e6, p.X, p.Z,
                tostring(State.mode), State.hazards or 0, hum.Health / 1e6
            )
            if #State.hits > 30 then
                table.remove(State.hits, 1)
            end
        end
    end
    State.prevHp = hum.Health

    -- Post-victory: climb and anchor above the arena so death animations cannot kill us.
    if State.raidStatus == "Victory" or State.finishReason == "Victory" then
        State.active = false
        State.mode = "victory"
        State.phase = "safe"
        State.wantDive = false
        State.diveCast = false
        State.frozenPos = nil
        releaseMouse()
        removeHover()
        if State.anchoredRoot ~= root and not State.anchoredRoot then
            State.anchoredRoot = root
            root.Anchored = true
        end
        if root.Anchored then
            local p = root.Position
            local ny = math.min(60, p.Y + 45 * math.min(dt, 0.05))
            root.CFrame = CFrame.new(p.X, ny, p.Z)
            hum.AutoRotate = false
        end
        if State.uiAccum >= 0.2 then
            State.uiAccum = 0
            updateUI()
        else
            State.uiAccum = State.uiAccum + dt
        end
        return
    end
    if State.anchoredRoot and State.anchoredRoot == root then
        root.Anchored = false
        State.anchoredRoot = nil
    end

    local enrActive = now < (State.enragedUntil or 0)
    if not State.emergency then
        if hpRatio < CFG.EmergencyHp then
            State.emergency = true
            State.emergencyLog[#State.emergencyLog + 1] = string.format("t=%.0f low hp=%.1fM", now, hum.Health / 1e6)
            if #State.emergencyLog > 8 then
                table.remove(State.emergencyLog, 1)
            end
        end
    elseif hpRatio >= CFG.EmergencyRecoverHp and not enrActive then
        State.emergency = false
        State.emergencyLog[#State.emergencyLog + 1] = string.format("t=%.0f recovered hp=%.1fM", now, hum.Health / 1e6)
        if #State.emergencyLog > 8 then
            table.remove(State.emergencyLog, 1)
        end
    end

    local target = getTarget(root.Position)
    if not target then
        State.active = false
        State.mode = "wait"
        State.phase = "safe"
        State.wantDive = false
        State.diveCast = false
        State.frozenPos = nil
        releaseMouse()
        State.targetPoint = nil
        State.bossPct = 0
        State.uiAccum = State.uiAccum + dt
        if State.uiAccum >= 0.2 then
            State.uiAccum = 0
            updateUI()
        end
        return
    end

    State.active = true
    State.targetName = target.model.Name
    State.targetHum = target.hum
    State.targetRadius = target.radius or 0
    State.bossMax = target.hum.MaxHealth
    State.bossHp = target.hum.Health
    State.bossPct = target.hum.MaxHealth > 0 and (target.hum.Health / target.hum.MaxHealth * 100) or 0

    if not State.arenaCenter then
        local spawn = workspace:FindFirstChild("SpawnLocation")
        if spawn and spawn:IsA("BasePart") then
            State.arenaCenter = Vector3.new(spawn.Position.X, 0, spawn.Position.Z)
        else
            State.arenaCenter = Vector3.new(target.root.Position.X, 0, target.root.Position.Z)
        end
    end

    if not State.groundRootY then
        local gy = raycastGroundRootY(char, root)
        State.groundRootY = gy or 362.0
    end

    if State.noclip then
        applyNoclip(char)
    end

    local bossAnchor = Vector3.new(target.root.Position.X, 0, target.root.Position.Z)
    local anchor = bossAnchor
    State.centerActive = false
    refreshSkillRanges()
    local attackRadius = CFG.AttackRadius
    local attackHeight = CFG.AttackHeight

    local groundRoot = State.groundRootY or 362.0
    local safeY = groundRoot + CFG.SafeHover
    local bossPos = target.root.Position
    local safeOrbitRadius = CFG.SafeOrbitRadius
    local safeOrbitSpeed = CFG.SafeOrbitSpeed

    if now - (State.lastDecision or 0) >= CFG.DecisionInterval then
        State.lastDecision = now
        local hazards = collectHazards(now)
        State.hazardsList = hazards
        State.hazards = #hazards
    end
    local hazards = State.hazardsList or {}

    -- Timed attack dive: safe orbit otherwise, dive only for the cast window
    -- right around the damage skill cooldown. No hazard gating so Q fires every
    -- cooldown; low exposure is only ~0.25s per 5s cycle.
    local pos = root.Position
    if State.emergency then
        State.phase = "safe"
        State.mode = "safe"
        State.frozenPos = nil
        State.wantDive = false
        releaseMouse()
    end
    if State.phase ~= "dive" then
        State.phase = "safe"
        State.mode = "safe"
        local relX = pos.X - anchor.X
        local relZ = pos.Z - anchor.Z
        local ang = math.atan2(relX, relZ)
        local nextAng = ang + (State.orbitDir or 1) * (safeOrbitSpeed * math.min(dt, 0.05) / safeOrbitRadius)
        State.targetPoint = Vector3.new(
            anchor.X + math.sin(nextAng) * safeOrbitRadius,
            0,
            anchor.Z + math.cos(nextAng) * safeOrbitRadius
        )
        if State.wantDive and not State.emergency and now >= (State.diveCooldown or 0) then
            local baseAng = math.atan2(pos.X - bossPos.X, pos.Z - bossPos.Z)
            -- Prefer a dive angle whose low point is clear of live red fills.
            -- Never wait: if all angles are covered, dive anyway (hits are allowed).
            local chosenAngle = baseAng
            local found = false
            local diveExtra = CFG.DiveClearPad - CFG.HazardPad
            for pass = 1, 2 do
                local extra = pass == 1 and diveExtra or -CFG.HazardPad
                local bestDa = math.huge
                for ai = 0, 23 do
                    local a = ai * math.pi / 12
                    local x = bossPos.X + math.sin(a) * attackRadius
                    local z = bossPos.Z + math.cos(a) * attackRadius
                    if not isDanger(x, z, hazards, extra) then
                        local da = math.abs(((a - baseAng + math.pi) % (2 * math.pi)) - math.pi)
                        if da < bestDa then
                            bestDa = da
                            chosenAngle = a
                            found = true
                        end
                    end
                end
                if found then
                    break
                end
            end
            State.diveAngle = chosenAngle
            State.diveRadius = attackRadius
            State.phase = "dive"
            State.mode = "dive"
            State.diveCast = false
            State.diveCastAt = 0
            State.diveStartAt = now
            State.diveLowAt = nil
            State.frozenPos = nil
            State.divePoint = Vector3.new(
                bossPos.X + math.sin(chosenAngle) * attackRadius,
                0,
                bossPos.Z + math.cos(chosenAngle) * attackRadius
            )
            State.wantDive = false
        end
    else
        State.mode = "dive"
        local dr = State.diveRadius or attackRadius
        State.divePoint = Vector3.new(
            bossPos.X + math.sin(State.diveAngle or 0) * dr,
            0,
            bossPos.Z + math.cos(State.diveAngle or 0) * dr
        )
        State.targetPoint = State.divePoint
        if now - (State.diveStartAt or 0) > CFG.DiveTimeout then
            State.phase = "safe"
            State.mode = "safe"
            State.diveCast = false
            State.frozenPos = nil
            State.diveCooldown = now + 0.15
            State.wantDive = false
            releaseMouse()
        end
    end

    -- Vertical flight: unanchored root + vertical BodyVelocity, fast smooth Y.
    if root.Anchored then
        root.Anchored = false
    end
    State.hoverRoot = root
    local hover = root:FindFirstChild("OceanAutoHover")
    if not hover or not hover:IsA("BodyVelocity") then
        if hover then
            hover:Destroy()
        end
        hover = Instance.new("BodyVelocity")
        hover.Name = "OceanAutoHover"
        hover.MaxForce = Vector3.new(0, 1e6, 0)
        hover.Velocity = Vector3.zero
        hover.P = 12500
        hover.Parent = root
    end
    if State.stableChar ~= char then
        State.stableChar = char
        pcall(function()
            hum:SetStateEnabled(Enum.HumanoidStateType.Freefall, false)
            hum:SetStateEnabled(Enum.HumanoidStateType.Jumping, false)
            hum:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)
            hum:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, false)
        end)
    end
    local hstate = hum:GetState()
    if hstate == Enum.HumanoidStateType.Freefall
        or hstate == Enum.HumanoidStateType.Jumping
        or hstate == Enum.HumanoidStateType.FallingDown then
        hum:ChangeState(Enum.HumanoidStateType.Running)
    end

    local pos = root.Position
    local anchorPos = target.root.Position
    local ao = ensureFacing(char, root)
    local frozen = State.frozenPos ~= nil and now < (State.freezeUntil or 0)
    local newPos
    if frozen then
        newPos = State.frozenPos
        root.CFrame = CFrame.lookAt(newPos, anchorPos)
    else
        local tp = State.targetPoint
        local nx, nz = pos.X, pos.Z
        if tp then
            local dx = tp.X - nx
            local dz = tp.Z - nz
            local mag = math.sqrt(dx * dx + dz * dz)
            if mag > 0.5 then
                local step = math.min(mag, CFG.FlySpeed * math.min(dt, 0.05))
                nx = nx + (dx / mag) * step
                nz = nz + (dz / mag) * step
            end
        end
        local desiredY = (State.phase == "dive") and (anchorPos.Y + attackHeight) or safeY
        local maxVy = CFG.VerticalSpeed * math.min(dt, 0.05)
        local newY = pos.Y + math.clamp(desiredY - pos.Y, -maxVy, maxVy)
        newPos = Vector3.new(nx, newY, nz)
        if (newPos - anchorPos).Magnitude > 0.4 then
            root.CFrame = CFrame.lookAt(newPos, anchorPos)
        else
            root.CFrame = CFrame.new(newPos) * root.CFrame.Rotation
        end
    end
    hum.AutoRotate = false
    if ao then
        pcall(function()
            ao.CFrame = root.CFrame
        end)
    end

    local dBoss3D = (newPos - anchorPos).Magnitude
    State.dist = dBoss3D
    if State.frozenPos and now >= (State.freezeUntil or 0) then
        State.frozenPos = nil
    end

    if State.pendingCast and now - State.pendingCast.at >= 0.65 then
        local pc = State.pendingCast
        local hit = false
        if pc.hum then
            if not pc.hum.Parent then
                hit = true
            else
                hit = pc.hum.Health < pc.hp - 1e9 or pc.hum.Health <= 0
            end
        end
        if hit then
            State.qHits = (State.qHits or 0) + 1
        else
            State.qMisses = (State.qMisses or 0) + 1
            State.qMissLog[#State.qMissLog + 1] = string.format(
                "t=%.1f tgt=%s dist=%.1f y=%.1f",
                pc.at, tostring(State.targetName), State.dist or -1, State.hp and 0 or 0
            )
            if #State.qMissLog > 10 then
                table.remove(State.qMissLog, 1)
            end
        end
        State.pendingCast = nil
    end

    if State.emergency then
        State.wantDive = false
    elseif State.phase == "safe" then
        updateSkillsSafe(now, dBoss3D, hpRatio)
    elseif State.phase == "dive" then
        State.wantDive = false
        local lowY = anchorPos.Y + attackHeight
        if not State.diveCast then
            if newPos.Y <= lowY + 1.0 and dBoss3D <= (State.dmgRange or 0) - CFG.AttackRangeMargin then
                if not State.diveLowAt then
                    State.diveLowAt = now
                    State.frozenPos = newPos
                    State.freezeUntil = now + (State.diveSettle or 0.22)
                end
                if now - State.diveLowAt >= (State.diveSettle or 0.22)
                    and now >= (State.nextCastAt or 0) then
                    if tryDiveDamageCast(now, dBoss3D, newPos) then
                        State.frozenPos = State.frozenPos or newPos
                        State.freezeUntil = now + CFG.CastFreeze
                    end
                end
            else
                State.diveLowAt = nil
            end
        elseif now >= (State.freezeUntil or 0) then
            State.phase = "safe"
            State.mode = "safe"
            State.frozenPos = nil
            State.diveLowAt = nil
            State.diveCooldown = now + 0.05
            releaseMouse()
        end
    end

    local holdRange = math.max((State.dmgRange or 20) + 2, 18)
    if State.phase == "dive" and dBoss3D <= holdRange then
        ensureMouseHold(now)
        if now >= (State.nextSlashAt or 0) then
            State.nextSlashAt = now + CFG.SlashInterval
            pcall(function()
                attackRemote:FireServer("Slash")
            end)
        end
    else
        releaseMouse()
    end

    State.uiAccum = State.uiAccum + dt
    if State.uiAccum >= 0.2 then
        State.uiAccum = 0
        updateUI()
    end
end

-- Character / death tracking ------------------------------------------------

local function onCharacterAdded(char)
    local humanoid = char:WaitForChild("Humanoid", 5)
    task.wait(0.2)
    if humanoid then
        humanoid.Died:Connect(function()
            State.deaths = (State.deaths or 0) + 1
            local entry = string.format("%.1f died mode=%s hz=%d hp=%.1fM", serverNow(), tostring(State.mode), State.hazards or 0, (State.hp or 0) / 1e6)
            State.deathLog[#State.deathLog + 1] = entry
            if #State.deathLog > 10 then
                table.remove(State.deathLog, 1)
            end
            releaseMouse()
        end)
    end
end

track(LP.CharacterAdded:Connect(onCharacterAdded))
if LP.Character then
    task.spawn(onCharacterAdded, LP.Character)
end

track(UIS.InputBegan:Connect(function(input, _processed)
    if input.UserInputType == Enum.UserInputType.Keyboard and input.KeyCode == Enum.KeyCode.F8 then
        if Auto.Destroy then
            Auto.Destroy()
        end
    end
end))

-- Main loop -----------------------------------------------------------------

track(RunService.RenderStepped:Connect(function(dt)
    if not State.running then
        return
    end
    local ok, err = pcall(mainStep, dt)
    if not ok then
        State.lastError = tostring(err)
    end
end))

-- Periodic optimization pass ------------------------------------------------

task.spawn(function()
    while State.running do
        task.wait(CFG.CleanupInterval)
        if State.running and CFG.SuperOptimize then
            pcall(stripEffects)
        end
    end
end)

buildUI()
applyFPS()
refreshSkillDefs(true)
State.groundRootY = State.groundRootY or 362.0

function Auto.GetState()
    return {
        active = State.active,
        mode = State.mode,
        targetName = State.targetName,
        hp = State.hp,
        maxHp = State.maxHp,
        bossHp = State.bossHp,
        bossPct = State.bossPct,
        hazards = State.hazards,
        deaths = State.deaths or 0,
        attempts = State.attempts or 0,
        wins = State.wins or 0,
        selfDrops = State.selfDrops or 0,
        enragedActive = serverNow() < (State.enragedUntil or 0),
        targetRadius = State.targetRadius or 0,
        dmgRange = State.dmgRange,
        phase = State.phase,
        wantDive = State.wantDive,
        diveRadius = State.diveRadius,
        lingering = #(State.lingering or {}),
        error = State.lastError,
        raidStatus = State.raidStatus,
        raidRound = State.raidRound,
        finishReason = State.finishReason,
        retryLog = table.move(State.retryLog or {}, 1, #(State.retryLog or {}), 1, {}),
        hits = table.move(State.hits or {}, 1, #(State.hits or {}), 1, {}),
        dropLog = table.move(State.dropLog or {}, 1, #(State.dropLog or {}), 1, {}),
        deathLog = table.move(State.deathLog or {}, 1, #(State.deathLog or {}), 1, {}),
        lastSkill = State.lastSkill,
        castQueue = #(State.castQueue or {}),
        rejected = State.rejected or 0,
        lastRejected = State.lastRejected,
        clearSeconds = State.lastClearSeconds,
        clearLog = table.move(State.clearLog or {}, 1, #(State.clearLog or {}), 1, {}),
        emergency = State.emergency == true,
        emergencyLog = table.move(State.emergencyLog or {}, 1, #(State.emergencyLog or {}), 1, {}),
        qAttempts = State.qAttempts or 0,
        qHits = State.qHits or 0,
        qMisses = State.qMisses or 0,
        qMissLog = table.move(State.qMissLog or {}, 1, #(State.qMissLog or {}), 1, {}),
        preDiveLead = State.preDiveLead,
        diveSettle = State.diveSettle,
        uptime = math.max(0, os.clock() - (State.sessionStart or os.clock())),
        rimeCoins = State.rimeValue or getRimeCoins(),
        dist = State.dist,
        groundRootY = State.groundRootY,
        hardcore = Hardcore,
        skillDefs = (function()
            local out = {}
            for i = 1, 3 do
                local d = State.skillDefs[i]
                if d then
                    out[i] = string.format(
                        "%s:%s:%s:r%s/eff%s",
                        d.name, d.kind, d.key,
                        tostring(d.baseRange or "-"),
                        d.effRange and string.format("%.1f", d.effRange) or "-"
                    )
                end
            end
            return table.concat(out, ",")
        end)(),
    }
end

function Auto.SetEnraged(on)
    CFG.UseEnraged = on ~= false
end

function Auto.Destroy()
    if not State.running then
        return
    end
    State.running = false
    releaseMouse()
    restoreCollide()
    restoreHumanoidStates()
    for _, c in ipairs(State.connections) do
        pcall(function()
            c:Disconnect()
        end)
    end
    for _, c in ipairs(State.castConns) do
        pcall(function()
            c:Disconnect()
        end)
    end
    table.clear(State.connections)
    table.clear(State.castConns)
    if State.anchoredRoot then
        pcall(function()
            State.anchoredRoot.Anchored = false
        end)
        State.anchoredRoot = nil
    end
    local ch = LP.Character
    if ch then
        clearFacing(ch)
    end
    removeHover()
    if State.ui then
        State.ui:Destroy()
        State.ui = nil
        State.uiRefs = nil
    end
    if env.OceanAuto == Auto then
        env.OceanAuto = nil
    end
    print("[OceanAuto] stopped")
end

env.OceanAuto = Auto
print("[OceanAuto] loaded; target=Ocean Floor hardcore=" .. tostring(Hardcore))
