-- SIM auto: lobby UI + Rime Valley / Ocean Floor dispatch + Rime Valley engine.
-- Place 2990100290 (hub) shows the dungeon toggles; Raids place runs the chosen engine.

if game.PlaceId == 2990100290 then
    local Players = game:GetService("Players")
    local UIS = game:GetService("UserInputService")
    local RS = game:GetService("ReplicatedStorage")
    local env = (typeof(getgenv) == "function" and getgenv()) or _G
    if type(env.SIMHubCleanup) == "function" then
        pcall(env.SIMHubCleanup)
    end

    local LP = Players.LocalPlayer
    pcall(function()
        local h = nil
        if type(gethui) == "function" then
            local ok, r = pcall(gethui)
            if ok then
                h = r
            end
        end
        local old = h and h:FindFirstChild("SIMAutoHubUI")
        if not old then
            local pg = LP:FindFirstChild("PlayerGui")
            old = pg and pg:FindFirstChild("SIMAutoHubUI")
        end
        if old then
            old:Destroy()
        end
    end)
    local state = {
        dungeon = nil,
        hardcore = false,
        loopGen = 0,
        connections = {},
        ui = nil,
        running = true,
    }
    local refs = {}

    local function track(conn)
        state.connections[#state.connections + 1] = conn
        return conn
    end

    local function cleanup()
        if not state.running then
            return
        end
        state.running = false
        state.loopGen = state.loopGen + 1
        for _, c in ipairs(state.connections) do
            pcall(function()
                c:Disconnect()
            end)
        end
        table.clear(state.connections)
        if state.ui then
            state.ui:Destroy()
            state.ui = nil
        end
        if env.SIMHubCleanup == cleanup then
            env.SIMHubCleanup = nil
        end
        print("[SIM] hub UI closed")
    end

    local function getQueueFn()
        local qfn = queue_on_teleport
        if type(qfn) ~= "function" and type(getgenv) == "function" then
            local g = getgenv()
            if type(g) == "table" then
                qfn = g.queue_on_teleport or (g.syn and g.syn.queue_on_teleport)
            end
        end
        if type(qfn) ~= "function" then
            local okSyn, synRef = pcall(function()
                return syn
            end)
            if okSyn and type(synRef) == "table" and type(synRef.queue_on_teleport) == "function" then
                qfn = synRef.queue_on_teleport
            end
        end
        return qfn
    end

    local function queueSelf(dungeon, hardcore)
        local qfn = getQueueFn()
        if type(qfn) ~= "function" then
            print("[SIM] queue_on_teleport unavailable; run the loader again in Raids")
            return
        end
        local cfg = string.format("{dungeon=%q,hardcore=%s}", dungeon, hardcore and "true" or "false")
        local code = string.format([[task.spawn(function()
    for _ = 1, 400 do
        if game:IsLoaded() then
            break
        end
        task.wait(0.1)
    end
    local ok, err = pcall(function()
        local g = (typeof(getgenv) == "function" and getgenv()) or _G
        g.SIMAutoConfig = %s
        local src
        local okHttp, fetched = pcall(function()
            return game:HttpGet("https://raw.githubusercontent.com/AttackerDestiny/SIM/main/auto.lua")
        end)
        if okHttp and type(fetched) == "string" and #fetched > 100 then
            src = fetched
            if type(writefile) == "function" then
                pcall(writefile, "rime_auto.lua", src)
            end
        elseif type(readfile) == "function" then
            local okRead, cached = pcall(readfile, "rime_auto.lua")
            if okRead then
                src = cached
            end
        end
        if type(src) ~= "string" or #src < 100 then
            warn("[SIM] queued load: no source available")
            return
        end
        local fn = loadstring or load
        local compiled, err2 = fn(src)
        if compiled then
            compiled()
        else
            warn("[SIM] loadstring failed: " .. tostring(err2))
        end
    end)
    if not ok then
        warn("[SIM] queued load failed: " .. tostring(err))
    end
end)
]], cfg)
        pcall(qfn, code)
        print("[SIM] queued loader:", dungeon, hardcore and "Hardcore" or "Normal")
    end

    local function fireRaid()
        local d, hc = state.dungeon, state.hardcore
        if not d then
            return
        end
        local ok, err = pcall(function()
            RS.Shared.Remotes.Events.raidEvent:FireServer("Raid", d, hc)
        end)
        print("[SIM] join", d, hc and "Hardcore" or "Normal", ok, err)
    end

    local function startJoin()
        local d, hc = state.dungeon, state.hardcore
        if not d then
            return
        end
        state.loopGen = state.loopGen + 1
        local gen = state.loopGen
        queueSelf(d, hc)
        fireRaid()
        task.spawn(function()
            for _ = 1, 20 do
                task.wait(2.5)
                if not state.running or state.loopGen ~= gen or state.dungeon ~= d or state.hardcore ~= hc then
                    break
                end
                fireRaid()
            end
        end)
    end

    local function refresh()
        if not refs.rime then
            return
        end
        local accentRime = Color3.fromRGB(86, 203, 255)
        local accentOcean = Color3.fromRGB(70, 225, 205)
        local function styleToggle(row, on, accent)
            row.card.BackgroundColor3 = on and Color3.fromRGB(24, 43, 59) or Color3.fromRGB(21, 29, 46)
            row.stroke.Color = on and accent or Color3.fromRGB(70, 95, 130)
            row.stroke.Transparency = on and 0.25 or 0.78
            row.track.BackgroundColor3 = on and accent or Color3.fromRGB(48, 60, 82)
            row.track.BackgroundTransparency = on and 0.15 or 0.35
            row.knob.Position = UDim2.fromOffset(on and 21 or 3, 3)
            row.title.TextColor3 = on and Color3.fromRGB(245, 250, 255) or Color3.fromRGB(185, 200, 220)
        end
        styleToggle(refs.rime, state.dungeon == "Rime Valley", accentRime)
        styleToggle(refs.ocean, state.dungeon == "Ocean Floor", accentOcean)

        if state.dungeon then
            local modeText = state.hardcore and "Hardcore" or "Normal"
            refs.pill.BackgroundColor3 = Color3.fromRGB(92, 235, 165)
            refs.dot.BackgroundColor3 = Color3.fromRGB(92, 235, 165)
            refs.status.Text = "JOIN"
            refs.status.TextColor3 = Color3.fromRGB(92, 235, 165)
            refs.footer.Text = string.format("Joining %s  (%s)...", state.dungeon, modeText)
        else
            refs.pill.BackgroundColor3 = Color3.fromRGB(130, 160, 200)
            refs.dot.BackgroundColor3 = Color3.fromRGB(130, 160, 200)
            refs.status.Text = "IDLE"
            refs.status.TextColor3 = Color3.fromRGB(175, 200, 225)
            refs.footer.Text = "Select a dungeon toggle to auto-join. Tap it again to stop."
        end
    end

    local function toggleDungeon(name)
        if state.dungeon == name then
            state.dungeon = nil
            state.loopGen = state.loopGen + 1
        else
            state.dungeon = name
            startJoin()
        end
        refresh()
    end

    local function setMode(hardcore)
        if state.hardcore == hardcore then
            refresh()
            return
        end
        state.hardcore = hardcore
        if state.dungeon then
            startJoin()
        end
        refresh()
    end

    -- Build lobby UI ---------------------------------------------------------
    local gui = Instance.new("ScreenGui")
    gui.Name = "SIMAutoHubUI"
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
    frame.Size = UDim2.fromOffset(330, 296)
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
    bgGrad.Color = ColorSequence.new(Color3.fromRGB(20, 28, 48), Color3.fromRGB(9, 13, 23))
    bgGrad.Parent = frame
    local stroke = Instance.new("UIStroke")
    stroke.Thickness = 1
    stroke.Color = Color3.fromRGB(82, 112, 165)
    stroke.Transparency = 0.62
    stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    stroke.Parent = frame

    local accent = Instance.new("Frame")
    accent.Size = UDim2.new(1, -28, 0, 2)
    accent.Position = UDim2.fromOffset(14, 0)
    accent.BackgroundColor3 = Color3.fromRGB(86, 203, 255)
    accent.BorderSizePixel = 0
    accent.Parent = frame
    local accentCorner = Instance.new("UICorner")
    accentCorner.CornerRadius = UDim.new(0, 1)
    accentCorner.Parent = accent
    local accentGrad = Instance.new("UIGradient")
    accentGrad.Color = ColorSequence.new(Color3.fromRGB(86, 203, 255), Color3.fromRGB(169, 132, 255))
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
    logo.BackgroundColor3 = Color3.fromRGB(86, 203, 255)
    logo.BorderSizePixel = 0
    logo.Parent = frame
    local logoCorner = Instance.new("UICorner")
    logoCorner.CornerRadius = UDim.new(0, 8)
    logoCorner.Parent = logo
    local logoGrad = Instance.new("UIGradient")
    logoGrad.Rotation = 45
    logoGrad.Color = ColorSequence.new(Color3.fromRGB(86, 203, 255), Color3.fromRGB(143, 104, 255))
    logoGrad.Parent = logo
    local logoText = Instance.new("TextLabel")
    logoText.Size = UDim2.new(1, 0, 1, 0)
    logoText.BackgroundTransparency = 1
    logoText.Font = Enum.Font.GothamBold
    logoText.TextSize = 15
    logoText.TextColor3 = Color3.fromRGB(255, 255, 255)
    logoText.Text = "S"
    logoText.Parent = logo

    local title = Instance.new("TextLabel")
    title.BackgroundTransparency = 1
    title.Position = UDim2.fromOffset(46, 6)
    title.Size = UDim2.fromOffset(160, 18)
    title.Font = Enum.Font.GothamBold
    title.TextSize = 13
    title.TextColor3 = Color3.fromRGB(240, 246, 255)
    title.TextXAlignment = Enum.TextXAlignment.Left
    title.Text = "SIM AUTO"
    title.Parent = frame

    local subtitle = Instance.new("TextLabel")
    subtitle.BackgroundTransparency = 1
    subtitle.Position = UDim2.fromOffset(46, 23)
    subtitle.Size = UDim2.fromOffset(160, 12)
    subtitle.Font = Enum.Font.GothamMedium
    subtitle.TextSize = 8
    subtitle.TextColor3 = Color3.fromRGB(125, 150, 185)
    subtitle.TextXAlignment = Enum.TextXAlignment.Left
    subtitle.Text = "DUNGEON CONTROL"
    subtitle.Parent = frame

    local pill = Instance.new("Frame")
    pill.Size = UDim2.fromOffset(58, 20)
    pill.Position = UDim2.new(1, -88, 0, 12)
    pill.BackgroundColor3 = Color3.fromRGB(130, 160, 200)
    pill.BackgroundTransparency = 0.82
    pill.BorderSizePixel = 0
    pill.Parent = frame
    local pillCorner = Instance.new("UICorner")
    pillCorner.CornerRadius = UDim.new(0, 10)
    pillCorner.Parent = pill
    local dot = Instance.new("Frame")
    dot.Size = UDim2.fromOffset(6, 6)
    dot.Position = UDim2.fromOffset(9, 7)
    dot.BackgroundColor3 = Color3.fromRGB(130, 160, 200)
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
    status.TextColor3 = Color3.fromRGB(175, 200, 225)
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
        cleanup()
    end)

    local function sectionLabel(text, y)
        local l = Instance.new("TextLabel")
        l.BackgroundTransparency = 1
        l.Position = UDim2.fromOffset(14, y)
        l.Size = UDim2.fromOffset(200, 12)
        l.Font = Enum.Font.GothamMedium
        l.TextSize = 9
        l.TextColor3 = Color3.fromRGB(135, 152, 180)
        l.TextXAlignment = Enum.TextXAlignment.Left
        l.Text = text
        l.Parent = frame
        return l
    end
    sectionLabel("DUNGEON TOGGLE", 47)

    local function makeToggle(y, titleText, subText, name)
        local card = Instance.new("TextButton")
        card.Name = name
        card.AutoButtonColor = false
        card.Text = ""
        card.Size = UDim2.fromOffset(306, 52)
        card.Position = UDim2.fromOffset(12, y)
        card.BackgroundColor3 = Color3.fromRGB(21, 29, 46)
        card.BackgroundTransparency = 0.08
        card.BorderSizePixel = 0
        card.Parent = frame
        local c = Instance.new("UICorner")
        c.CornerRadius = UDim.new(0, 10)
        c.Parent = card
        local st = Instance.new("UIStroke")
        st.Thickness = 1
        st.Color = Color3.fromRGB(70, 95, 130)
        st.Transparency = 0.78
        st.Parent = card
        local t = Instance.new("TextLabel")
        t.BackgroundTransparency = 1
        t.Position = UDim2.fromOffset(14, 9)
        t.Size = UDim2.fromOffset(220, 18)
        t.Font = Enum.Font.GothamBold
        t.TextSize = 14
        t.TextColor3 = Color3.fromRGB(185, 200, 220)
        t.TextXAlignment = Enum.TextXAlignment.Left
        t.Text = titleText
        t.Parent = card
        local s = Instance.new("TextLabel")
        s.BackgroundTransparency = 1
        s.Position = UDim2.fromOffset(14, 29)
        s.Size = UDim2.fromOffset(220, 12)
        s.Font = Enum.Font.GothamMedium
        s.TextSize = 9
        s.TextColor3 = Color3.fromRGB(120, 140, 170)
        s.TextXAlignment = Enum.TextXAlignment.Left
        s.Text = subText
        s.Parent = card
        local track = Instance.new("Frame")
        track.Size = UDim2.fromOffset(40, 22)
        track.Position = UDim2.new(1, -52, 0, 15)
        track.BackgroundColor3 = Color3.fromRGB(48, 60, 82)
        track.BackgroundTransparency = 0.35
        track.BorderSizePixel = 0
        track.Parent = card
        local tc = Instance.new("UICorner")
        tc.CornerRadius = UDim.new(0, 11)
        tc.Parent = track
        local knob = Instance.new("Frame")
        knob.Size = UDim2.fromOffset(16, 16)
        knob.Position = UDim2.fromOffset(3, 3)
        knob.BackgroundColor3 = Color3.fromRGB(235, 243, 255)
        knob.BorderSizePixel = 0
        knob.Parent = track
        local kc = Instance.new("UICorner")
        kc.CornerRadius = UDim.new(0, 8)
        kc.Parent = knob
        card.Activated:Connect(function()
            toggleDungeon(name)
        end)
        return { card = card, stroke = st, title = t, track = track, knob = knob }
    end

    refs.rime = makeToggle(64, "Rime Valley", "Frost Dragon  /  Rime Coins", "Rime Valley")
    refs.ocean = makeToggle(122, "Ocean Floor", "Leviathan  /  Raid Coins", "Ocean Floor")
    sectionLabel("MODE", 185)

    local function makeModeButton(x, text, hardcore, accent)
        local btn = Instance.new("TextButton")
        btn.AutoButtonColor = false
        btn.Text = ""
        btn.Size = UDim2.fromOffset(149, 36)
        btn.Position = UDim2.fromOffset(x, 202)
        btn.BackgroundColor3 = Color3.fromRGB(21, 29, 46)
        btn.BackgroundTransparency = 0.08
        btn.BorderSizePixel = 0
        btn.Parent = frame
        local c = Instance.new("UICorner")
        c.CornerRadius = UDim.new(0, 9)
        c.Parent = btn
        local st = Instance.new("UIStroke")
        st.Thickness = 1
        st.Color = Color3.fromRGB(70, 95, 130)
        st.Transparency = 0.78
        st.Parent = btn
        local lbl = Instance.new("TextLabel")
        lbl.Size = UDim2.new(1, 0, 1, 0)
        lbl.BackgroundTransparency = 1
        lbl.Font = Enum.Font.GothamBold
        lbl.TextSize = 12
        lbl.TextColor3 = Color3.fromRGB(145, 160, 185)
        lbl.Text = text
        lbl.Parent = btn
        btn.Activated:Connect(function()
            setMode(hardcore)
        end)
        return btn, lbl, st
    end

    local normalBtn, normalLbl, normalStroke = makeModeButton(12, "Normal", false, Color3.fromRGB(86, 203, 255))
    local hardBtn, hardLbl, hardStroke = makeModeButton(169, "Hardcore", true, Color3.fromRGB(255, 130, 105))

    local footer = Instance.new("TextLabel")
    footer.BackgroundTransparency = 1
    footer.Position = UDim2.fromOffset(14, 246)
    footer.Size = UDim2.fromOffset(302, 38)
    footer.Font = Enum.Font.GothamMedium
    footer.TextSize = 10
    footer.TextColor3 = Color3.fromRGB(125, 145, 175)
    footer.TextXAlignment = Enum.TextXAlignment.Left
    footer.TextYAlignment = Enum.TextYAlignment.Top
    footer.TextWrapped = true
    footer.Text = "Select a dungeon toggle to auto-join. Tap it again to stop."
    footer.Parent = frame

    refs.pill = pill
    refs.dot = dot
    refs.status = status
    refs.footer = footer

    -- refresh() writes normalBtn/hardBtn backgrounds via closures, so patch its
    -- mode styling through a compact local helper.
    local function updateModeVisual()
        local normalOn = not state.hardcore
        normalBtn.BackgroundColor3 = normalOn and Color3.fromRGB(28, 62, 82) or Color3.fromRGB(21, 29, 46)
        normalStroke.Color = normalOn and Color3.fromRGB(86, 203, 255) or Color3.fromRGB(70, 95, 130)
        normalStroke.Transparency = normalOn and 0.2 or 0.78
        normalLbl.TextColor3 = normalOn and Color3.fromRGB(240, 250, 255) or Color3.fromRGB(145, 160, 185)
        hardBtn.BackgroundColor3 = state.hardcore and Color3.fromRGB(74, 35, 32) or Color3.fromRGB(21, 29, 46)
        hardStroke.Color = state.hardcore and Color3.fromRGB(255, 130, 105) or Color3.fromRGB(70, 95, 130)
        hardStroke.Transparency = state.hardcore and 0.2 or 0.78
        hardLbl.TextColor3 = state.hardcore and Color3.fromRGB(255, 215, 205) or Color3.fromRGB(145, 160, 185)
    end
    -- Full refresh with direct mode button updates.
    refresh = function()
        if not refs.rime then
            return
        end
        local accentRime = Color3.fromRGB(86, 203, 255)
        local accentOcean = Color3.fromRGB(70, 225, 205)
        local function styleToggle(row, on, accent)
            row.card.BackgroundColor3 = on and Color3.fromRGB(24, 43, 59) or Color3.fromRGB(21, 29, 46)
            row.stroke.Color = on and accent or Color3.fromRGB(70, 95, 130)
            row.stroke.Transparency = on and 0.25 or 0.78
            row.track.BackgroundColor3 = on and accent or Color3.fromRGB(48, 60, 82)
            row.track.BackgroundTransparency = on and 0.15 or 0.35
            row.knob.Position = UDim2.fromOffset(on and 21 or 3, 3)
            row.title.TextColor3 = on and Color3.fromRGB(245, 250, 255) or Color3.fromRGB(185, 200, 220)
        end
        styleToggle(refs.rime, state.dungeon == "Rime Valley", accentRime)
        styleToggle(refs.ocean, state.dungeon == "Ocean Floor", accentOcean)
        updateModeVisual()
        if state.dungeon then
            local modeText = state.hardcore and "Hardcore" or "Normal"
            pill.BackgroundColor3 = Color3.fromRGB(92, 235, 165)
            dot.BackgroundColor3 = Color3.fromRGB(92, 235, 165)
            status.Text = "JOIN"
            status.TextColor3 = Color3.fromRGB(92, 235, 165)
            footer.Text = string.format("Joining %s  (%s)...", state.dungeon, modeText)
        else
            pill.BackgroundColor3 = Color3.fromRGB(130, 160, 200)
            dot.BackgroundColor3 = Color3.fromRGB(130, 160, 200)
            status.Text = "IDLE"
            status.TextColor3 = Color3.fromRGB(175, 200, 225)
            footer.Text = "Select a dungeon toggle to auto-join. Tap it again to stop."
        end
    end

    -- Responsive scale for Android / Arceus X.
    local uiScale = Instance.new("UIScale")
    uiScale.Parent = frame
    local function applyScale()
        local cam = workspace.CurrentCamera
        local vp = cam and cam.ViewportSize or Vector2.new(1280, 720)
        if vp.X < 560 or vp.Y < 400 then
            uiScale.Scale = 0.74
        elseif vp.X < 800 or vp.Y < 560 then
            uiScale.Scale = 0.88
        else
            uiScale.Scale = 1
        end
    end
    applyScale()
    local cam = workspace.CurrentCamera
    if cam then
        track(cam:GetPropertyChangedSignal("ViewportSize"):Connect(applyScale))
    end

    -- Drag: mouse + touch, clamped to viewport.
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
        frame.Position = UDim2.fromOffset(
            math.floor(math.clamp(startPos.X + dx, 0, maxX) + 0.5),
            math.floor(math.clamp(startPos.Y + dy, 0, maxY) + 0.5)
        )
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
    track(UIS.InputBegan:Connect(function(input, processed)
        if not processed and input.UserInputType == Enum.UserInputType.Keyboard and input.KeyCode == Enum.KeyCode.F8 then
            cleanup()
        end
    end))

    state.ui = gui
    env.SIMHubCleanup = cleanup
    refresh()
    print("[SIM] lobby UI ready; pick Rime Valley or Ocean Floor")
    return
end

-- Raids place: pick the selected dungeon (config from hub, or auto-detect).
local bootEnv = (typeof(getgenv) == "function" and getgenv()) or _G
local bootCfg = bootEnv.SIMAutoConfig
local targetDungeon = bootCfg and bootCfg.dungeon or nil
if not targetDungeon then
    local mobs = workspace:FindFirstChild("Mobs")
    if mobs and mobs:FindFirstChild("Leviathan") then
        targetDungeon = "Ocean Floor"
    else
        targetDungeon = "Rime Valley"
    end
end

if targetDungeon == "Ocean Floor" then
    local function fetchOceanSource()
        local okHttp, fetched = pcall(function()
            return game:HttpGet("https://raw.githubusercontent.com/AttackerDestiny/SIM/main/ocean.lua")
        end)
        if okHttp and type(fetched) == "string" and #fetched > 100 then
            if type(writefile) == "function" then
                pcall(writefile, "sim_ocean.lua", fetched)
            end
            return fetched
        end
        if type(readfile) == "function" then
            local okRead, cached = pcall(readfile, "sim_ocean.lua")
            if okRead and type(cached) == "string" and #cached > 100 then
                return cached
            end
        end
        return nil
    end
    local oceanSrc = fetchOceanSource()
    if oceanSrc then
        local chunk, err = (loadstring or load)(oceanSrc)
        if chunk then
            local ok, runErr = pcall(chunk)
            if not ok then
                warn("[SIM] ocean runtime error: " .. tostring(runErr))
            end
        else
            warn("[SIM] ocean loadstring error: " .. tostring(err))
        end
    else
        warn("[SIM] ocean.lua unavailable")
    end
    return
end

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local VIM = game:GetService("VirtualInputManager")
local RS = game:GetService("ReplicatedStorage")
local env = (typeof(getgenv) == "function" and getgenv()) or _G

if env.RimeAuto and env.RimeAuto.Destroy then
    pcall(env.RimeAuto.Destroy)
end

local LocalPlayer = Players.LocalPlayer
local rv = RS.Shared.Assets.Effects.RimeValley

local M = {
    Breath = require(rv.FrostDragonBreath.Motion),
    Stalactites = require(rv.FrostDragonStalactites.Motion),
    Scales = require(rv.FrostDragonScales.Motion),
    TailSlam = require(rv.FrostDragonTailSlam.Motion),
    Sentinels = require(rv.FrostDragonSentinels.Motion),
    Spike = require(rv.FrostDragonSpikeField.Motion),
    Lance = require(rv.FrostDragonLance.Motion),
    Cyclone = require(rv.FrostDragonCyclone.Motion),
    Gaze = require(rv.FrostDragonGaze.Motion),
    Orb = require(rv.FrostDragonOrb.Motion),
    Flight = require(rv.FrostDragonBoss.FlightMotion),
}

local CFG = {
    WalkSpeed = 220,
    OrbitRadius = 17,
    OrbitRadius2 = 27,
    OrbitStops = 16,
    HealThreshold = 0.65,
    Lookahead = 0.18,
    DecisionInterval = 0.075,
    JumpLead = 0.37,
    Pad = 3.2,
    EscapeRadius = 78,
    BossMelee = 44,
    BlessingSpeed = 260,
    CollectStarRange = 50,
    SkillRange = 55,
    FPSBoost = true,
    FPSCap = 240,
    VisualFPS = false, -- keep false: no render/effect hiding, no screen artifacts
    ShowUI = true,     -- draggable status HUD (touch + mouse, Arceus X safe)
    Fly = true,
    HoverHeight = 14.0,
    HighHover = false, -- true climbs to boss root height; boss contact kills at that altitude
    HoverAboveBoss = 3,
    SuperOptimize = true,
    CleanupInterval = 0.75,
    InstantRetry = true,
    RetryDelay = 0.35,
    CooldownBypass = false, -- tested: server rejects Skill remote while its cooldown is active
    SkillSpamInterval = 0.3,
    DirectSkillSpam = false,
    KillAura = true,
    KillAuraRange = 42,
    KillAuraSwitch = 0.075,
    Circle = true,
    CircleSpeedBoss = 80,
    CircleSpeedCrystal = 55,
    CircleRadiusBoss = 11,
    CircleRadiusCrystal = 7,
}

local Auto = {}
local State = {
    running = true,
    active = false,
    target = nil,
    mode = "wait",
    hp = 0,
    now = 0,
    circles = {},
    connections = {},
    castConns = {},
    originalCollide = setmetatable({}, { __mode = "k" }),
    noclip = true,
    holdingMouse = false,
    pendingSkillUntil = 0,
    nextSkillAt = 0,
    nextMouseAt = 0,
    nextSlashAt = 0,
    lastDecision = 0,
    baseWalkSpeed = 16,
    circleCount = 0,
    noclipChar = nil,
    ui = nil,
    label = nil,
    lastError = nil,
    deaths = 0,
    jumps = 0,
    hits = {},
    deathLog = {},
    prevHp = nil,
    lastHitAt = 0,
    decMode = nil,
    flyY = nil,
    flyChar = nil,
    flyMode = true,
    groundY = nil,
    raidRound = 0,
    finishReason = nil,
    lastRetryAt = 0,
    retryLog = {},
    raidStatus = nil,
    skillCursor = 0,
    auraTarget = nil,
    auraCount = 0,
    auraIdx = 0,
    auraNextAt = 0,
    directSkillNextAt = 0,
    directSkillCursor = 0,
    directSkillSent = 0,
    rejected = 0,
    anchorRoot = nil,
    stableChar = nil,
    celebrateAnchor = nil,
    wallKey = nil,
    wallBase = nil,
    wallTangent = nil,
    wallMaxOff = 48,
    wallOffset = 0,
    evadeActor = nil,
    evadeUntil = 0,
    lastRestartCheck = 0,
    lastRestartClick = 0,
    restartClicks = 0,
    runStartedAt = nil,
    winStartedAt = nil,
    winLog = {},
    lastElapsed = nil,
    lastCycle = nil,
    lastIntermission = nil,
    lastVictoryAt = nil,
    currentWin = nil,
    orbitDir = 1,
    orbitFlipAt = 0,
    circling = false,
    circleSpeed = 72,
    sessionStart = os.clock(),
    attempts = 0,
    wins = 0,
    lastWinRound = nil,
    rimeValue = nil,
    rimeLast = nil,
    rimeEarned = 0,
    uiRefs = nil,
}

-- Reused flat circle buffer: zero allocations per decision tick.
local circleBuf = {}
local circleCount = 0

local casts = {
    stalactites = {},
    gaze = {},
    tail = {},
    breath = {},
    lance = {},
    spike = {},
    scales = {},
    sentinels = {},
    orbs = {},
}

local function track(conn)
    State.connections[#State.connections + 1] = conn
    return conn
end

local function serverNow()
    return workspace:GetServerTimeNow()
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
    local stats = LocalPlayer:FindFirstChild("Stats")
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

local function getBoss()
    local mobs = workspace:FindFirstChild("Mobs")
    if not mobs then
        return nil
    end
    return mobs:FindFirstChild("True Frost Dragon") or mobs:FindFirstChildWhichIsA("Model")
end

local function getRig(boss)
    if not boss then
        return nil, nil
    end
    local rig = boss:FindFirstChild("Rig")
    if not rig then
        return nil, nil
    end
    return rig:FindFirstChild("Root"), rig
end

local function getCharacter()
    local char = LocalPlayer.Character
    if not char or not char.Parent then
        return nil, nil, nil
    end
    local humanoid = char:FindFirstChildOfClass("Humanoid")
    local root = char:FindFirstChild("HumanoidRootPart")
    if not humanoid or not root or humanoid.Health <= 0 then
        return nil, nil, nil
    end
    return char, humanoid, root
end

local function dist2D(a, b)
    local dx = a.X - b.X
    local dz = a.Z - b.Z
    return math.sqrt(dx * dx + dz * dz)
end

local function flat(v)
    return Vector3.new(v.X, 0, v.Z)
end

-- cleanup expired casts
local function cleanupCasts(now)
    local function clean(list, field)
        for i = #list, 1, -1 do
            if list[i][field] and list[i][field] < now then
                table.remove(list, i)
            end
        end
    end
    clean(casts.stalactites, "expire")
    clean(casts.gaze, "expire")
    clean(casts.tail, "expire")
    clean(casts.breath, "expire")
    clean(casts.lance, "expire")
    clean(casts.spike, "expire")
    clean(casts.scales, "expire")
    clean(casts.sentinels, "expire")
    clean(casts.orbs, "expire")
end

-- cast listeners -------------------------------------------------------------
local castConnect = {}

castConnect[#castConnect + 1] = rv.FrostDragonBreath.Cast.OnClientEvent:Connect(function(start, a, b)
    local boss = getBoss()
    local root, rig = getRig(boss)
    local neck = rig and rig:FindFirstChild("Neck")
    if not root or not neck then
        return
    end
    table.insert(casts.breath, {
        start = start,
        origin = Vector3.new(neck.Position.X, 0, neck.Position.Z),
        cf = root.CFrame,
        a = a,
        b = b,
        expire = start + M.Breath.Duration + 0.25,
    })
end)

castConnect[#castConnect + 1] = rv.FrostDragonStalactites.Volley.OnClientEvent:Connect(function(impactTime, positions)
    for _, p in ipairs(positions) do
        if typeof(p) == "Vector3" then
            table.insert(casts.stalactites, { pos = Vector3.new(p.X, 0, p.Z), expire = impactTime + 0.35 })
        end
    end
end)

castConnect[#castConnect + 1] = rv.FrostDragonScales.Cast.OnClientEvent:Connect(function(start, rotationY, origin)
    local boss = getBoss()
    local root = getRig(boss)
    if not root then
        return
    end
    local mov = M.Scales
    local volleys = {}
    local cf = root.CFrame
    for v = 1, (mov.Volleys or 6) do
        local dirs = {}
        local rngs = {}
        for k = 1, (mov.Count or 40) do
            local ang = mov.angle(rotationY, v, k)
            dirs[k] = cf:VectorToWorldSpace(Vector3.new(math.sin(ang), 0, math.cos(ang)))
            rngs[k] = mov.range(v, k)
        end
        volleys[v] = { time = start + mov.volleyTime(v), dirs = dirs, rngs = rngs }
    end
    table.insert(casts.scales, {
        start = start,
        origin = Vector3.new(origin.X, 0, origin.Z),
        volleys = volleys,
        expire = start + mov.Duration + 0.2,
    })
end)

castConnect[#castConnect + 1] = rv.FrostDragonTailSlam.Cast.OnClientEvent:Connect(function(start, center, _gaps)
    table.insert(casts.tail, {
        start = start,
        center = Vector3.new(center.X, 0, center.Z),
        jumped = {},
        expire = start + M.TailSlam.Duration + 0.2,
    })
end)

castConnect[#castConnect + 1] = rv.FrostDragonSentinels.Cast.OnClientEvent:Connect(function(start, turrets)
    local mov = M.Sentinels
    local emissions = mov.emissions()
    local fireStart = mov.FireStart or 1.3
    local rate = mov.Rate or 0.25
    local arms = mov.Arms or 3
    local turretData = {}
    if type(turrets) == "table" then
        for ti, t in ipairs(turrets) do
            if type(t) == "table" and t.pos then
                local phase = tonumber(t.phase) or 0
                local emits = {}
                for e = 0, emissions do
                    local dirs = {}
                    for arm = 1, arms do
                        local ang = mov.angle(ti, e, arm, phase)
                        dirs[arm] = { math.cos(ang), math.sin(ang) }
                    end
                    emits[#emits + 1] = { time = start + fireStart + e * rate, dirs = dirs }
                end
                turretData[#turretData + 1] = {
                    x = t.pos.X,
                    z = t.pos.Z,
                    emits = emits,
                }
            end
        end
    end
    table.insert(casts.sentinels, {
        start = start,
        turrets = turretData,
        expire = start + mov.Duration + 0.2,
    })
end)

castConnect[#castConnect + 1] = rv.FrostDragonSpikeField.Cast.OnClientEvent:Connect(function(start, cf)
    if typeof(cf) ~= "CFrame" then
        return
    end
    table.insert(casts.spike, {
        start = start,
        cf = cf,
        expire = start + M.Spike.Duration + 0.25,
    })
end)

castConnect[#castConnect + 1] = rv.FrostDragonLance.Cast.OnClientEvent:Connect(function(start, lanes)
    local normalized = {}
    if type(lanes) == "table" then
        for _, l in ipairs(lanes) do
            if type(l) == "table" and l.origin and l.dir then
                local d = Vector3.new(l.dir.X, 0, l.dir.Z)
                if d.Magnitude > 0.001 then
                    normalized[#normalized + 1] = {
                        origin = Vector3.new(l.origin.X, 0, l.origin.Z),
                        dir = d.Unit,
                    }
                end
            end
        end
    end
    table.insert(casts.lance, {
        start = start,
        lanes = normalized,
        expire = start + M.Lance.VolleyTime + 0.25,
    })
end)

castConnect[#castConnect + 1] = rv.FrostDragonGaze.Cast.OnClientEvent:Connect(function(kind, pos, detonateAt)
    if typeof(pos) ~= "Vector3" then
        return
    end
    local radius = kind == "Blast" and M.Gaze.BlastRadius or M.Gaze.TrailRadius
    table.insert(casts.gaze, {
        pos = Vector3.new(pos.X, 0, pos.Z),
        radius = radius,
        impact = detonateAt,
        expire = detonateAt + 0.2,
    })
end)

castConnect[#castConnect + 1] = rv.FrostDragonOrb.Cast.OnClientEvent:Connect(function(start, startValue, targetValue, y, ultimate)
    local motion = ultimate and M.Orb.Ultimate or M.Orb
    local duration = (type(motion) == "table" and motion.Duration) or M.Orb.Duration
    local pulses = {}
    local pcount = motion.Pulses or 8
    local count = motion.Count or 26
    for p = 0, pcount - 1 do
        local cs, sn = {}, {}
        for k = 1, count do
            local ang = motion.angle(p, k)
            cs[k] = math.cos(ang)
            sn[k] = math.sin(ang)
        end
        pulses[p + 1] = { time = start + motion.pulseTime(p), cs = cs, sn = sn }
    end
    table.insert(casts.orbs, {
        start = start,
        targetValue = Vector3.new(targetValue.X, 0, targetValue.Z),
        y = y or 0,
        motion = motion,
        pulses = pulses,
        jumped = false,
        expire = start + duration + 0.3,
    })
end)

for _, c in ipairs(castConnect) do
    State.castConns[#State.castConns + 1] = c
end

-- Raid state listener: tracks round number and triggers instant RestartNow.
do
    local raidState = RS.Shared.Remotes.RaidState
    local conn = raidState.OnClientEvent:Connect(function(kind, payload, extra)
        local now = workspace:GetServerTimeNow()
        if (kind == "Snapshot" or kind == "State") and type(payload) == "table" then
            if type(payload.round) == "number" then
                State.raidRound = payload.round
            end
            if type(payload.status) == "string" then
                local prevStatus = State.raidStatus
                State.raidStatus = payload.status
                if payload.status == "Running" and prevStatus ~= "Running" then
                    State.attempts = (State.attempts or 0) + 1
                    if State.currentWin and not State.currentWin.recorded then
                        State.currentWin.nextStartAt = now
                        if State.lastVictoryAt then
                            State.lastIntermission = now - State.lastVictoryAt
                            State.currentWin.intermission = State.lastIntermission
                        end
                        if State.winStartedAt then
                            State.currentWin.startedAt = State.winStartedAt
                        end
                        if State.currentWin.startedAt then
                            State.lastCycle = now - State.currentWin.startedAt
                            State.currentWin.cycle = State.lastCycle
                        end
                        State.currentWin.recorded = true
                        State.winLog[#State.winLog + 1] = string.format(
                            "r%s fight=%.1f inter=%.1f cycle=%.1f",
                            tostring(State.currentWin.round),
                            tonumber(State.currentWin.elapsed) or -1,
                            State.currentWin.intermission or -1,
                            State.currentWin.cycle or -1
                        )
                        if #State.winLog > 12 then
                            table.remove(State.winLog, 1)
                        end
                    end
                    State.winStartedAt = now
                    State.lastVictoryAt = nil
                end
                if payload.status == "Failed" or payload.status == "Victory" then
                    State.finishReason = payload.status
                    if payload.status == "Victory" then
                        State.lastVictoryAt = now
                        if prevStatus ~= "Victory" then
                            recordWin(State.raidRound or payload.round)
                        end
                        if State.currentWin then
                            State.currentWin.victoryAt = now
                            if not State.currentWin.startedAt then
                                State.currentWin.startedAt = State.winStartedAt or now
                            end
                        end
                    end
                elseif payload.status == "Countdown" or payload.status == "Running" then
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
            State.currentWin = {
                round = State.raidRound,
                elapsed = type(extra) == "table" and tonumber(extra.elapsed) or nil,
                startedAt = State.winStartedAt or now,
                finishedAt = now,
                recorded = false,
            }
            if State.currentWin.elapsed then
                State.lastElapsed = State.currentWin.elapsed
            end
        end
    end)
    State.castConns[#State.castConns + 1] = conn
    pcall(function()
        raidState:FireServer("Snapshot")
    end)
    local eventsFolder = RS.Shared.Remotes.Events
    local rej = eventsFolder:FindFirstChild("AbilityRejected")
    if rej and rej:IsA("RemoteEvent") then
        local rc = rej.OnClientEvent:Connect(function()
            State.rejected = (State.rejected or 0) + 1
        end)
        State.castConns[#State.castConns + 1] = rc
    end
end

-- hazard math ---------------------------------------------------------------

local function circlePush(x, z, r)
    circleCount = circleCount + 1
    local c = circleBuf[circleCount]
    if c then
        c.x = x
        c.z = z
        c.r = r
    else
        circleBuf[circleCount] = { x = x, z = z, r = r }
    end
end

local SCALE_SPEED = M.Scales.Speed or 95
local SCALE_HIT = (M.Scales.HitRadius or 5) + CFG.Pad
local SENT_SPEED = M.Sentinels.Speed or 60
local SENT_RANGE = M.Sentinels.Range or 220
local SENT_HIT = (M.Sentinels.HitRadius or 3.5) + CFG.Pad
local STAL_R = M.Stalactites.Radius + CFG.Pad
local CYCLONE_R = (M.Cyclone.Radius or 14) + CFG.Pad + 12
local GAZE_R = (M.Gaze.Radius or 22) + CFG.Pad + 6

local function buildCircles(tf, now)
    circleCount = 0
    local pad = CFG.Pad

    local stal = casts.stalactites
    for i = 1, #stal do
        local z = stal[i]
        if tf <= z.expire + 0.05 then
            circlePush(z.pos.X, z.pos.Z, STAL_R)
        end
    end

    local gazes = casts.gaze
    for i = 1, #gazes do
        local g = gazes[i]
        if tf <= g.impact + 0.15 then
            circlePush(g.pos.X, g.pos.Z, g.radius + pad)
        end
    end

    local scales = casts.scales
    for i = 1, #scales do
        local c = scales[i]
        if tf >= c.start and tf <= c.expire then
            local volleys = c.volleys
            local ox, oz = c.origin.X, c.origin.Z
            for v = 1, #volleys do
                local vol = volleys[v]
                local trav = (tf - vol.time) * SCALE_SPEED
                if trav >= 0 then
                    local dirs, rngs = vol.dirs, vol.rngs
                    for k = 1, #dirs do
                        if trav < rngs[k] then
                            local d = dirs[k]
                            circlePush(ox + d.X * trav, oz + d.Z * trav, SCALE_HIT)
                        end
                    end
                end
            end
        end
    end

    local sentinels = casts.sentinels
    for i = 1, #sentinels do
        local c = sentinels[i]
        if tf >= c.start and tf <= c.expire then
            local turrets = c.turrets
            for ti = 1, #turrets do
                local t = turrets[ti]
                local emits = t.emits
                for e = 1, #emits do
                    local em = emits[e]
                    local trav = (tf - em.time) * SENT_SPEED
                    if trav >= 0 and trav < SENT_RANGE then
                        local dirs = em.dirs
                        for arm = 1, #dirs do
                            local d = dirs[arm]
                            circlePush(t.x + d[1] * trav, t.z + d[2] * trav, SENT_HIT)
                        end
                    end
                end
            end
        end
    end

    local orbs = casts.orbs
    for i = 1, #orbs do
        local c = orbs[i]
        if tf >= c.start and tf <= c.expire then
            local motion = c.motion
            local speed = motion.Speed or 75
            local range = motion.Range or 540
            local hitR = (motion.HitRadius or 3.5) + pad
            local tx, tz = c.targetValue.X, c.targetValue.Z
            local pulses = c.pulses
            for p = 1, #pulses do
                local pulse = pulses[p]
                local trav = (tf - pulse.time) * speed
                if trav >= 0 and trav < range then
                    local cs, sn = pulse.cs, pulse.sn
                    for k = 1, #cs do
                        circlePush(tx + cs[k] * trav, tz + sn[k] * trav, hitR)
                    end
                end
            end
        end
    end

    local actors = workspace:FindFirstChild("FrostDragonActors")
    if actors then
        for _, a in ipairs(actors:GetChildren()) do
            if a:IsA("BasePart") then
                local p = a.Position
                if a.Name == "Cyclone" then
                    circlePush(p.X, p.Z, CYCLONE_R)
                elseif a.Name == "GazeTarget" then
                    circlePush(p.X, p.Z, GAZE_R)
                end
            end
        end
    end

    return circleCount
end

local function lanesUnsafe(pos, tf)
    local pad = CFG.Pad
    for _, c in ipairs(casts.lance) do
        if tf <= c.expire and tf >= c.start - 0.05 then
            for _, lane in ipairs(c.lanes) do
                local rx = pos.X - lane.origin.X
                local rz = pos.Z - lane.origin.Z
                local along = -(rx * lane.dir.X + rz * lane.dir.Z)
                if along > -2 and along < M.Lance.Length then
                    local px = rx + lane.dir.X * along
                    local pz = rz + lane.dir.Z * along
                    local perp = math.sqrt(px * px + pz * pz)
                    if perp < M.Lance.HalfWidth + pad + 1.5 then
                        return true
                    end
                end
            end
        end
    end
    return false
end

local function breathUnsafe(pos, tf)
    for _, c in ipairs(casts.breath) do
        if tf <= c.expire and tf >= c.start - 0.1 then
            local rel = Vector3.new(pos.X - c.origin.X, 0, pos.Z - c.origin.Z)
            if rel.Magnitude <= M.Breath.Reach then
                local localRel = c.cf:VectorToObjectSpace(rel)
                local t0 = math.max(tf, c.start + M.Breath.Windup)
                local t1 = c.start + M.Breath.BreathEnd
                if t0 <= t1 then
                    local pad = CFG.Pad + 3
                    local steps = math.max(1, math.ceil((t1 - t0) / 0.08))
                    for i = 0, steps do
                        local tt = t0 + (t1 - t0) * (i / steps)
                        local ang = M.Breath.angle(tt - c.start, c.a, c.b)
                        local dx = math.sin(ang)
                        local dz = math.cos(ang)
                        local proj = localRel.X * dx + localRel.Z * dz
                        if proj > -3 and proj < M.Breath.Reach then
                            local perp = math.abs(localRel.X * dz - localRel.Z * dx)
                            if perp < M.Breath.Width / 2 + pad then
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

local SPIKE = M.Spike
local SPIKE_GRID = SPIKE.Grid
local SPIKE_TILE = SPIKE.Tile
local SPIKE_HALF = (SPIKE_GRID + 1) / 2

local function spikeUnsafe(pos, tf)
    for _, c in ipairs(casts.spike) do
        if tf <= c.expire and tf >= c.start then
            local localPos = c.cf:PointToObjectSpace(Vector3.new(pos.X, c.cf.Position.Y, pos.Z))
            local ix = math.floor(localPos.X / SPIKE_TILE + SPIKE_HALF + 0.5)
            local iz = math.floor(localPos.Z / SPIKE_TILE + SPIKE_HALF + 0.5)
            if ix >= 1 and ix <= SPIKE_GRID and iz >= 1 and iz <= SPIKE_GRID then
                for w = 1, #SPIKE.Waves do
                    local pop = c.start + SPIKE.Waves[w] + SPIKE.Warn
                    if tf >= pop - 0.4 and tf <= pop + 0.74 then
                        local ok, active = pcall(SPIKE.active, w, ix, iz)
                        if ok and active then
                            return true
                        end
                    end
                end
            end
        end
    end
    return false
end

local function pointDanger(pos, tf)
    local pad = CFG.Pad
    local danger = 0
    local px, pz = pos.X, pos.Z
    for i = 1, circleCount do
        local c = circleBuf[i]
        local dx = px - c.x
        local dz = pz - c.z
        local rr = c.r
        local d2 = dx * dx + dz * dz
        if d2 < rr * rr then
            danger = danger + (rr - math.sqrt(d2)) + 1
        end
    end
    if lanesUnsafe(pos, tf) then
        danger = danger + 500
    end
    if breathUnsafe(pos, tf) then
        danger = danger + 400
    end
    if spikeUnsafe(pos, tf) then
        danger = danger + 300
    end
    return danger
end

-- healing -------------------------------------------------------------------
local function findBlessing(name, curPos)
    local rb = workspace:FindFirstChild("RaidBlessings")
    if not rb then
        return nil
    end
    local best, bestD = nil, math.huge
    for _, p in ipairs(rb:GetChildren()) do
        if p:IsA("BasePart") and p.Name == name then
            local d = dist2D(curPos, p.Position)
            if d < bestD then
                best, bestD = p, d
            end
        end
    end
    return best
end

local function findHealTarget(curPos)
    return findBlessing("NatureBlessing", curPos)
end

local function findCrystal(boss, curPos)
    if not boss then
        return nil
    end
    local best, bestD = nil, math.huge
    for _, c in ipairs(boss:GetChildren()) do
        if c.Name == "FrostCrystal" then
            local part = c:FindFirstChild("HumanoidRootPart")
                or c:FindFirstChild("Head")
                or (c:IsA("BasePart") and c)
                or (c:IsA("Model") and (c.PrimaryPart or c:FindFirstChildWhichIsA("BasePart")))
            if part then
                local p = Vector3.new(part.Position.X, 0, part.Position.Z)
                local d = dist2D(curPos, p)
                if d < bestD then
                    best, bestD = p, d
                end
            end
        end
    end
    return best
end

-- targeting -----------------------------------------------------------------

local function chooseTarget(now, pos, bossPos, hpRatio)
    local tf = now + CFG.Lookahead
    local candidates = {}
    local speed = CFG.WalkSpeed

    local function add(x, z, kind)
        candidates[#candidates + 1] = { pos = Vector3.new(x, 0, z), kind = kind or "orbit" }
    end

    if bossPos then
        local n = CFG.OrbitStops
        for i = 0, n - 1 do
            local ang = (i / n) * math.pi * 2
            local sx, sz = math.sin(ang), math.cos(ang)
            add(bossPos.X + sx * CFG.OrbitRadius, bossPos.Z + sz * CFG.OrbitRadius, "orbit")
            add(bossPos.X + sx * CFG.OrbitRadius2, bossPos.Z + sz * CFG.OrbitRadius2, "orbit2")
            add(bossPos.X + sx * 40, bossPos.Z + sz * 40, "orbit3")
        end
    end

    -- local escape candidates
    for i = 0, 7 do
        local ang = (i / 8) * math.pi * 2
        local sx, sz = math.sin(ang), math.cos(ang)
        add(pos.X + sx * 26, pos.Z + sz * 26, "near")
        add(pos.X + sx * CFG.EscapeRadius, pos.Z + sz * CFG.EscapeRadius, "escape")
    end

    -- heal orb target
    local healOrb = nil
    if hpRatio < CFG.HealThreshold then
        healOrb = findHealTarget(pos)
        if healOrb then
            add(healOrb.Position.X, healOrb.Position.Z, "heal")
        end
    end

    local best, bestScore = nil, math.huge
    for i = 1, #candidates do
        local cand = candidates[i]
        local danger = pointDanger(cand.pos, tf)
        local dCur = dist2D(pos, cand.pos)
        local eta = dCur / speed
        if eta > CFG.Lookahead + 0.02 then
            danger = danger + pointDanger(cand.pos, tf + (eta - CFG.Lookahead) * 0.5)
        end
        local score = danger * 100
        if bossPos then
            local dB = dist2D(cand.pos, bossPos)
            if dB > CFG.BossMelee then
                score = score + (dB - CFG.BossMelee) * 12
            elseif dB < 11 then
                score = score + (11 - dB) * 2
            else
                score = score + math.abs(dB - CFG.OrbitRadius) * 0.1
            end
        end
        score = score + dCur * 0.45
        if cand.kind == "heal" then
            score = score - 80
        elseif cand.kind == "escape" then
            score = score + 5
        end
        if danger == 0 then
            if not best or score < bestScore then
                best, bestScore = cand, score
            end
        elseif not best or bestScore >= 100 then
            if not best or score < bestScore then
                best, bestScore = cand, score
            end
        end
    end

    -- If every coarse candidate is still in danger (dense bolts, expanding rings), search a finer ring set.
    if (not best) or bestScore >= 100 then
        local searchBest, searchScore = best, bestScore
        local radii = { 14, 24, 36, 50, 68 }
        for ri = 1, #radii do
            local r = radii[ri]
            for i = 0, 15 do
                local ang = (i / 16) * math.pi * 2
                local cand = { pos = Vector3.new(pos.X + math.sin(ang) * r, 0, pos.Z + math.cos(ang) * r), kind = "search" }
                local danger = pointDanger(cand.pos, tf)
                local score = danger * 100 + dist2D(pos, cand.pos) * 0.4
                if bossPos then
                    local dB = dist2D(cand.pos, bossPos)
                    if dB > CFG.BossMelee then
                        score = score + (dB - CFG.BossMelee) * 2.5
                    end
                end
                if not searchBest or score < searchScore then
                    searchBest, searchScore = cand, score
                end
            end
        end
        if searchBest then
            best, bestScore = searchBest, searchScore
        end
    end

    if not best then
        best = { pos = pos, kind = "stay" }
    end
    local kind = best.kind
    if healOrb and hpRatio < CFG.HealThreshold and dist2D(pos, healOrb.Position) < 18 then
        kind = "heal"
    end
    return best.pos, kind, bestScore
end

-- movement / noclip ---------------------------------------------------------

local function ensureFacing(char, root)
    local att = root:FindFirstChild("RimeAutoAtt")
    if not att or not att:IsA("Attachment") then
        att = Instance.new("Attachment")
        att.Name = "RimeAutoAtt"
        att.Parent = root
    end
    local ao = root:FindFirstChild("RimeAutoFacing")
    if not ao or not ao:IsA("AlignOrientation") then
        pcall(function()
            local old = root:FindFirstChild("RimeAutoFacing")
            if old then
                old:Destroy()
            end
        end)
        ao = Instance.new("AlignOrientation")
        ao.Name = "RimeAutoFacing"
        ao.Mode = Enum.OrientationAlignmentMode.OneAttachment
        ao.MaxTorque = 1e8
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
    for _, name in ipairs({ "RimeAutoFacing", "RimeAutoAtt" }) do
        local d = char:FindFirstChild(name, true)
        if d then
            d:Destroy()
        end
    end
end

local function applyNoclip(char)
    if not State.noclip then
        return
    end
    for _, part in ipairs(char:GetDescendants()) do
        if part:IsA("BasePart") then
            if State.originalCollide[part] == nil then
                State.originalCollide[part] = part.CanCollide
            end
            if part.CanCollide then
                part.CanCollide = false
            end
        end
    end
end

local function restoreCollide()
    for part, original in pairs(State.originalCollide) do
        if part.Parent and part:IsA("BasePart") then
            part.CanCollide = original
        end
    end
    table.clear(State.originalCollide)
end

local UIS = game:GetService("UserInputService")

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
    local shownRime = State.rimeValue or 0
    local rate = uptime > 0.75 and ((State.rimeEarned or 0) * 3600 / uptime) or 0

    refs.uptime.Text = fmtDuration(uptime)
    refs.attempts.Text = tostring(State.attempts or 0)
    refs.rime.Text = fmtInt(shownRime)
    refs.rate.Text = (rate > 0 and "+" or "") .. fmtCompact(rate) .. "/h"

    local status, color
    if State.lastError then
        status, color = "ERROR", Color3.fromRGB(255, 95, 115)
    elseif State.finishReason then
        status, color = "RETRY", Color3.fromRGB(255, 196, 87)
    elseif State.raidStatus == "Running" and State.active then
        status, color = "LIVE", Color3.fromRGB(92, 235, 165)
    elseif State.raidStatus == "Running" then
        status, color = "ARMED", Color3.fromRGB(92, 198, 255)
    elseif State.raidStatus then
        status, color = tostring(State.raidStatus):upper():sub(1, 7), Color3.fromRGB(92, 198, 255)
    else
        status, color = "IDLE", Color3.fromRGB(150, 165, 190)
    end
    refs.status.Text = status
    refs.status.TextColor3 = color
    refs.pill.BackgroundColor3 = color
    refs.dot.BackgroundColor3 = color

    local hp = math.max(0, State.hp or 0)
    refs.footer.Text = string.format(
        "WINS %d  |  ROUND %s  |  HP %s",
        State.wins or 0,
        tostring(State.raidRound or 0),
        fmtCompact(hp)
    )
end

local function buildUI()
    if not CFG.ShowUI then
        State.ui = nil
        State.uiRefs = nil
        return
    end

    local gui = Instance.new("ScreenGui")
    gui.Name = "RimeAutoUI"
    gui.ResetOnSpawn = false
    gui.IgnoreGuiInset = true
    gui.DisplayOrder = 99998
    gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

    -- Prefer executor hidden UI (Arceus X / Volt); fall back to PlayerGui.
    local parent = LocalPlayer:FindFirstChild("PlayerGui") or LocalPlayer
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
        gui.Parent = LocalPlayer:FindFirstChild("PlayerGui") or LocalPlayer
    end

    local frame = Instance.new("Frame")
    frame.Name = "Panel"
    frame.Size = UDim2.fromOffset(310, 178)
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
    bgGrad.Color = ColorSequence.new(Color3.fromRGB(20, 28, 46), Color3.fromRGB(9, 13, 23))
    bgGrad.Parent = frame

    local stroke = Instance.new("UIStroke")
    stroke.Thickness = 1
    stroke.Color = Color3.fromRGB(82, 112, 155)
    stroke.Transparency = 0.62
    stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    stroke.Parent = frame

    local accent = Instance.new("Frame")
    accent.Name = "Accent"
    accent.Size = UDim2.new(1, -28, 0, 2)
    accent.Position = UDim2.fromOffset(14, 0)
    accent.BackgroundColor3 = Color3.fromRGB(86, 203, 255)
    accent.BorderSizePixel = 0
    accent.Parent = frame
    local accentCorner = Instance.new("UICorner")
    accentCorner.CornerRadius = UDim.new(0, 1)
    accentCorner.Parent = accent
    local accentGrad = Instance.new("UIGradient")
    accentGrad.Color = ColorSequence.new(Color3.fromRGB(86, 203, 255), Color3.fromRGB(169, 132, 255))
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
    logo.BackgroundColor3 = Color3.fromRGB(86, 203, 255)
    logo.BorderSizePixel = 0
    logo.Parent = frame
    local logoCorner = Instance.new("UICorner")
    logoCorner.CornerRadius = UDim.new(0, 8)
    logoCorner.Parent = logo
    local logoGrad = Instance.new("UIGradient")
    logoGrad.Rotation = 45
    logoGrad.Color = ColorSequence.new(Color3.fromRGB(86, 203, 255), Color3.fromRGB(143, 104, 255))
    logoGrad.Parent = logo
    local logoText = Instance.new("TextLabel")
    logoText.Size = UDim2.new(1, 0, 1, 0)
    logoText.BackgroundTransparency = 1
    logoText.Font = Enum.Font.GothamBold
    logoText.TextSize = 15
    logoText.TextColor3 = Color3.fromRGB(255, 255, 255)
    logoText.Text = "R"
    logoText.Parent = logo

    local title = Instance.new("TextLabel")
    title.BackgroundTransparency = 1
    title.Position = UDim2.fromOffset(46, 6)
    title.Size = UDim2.fromOffset(150, 18)
    title.Font = Enum.Font.GothamBold
    title.TextSize = 13
    title.TextColor3 = Color3.fromRGB(240, 246, 255)
    title.TextXAlignment = Enum.TextXAlignment.Left
    title.Text = "RIME VALLEY"
    title.Parent = frame

    local subtitle = Instance.new("TextLabel")
    subtitle.BackgroundTransparency = 1
    subtitle.Position = UDim2.fromOffset(46, 23)
    subtitle.Size = UDim2.fromOffset(150, 12)
    subtitle.Font = Enum.Font.GothamMedium
    subtitle.TextSize = 8
    subtitle.TextColor3 = Color3.fromRGB(125, 150, 185)
    subtitle.TextXAlignment = Enum.TextXAlignment.Left
    subtitle.Text = "AUTO FARM  /  STATUS"
    subtitle.Parent = frame

    local pill = Instance.new("Frame")
    pill.Name = "StatusPill"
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
    close.Name = "Close"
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
        card.BackgroundColor3 = Color3.fromRGB(21, 29, 46)
        card.BackgroundTransparency = 0.12
        card.BorderSizePixel = 0
        card.Parent = frame
        local c = Instance.new("UICorner")
        c.CornerRadius = UDim.new(0, 9)
        c.Parent = card
        local st = Instance.new("UIStroke")
        st.Thickness = 1
        st.Color = Color3.fromRGB(70, 95, 130)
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

    local footer = Instance.new("TextLabel")
    footer.Name = "Footer"
    footer.BackgroundTransparency = 1
    footer.Position = UDim2.fromOffset(14, 151)
    footer.Size = UDim2.fromOffset(282, 16)
    footer.Font = Enum.Font.GothamMedium
    footer.TextSize = 9
    footer.TextColor3 = Color3.fromRGB(120, 140, 170)
    footer.TextXAlignment = Enum.TextXAlignment.Left
    footer.Text = "WINS 0  |  ROUND 0  |  HP 0"
    footer.Parent = frame

    -- Scale down on small Android viewports (Arceus X).
    local uiScale = Instance.new("UIScale")
    uiScale.Parent = frame
    local function applyScale()
        local cam = workspace.CurrentCamera
        local vp = cam and cam.ViewportSize or Vector2.new(1280, 720)
        if vp.X < 560 or vp.Y < 360 then
            uiScale.Scale = 0.78
        elseif vp.X < 800 or vp.Y < 520 then
            uiScale.Scale = 0.9
        else
            uiScale.Scale = 1
        end
    end
    applyScale()
    local cam = workspace.CurrentCamera
    if cam then
        track(cam:GetPropertyChangedSignal("ViewportSize"):Connect(applyScale))
    end

    -- Drag: mouse on desktop, touch on Android. InputChanged is bound globally so
    -- the drag keeps tracking even when the finger leaves the header.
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
        footer = footer,
        status = status,
        pill = pill,
        dot = dot,
    }
    updateUI()
end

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

local function isMobileExecutor()
    if UIS.TouchEnabled and not UIS.KeyboardEnabled then
        return true
    end
    local ok, name = pcall(function()
        return identifyexecutor and identifyexecutor()
    end)
    if ok and type(name) == "string" then
        local n = name:lower()
        if n:find("arceus", 1, true) or n:find("delta", 1, true) or n:find("fluxus", 1, true)
            or n:find("codex", 1, true) or n:find("hydrogen", 1, true) or n:find("trigon", 1, true) then
            return true
        end
    end
    return false
end

local function castSkillRemoteSlot(slot)
    local ev = RS.Shared.Remotes.Events:FindFirstChild("attack")
    if not ev then
        return false
    end
    local ok = pcall(function()
        ev:FireServer("Skill", "Skill" .. slot, nil, nil)
    end)
    return ok
end

local function fireSlashRemote()
    local ev = RS.Shared.Remotes.Events:FindFirstChild("attack")
    if not ev then
        return
    end
    pcall(function()
        ev:FireServer("Slash")
    end)
end

local function skillReady()
    local p = LocalPlayer
    local stats = p:FindFirstChild("Stats")
    if not stats then
        return nil
    end
    local skillAttack = p:FindFirstChild("skillAttack")
    if skillAttack and skillAttack.Value then
        return nil
    end
    if p:FindFirstChild("Disabled") then
        return nil
    end
    -- Z sword skill is not present for the equipped sword ("Prot"), F rune resolves to nil.
    -- Use the three slot skills only so one dead key cannot starve the others.
    local cursor = State.skillCursor or 0
    for off = 1, 3 do
        local i = ((cursor + off - 1) % 3) + 1
        local st = stats["Skill" .. i]
        if st and st.Value ~= "" then
            local cd = st:FindFirstChild("cooldown")
            local can = st:FindFirstChild("canAttack")
            if cd and can and cd.Value == 0 and can.Value then
                State.skillCursor = i
                return ({ "Q", "E", "R" })[i]
            end
        end
    end
    return nil
end

-- prediction time for jump scheduling (velocity-aware so moving through rings still clears them)
local function ringJumpCheck(now, humanoid, root)
    if CFG.Fly then
        return false
    end
    local state = humanoid:GetState()
    local onGround = humanoid.FloorMaterial ~= Enum.Material.Air
        and state ~= Enum.HumanoidStateType.Jumping
        and state ~= Enum.HumanoidStateType.Freefall
    if not onGround then
        return false
    end
    local pos = root.Position
    local vel = root.AssemblyLinearVelocity
    local jumpWindow = CFG.JumpLead

    local function timeToRing(center, ringRadius, ringSpeed)
        local dx = pos.X - center.X
        local dz = pos.Z - center.Z
        local dist = math.sqrt(dx * dx + dz * dz)
        if dist < 0.01 then
            return (ringRadius / ringSpeed), 0, 0
        end
        local nx, nz = dx / dist, dz / dist
        local vRad = vel.X * nx + vel.Z * nz -- positive = moving outward
        local vGap = ringSpeed - vRad
        if math.abs(vGap) < 1 then
            return nil, dist, vRad
        end
        return (dist - ringRadius) / vGap, dist, vRad
    end

    local function doJump(tag, ringR, dist, vRad, dt)
        humanoid.Jump = true
        humanoid.Jump = false
        humanoid.Jump = true
        State.jumps = (State.jumps or 0) + 1
        State.lastJumpAt = now
        State.jumpLog = State.jumpLog or {}
        State.jumpLog[#State.jumpLog + 1] = string.format(
            "%.1f %s r=%.0f d=%.0f vr=%.0f dt=%.2f",
            now, tag, ringR, dist, vRad, dt
        )
        if #State.jumpLog > 20 then
            table.remove(State.jumpLog, 1)
        end
        return true
    end

    local tail = casts.tail
    for i = 1, #tail do
        local c = tail[i]
        local speed = M.TailSlam.Speed or 80
        local range = (M.TailSlam.Range or 560) + 12
        for k, slam in ipairs(M.TailSlam.Slams) do
            if not c.jumped[k] then
                local age = now - (c.start + slam)
                if age >= 0 then
                    local ringR = age * speed
                    if ringR <= range then
                        local dt, dist, vRad = timeToRing(c.center, ringR, speed)
                        if dt and dt > 0 and dt <= jumpWindow then
                            c.jumped[k] = true
                            return doJump("tail" .. k, ringR, dist, vRad, dt)
                        end
                    end
                end
            end
        end
    end

    local orbs = casts.orbs
    for i = 1, #orbs do
        local c = orbs[i]
        if not c.jumped then
            local tExplode = c.start + (c.motion.ExplodeAt or 7.2)
            local speed = c.motion.ShockSpeed or 120
            local range = (c.motion.Range or 540) + 12
            if now >= tExplode then
                local ringR = (now - tExplode) * speed
                if ringR <= range then
                    local dt, dist, vRad = timeToRing(c.targetValue, ringR, speed)
                    if dt and dt > 0 and dt <= jumpWindow then
                        c.jumped = true
                        return doJump("orb", ringR, dist, vRad, dt)
                    end
                end
            end
        end
    end
    return false
end

local function getBossXZ(boss)
    local root = getRig(boss)
    if not root then
        return nil
    end
    return Vector3.new(root.Position.X, 0, root.Position.Z)
end

-- High-priority scripted positions for Cataclysm wall and Flight slam.
local function getSpecialTarget(boss, now, pos)
    if not boss then
        return nil
    end

    -- Cataclysm: hide behind the BreathWall actor, away from the boss.
    local wallStart = boss:GetAttribute("WallStarted")
    local wallEnd = boss:GetAttribute("WallEnd")
    if type(wallStart) == "number" and type(wallEnd) == "number" and now <= wallEnd + 0.3 then
        local actors = workspace:FindFirstChild("FrostDragonActors")
        local wall = actors and actors:FindFirstChild("BreathWall")
        local root, rig = getRig(boss)
        local head = rig and rig:FindFirstChild("Head")
        if wall and wall:IsA("BasePart") and head then
            local dir = flat(wall.Position - head.Position)
            if dir.Magnitude > 0.1 then
                dir = dir.Unit
                local halfThick = math.max(wall.Size.Z, wall.Size.X) / 2
                local safe = wall.Position + dir * (halfThick + 10)
                local tangent = Vector3.new(-dir.Z, 0, dir.X)
                return Vector3.new(safe.X, 0, safe.Z), "wall", tangent
            end
        end
    end

    -- Flight slam: stay outside SlamRadius of the landing point until the slam passes.
    local flightStart = boss:GetAttribute("FlightStarted")
    if type(flightStart) == "number" then
        local land = (M.Flight.Land or 1.9)
        local slamR = M.Flight.SlamRadius or 140
        local flightDur = M.Flight.Duration or 2.5
        if now >= flightStart and now <= flightStart + math.min(flightDur + 0.2, land + 0.6) then
            local flightTo = boss:GetAttribute("FlightTo")
            local dest = nil
            if typeof(flightTo) == "CFrame" then
                dest = Vector3.new(flightTo.X, 0, flightTo.Z)
            elseif typeof(flightTo) == "Vector3" then
                dest = Vector3.new(flightTo.X, 0, flightTo.Z)
            elseif typeof(flightTo) == "table" and flightTo.X and flightTo.Z then
                dest = Vector3.new(flightTo.X, 0, flightTo.Z)
            end
            if not dest then
                local root = getRig(boss)
                if root then
                    dest = Vector3.new(root.Position.X, 0, root.Position.Z)
                end
            end
            if dest then
                if now >= flightStart + 0.15 then
                    local away = flat(pos - dest)
                    if away.Magnitude < 1 then
                        away = Vector3.new(0, 0, 1)
                    else
                        away = away.Unit
                    end
                    return dest + away * (slamR + 20), "flight"
                end
            end
        end
    end

    return nil
end

local function removeHover()
    local root = State.hoverRoot
    if root then
        local hover = root:FindFirstChild("RimeAutoHover")
        if hover then
            hover:Destroy()
        end
        State.hoverRoot = nil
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

local function autoClickRestart(now)
    if not CFG.InstantRetry then
        return
    end
    if now - (State.lastRestartCheck or 0) < 0.05 then
        return
    end
    State.lastRestartCheck = now
    local gui = LocalPlayer:FindFirstChild("PlayerGui")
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
    State.retryLog[#State.retryLog + 1] = string.format("%.1f restartBtn fired=%s err=%s", now, tostring(fired), tostring(fireErr))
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
    if State.lastRetryKey == key and now - (State.lastRetryKeyAt or 0) < 3 then
        State.finishReason = nil
        return
    end
    State.lastRetryKey = key
    State.lastRetryKeyAt = now
    local ok, err = pcall(function()
        RS.Shared.Remotes.RaidState:FireServer("RestartNow", round)
    end)
    State.retryAttempts = (State.retryAttempts or 0) + 1
    State.retryLog[#State.retryLog + 1] = string.format(
        "%.1f retry round=%s reason=%s ok=%s",
        now, tostring(round), tostring(State.finishReason), tostring(ok)
    )
    if #State.retryLog > 10 then
        table.remove(State.retryLog, 1)
    end
    if State.retryAttempts >= 6 then
        State.finishReason = nil
        State.retryAttempts = 0
    end
end

local function scanKillAura(pos, now)
    if not CFG.KillAura then
        State.auraTarget = nil
        State.auraCount = 0
        return nil
    end
    local mobs = workspace:FindFirstChild("Mobs")
    if not mobs then
        State.auraTarget = nil
        State.auraCount = 0
        return nil
    end
    local list = {}
    local range = CFG.KillAuraRange
    for _, m in ipairs(mobs:GetChildren()) do
        local hum = m:FindFirstChildOfClass("Humanoid")
        local part = m:FindFirstChild("HumanoidRootPart") or m:FindFirstChild("Head")
        if hum and part and hum.Health > 0 then
            local d = dist2D(pos, part.Position)
            if d <= range then
                list[#list + 1] = { x = part.Position.X, z = part.Position.Z, d = d }
            end
        end
    end
    State.auraCount = #list
    if #list == 0 then
        State.auraTarget = nil
        return nil
    end
    table.sort(list, function(a, b)
        return a.d < b.d
    end)
    local pick = 1
    if #list > 1 then
        if now >= (State.auraNextAt or 0) then
            State.auraIdx = ((State.auraIdx or 0) % #list) + 1
            State.auraNextAt = now + CFG.KillAuraSwitch
        end
        pick = math.clamp(State.auraIdx or 1, 1, #list)
    end
    local t = list[pick]
    State.auraTarget = Vector3.new(t.x, 0, t.z)
    return State.auraTarget
end

local function getEvadeTarget(pos, closeGuard, now, anchorXZ)
    local actors = workspace:FindFirstChild("FrostDragonActors")
    State.evadeActor = nil
    if not actors or not anchorXZ then
        return nil
    end

    -- Tornado dodge: pick the point on a small safety circle around the Cyclone that is
    -- closest to the boss/crystal (the side facing the target). Character stays in skill/M1
    -- range and keeps attacking while the Cyclone slides past.
    local safeR = 19
    local best, bestScore = nil, math.huge
    for _, a in ipairs(actors:GetChildren()) do
        if a:IsA("BasePart") and a.Name == "Cyclone" then
            local sep = dist2D(anchorXZ, a.Position)
            local d = dist2D(pos, a.Position)
            if sep <= 110 and d < safeR + 22 then
                local dx = anchorXZ.X - a.Position.X
                local dz = anchorXZ.Z - a.Position.Z
                local m = math.sqrt(dx * dx + dz * dz)
                local ux, uz
                if m > 0.1 then
                    ux, uz = dx / m, dz / m
                else
                    local px = pos.X - a.Position.X
                    local pz = pos.Z - a.Position.Z
                    local pm = math.sqrt(px * px + pz * pz)
                    if pm > 0.1 then
                        ux, uz = px / pm, pz / pm
                    else
                        ux, uz = 1, 0
                    end
                end
                local cand = Vector3.new(a.Position.X + ux * safeR, 0, a.Position.Z + uz * safeR)
                local score = sep + math.abs(d - safeR)
                if score < bestScore then
                    bestScore = score
                    best = cand
                end
            end
        end
    end
    return best
end

local function mainStep(dt)
    local now = serverNow()
    State.now = now
    autoClickRestart(now)
    handleInstantRetry(now)
    local char, humanoid, root = getCharacter()
    local boss = getBoss()
    if not char or not humanoid or not root then
        State.active = false
        State.mode = "nochar"
        return
    end

    -- After Victory the boss death/explosion tick can still kill a grounded character.
    -- Ascend and anchor above the arena until the next Countdown restores the spawn.
    if State.raidStatus == "Victory" or State.finishReason == "Victory" then
        State.active = false
        State.mode = "victory"
        releaseMouse()
        if State.celebrateAnchor ~= root and State.hoverRoot ~= root and not State.celebrateAnchor then
            State.celebrateAnchor = root
            root.Anchored = true
        end
        if State.hoverRoot == root then
            root.Anchored = false
        end
        local p = root.Position
        local ny = math.min(60, p.Y + 45 * math.min(dt, 0.05))
        root.CFrame = CFrame.new(p.X, ny, p.Z)
        humanoid.AutoRotate = false
        return
    end

    State.hp = humanoid.Health
    local hp = State.hp
    if State.prevHp and State.prevHp - hp > 250000 and now - State.lastHitAt > 0.18 then
        State.lastHitAt = now
        local p = root.Position
        State.hits[#State.hits + 1] = string.format(
            "%.1f dmg=%dk pos=%.0f,%.0f mode=%s c=%d hp=%d",
            now, math.floor((State.prevHp - hp) / 1000), p.X, p.Z,
            tostring(State.decMode), State.circles or 0, math.floor(hp)
        )
        if #State.hits > 30 then
            table.remove(State.hits, 1)
        end
    end
    State.prevHp = hp
    local hpRatio = humanoid.Health / math.max(humanoid.MaxHealth, 1)
    local bossRoot = getRig(boss)
    local fighting = boss and boss.Parent and boss:GetAttribute("Fighting") == true
    local bossXZ = getBossXZ(boss)

    if not fighting or not bossXZ then
        local status = State.raidStatus
        local holdHover = CFG.Fly and State.hoverRoot == root and not root.Anchored
            and status ~= "Countdown" and status ~= "Failed" and status ~= "Victory"
        if holdHover then
            -- Boss is travelling/breathing between phases: stay exactly where we are instead of
            -- dropping to the floor and flying up again (that looked like lag-back/tweak-back).
            State.active = false
            State.mode = "boss_travel"
            releaseMouse()
            return
        end
        State.active = false
        State.mode = "waiting"
        releaseMouse()
        humanoid.WalkSpeed = State.baseWalkSpeed
        if State.anchorRoot then
            pcall(function()
                State.anchorRoot.Anchored = false
            end)
            State.anchorRoot = nil
        end
        if State.celebrateAnchor then
            pcall(function()
                State.celebrateAnchor.Anchored = false
            end)
            State.celebrateAnchor = nil
        end
        removeHover()
        restoreHumanoidStates()
        return
    end

    State.active = true
    State.mode = "fight"

    if humanoid.WalkSpeed ~= CFG.WalkSpeed then
        humanoid.WalkSpeed = CFG.WalkSpeed
    end
    if State.noclip then
        -- re-scan every step: torso MeshParts can stream in after CharacterAdded
        applyNoclip(char)
    end

    -- Decision loop runs every CFG.DecisionInterval seconds
    if now - State.lastDecision >= CFG.DecisionInterval then
        State.lastDecision = now
        if CFG.SuperOptimize and now - (State.lastCleanup or 0) >= CFG.CleanupInterval then
            State.lastCleanup = now
            pcall(stripEffects)
        end
        cleanupCasts(now)
        local pos = root.Position
        local tf = now + CFG.Lookahead
        State.circles = buildCircles(tf, now)
        local crystalPos = findCrystal(boss, pos)
        State.crystal = crystalPos
        local wf = boss:GetAttribute("WallFire")
        local we = boss:GetAttribute("WallEnd")
        local wallFiringNow = type(wf) == "number" and type(we) == "number" and now >= wf - 0.25 and now <= we + 0.25
        local healOrb = nil
        if hpRatio < 0.65 then
            healOrb = findHealTarget(pos)
        end
        local starOrb = nil
        if not healOrb and not wallFiringNow and not crystalPos then
            local nearStar = findBlessing("StarBlessing", pos)
            if nearStar and dist2D(pos, nearStar.Position) <= CFG.CollectStarRange then
                starOrb = nearStar
            end
        end
        if healOrb or starOrb then
            local orb = healOrb or starOrb
            State.target = Vector3.new(orb.Position.X, 0, orb.Position.Z)
            State.mode = "heal"
            State.score = 0
            State.faceTarget = crystalPos or bossXZ
            State.blessingTarget = orb.Name
        elseif crystalPos then
            State.blessingTarget = nil
            local healOrb2 = nil
            if hpRatio < 0.55 then
                healOrb2 = findHealTarget(pos)
            end
            if healOrb2 then
                State.target = Vector3.new(healOrb2.Position.X, 0, healOrb2.Position.Z)
                State.mode = "heal"
                State.score = 0
                State.faceTarget = crystalPos
            else
                -- Stay around the crystal but dodge active hazards (Cyclone ticks killed here before).
                local bestPt, bestScore = nil, math.huge
                local offsets = { 6, 10, 14 }
                for oi = 1, #offsets do
                    local r = offsets[oi]
                    for i = 0, 15 do
                        local ang = (i / 16) * math.pi * 2
                        local cand = Vector3.new(crystalPos.X + math.sin(ang) * r, 0, crystalPos.Z + math.cos(ang) * r)
                        local sc = pointDanger(cand, tf) * 100 + dist2D(pos, cand) * 0.45
                        if sc < bestScore then
                            bestScore = sc
                            bestPt = cand
                        end
                    end
                end
                if bestPt then
                    State.target = bestPt
                else
                    local away = flat(pos - crystalPos)
                    if away.Magnitude > 0.1 then
                        State.target = crystalPos + away.Unit * 6
                    else
                        State.target = crystalPos
                    end
                end
                State.mode = "crystal"
                State.score = bestScore or 0
                State.faceTarget = crystalPos
            end
        else
            State.faceTarget = bossXZ
            local special, specialKind, specialTangent = getSpecialTarget(boss, now, pos)
            if special then
                local bestPt = special
                local bestD = pointDanger(special, tf)
                if specialKind == "wall" then
                    -- Lock the wall anchor once per wall event; only slide along the wall when the
                    -- current spot becomes dangerous. Re-picking every tick caused left/right tweening.
                    local wallKey = tostring(boss:GetAttribute("WallStarted")) .. ":" .. tostring(boss:GetAttribute("WallEnd"))
                    local actors = workspace:FindFirstChild("FrostDragonActors")
                    local wall = actors and actors:FindFirstChild("BreathWall")
                    if State.wallKey ~= wallKey or not State.wallBase then
                        State.wallKey = wallKey
                        State.wallBase = special
                        local tangent = specialTangent
                        if not tangent then
                            local axis = flat(special - pos)
                            if axis.Magnitude > 0.1 then
                                axis = axis.Unit
                            else
                                axis = Vector3.new(1, 0, 0)
                            end
                            tangent = Vector3.new(-axis.Z, 0, axis.X)
                        end
                        State.wallTangent = tangent
                        local maxOff = 48
                        if wall and wall:IsA("BasePart") then
                            maxOff = math.clamp(math.max(wall.Size.X, wall.Size.Z) / 2 - 6, 14, 96)
                        end
                        State.wallMaxOff = maxOff
                        local rel = flat(pos - special)
                        State.wallOffset = math.clamp(rel.X * tangent.X + rel.Z * tangent.Z, -maxOff, maxOff)
                    end
                    local base = State.wallBase
                    local tangent = State.wallTangent or Vector3.new(1, 0, 0)
                    local maxOff = State.wallMaxOff or 48
                    local curOff = State.wallOffset or 0
                    local curPt = base + tangent * curOff
                    local curDanger = pointDanger(curPt, tf)
                    if curDanger > 0 then
                        local step = math.max(8, maxOff / 6)
                        local offsets = {}
                        local o = -maxOff
                        while o <= maxOff + 0.01 do
                            offsets[#offsets + 1] = o
                            o = o + step
                        end
                        table.sort(offsets, function(a, b)
                            return math.abs(a - curOff) < math.abs(b - curOff)
                        end)
                        local moveOff, movePt, moveD = nil, nil, curDanger
                        for _, off in ipairs(offsets) do
                            local cand = base + tangent * off
                            local d = pointDanger(cand, tf)
                            if d < moveD then
                                moveOff, movePt, moveD = off, cand, d
                                if d == 0 then
                                    break
                                end
                            end
                        end
                        if movePt then
                            State.wallOffset = moveOff
                            curPt = movePt
                            curDanger = moveD
                        end
                    end
                    bestPt = curPt
                    bestD = curDanger
                elseif specialKind == "flight" then
                    local tangent = specialTangent
                    if not tangent then
                        local axis = flat(special - pos)
                        if axis.Magnitude > 0.1 then
                            axis = axis.Unit
                        else
                            axis = Vector3.new(1, 0, 0)
                        end
                        tangent = Vector3.new(-axis.Z, 0, axis.X)
                    end
                    for _, off in ipairs({ -72, -48, -24, 24, 48, 72 }) do
                        local cand = special + tangent * off
                        local d = pointDanger(cand, tf)
                        if d < bestD then
                            bestD = d
                            bestPt = cand
                        end
                    end
                end
                State.target = bestPt
                State.mode = specialKind
                State.score = bestD
            else
                local targetPos, mode, score = chooseTarget(now, pos, bossXZ, hpRatio)
                State.target = targetPos
                State.mode = mode
                State.score = score
            end
        end
        State.decMode = State.mode
        if not crystalPos and CFG.KillAura then
            local aura = scanKillAura(root.Position, now)
            if aura then
                State.faceTarget = aura
            end
        end
    end

    -- Radial escape from Cyclone/GazeTarget actors overrides orbit/crystal targets while close.
    local evade = nil
    local evadeAnchor = State.crystal or bossXZ
    if State.decMode == "heal" and State.target then
        evadeAnchor = State.target
    end
    if State.decMode ~= "wall" then
        evade = getEvadeTarget(root.Position, State.decMode == "crystal", now, evadeAnchor)
    else
        -- While the wall is actually firing, cover beats dodging a Cyclone tick.
        local wallFire = boss and boss:GetAttribute("WallFire")
        local wallEnd = boss and boss:GetAttribute("WallEnd")
        local firing = type(wallFire) == "number" and type(wallEnd) == "number"
            and now >= wallFire - 0.2 and now <= wallEnd + 0.2
        if not firing then
            evade = getEvadeTarget(root.Position, false, now, bossXZ)
        end
    end
    if evade then
        State.target = evade
        State.mode = "evade"
    end

    -- Continuous circular strafe around the active anchor (crystal while breaking, otherwise boss).
    -- Keeps moving so tornadoes/projectiles miss while still facing the target for M1/skills.
    State.circling = false
    if CFG.Circle and not evade and (State.score or 0) < 100 then
        local anchor, cRadius, cSpeed = nil, nil, nil
        if State.decMode == "crystal" and State.crystal then
            anchor, cRadius, cSpeed = State.crystal, CFG.CircleRadiusCrystal, CFG.CircleSpeedCrystal
        elseif (State.decMode == "orbit" or State.decMode == "orbit2" or State.decMode == "orbit3") and bossXZ then
            anchor, cRadius, cSpeed = bossXZ, CFG.CircleRadiusBoss, CFG.CircleSpeedBoss
        end
        if anchor then
            local rel = flat(root.Position - anchor)
            local r = rel.Magnitude
            local ang = r > 0.1 and math.atan2(rel.X, rel.Z) or 0
            local dir = State.orbitDir or 1
            -- Outrun GazeTarget while staying on the boss/crystal circle so hits never land.
            local nearbyGaze = false
            local actorsC = workspace:FindFirstChild("FrostDragonActors")
            if actorsC then
                for _, a in ipairs(actorsC:GetChildren()) do
                    if a.Name == "GazeTarget" and a:IsA("BasePart") and dist2D(root.Position, a.Position) < 55 then
                        nearbyGaze = true
                        break
                    end
                end
            end
            if nearbyGaze then
                cSpeed = math.max(cSpeed, 105)
            end
            local dtc = math.clamp(dt, 1 / 240, 0.05)
            local chord = math.max(cSpeed * dtc, 2.2)
            local nextAng = ang + dir * (chord / cRadius)
            local cand = Vector3.new(anchor.X + math.sin(nextAng) * cRadius, 0, anchor.Z + math.cos(nextAng) * cRadius)
            if pointDanger(cand, now + CFG.Lookahead) > 0 and now - (State.orbitFlipAt or 0) > 0.25 then
                State.orbitDir = -dir
                State.orbitFlipAt = now
                nextAng = ang - dir * (chord / cRadius)
                cand = Vector3.new(anchor.X + math.sin(nextAng) * cRadius, 0, anchor.Z + math.cos(nextAng) * cRadius)
            end
            State.target = cand
            State.mode = State.decMode
            State.circling = true
            State.circleSpeed = cSpeed
        end
    end

    -- movement
    local pos = root.Position
    local face = State.faceTarget or bossXZ
    if CFG.Fly then
        -- Client-authoritative flight: high hover clears ground attacks, descends for orbs/crystals/wall.
        if State.flyChar ~= char or not State.flyY or not State.groundY then
            State.flyChar = char
            State.groundY = 3.0 -- arena floor root height; never capture midair Y
            State.flyY = State.groundY + CFG.HoverHeight
        end
        -- Keep the root unanchored (anchored roots stop server-side position sync and hits),
        -- cancel gravity with a vertical-only BodyVelocity so CFrame flight stays smooth.
        if root.Anchored then
            root.Anchored = false
        end
        State.hoverRoot = root
        local hover = root:FindFirstChild("RimeAutoHover")
        if not hover or not hover:IsA("BodyVelocity") then
            if hover then
                hover:Destroy()
            end
            hover = Instance.new("BodyVelocity")
            hover.Name = "RimeAutoHover"
            hover.MaxForce = Vector3.new(0, 1e6, 0)
            hover.Velocity = Vector3.zero
            hover.P = 12500
            hover.Parent = root
        end
        if State.stableChar ~= char then
            State.stableChar = char
            pcall(function()
                humanoid:SetStateEnabled(Enum.HumanoidStateType.Freefall, false)
                humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, false)
                humanoid:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)
                humanoid:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, false)
            end)
        end
        local hstate = humanoid:GetState()
        if hstate == Enum.HumanoidStateType.Freefall
            or hstate == Enum.HumanoidStateType.Jumping
            or hstate == Enum.HumanoidStateType.FallingDown then
            humanoid:ChangeState(Enum.HumanoidStateType.Running)
        end
        local nx, nz = pos.X, pos.Z
        if State.target then
            local dx = State.target.X - nx
            local dz = State.target.Z - nz
            local mag = math.sqrt(dx * dx + dz * dz)
            if mag > 0.8 then
                local moveSpeed = CFG.WalkSpeed
                if State.circling then
                    moveSpeed = State.circleSpeed
                elseif State.decMode == "heal" then
                    moveSpeed = CFG.BlessingSpeed
                end
                local step = math.min(mag, moveSpeed * math.min(dt, 0.05))
                nx = nx + (dx / mag) * step
                nz = nz + (dz / mag) * step
            end
        end

        local desiredY
        local mode = State.decMode
        if mode == "heal" then
            -- Low enough for the 12-stud heal pickup, still above JumpClear rings.
            desiredY = (State.groundY or 0) + 6.0
        elseif mode == "wall" then
            -- Stay low enough that the BreathWall actually covers us.
            desiredY = (State.groundY or 0) + 6.8
        elseif CFG.HighHover then
            local by = bossRoot and bossRoot.Position.Y
            desiredY = by and (by + CFG.HoverAboveBoss) or ((State.groundY or 0) + 40)
        else
            desiredY = (State.groundY or 0) + CFG.HoverHeight
        end
        local alpha = 1 - math.exp(-7 * math.min(dt, 0.05))
        local newY = pos.Y + (desiredY - pos.Y) * alpha
        State.flyY = newY

        local newPos = Vector3.new(nx, newY, nz)
        if face and dist2D(flat(newPos), face) > 0.5 then
            root.CFrame = CFrame.lookAt(newPos, Vector3.new(face.X, newY, face.Z))
        else
            root.CFrame = CFrame.new(newPos) * root.CFrame.Rotation
        end
        humanoid.AutoRotate = false
        pos = newPos
    else
        if State.target then
            local dx = State.target.X - pos.X
            local dz = State.target.Z - pos.Z
            local mag = math.sqrt(dx * dx + dz * dz)
            if mag > 1.5 then
                humanoid:Move(Vector3.new(dx / mag, 0, dz / mag), false)
            else
                humanoid:Move(Vector3.zero, false)
            end
        end

        humanoid.AutoRotate = false
        local ao = ensureFacing(char, root)
        if face and dist2D(flat(pos), face) > 0.5 then
            ao.CFrame = CFrame.lookAt(root.Position, Vector3.new(face.X, root.Position.Y, face.Z))
        end
    end

    -- attack once near boss (or the crystal)
    local dBoss = dist2D(pos, face)
    if dBoss <= CFG.SkillRange then
        local mobileExec = isMobileExecutor()
        if mobileExec then
            if now >= (State.nextSlashAt or 0) then
                State.nextSlashAt = now + 0.22
                fireSlashRemote()
            end
        elseif not State.holdingMouse or now >= State.nextMouseAt then
            State.holdingMouse = false
            startMouseHold()
            State.nextMouseAt = now + 2.0
        end
        if now >= State.nextSkillAt and now >= State.pendingSkillUntil then
            local key = skillReady()
            if key then
                local slot = State.skillCursor or 1
                if not (mobileExec and castSkillRemoteSlot(slot)) then
                    pressKey(key)
                end
                State.pendingSkillUntil = now + 0.35
                State.nextSkillAt = now + 0.12
                State.lastSkill = key
            end
        end
    end

    -- UI refresh 5 Hz
    State.uiAccum = (State.uiAccum or 0) + dt
    if State.uiAccum >= 0.2 then
        State.uiAccum = 0
        updateUI()
    end
end

-- Escape / keys -------------------------------------------------------------
track(game:GetService("UserInputService").InputBegan:Connect(function(input, _processed)
    if input.UserInputType == Enum.UserInputType.Keyboard and input.KeyCode == Enum.KeyCode.F8 then
        if Auto.Destroy then
            Auto.Destroy()
        end
    end
end))

local function onCharacterAdded(char)
    local humanoid = char:WaitForChild("Humanoid", 5)
    task.wait(0.2)
    if humanoid and humanoid.WalkSpeed > 0 then
        State.baseWalkSpeed = humanoid.WalkSpeed
    end
    if humanoid then
        humanoid.Died:Connect(function()
            State.deaths = (State.deaths or 0) + 1
            local entry = string.format("%.1f died mode=%s c=%d", serverNow(), tostring(State.decMode), State.circles or 0)
            State.deathLog[#State.deathLog + 1] = entry
            if #State.deathLog > 10 then
                table.remove(State.deathLog, 1)
            end
        end)
    end
end

track(LocalPlayer.CharacterAdded:Connect(onCharacterAdded))
if LocalPlayer.Character then
    task.spawn(onCharacterAdded, LocalPlayer.Character)
end

-- Main loop (movement/speed is handled inside mainStep; no per-frame Heartbeat scan)
-- Run every frame so ControlModule cannot zero MoveDirection between decisions.
track(RunService.RenderStepped:Connect(function(dt)
    if not State.running then
        return
    end
    local ok, err = pcall(mainStep, dt)
    if not ok then
        State.lastError = tostring(err)
    end
end))

-- keep ring jumps responsive at full frame rate
track(RunService.RenderStepped:Connect(function()
    if not State.running or not State.active then
        return
    end
    local _, humanoid, root = getCharacter()
    if humanoid and root then
        pcall(ringJumpCheck, serverNow(), humanoid, root)
    end
end))

local function stripEffects()
    local ws = workspace
    for _, d in ipairs(ws:GetDescendants()) do
        local cls = d.ClassName
        if cls == "ParticleEmitter" or cls == "Beam" or cls == "Trail" or cls == "Highlight"
            or cls == "Fire" or cls == "Smoke" or cls == "Sparkles" or cls == "SelectionBox" then
            if d.Enabled then
                pcall(function()
                    d.Enabled = false
                end)
            end
        end
    end
end

local function applySuperOptimize()
    if not CFG.SuperOptimize then
        return
    end
    pcall(function()
        local ps = LocalPlayer:FindFirstChild("PlayerScripts")
        if ps then
            for _, d in ipairs(ps:GetDescendants()) do
                if d:IsA("LocalScript") and (d.Name == "RimeDragonEffects" or d.Name == "RimeDragonAnimation") then
                    d.Disabled = true
                end
            end
        end
        local fx = workspace:FindFirstChild("RimeDragonEffectParts")
        if fx then
            for _, p in ipairs(fx:GetChildren()) do
                pcall(function()
                    p:Destroy()
                end)
            end
        end
        local arena = workspace:FindFirstChild("FrozenArena")
        if arena then
            for _, c in ipairs(arena:GetChildren()) do
                if c.Name ~= "Floor" then
                    pcall(function()
                        c:Destroy()
                    end)
                end
            end
        end
        local blizzard = workspace:FindFirstChild("Blizzard")
        if blizzard then
            blizzard:Destroy()
        end
    end)
    pcall(stripEffects)
end

local function applyFPSBoost()
    if not CFG.FPSBoost then
        return
    end
    pcall(function()
        if setfpscap then
            setfpscap(CFG.FPSCap)
        end
    end)
    -- Only touch rendering when explicitly enabled; visual overrides caused screen artifacts.
    if not CFG.VisualFPS then
        return
    end
    pcall(function()
        local s = settings()
        if s and s.Rendering then
            s.Rendering.QualityLevel = Enum.QualityLevel.Level01
        end
    end)
    pcall(function()
        local ug = UserSettings():GetService("UserGameSettings")
        ug.SavedQualityLevel = Enum.SavedQualitySetting.QualityLevel1
    end)
    pcall(function()
        local lighting = game:GetService("Lighting")
        lighting.GlobalShadows = false
        for _, e in ipairs(lighting:GetChildren()) do
            if e:IsA("PostEffect") then
                e.Enabled = false
            end
        end
    end)
    pcall(function()
        local fx = workspace:FindFirstChild("RimeDragonEffectParts")
        if fx then
            for _, p in ipairs(fx:GetChildren()) do
                if p:IsA("BasePart") then
                    p.LocalTransparencyModifier = 1
                    p.CastShadow = false
                end
            end
        end
    end)
end

buildUI()
applyFPSBoost()
applySuperOptimize()

function Auto.GetState()
    return {
        active = State.active,
        mode = State.mode,
        target = State.target,
        hp = State.hp,
        error = State.lastError,
        score = State.score,
        circles = State.circles or 0,
        holdingMouse = State.holdingMouse,
        lastSkill = State.lastSkill,
        deaths = State.deaths or 0,
        jumps = State.jumps or 0,
        decMode = State.decMode,
        hits = table.move(State.hits, 1, #State.hits, 1, {}),
        deathLog = table.move(State.deathLog, 1, #State.deathLog, 1, {}),
        jumpLog = table.move(State.jumpLog or {}, 1, #(State.jumpLog or {}), 1, {}),
        spikes = #casts.spike,
        casts = #casts.stalactites + #casts.gaze + #casts.tail + #casts.breath + #casts.lance + #casts.spike + #casts.scales + #casts.sentinels + #casts.orbs,
        raidStatus = State.raidStatus,
        raidRound = State.raidRound,
        finishReason = State.finishReason,
        retryLog = table.move(State.retryLog or {}, 1, #(State.retryLog or {}), 1, {}),
        rejected = State.rejected or 0,
        auraCount = State.auraCount or 0,
        auraTarget = State.auraTarget,
        lastElapsed = State.lastElapsed,
        lastCycle = State.lastCycle,
        lastIntermission = State.lastIntermission,
        winLog = table.move(State.winLog or {}, 1, #(State.winLog or {}), 1, {}),
        attempts = State.attempts or 0,
        wins = State.wins or 0,
        uptime = math.max(0, os.clock() - (State.sessionStart or os.clock())),
        rimeCoins = State.rimeValue,
        rimeEarned = State.rimeEarned or 0,
    }
end

function Auto.DebugSpike(px, pz)
    local now = serverNow()
    local tf = now + CFG.Lookahead
    local out = {}
    for i, c in ipairs(casts.spike) do
        local localPos = c.cf:PointToObjectSpace(Vector3.new(px, c.cf.Position.Y, pz))
        local ix = math.floor(localPos.X / SPIKE_TILE + SPIKE_HALF + 0.5)
        local iz = math.floor(localPos.Z / SPIKE_TILE + SPIKE_HALF + 0.5)
        local waves = {}
        for w = 1, #SPIKE.Waves do
            local pop = c.start + SPIKE.Waves[w] + SPIKE.Warn
            local ok, act = pcall(SPIKE.active, w, ix, iz)
            waves[#waves + 1] = string.format("w%d:%.2f:%s:%s", w, pop - now, tostring(tf >= pop - 0.4 and tf <= pop + 0.74), tostring(ok and act))
        end
        out[#out + 1] = string.format("#%d t=%.1f ix=%d iz=%d lx=%.1f lz=%.1f unsafe=%s %s",
            i, c.start, ix, iz, localPos.X, localPos.Z, tostring(spikeUnsafe(Vector3.new(px, 0, pz), tf)), table.concat(waves, ","))
    end
    return table.concat(out, " || ")
end

function Auto.SetNoclip(on)
    State.noclip = on == true
    if not State.noclip then
        restoreCollide()
    end
end

function Auto.Destroy()
    if not State.running then
        return
    end
    State.running = false
    releaseMouse()
    restoreCollide()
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
    local char, humanoid = getCharacter()
    if char then
        clearFacing(char)
    end
    if humanoid then
        humanoid.AutoRotate = true
        if humanoid.WalkSpeed == CFG.WalkSpeed then
            humanoid.WalkSpeed = State.baseWalkSpeed
        end
    end
    if State.anchorRoot then
        pcall(function()
            State.anchorRoot.Anchored = false
        end)
        State.anchorRoot = nil
    end
    if State.celebrateAnchor then
        pcall(function()
            State.celebrateAnchor.Anchored = false
        end)
        State.celebrateAnchor = nil
    end
    removeHover()
    restoreHumanoidStates()
    if State.ui then
        State.ui:Destroy()
        State.ui = nil
        State.uiRefs = nil
    end
    if env.RimeAuto == Auto then
        env.RimeAuto = nil
    end
    print("[RimeAuto] stopped")
end

env.RimeAuto = Auto
print("[RimeAuto] loaded; F8 stops")