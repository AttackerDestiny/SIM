-- Rime Valley movement bypass module
-- Tested against [🎄] RPG Simulator (place 2990100290), 2026-12-31.
-- No server-side movement AC observed: WalkSpeed, CFrame tween and noclip all hold.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local env = (typeof(getgenv) == "function" and getgenv()) or _G
if env.RimeBypass and env.RimeBypass.Destroy then
    pcall(env.RimeBypass.Destroy)
end

local Bypass = {}
Bypass.Config = {
    KeySpeed = Enum.KeyCode.F6,
    KeyNoclip = Enum.KeyCode.F7,
    WalkSpeed = 120,
    MinimumTweenSpeed = 20,
    MaximumTweenSpeed = 220,
}

local BASE_WALK_SPEED = 16
local State = {
    speedEnabled = false,
    noclipEnabled = false,
    baseWalkSpeed = BASE_WALK_SPEED,
    tweening = false,
    activeTween = nil,
    activeHumanoid = nil,
    originalCollide = setmetatable({}, { __mode = "k" }),
    connections = {},
    ui = nil,
    uiLabel = nil,
    status = "idle",
}

local function getCharacter()
    local char = Players.LocalPlayer.Character
    if not char or not char.Parent then
        return nil
    end
    local humanoid = char:FindFirstChildOfClass("Humanoid")
    local root = char:FindFirstChild("HumanoidRootPart")
    if not humanoid or not root or humanoid.Health <= 0 then
        return nil
    end
    return char, humanoid, root
end

local function track(connection)
    State.connections[#State.connections + 1] = connection
    return connection
end

local function noclipApplyParts(char)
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

local function noclipRestoreParts()
    for part, original in pairs(State.originalCollide) do
        if part.Parent and part:IsA("BasePart") then
            part.CanCollide = original
        end
    end
    table.clear(State.originalCollide)
end

local function applySpeed()
    local _, humanoid = getCharacter()
    if humanoid and State.speedEnabled and not State.tweening then
        humanoid.WalkSpeed = Bypass.Config.WalkSpeed
    end
end

local function updateUI()
    if not State.uiLabel then
        return
    end
    local char, humanoid = getCharacter()
    local current = humanoid and math.floor(humanoid.WalkSpeed + 0.5) or 0
    State.uiLabel.Text = string.format(
        "RimeBypass | speed:%s (%d) [F6] | noclip:%s [F7] | tween:%s | %s",
        State.speedEnabled and "ON" or "off",
        current,
        State.noclipEnabled and "ON" or "off",
        State.tweening and "ON" or "off",
        State.status
    )
end

local function buildUI()
    local gui = Instance.new("ScreenGui")
    gui.Name = "RimeBypassUI"
    gui.ResetOnSpawn = false
    gui.IgnoreGuiInset = true
    gui.DisplayOrder = 99999
    gui.Parent = Players.LocalPlayer:FindFirstChild("PlayerGui") or Players.LocalPlayer

    local frame = Instance.new("Frame")
    frame.Name = "Bar"
    frame.Size = UDim2.new(0, 520, 0, 26)
    frame.Position = UDim2.new(0, 12, 0, 12)
    frame.BackgroundColor3 = Color3.fromRGB(18, 18, 22)
    frame.BackgroundTransparency = 0.15
    frame.BorderSizePixel = 0
    frame.Parent = gui

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 6)
    corner.Parent = frame

    local label = Instance.new("TextLabel")
    label.Name = "Status"
    label.Size = UDim2.new(1, -16, 1, 0)
    label.Position = UDim2.new(0, 8, 0, 0)
    label.BackgroundTransparency = 1
    label.Font = Enum.Font.Code
    label.TextSize = 14
    label.TextColor3 = Color3.fromRGB(235, 235, 240)
    label.TextXAlignment = Enum.TextXAlignment.Left
    label.Text = "RimeBypass"
    label.Parent = frame

    State.ui = gui
    State.uiLabel = label
    updateUI()
end

local function restoreHumanoidSpeed()
    local _, humanoid = getCharacter()
    if not humanoid then
        return
    end
    if State.speedEnabled and not State.tweening then
        humanoid.WalkSpeed = Bypass.Config.WalkSpeed
    elseif not State.tweening and humanoid.WalkSpeed == 0 then
        humanoid.WalkSpeed = State.baseWalkSpeed
    end
end

local function cancelTween()
    if State.activeTween then
        pcall(function()
            State.activeTween:Cancel()
        end)
        State.activeTween = nil
    end
    State.tweening = false
    restoreHumanoidSpeed()
    updateUI()
end

-- target: Vector3 or CFrame. opts: { speed = number, onDone = function(ok), timeout = number }
-- Returns true if the tween was started; completion is signalled through onDone.
function Bypass.TweenTo(target, opts)
    opts = opts or {}
    local char, humanoid, root = getCharacter()
    if not char then
        State.status = "tween: no character"
        updateUI()
        return false
    end

    local targetCFrame
    if typeof(target) == "Vector3" then
        targetCFrame = root.CFrame.Rotation + target
    elseif typeof(target) == "CFrame" then
        targetCFrame = target
    else
        error("RimeBypass.TweenTo expects Vector3 or CFrame", 2)
    end

    local distance = (targetCFrame.Position - root.Position).Magnitude
    if distance < 0.05 then
        State.status = "tween: already there"
        updateUI()
        return false
    end

    local speed = tonumber(opts.speed) or 160
    speed = math.clamp(speed, Bypass.Config.MinimumTweenSpeed, Bypass.Config.MaximumTweenSpeed)
    local duration = math.max(distance / speed, 0.05)

    cancelTween()

    State.tweening = true
    State.activeHumanoid = humanoid
    humanoid.WalkSpeed = 0

    local info = TweenInfo.new(duration, Enum.EasingStyle.Linear, Enum.EasingDirection.In)
    local tween = TweenService:Create(root, info, { CFrame = targetCFrame })
    State.activeTween = tween
    State.status = string.format("tween %.0f studs @ %.0f/s", distance, speed)
    updateUI()

    tween.Completed:Connect(function(playbackState)
        if State.activeTween ~= tween then
            return
        end
        State.activeTween = nil
        State.tweening = false
        State.activeHumanoid = nil
        local ok = playbackState == Enum.PlaybackState.Completed
        State.status = ok and "tween: done" or "tween: cancelled"
        restoreHumanoidSpeed()
        updateUI()
        if type(opts.onDone) == "function" then
            task.spawn(opts.onDone, ok)
        end
    end)
    tween:Play()
    return true
end

-- Chain of waypoints; each segment uses the same speed cap.
function Bypass.TweenPath(points, opts)
    opts = opts or {}
    local index = 0
    local callback = opts.onDone

    local function step()
        index = index + 1
        if index > #points then
            State.status = "tween path: done"
            updateUI()
            if type(callback) == "function" then
                task.spawn(callback, true)
            end
            return
        end
        local point = points[index]
        Bypass.TweenTo(point, {
            speed = opts.speed,
            onDone = function(ok)
                if not ok then
                    if type(callback) == "function" then
                        task.spawn(callback, false)
                    end
                    return
                end
                step()
            end,
        })
    end
    step()
    return true
end

function Bypass.CancelTween()
    cancelTween()
end

function Bypass.SetWalkSpeed(enabled, speed)
    if speed then
        Bypass.Config.WalkSpeed = math.clamp(tonumber(speed) or 120, 17, 1000)
    end
    State.speedEnabled = enabled == true
    if State.speedEnabled then
        applySpeed()
        State.status = "speed on"
    else
        local _, humanoid = getCharacter()
        if humanoid and humanoid.WalkSpeed == Bypass.Config.WalkSpeed then
            humanoid.WalkSpeed = State.baseWalkSpeed
        end
        State.status = "speed off"
    end
    updateUI()
end

function Bypass.SetNoclip(enabled)
    State.noclipEnabled = enabled == true
    local char = getCharacter()
    if State.noclipEnabled then
        if char then
            noclipApplyParts(char)
        end
        State.status = "noclip on"
    else
        noclipRestoreParts()
        State.status = "noclip off"
    end
    updateUI()
end

function Bypass.Destroy()
    cancelTween()
    State.noclipEnabled = false
    noclipRestoreParts()
    State.speedEnabled = false
    local _, humanoid = getCharacter()
    if humanoid and humanoid.WalkSpeed == Bypass.Config.WalkSpeed then
        humanoid.WalkSpeed = State.baseWalkSpeed
    end
    for _, connection in ipairs(State.connections) do
        pcall(function()
            connection:Disconnect()
        end)
    end
    table.clear(State.connections)
    if State.ui then
        State.ui:Destroy()
        State.ui = nil
        State.uiLabel = nil
    end
    if env.RimeBypass == Bypass then
        env.RimeBypass = nil
    end
end

function Bypass.GetState()
    local _, humanoid, root = getCharacter()
    return {
        speedEnabled = State.speedEnabled,
        noclipEnabled = State.noclipEnabled,
        tweening = State.tweening,
        walkSpeed = humanoid and humanoid.WalkSpeed or 0,
        position = root and root.Position or nil,
        status = State.status,
    }
end

local function onCharacterAdded(char)
    local humanoid = char:WaitForChild("Humanoid", 5)
    task.wait(0.25)
    if not char.Parent or not humanoid then
        return
    end
    if humanoid.WalkSpeed > 0 then
        State.baseWalkSpeed = humanoid.WalkSpeed
    end
    if State.noclipEnabled then
        table.clear(State.originalCollide)
        noclipApplyParts(char)
    end
    if State.speedEnabled and not State.tweening then
        humanoid.WalkSpeed = Bypass.Config.WalkSpeed
    end
    updateUI()
end

local function bindCharacter()
    local char = Players.LocalPlayer.Character
    if char then
        local humanoid = char:FindFirstChildOfClass("Humanoid")
        if humanoid and humanoid.WalkSpeed > 0 then
            State.baseWalkSpeed = humanoid.WalkSpeed
        end
    end
end

bindCharacter()
track(Players.LocalPlayer.CharacterAdded:Connect(onCharacterAdded))

-- Re-apply every frame: the game's combat scripts can overwrite WalkSpeed at any time.
track(RunService.Heartbeat:Connect(function()
    local char, humanoid = getCharacter()
    if not char then
        return
    end
    if State.noclipEnabled then
        noclipApplyParts(char)
    end
    if State.speedEnabled and not State.tweening and humanoid.WalkSpeed ~= Bypass.Config.WalkSpeed then
        humanoid.WalkSpeed = Bypass.Config.WalkSpeed
    end
end))

local uiAccumulator = 0
track(RunService.Heartbeat:Connect(function(dt)
    uiAccumulator = uiAccumulator + dt
    if uiAccumulator >= 0.1 then
        uiAccumulator = 0
        updateUI()
    end
end))

track(UserInputService.InputBegan:Connect(function(input, _processed)
    -- F6/F7 arrive with gameProcessed=true in this game, so do not gate on processed.
    if input.UserInputType ~= Enum.UserInputType.Keyboard then
        return
    end
    if input.KeyCode == Bypass.Config.KeySpeed then
        Bypass.SetWalkSpeed(not State.speedEnabled)
    elseif input.KeyCode == Bypass.Config.KeyNoclip then
        Bypass.SetNoclip(not State.noclipEnabled)
    end
end))

buildUI()
env.RimeBypass = Bypass
print(string.format("[RimeBypass] loaded: F6 speed (%d), F7 noclip, tween cap %.0f/s", Bypass.Config.WalkSpeed, Bypass.Config.MaximumTweenSpeed))

return Bypass
