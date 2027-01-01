--[[
    Steal An Egg - Apex Edition (v4.0.0)
    100% self-contained engine: custom Animated Splash Screen, Glassmorphic UI/UX,
    multi-theme system, global search, hotkey binder, quick-pin dock, and upgraded automation.
    Zero external GitHub or third-party UI library fetches.

    Tabs & Sections:
      Farm: Dr Scramble Event, Auto Steal, Auto Place Egg, Auto Treadmill,
            Auto Hatch & Equip, Auto Sell, Auto Fuse Machine, Auto Favorite,
            Auto Rift & Boss
      Player: ESP, Movement, Character, Combat
      Predictor: Discord Webhook, Egg Predictor, Rift Predictor, Fuse Predictor
      Progress: Auto Progression
      Server: Server
      Misc: Performance, Utility
      Info / Community (Right): Hub Info, Themes & Keybinds
]]

-- Compile-check guard: the standalone Luau CLI has no `game` global.
-- In Roblox this is always false, so the script continues normally.
if not game then
    return
end

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local CollectionService = game:GetService("CollectionService")
local ProximityPromptService = game:GetService("ProximityPromptService")
local TweenService = game:GetService("TweenService")
local HttpService = game:GetService("HttpService")
local TeleportService = game:GetService("TeleportService")
local CoreGui = game:GetService("CoreGui")
local Lighting = game:GetService("Lighting")
local GuiService = game:GetService("GuiService")
local StatsService = game:GetService("Stats")
local AssetService = game:GetService("AssetService")

local localPlayer = Players.LocalPlayer

-- ============================================================================
-- HUB CORE
-- ============================================================================

local HUB = {
    Version = "4.0.0",
    Alive = true,
    Connections = {},
    Cleanups = {},
    Threads = {},
    UI = {
        Handles = {},
        HandleOrder = {},
        HandleMeta = {},
        Tabs = {},
        Sections = {},
    },
    Modules = {},
    Debug = true,
}

function HUB.Log(...)
    if not HUB.Debug then
        return
    end
    local parts = table.pack(...)
    for i = 1, parts.n do
        parts[i] = tostring(parts[i])
    end
    print("[StealAnEgg]", table.concat(parts, " "))
end

function HUB.Safe(fn, ...)
    local ok, result = pcall(fn, ...)
    if not ok then
        HUB.Log("safe call failed:", result)
    end
    return ok, result
end

function HUB.Connect(signal, callback)
    if not signal or type(signal.Connect) ~= "function" then
        return nil
    end
    local connection = signal:Connect(callback)
    table.insert(HUB.Connections, connection)
    return connection
end

function HUB.AddCleanup(fn)
    if type(fn) == "function" then
        table.insert(HUB.Cleanups, fn)
    end
end

function HUB.Cleanup()
    HUB.Alive = false

    for _, connection in ipairs(HUB.Connections) do
        pcall(function()
            connection:Disconnect()
        end)
    end
    table.clear(HUB.Connections)

    for i = #HUB.Cleanups, 1, -1 do
        pcall(HUB.Cleanups[i])
    end
    table.clear(HUB.Cleanups)

    for _, thread in ipairs(HUB.Threads) do
        pcall(task.cancel, thread)
    end
    table.clear(HUB.Threads)
end

function HUB.Spawn(fn, ...)
    local args = table.pack(...)
    local thread = task.spawn(function()
        local ok, err = pcall(fn, table.unpack(args, 1, args.n))
        if not ok then
            HUB.Log("thread error:", err)
        end
    end)
    table.insert(HUB.Threads, thread)
    return thread
end

function HUB.Notify(title, message, duration)
    local library = HUB.Library
    if library and type(library.Notify) == "function" then
        pcall(library.Notify, library, tostring(title), tostring(message), tonumber(duration) or 5)
    end
    HUB.Log("notify:", title, message)
end

function HUB.GuiParent()
    if type(gethui) == "function" then
        local ok, result = pcall(gethui)
        if ok and typeof(result) == "Instance" then
            return result
        end
    end
    local coreOk = pcall(function()
        return CoreGui:FindFirstChild("RobloxGui") or CoreGui.Name
    end)
    if coreOk and CoreGui then
        return CoreGui
    end
    local playerGui = localPlayer and localPlayer:FindFirstChild("PlayerGui")
    return playerGui or CoreGui
end

function HUB.RandomName()
    local chars = table.create(12)
    for i = 1, 12 do
        chars[i] = string.char(math.random(97, 122))
    end
    return table.concat(chars)
end

function HUB.Read(handle)
    if handle == nil then
        return nil
    end
    if type(handle) ~= "table" then
        return handle
    end
    local ok, value = pcall(function()
        return handle:Get()
    end)
    if ok and value ~= nil then
        return value
    end
    ok, value = pcall(function()
        return handle:GetValue()
    end)
    if ok and value ~= nil then
        return value
    end
    local state = rawget(handle, "State")
    if type(state) == "table" then
        return state.Value
    end
    return nil
end

function HUB.Enabled(handle, fallback)
    local value = HUB.Read(handle)
    if type(value) == "boolean" then
        return value
    end
    return fallback == true
end

function HUB.Write(handle, value, fireCallback)
    if type(handle) ~= "table" then
        return false
    end
    local methods = { "Set", "SetValue" }
    for _, method in ipairs(methods) do
        local fn = handle[method]
        if type(fn) == "function" then
            local ok = pcall(fn, handle, value, fireCallback == true)
            if ok then
                return true
            end
        end
    end
    return false
end

function HUB.NormalizeMulti(value)
    local result = {}
    if type(value) ~= "table" then
        return result
    end
    for key, item in pairs(value) do
        if item == true and type(key) == "string" then
            result[key] = true
        elseif type(item) == "string" then
            result[item] = true
        end
    end
    return result
end

function HUB.DropdownValue(valueOrHandle, fallback)
    if type(valueOrHandle) == "string" then
        return valueOrHandle
    end
    local value = HUB.Read(valueOrHandle)
    if type(value) == "table" then
        value = value[1] or next(value)
    end
    if value == nil then
        return fallback
    end
    return tostring(value)
end

function HUB.ParseNumber(text)
    if type(text) == "number" then
        return text
    end
    local raw = tostring(text or ""):lower():gsub(",", ""):gsub("%$", ""):gsub("/s", ""):gsub("%s+", "")
    if raw == "" then
        return 0
    end
    local number, suffix = string.match(raw, "^(%-?%d*%.?%d+)(%a*)$")
    if not number then
        return tonumber(text) or 0
    end
    local multipliers = {
        k = 1e3,
        m = 1e6,
        b = 1e9,
        t = 1e12,
        qa = 1e15,
        q = 1e15,
        qi = 1e18,
        sx = 1e21,
        sp = 1e24,
    }
    return (tonumber(number) or 0) * (multipliers[suffix] or 1)
end

function HUB.FormatNumber(value)
    local number = tonumber(value) or 0
    local units = { "", "K", "M", "B", "T", "Qa", "Qi", "Sx", "Sp" }
    local index = 1
    local sign = number < 0 and -1 or 1
    number = math.abs(number)
    while number >= 1000 and index < #units do
        number /= 1000
        index += 1
    end
    local fmt = index == 1 and "%.0f%s" or "%.2f%s"
    local text = string.format(fmt, number * sign, units[index])
    if index > 1 then
        text = text:gsub("(%.%d-)0+([A-Z])", "%1%2"):gsub("%.([A-Z])", "%1")
    end
    return text
end

function HUB.FormatMoney(value)
    return "$" .. HUB.FormatNumber(value)
end

function HUB.FormatRate(value)
    return "$" .. HUB.FormatNumber(value) .. "/s"
end

function HUB.FormatWeight(kg)
    local num = tonumber(kg) or 0
    if num >= 100 then
        return string.format("%.0f kg", num)
    elseif num >= 10 then
        return string.format("%.1f kg", num)
    end
    return string.format("%.2f kg", num)
end

function HUB.FormatTime(seconds)
    local total = math.max(0, math.floor(tonumber(seconds) or 0))
    local days = math.floor(total / 86400)
    local hours = math.floor((total % 86400) / 3600)
    local minutes = math.floor((total % 3600) / 60)
    local secs = total % 60
    if days > 0 then
        return string.format("%dd %dh %02dm", days, hours, minutes)
    end
    if hours > 0 then
        return string.format("%d:%02d:%02d", hours, minutes, secs)
    end
    return string.format("%d:%02d", minutes, secs)
end

function HUB.Root()
    local character = localPlayer and localPlayer.Character
    return character and character:FindFirstChild("HumanoidRootPart")
end

function HUB.Humanoid()
    local character = localPlayer and localPlayer.Character
    return character and character:FindFirstChildOfClass("Humanoid")
end

function HUB.DistanceTo(position)
    local root = HUB.Root()
    if not root or typeof(position) ~= "Vector3" then
        return math.huge
    end
    return (root.Position - position).Magnitude
end

function HUB.GetRemote(name)
    local packages = ReplicatedStorage:FindFirstChild("Packages")
    local networking = packages and packages:FindFirstChild("Networking")
    return networking and networking:FindFirstChild(name)
end

function HUB.Invoke(name, ...)
    local remote = HUB.GetRemote(name)
    if not remote or not remote:IsA("RemoteFunction") then
        return false, nil
    end
    local args = table.pack(...)
    local ok, result, result2 = pcall(function()
        return remote:InvokeServer(table.unpack(args, 1, args.n))
    end)
    return ok, result, result2
end

function HUB.Success(ok, result)
    if not ok or result == false then
        return false
    end
    if type(result) == "table" and result.Success == false then
        return false
    end
    return true
end

function HUB.Fire(name, ...)
    local remote = HUB.GetRemote(name)
    if not remote or not remote:IsA("RemoteEvent") then
        return false
    end
    local args = table.pack(...)
    return pcall(function()
        remote:FireServer(table.unpack(args, 1, args.n))
    end)
end

-- ============================================================================
-- APEX OBSIDIAN AURORA UI ENGINE & ANIMATED SPLASH (100% SELF-CONTAINED)
-- ============================================================================

HUB.Themes = {
    ["Abyss Cyan"] = {
        Bg = Color3.fromRGB(8, 11, 20),
        Sidebar = Color3.fromRGB(11, 15, 26),
        Card = Color3.fromRGB(15, 20, 35),
        Surface = Color3.fromRGB(22, 29, 49),
        SurfaceHover = Color3.fromRGB(30, 40, 68),
        Stroke = Color3.fromRGB(46, 62, 98),
        Accent = Color3.fromRGB(56, 189, 248),
        Accent2 = Color3.fromRGB(129, 140, 248),
        Text = Color3.fromRGB(244, 247, 252),
        SubText = Color3.fromRGB(148, 163, 184),
        Success = Color3.fromRGB(52, 211, 153),
        Danger = Color3.fromRGB(248, 113, 113),
    },
    ["Obsidian Violet"] = {
        Bg = Color3.fromRGB(9, 9, 17),
        Sidebar = Color3.fromRGB(13, 12, 23),
        Card = Color3.fromRGB(18, 17, 32),
        Surface = Color3.fromRGB(26, 24, 46),
        SurfaceHover = Color3.fromRGB(36, 33, 64),
        Stroke = Color3.fromRGB(62, 54, 102),
        Accent = Color3.fromRGB(167, 139, 250),
        Accent2 = Color3.fromRGB(56, 189, 248),
        Text = Color3.fromRGB(245, 244, 255),
        SubText = Color3.fromRGB(156, 154, 188),
        Success = Color3.fromRGB(52, 211, 153),
        Danger = Color3.fromRGB(244, 63, 94),
    },
    ["Imperial Gold"] = {
        Bg = Color3.fromRGB(12, 11, 8),
        Sidebar = Color3.fromRGB(17, 15, 11),
        Card = Color3.fromRGB(23, 20, 15),
        Surface = Color3.fromRGB(33, 29, 21),
        SurfaceHover = Color3.fromRGB(45, 39, 28),
        Stroke = Color3.fromRGB(84, 70, 43),
        Accent = Color3.fromRGB(245, 158, 11),
        Accent2 = Color3.fromRGB(253, 224, 71),
        Text = Color3.fromRGB(252, 248, 240),
        SubText = Color3.fromRGB(184, 170, 144),
        Success = Color3.fromRGB(74, 222, 128),
        Danger = Color3.fromRGB(248, 113, 113),
    },
    ["Crimson Pulse"] = {
        Bg = Color3.fromRGB(14, 9, 13),
        Sidebar = Color3.fromRGB(20, 12, 19),
        Card = Color3.fromRGB(27, 16, 25),
        Surface = Color3.fromRGB(39, 23, 36),
        SurfaceHover = Color3.fromRGB(54, 31, 49),
        Stroke = Color3.fromRGB(88, 46, 77),
        Accent = Color3.fromRGB(251, 113, 133),
        Accent2 = Color3.fromRGB(192, 132, 252),
        Text = Color3.fromRGB(252, 242, 248),
        SubText = Color3.fromRGB(188, 152, 178),
        Success = Color3.fromRGB(52, 211, 153),
        Danger = Color3.fromRGB(244, 63, 94),
    },
    ["Emerald Matrix"] = {
        Bg = Color3.fromRGB(7, 13, 12),
        Sidebar = Color3.fromRGB(10, 19, 17),
        Card = Color3.fromRGB(14, 26, 23),
        Surface = Color3.fromRGB(20, 38, 33),
        SurfaceHover = Color3.fromRGB(28, 52, 45),
        Stroke = Color3.fromRGB(40, 78, 66),
        Accent = Color3.fromRGB(16, 185, 129),
        Accent2 = Color3.fromRGB(34, 211, 238),
        Text = Color3.fromRGB(238, 253, 246),
        SubText = Color3.fromRGB(142, 184, 168),
        Success = Color3.fromRGB(52, 211, 153),
        Danger = Color3.fromRGB(248, 113, 113),
    },
    ["Monochrome Frost"] = {
        Bg = Color3.fromRGB(10, 11, 14),
        Sidebar = Color3.fromRGB(14, 16, 20),
        Card = Color3.fromRGB(19, 22, 28),
        Surface = Color3.fromRGB(27, 31, 40),
        SurfaceHover = Color3.fromRGB(37, 42, 54),
        Stroke = Color3.fromRGB(58, 66, 82),
        Accent = Color3.fromRGB(226, 232, 240),
        Accent2 = Color3.fromRGB(125, 211, 252),
        Text = Color3.fromRGB(248, 250, 252),
        SubText = Color3.fromRGB(148, 163, 184),
        Success = Color3.fromRGB(52, 211, 153),
        Danger = Color3.fromRGB(248, 113, 113),
    },
}
HUB.ThemeOrder = { "Abyss Cyan", "Obsidian Violet", "Imperial Gold", "Crimson Pulse", "Emerald Matrix", "Monochrome Frost" }
HUB.ThemeName = "Abyss Cyan"

local uiMake, uiTween, uiMakeDraggable, buildApexUiLibrary

do
    local function uiCurrentTheme()
        return HUB.Themes[HUB.ThemeName] or HUB.Themes["Abyss Cyan"]
    end

    uiMake = function(className, props, parent)
        local inst = Instance.new(className)
        if type(props) == "table" then
            for k, v in pairs(props) do
                pcall(function()
                    inst[k] = v
                end)
            end
        end
        if parent ~= nil then
            inst.Parent = parent
        end
        return inst
    end

    uiTween = function(obj, duration, props, style)
        if not obj then
            return nil
        end
        local ok = pcall(function()
            local info = TweenInfo.new(duration or 0.18, style or Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
            TweenService:Create(obj, info, props):Play()
        end)
        if not ok then
            for k, v in pairs(props) do
                pcall(function()
                    obj[k] = v
                end)
            end
        end
        return obj
    end

    uiMakeDraggable = function(handle, target, onStop)
        local dragging, dragInput, dragStart, startPos = false, nil, nil, nil
        HUB.Connect(handle and handle.InputBegan, function(inp)
            if not inp or inp.UserInputState ~= Enum.UserInputState.Begin then
                return
            end
            if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
                dragging = true
                dragInput = inp.UserInputType == Enum.UserInputType.Touch and inp or nil
                dragStart = Vector2.new(inp.Position.X, inp.Position.Y)
                startPos = target.Position
            end
        end)
        HUB.Connect(UserInputService.InputChanged, function(inp)
            if not dragging or not startPos or not inp then
                return
            end
            local match = (dragInput and inp == dragInput) or (not dragInput and inp.UserInputType == Enum.UserInputType.MouseMovement)
            if match then
                local delta = Vector2.new(inp.Position.X, inp.Position.Y) - dragStart
                target.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
            end
        end)
        HUB.Connect(UserInputService.InputEnded, function(inp)
            if not dragging or not inp then
                return
            end
            local match = (dragInput and inp == dragInput) or (not dragInput and inp.UserInputType == Enum.UserInputType.MouseButton1)
            if match then
                dragging = false
                dragInput = nil
                if type(onStop) == "function" then
                    pcall(onStop, target.Position)
                end
            end
        end)
    end

    local function clearExistingUi()
        local genv = typeof(getgenv) == "function" and getgenv() or _G
        for _, fnKey in ipairs({ "ApexHubSaeCleanup", "ChilliHubSaeCleanup" }) do
            local fn = type(genv) == "table" and genv[fnKey] or nil
            if type(fn) == "function" then
                pcall(fn)
            end
        end
        local parents = { CoreGui }
        if typeof(gethui) == "function" then
            local ok, h = pcall(gethui)
            if ok and typeof(h) == "Instance" then
                table.insert(parents, h)
            end
        end
        for _, parent in ipairs(parents) do
            for _, child in ipairs(parent:GetChildren()) do
                if child:IsA("ScreenGui") and (child:GetAttribute("ApexEggHubOwned") == true or child:GetAttribute("ChilliLibraryOwned") == true) then
                    pcall(function()
                        child:Destroy()
                    end)
                end
            end
        end
    end

    clearExistingUi()

    function HUB.ShowSplash()
        local theme = uiCurrentTheme()
        local gui = uiMake("ScreenGui", {
            Name = HUB.RandomName(),
            ResetOnSpawn = false,
            IgnoreGuiInset = true,
            DisplayOrder = 220,
            ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
        })
        pcall(function()
            gui:SetAttribute("ApexEggHubOwned", true)
            gui.Parent = HUB.GuiParent()
        end)

        local backdrop = uiMake("Frame", {
            Size = UDim2.fromScale(1, 1),
            BackgroundColor3 = Color3.fromRGB(4, 6, 12),
            BackgroundTransparency = 0.36,
            BorderSizePixel = 0,
        }, gui)

        local card = uiMake("Frame", {
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(0.5, 0.5),
            Size = UDim2.fromOffset(468, 268),
            BackgroundColor3 = theme.Bg,
            BackgroundTransparency = 0.03,
            BorderSizePixel = 0,
            ClipsDescendants = true,
        }, backdrop)
        uiMake("UICorner", { CornerRadius = UDim.new(0, 20) }, card)
        local cardScale = uiMake("UIScale", { Scale = 0.86 }, card)
        local borderStroke = uiMake("UIStroke", { Thickness = 1.6, Color = Color3.new(1, 1, 1), Transparency = 0.12 }, card)
        local borderGrad = uiMake("UIGradient", {
            Rotation = 35,
            Color = ColorSequence.new(theme.Accent, theme.Accent2),
        }, borderStroke)

        -- Soft Ambient Aurora Wash at top of card
        local auraWash = uiMake("Frame", {
            Size = UDim2.new(1, 0, 0, 120),
            BackgroundColor3 = theme.Accent,
            BackgroundTransparency = 0.88,
            BorderSizePixel = 0,
        }, card)
        local auraGrad = uiMake("UIGradient", {
            Rotation = 90,
            Color = ColorSequence.new(theme.Accent, theme.Accent2),
        }, auraWash)
        if NumberSequence and NumberSequenceKeypoint then
            pcall(function()
                auraGrad.Transparency = NumberSequence.new({
                    NumberSequenceKeypoint.new(0, 0.72),
                    NumberSequenceKeypoint.new(1, 1),
                })
            end)
        end

        local topAccent = uiMake("Frame", {
            Size = UDim2.new(1, 0, 0, 3),
            BackgroundColor3 = Color3.new(1, 1, 1),
            BorderSizePixel = 0,
        }, card)
        uiMake("UIGradient", { Color = ColorSequence.new(theme.Accent, theme.Accent2) }, topAccent)

        local emblem = uiMake("Frame", {
            Position = UDim2.fromOffset(26, 26),
            Size = UDim2.fromOffset(54, 54),
            BackgroundColor3 = Color3.new(1, 1, 1),
            BorderSizePixel = 0,
        }, card)
        uiMake("UICorner", { CornerRadius = UDim.new(0, 15) }, emblem)
        uiMake("UIGradient", { Rotation = 45, Color = ColorSequence.new(theme.Accent, theme.Accent2) }, emblem)
        local emblemRing = uiMake("UIStroke", { Thickness = 1.5, Color = Color3.new(1, 1, 1), Transparency = 0.55 }, emblem)
        local emblemMark = uiMake("Frame", {
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(0.5, 0.5),
            Size = UDim2.fromOffset(22, 22),
            Rotation = 45,
            BackgroundColor3 = Color3.fromRGB(9, 13, 22),
            BorderSizePixel = 0,
        }, emblem)
        uiMake("UICorner", { CornerRadius = UDim.new(0, 6) }, emblemMark)
        local emblemInner = uiMake("Frame", {
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(0.5, 0.5),
            Size = UDim2.fromOffset(8, 8),
            BackgroundColor3 = theme.Accent,
            BorderSizePixel = 0,
        }, emblemMark)
        uiMake("UICorner", { CornerRadius = UDim.new(1, 0) }, emblemInner)

        uiMake("TextLabel", {
            Position = UDim2.fromOffset(94, 28),
            Size = UDim2.new(1, -120, 0, 24),
            BackgroundTransparency = 1,
            Text = "STEAL AN EGG // APEX",
            Font = Enum.Font.GothamBlack,
            TextSize = 20,
            TextColor3 = theme.Text,
            TextXAlignment = Enum.TextXAlignment.Left,
        }, card)

        local pill = uiMake("Frame", {
            Position = UDim2.fromOffset(94, 57),
            Size = UDim2.fromOffset(204, 22),
            BackgroundColor3 = theme.Surface,
            BorderSizePixel = 0,
        }, card)
        uiMake("UICorner", { CornerRadius = UDim.new(1, 0) }, pill)
        uiMake("UIStroke", { Thickness = 1, Color = theme.Accent, Transparency = 0.6 }, pill)
        uiMake("TextLabel", {
            Size = UDim2.fromScale(1, 1),
            BackgroundTransparency = 1,
            Text = "v" .. HUB.Version .. "  •  OBSIDIAN AURORA",
            Font = Enum.Font.GothamBold,
            TextSize = 10,
            TextColor3 = theme.Accent,
        }, pill)

        local stepTitle = uiMake("TextLabel", {
            Position = UDim2.fromOffset(28, 108),
            Size = UDim2.new(1, -134, 0, 20),
            BackgroundTransparency = 1,
            Text = "Booting Apex Core...",
            Font = Enum.Font.GothamBold,
            TextSize = 14,
            TextColor3 = theme.Text,
            TextXAlignment = Enum.TextXAlignment.Left,
        }, card)

        local pctLbl = uiMake("TextLabel", {
            AnchorPoint = Vector2.new(1, 0),
            Position = UDim2.new(1, -28, 0, 108),
            Size = UDim2.fromOffset(90, 20),
            BackgroundTransparency = 1,
            Text = "0%",
            Font = Enum.Font.GothamBlack,
            TextSize = 15,
            TextColor3 = theme.Accent,
            TextXAlignment = Enum.TextXAlignment.Right,
        }, card)

        local detailLbl = uiMake("TextLabel", {
            Position = UDim2.fromOffset(28, 130),
            Size = UDim2.new(1, -56, 0, 18),
            BackgroundTransparency = 1,
            Text = "Self-contained Obsidian engine • Zero external fetches",
            Font = Enum.Font.Gotham,
            TextSize = 12,
            TextColor3 = theme.SubText,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextTruncate = Enum.TextTruncate.AtEnd,
        }, card)

        local track = uiMake("Frame", {
            Position = UDim2.fromOffset(28, 160),
            Size = UDim2.new(1, -56, 0, 8),
            BackgroundColor3 = theme.Surface,
            BorderSizePixel = 0,
            ClipsDescendants = true,
        }, card)
        uiMake("UICorner", { CornerRadius = UDim.new(1, 0) }, track)
        local fill = uiMake("Frame", {
            Size = UDim2.fromScale(0.05, 1),
            BackgroundColor3 = Color3.new(1, 1, 1),
            BorderSizePixel = 0,
        }, track)
        uiMake("UICorner", { CornerRadius = UDim.new(1, 0) }, fill)
        uiMake("UIGradient", { Color = ColorSequence.new(theme.Accent, theme.Accent2) }, fill)

        -- 5 Stage Timeline Pills
        local stepDots = {}
        local dotsRow = uiMake("Frame", {
            Position = UDim2.fromOffset(28, 178),
            Size = UDim2.new(1, -56, 0, 6),
            BackgroundTransparency = 1,
        }, card)
        uiMake("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6) }, dotsRow)
        for i = 1, 5 do
            local seg = uiMake("Frame", {
                Size = UDim2.new(0.2, -5, 1, 0),
                BackgroundColor3 = theme.Surface,
                BorderSizePixel = 0,
            }, dotsRow)
            uiMake("UICorner", { CornerRadius = UDim.new(1, 0) }, seg)
            stepDots[i] = seg
        end

        uiMake("Frame", {
            Position = UDim2.new(0, 28, 1, -50),
            Size = UDim2.new(1, -56, 0, 1),
            BackgroundColor3 = theme.Stroke,
            BackgroundTransparency = 0.45,
            BorderSizePixel = 0,
        }, card)
        local playerName = localPlayer and localPlayer.DisplayName or "Player"
        uiMake("TextLabel", {
            Position = UDim2.new(0, 28, 1, -38),
            Size = UDim2.new(0.6, 0, 0, 20),
            BackgroundTransparency = 1,
            Text = "Welcome, " .. tostring(playerName),
            Font = Enum.Font.GothamSemibold,
            TextSize = 12,
            TextColor3 = theme.SubText,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextTruncate = Enum.TextTruncate.AtEnd,
        }, card)
        local badgeLbl = uiMake("TextLabel", {
            AnchorPoint = Vector2.new(1, 0),
            Position = UDim2.new(1, -28, 1, -38),
            Size = UDim2.fromOffset(110, 20),
            BackgroundTransparency = 1,
            Text = "STAGE 0 / 5",
            Font = Enum.Font.GothamBold,
            TextSize = 11,
            TextColor3 = theme.Accent,
            TextXAlignment = Enum.TextXAlignment.Right,
        }, card)

        uiTween(cardScale, 0.26, { Scale = 1 }, Enum.EasingStyle.Back)

        local alive = true
        local spinConn = HUB.Connect(RunService.RenderStepped, function(dt)
            if alive and borderGrad and borderGrad.Parent then
                borderGrad.Rotation = (borderGrad.Rotation + (tonumber(dt) or 0.016) * 85) % 360
            end
        end)

        local ctrl = { Gui = gui, History = {}, Completed = false }
        function ctrl.SetProgress(ratio, title, detail, stageBadge)
            local clamped = math.clamp(tonumber(ratio) or 0, 0, 1)
            table.insert(ctrl.History, { Ratio = clamped, Title = title, Detail = detail })
            if title then
                stepTitle.Text = tostring(title)
            end
            if detail then
                detailLbl.Text = tostring(detail)
            end
            if stageBadge then
                badgeLbl.Text = tostring(stageBadge)
            end
            pctLbl.Text = tostring(math.floor(clamped * 100 + 0.5)) .. "%"
            uiTween(fill, 0.2, { Size = UDim2.fromScale(math.max(0.05, clamped), 1) })
            local lit = math.max(1, math.floor(clamped * 5 + 0.2))
            for idx, dot in ipairs(stepDots) do
                dot.BackgroundColor3 = idx <= lit and theme.Accent or theme.Surface
            end
            task.wait(0.14)
        end

        function ctrl.FinishAndHide()
            if ctrl.Completed then
                return
            end
            ctrl.Completed = true
            alive = false
            if spinConn then
                pcall(function()
                    spinConn:Disconnect()
                end)
            end
            task.wait(0.2)
            uiTween(cardScale, 0.18, { Scale = 0.92 })
            uiTween(backdrop, 0.2, { BackgroundTransparency = 1 })
            task.wait(0.18)
            pcall(function()
                gui:Destroy()
            end)
        end

        HUB.AddCleanup(function()
            alive = false
            pcall(function()
                gui:Destroy()
            end)
        end)

        return ctrl
    end

    -- Modular Obsidian Aurora UI Helpers (each <= 45 locals)
    local function uiStyleStroke(inst, themeState, accent)
        return uiMake("UIStroke", {
            Thickness = accent and 1.25 or 1,
            Color = accent and themeState.Accent or themeState.Stroke,
            Transparency = accent and 0.2 or 0.45,
        }, inst)
    end

    local function uiBindHover(btn, onHover)
        if not btn then
            return
        end
        HUB.Connect(btn.MouseEnter, function()
            pcall(onHover, true)
        end)
        HUB.Connect(btn.MouseLeave, function()
            pcall(onHover, false)
        end)
    end

    -- Pure geometric vector glyphs for sidebar icon wells (zero Unicode/emoji risk)
    local function uiDrawTabGlyph(holder, tabName, color)
        local parts = {}
        local function addPart(props)
            local p = uiMake("Frame", props, holder)
            table.insert(parts, p)
            return p
        end
        if tabName == "Farm" then
            local d = addPart({
                AnchorPoint = Vector2.new(0.5, 0.5),
                Position = UDim2.fromScale(0.5, 0.5),
                Size = UDim2.fromOffset(9, 9),
                Rotation = 45,
                BackgroundColor3 = color,
                BorderSizePixel = 0,
                ZIndex = 6,
            })
            uiMake("UICorner", { CornerRadius = UDim.new(0, 2) }, d)
        elseif tabName == "Player" then
            for i, h in ipairs({ 7, 11, 7 }) do
                local b = addPart({
                    AnchorPoint = Vector2.new(0.5, 0.5),
                    Position = UDim2.new(0.24 + (i - 1) * 0.26, 0, 0.5, 0),
                    Size = UDim2.fromOffset(3, h),
                    BackgroundColor3 = color,
                    BorderSizePixel = 0,
                    ZIndex = 6,
                })
                uiMake("UICorner", { CornerRadius = UDim.new(1, 0) }, b)
            end
        elseif tabName == "Predictor" then
            local ring = uiMake("Frame", {
                AnchorPoint = Vector2.new(0.5, 0.5),
                Position = UDim2.fromScale(0.5, 0.5),
                Size = UDim2.fromOffset(11, 11),
                BackgroundTransparency = 1,
                ZIndex = 6,
            }, holder)
            uiMake("UICorner", { CornerRadius = UDim.new(1, 0) }, ring)
            local st = uiMake("UIStroke", { Thickness = 1.6, Color = color }, ring)
            local core = addPart({
                AnchorPoint = Vector2.new(0.5, 0.5),
                Position = UDim2.fromScale(0.5, 0.5),
                Size = UDim2.fromOffset(4, 4),
                BackgroundColor3 = color,
                BorderSizePixel = 0,
                ZIndex = 6,
            })
            uiMake("UICorner", { CornerRadius = UDim.new(1, 0) }, core)
            return function(c)
                st.Color = c
                core.BackgroundColor3 = c
            end
        elseif tabName == "Progress" then
            for i, h in ipairs({ 5, 8, 12 }) do
                local b = addPart({
                    AnchorPoint = Vector2.new(0, 1),
                    Position = UDim2.new(0.18 + (i - 1) * 0.25, 0, 0.82, 0),
                    Size = UDim2.fromOffset(3, h),
                    BackgroundColor3 = color,
                    BorderSizePixel = 0,
                    ZIndex = 6,
                })
                uiMake("UICorner", { CornerRadius = UDim.new(1, 0) }, b)
            end
        elseif tabName == "Server" then
            for _, pos in ipairs({ { 0.34, 0.34 }, { 0.66, 0.34 }, { 0.34, 0.66 }, { 0.66, 0.66 } }) do
                local d = addPart({
                    AnchorPoint = Vector2.new(0.5, 0.5),
                    Position = UDim2.fromScale(pos[1], pos[2]),
                    Size = UDim2.fromOffset(4, 4),
                    BackgroundColor3 = color,
                    BorderSizePixel = 0,
                    ZIndex = 6,
                })
                uiMake("UICorner", { CornerRadius = UDim.new(0, 1) }, d)
            end
        elseif tabName == "Misc" then
            for _, py in ipairs({ 0.36, 0.64 }) do
                local l = addPart({
                    AnchorPoint = Vector2.new(0.5, 0.5),
                    Position = UDim2.fromScale(0.5, py),
                    Size = UDim2.fromOffset(11, 2),
                    BackgroundColor3 = color,
                    BorderSizePixel = 0,
                    ZIndex = 6,
                })
                uiMake("UICorner", { CornerRadius = UDim.new(1, 0) }, l)
            end
        else
            local c = addPart({
                AnchorPoint = Vector2.new(0.5, 0.5),
                Position = UDim2.fromScale(0.5, 0.32),
                Size = UDim2.fromOffset(3, 3),
                BackgroundColor3 = color,
                BorderSizePixel = 0,
                ZIndex = 6,
            })
            uiMake("UICorner", { CornerRadius = UDim.new(1, 0) }, c)
            local s = addPart({
                AnchorPoint = Vector2.new(0.5, 0),
                Position = UDim2.fromScale(0.5, 0.46),
                Size = UDim2.fromOffset(3, 7),
                BackgroundColor3 = color,
                BorderSizePixel = 0,
                ZIndex = 6,
            })
            uiMake("UICorner", { CornerRadius = UDim.new(1, 0) }, s)
        end
        return function(c)
            for _, p in ipairs(parts) do
                p.BackgroundColor3 = c
            end
        end
    end

    local function uiCreateNotifier(rootGui, lib)
        local container = uiMake("Frame", {
            AnchorPoint = Vector2.new(1, 1),
            Position = UDim2.new(1, -20, 1, -20),
            Size = UDim2.fromOffset(324, 400),
            BackgroundTransparency = 1,
            ZIndex = 90,
        }, rootGui)
        uiMake("UIListLayout", {
            Padding = UDim.new(0, 8),
            FillDirection = Enum.FillDirection.Vertical,
            HorizontalAlignment = Enum.HorizontalAlignment.Right,
            VerticalAlignment = Enum.VerticalAlignment.Bottom,
            SortOrder = Enum.SortOrder.LayoutOrder,
        }, container)

        local function notify(title, message, duration)
            local th = uiCurrentTheme()
            duration = math.clamp(tonumber(duration) or 4, 1.5, 12)
            local toast = uiMake("Frame", {
                Size = UDim2.fromOffset(316, 0),
                AutomaticSize = Enum.AutomaticSize.Y,
                BackgroundColor3 = th.Card,
                BackgroundTransparency = 0.04,
                BorderSizePixel = 0,
                ClipsDescendants = true,
                ZIndex = 91,
            }, container)
            uiMake("UICorner", { CornerRadius = UDim.new(0, 12) }, toast)
            uiStyleStroke(toast, th, true)

            local stripe = uiMake("Frame", {
                Size = UDim2.new(0, 4, 1, 0),
                BackgroundColor3 = Color3.new(1, 1, 1),
                BorderSizePixel = 0,
                ZIndex = 92,
            }, toast)
            uiMake("UIGradient", { Rotation = 90, Color = ColorSequence.new(th.Accent, th.Accent2) }, stripe)

            local dot = uiMake("Frame", {
                Position = UDim2.fromOffset(14, 12),
                Size = UDim2.fromOffset(7, 7),
                BackgroundColor3 = th.Accent,
                BorderSizePixel = 0,
                ZIndex = 92,
            }, toast)
            uiMake("UICorner", { CornerRadius = UDim.new(1, 0) }, dot)

            uiMake("TextLabel", {
                Position = UDim2.fromOffset(26, 8),
                Size = UDim2.new(1, -36, 0, 17),
                BackgroundTransparency = 1,
                Text = tostring(title or "Notice"),
                Font = Enum.Font.GothamBold,
                TextSize = 13,
                TextColor3 = th.Text,
                TextXAlignment = Enum.TextXAlignment.Left,
                ZIndex = 92,
            }, toast)

            uiMake("TextLabel", {
                Position = UDim2.fromOffset(14, 27),
                Size = UDim2.new(1, -24, 0, 0),
                AutomaticSize = Enum.AutomaticSize.Y,
                BackgroundTransparency = 1,
                Text = tostring(message or ""),
                Font = Enum.Font.Gotham,
                TextSize = 12,
                TextWrapped = true,
                TextColor3 = th.SubText,
                TextXAlignment = Enum.TextXAlignment.Left,
                ZIndex = 92,
            }, toast)

            uiMake("Frame", {
                Position = UDim2.new(0, 0, 1, -2),
                Size = UDim2.new(1, 0, 0, 6),
                BackgroundTransparency = 1,
                ZIndex = 92,
            }, toast)

            local bar = uiMake("Frame", {
                AnchorPoint = Vector2.new(0, 1),
                Position = UDim2.fromScale(0, 1),
                Size = UDim2.new(1, 0, 0, 2),
                BackgroundColor3 = th.Accent,
                BorderSizePixel = 0,
                ZIndex = 93,
            }, toast)
            uiTween(bar, duration, { Size = UDim2.new(0, 0, 0, 2) }, Enum.EasingStyle.Linear)

            task.delay(duration, function()
                if toast and toast.Parent then
                    pcall(function()
                        toast:Destroy()
                    end)
                end
            end)
        end

        return notify
    end

    local function uiCreatePopoverHost(rootGui, lib)
        local layer = uiMake("Frame", {
            Size = UDim2.fromScale(1, 1),
            BackgroundTransparency = 1,
            Visible = false,
            ZIndex = 70,
        }, rootGui)
        local backdropBtn = uiMake("TextButton", {
            Size = UDim2.fromScale(1, 1),
            BackgroundTransparency = 1,
            Text = "",
            AutoButtonColor = false,
            ZIndex = 70,
        }, layer)

        local activeMenu, onDismiss = nil, nil
        local function closePopover()
            if activeMenu and activeMenu.Parent then
                pcall(function()
                    activeMenu:Destroy()
                end)
            end
            activeMenu = nil
            if type(onDismiss) == "function" then
                pcall(onDismiss)
            end
            onDismiss = nil
            layer.Visible = false
        end
        HUB.Connect(backdropBtn.MouseButton1Click, closePopover)

        local function openPopover(anchorInst, width, options, isMulti, isSelectedFn, onToggleFn, onBulkFn, dismissCb)
            closePopover()
            local th = uiCurrentTheme()
            onDismiss = dismissCb
            layer.Visible = true

            local ap = anchorInst and anchorInst.AbsolutePosition or { X = 320, Y = 180 }
            local as = anchorInst and anchorInst.AbsoluteSize or { X = 200, Y = 28 }
            local cam = workspace.CurrentCamera
            local vp = cam and cam.ViewportSize or { X = 1280, Y = 720 }
            local menuW = math.max(width or 200, as.X or 200)
            local px = math.clamp(ap.X, 12, math.max(12, vp.X - menuW - 12))
            local estH = math.min(270, #options * 28 + (#options > 6 and 44 or 16) + (isMulti and 34 or 10))
            local py = ap.Y + as.Y + 6
            if py + estH > vp.Y - 14 then
                py = math.max(14, ap.Y - estH - 6)
            end

            local menu = uiMake("Frame", {
                Position = UDim2.fromOffset(px, py),
                Size = UDim2.fromOffset(menuW, estH),
                BackgroundColor3 = th.Card,
                BorderSizePixel = 0,
                ClipsDescendants = true,
                ZIndex = 72,
            }, layer)
            uiMake("UICorner", { CornerRadius = UDim.new(0, 10) }, menu)
            uiStyleStroke(menu, th, true)
            activeMenu = menu

            local topY = 8
            local searchBox = nil
            if #options > 6 then
                searchBox = uiMake("TextBox", {
                    Position = UDim2.fromOffset(8, topY),
                    Size = UDim2.new(1, -16, 0, 26),
                    BackgroundColor3 = th.Surface,
                    Text = "",
                    PlaceholderText = "Filter options...",
                    PlaceholderColor3 = th.SubText,
                    Font = Enum.Font.Gotham,
                    TextSize = 12,
                    TextColor3 = th.Text,
                    ClearTextOnFocus = false,
                    BorderSizePixel = 0,
                    ZIndex = 73,
                }, menu)
                uiMake("UICorner", { CornerRadius = UDim.new(0, 7) }, searchBox)
                uiMake("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) }, searchBox)
                topY += 32
            end

            local bulkY = 0
            if isMulti then
                local row = uiMake("Frame", {
                    Position = UDim2.fromOffset(8, topY),
                    Size = UDim2.new(1, -16, 0, 24),
                    BackgroundTransparency = 1,
                    ZIndex = 73,
                }, menu)
                local allBtn = uiMake("TextButton", {
                    Size = UDim2.new(0.48, 0, 1, 0),
                    BackgroundColor3 = th.Surface,
                    Text = "Select All",
                    Font = Enum.Font.GothamBold,
                    TextSize = 11,
                    TextColor3 = th.Accent,
                    AutoButtonColor = false,
                    BorderSizePixel = 0,
                    ZIndex = 74,
                }, row)
                uiMake("UICorner", { CornerRadius = UDim.new(0, 6) }, allBtn)
                local clrBtn = uiMake("TextButton", {
                    Position = UDim2.fromScale(0.52, 0),
                    Size = UDim2.new(0.48, 0, 1, 0),
                    BackgroundColor3 = th.Surface,
                    Text = "Clear",
                    Font = Enum.Font.GothamBold,
                    TextSize = 11,
                    TextColor3 = th.SubText,
                    AutoButtonColor = false,
                    BorderSizePixel = 0,
                    ZIndex = 74,
                }, row)
                uiMake("UICorner", { CornerRadius = UDim.new(0, 6) }, clrBtn)
                topY += 30
                bulkY = 1

                local rebuildBtns
                HUB.Connect(allBtn.MouseButton1Click, function()
                    onBulkFn(true)
                    if rebuildBtns then
                        rebuildBtns()
                    end
                end)
                HUB.Connect(clrBtn.MouseButton1Click, function()
                    onBulkFn(false)
                    if rebuildBtns then
                        rebuildBtns()
                    end
                end)
            end

            local scroll = uiMake("ScrollingFrame", {
                Position = UDim2.fromOffset(6, topY),
                Size = UDim2.new(1, -12, 1, -(topY + 6)),
                BackgroundTransparency = 1,
                BorderSizePixel = 0,
                ScrollBarThickness = 3,
                ScrollBarImageColor3 = th.Accent,
                AutomaticCanvasSize = Enum.AutomaticSize.Y,
                CanvasSize = UDim2.new(0, 0, 0, 0),
                ZIndex = 73,
            }, menu)
            uiMake("UIListLayout", { Padding = UDim.new(0, 3), SortOrder = Enum.SortOrder.LayoutOrder }, scroll)

            local rows = {}
            local function renderItems()
                for _, item in ipairs(rows) do
                    item.Btn:Destroy()
                end
                table.clear(rows)
                local query = searchBox and string.lower(searchBox.Text or "") or ""
                for idx, opt in ipairs(options) do
                    local label = tostring(opt)
                    if query == "" or string.find(string.lower(label), query, 1, true) then
                        local sel = isSelectedFn(opt)
                        local btn = uiMake("TextButton", {
                            Size = UDim2.new(1, 0, 0, 26),
                            BackgroundColor3 = sel and th.SurfaceHover or th.Surface,
                            BackgroundTransparency = sel and 0 or 0.35,
                            Text = "",
                            AutoButtonColor = false,
                            BorderSizePixel = 0,
                            LayoutOrder = idx,
                            ZIndex = 74,
                        }, scroll)
                        uiMake("UICorner", { CornerRadius = UDim.new(0, 6) }, btn)
                        local txt = uiMake("TextLabel", {
                            Position = UDim2.fromOffset(10, 0),
                            Size = UDim2.new(1, -34, 1, 0),
                            BackgroundTransparency = 1,
                            Text = label,
                            Font = sel and Enum.Font.GothamBold or Enum.Font.Gotham,
                            TextSize = 12,
                            TextColor3 = sel and th.Accent or th.Text,
                            TextXAlignment = Enum.TextXAlignment.Left,
                            TextTruncate = Enum.TextTruncate.AtEnd,
                            ZIndex = 75,
                        }, btn)
                        local chk = uiMake("TextLabel", {
                            AnchorPoint = Vector2.new(1, 0.5),
                            Position = UDim2.new(1, -8, 0.5, 0),
                            Size = UDim2.fromOffset(26, 18),
                            BackgroundTransparency = 1,
                            Text = sel and "ON" or "",
                            Font = Enum.Font.GothamBold,
                            TextSize = 10,
                            TextColor3 = th.Accent,
                            ZIndex = 75,
                        }, btn)
                        table.insert(rows, { Opt = opt, Btn = btn, Txt = txt, Chk = chk })
                        HUB.Connect(btn.MouseButton1Click, function()
                            onToggleFn(opt)
                            if not isMulti then
                                closePopover()
                            else
                                local nowSel = isSelectedFn(opt)
                                btn.BackgroundColor3 = nowSel and th.SurfaceHover or th.Surface
                                btn.BackgroundTransparency = nowSel and 0 or 0.35
                                txt.TextColor3 = nowSel and th.Accent or th.Text
                                chk.Text = nowSel and "ON" or ""
                            end
                        end)
                    end
                end
            end
            renderItems()
            if searchBox then
                HUB.Connect(searchBox:GetPropertyChangedSignal("Text"), renderItems)
            end
            if bulkY == 1 then
                local parentRow = menu:FindFirstChildWhichIsA("Frame")
                if parentRow then
                    for _, child in ipairs(parentRow:GetChildren()) do
                        if child:IsA("TextButton") then
                            HUB.Connect(child.MouseButton1Click, renderItems)
                        end
                    end
                end
            end
        end

        return openPopover, closePopover
    end

    local function uiCreateQuickDock(rootGui, lib)
        local th = uiCurrentTheme()
        local dock = uiMake("Frame", {
            Position = UDim2.new(0, 18, 0.5, -90),
            Size = UDim2.fromOffset(204, 44),
            AutomaticSize = Enum.AutomaticSize.Y,
            BackgroundColor3 = th.Bg,
            BackgroundTransparency = 0.04,
            BorderSizePixel = 0,
            ClipsDescendants = true,
            Visible = false,
            ZIndex = 45,
        }, rootGui)
        uiMake("UICorner", { CornerRadius = UDim.new(0, 14) }, dock)
        local dockStroke = uiStyleStroke(dock, th, true)

        local topBar = uiMake("Frame", {
            Size = UDim2.new(1, 0, 0, 2),
            BackgroundColor3 = Color3.new(1, 1, 1),
            BorderSizePixel = 0,
            ZIndex = 47,
        }, dock)
        local topGrad = uiMake("UIGradient", { Color = ColorSequence.new(th.Accent, th.Accent2) }, topBar)

        local head = uiMake("Frame", {
            Position = UDim2.fromOffset(0, 2),
            Size = UDim2.new(1, 0, 0, 30),
            BackgroundColor3 = th.Sidebar,
            BorderSizePixel = 0,
            ZIndex = 46,
        }, dock)
        local headDot = uiMake("Frame", {
            AnchorPoint = Vector2.new(0, 0.5),
            Position = UDim2.new(0, 10, 0.5, 0),
            Size = UDim2.fromOffset(6, 6),
            BackgroundColor3 = th.Accent,
            BorderSizePixel = 0,
            ZIndex = 47,
        }, head)
        uiMake("UICorner", { CornerRadius = UDim.new(1, 0) }, headDot)
        local headTitle = uiMake("TextLabel", {
            Position = UDim2.fromOffset(22, 0),
            Size = UDim2.new(1, -30, 1, 0),
            BackgroundTransparency = 1,
            Text = "QUICK DOCK",
            Font = Enum.Font.GothamBlack,
            TextSize = 11,
            TextColor3 = th.Text,
            TextXAlignment = Enum.TextXAlignment.Left,
            ZIndex = 47,
        }, head)
        uiMakeDraggable(head, dock)

        local body = uiMake("Frame", {
            Position = UDim2.fromOffset(8, 36),
            Size = UDim2.new(1, -16, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            BackgroundTransparency = 1,
            ZIndex = 46,
        }, dock)
        uiMake("UIListLayout", { Padding = UDim.new(0, 5), SortOrder = Enum.SortOrder.LayoutOrder }, body)
        uiMake("UIPadding", { PaddingBottom = UDim.new(0, 9) }, dock)

        local items = {}
        local function refresh()
            local count = 0
            local cur = uiCurrentTheme()
            dock.BackgroundColor3 = cur.Bg
            head.BackgroundColor3 = cur.Sidebar
            headDot.BackgroundColor3 = cur.Accent
            headTitle.TextColor3 = cur.Text
            topGrad.Color = ColorSequence.new(cur.Accent, cur.Accent2)
            dockStroke.Color = cur.Accent
            for _, entry in pairs(items) do
                if entry.Frame and entry.Frame.Parent then
                    count += 1
                    entry.Sync()
                end
            end
            dock.Visible = lib.DockOpen == true and count > 0
        end

        local function setPinned(name, pinned, meta)
            if not pinned then
                lib.Pinned[name] = nil
                if items[name] then
                    items[name].Frame:Destroy()
                    items[name] = nil
                end
                refresh()
                return
            end
            lib.Pinned[name] = true
            if items[name] then
                refresh()
                return
            end
            local cur = uiCurrentTheme()
            local btn = uiMake("TextButton", {
                Size = UDim2.new(1, 0, 0, 26),
                BackgroundColor3 = cur.Surface,
                Text = "",
                AutoButtonColor = false,
                BorderSizePixel = 0,
                ZIndex = 47,
            }, body)
            uiMake("UICorner", { CornerRadius = UDim.new(0, 7) }, btn)
            local lbl = uiMake("TextLabel", {
                Position = UDim2.fromOffset(8, 0),
                Size = UDim2.new(1, -28, 1, 0),
                BackgroundTransparency = 1,
                Text = name,
                Font = Enum.Font.GothamSemibold,
                TextSize = 11,
                TextColor3 = cur.Text,
                TextXAlignment = Enum.TextXAlignment.Left,
                TextTruncate = Enum.TextTruncate.AtEnd,
                ZIndex = 48,
            }, btn)
            local dot = uiMake("Frame", {
                AnchorPoint = Vector2.new(1, 0.5),
                Position = UDim2.new(1, -8, 0.5, 0),
                Size = UDim2.fromOffset(8, 8),
                BackgroundColor3 = cur.SubText,
                BorderSizePixel = 0,
                ZIndex = 48,
            }, btn)
            uiMake("UICorner", { CornerRadius = UDim.new(1, 0) }, dot)

            local entry = { Frame = btn }
            function entry.Sync()
                local t = uiCurrentTheme()
                if meta.Kind == "toggle" then
                    local on = meta.Get() == true
                    btn.BackgroundColor3 = on and t.SurfaceHover or t.Surface
                    lbl.TextColor3 = on and t.Accent or t.Text
                    dot.BackgroundColor3 = on and t.Success or t.SubText
                else
                    btn.BackgroundColor3 = t.Surface
                    lbl.TextColor3 = t.Text
                    dot.BackgroundColor3 = t.Accent
                end
            end

            HUB.Connect(btn.MouseButton1Click, function()
                if meta.Kind == "toggle" then
                    meta.Set(not (meta.Get() == true), true)
                elseif type(meta.Fire) == "function" then
                    meta.Fire()
                end
            end)
            items[name] = entry
            lib.DockOpen = true
            refresh()
        end

        return dock, setPinned, refresh
    end

    local function uiMakeControlRow(parent, name, note, subOf, lib)
        local th = uiCurrentTheme()
        local isSub = subOf ~= nil
        local hasNote = type(note) == "string" and note ~= ""
        local row = uiMake("Frame", {
            Size = UDim2.new(1, 0, 0, hasNote and 56 or 42),
            AutomaticSize = hasNote and Enum.AutomaticSize.Y or Enum.AutomaticSize.None,
            BackgroundColor3 = th.Surface,
            BackgroundTransparency = isSub and 0.42 or 0.12,
            BorderSizePixel = 0,
        }, parent)
        uiMake("UICorner", { CornerRadius = UDim.new(0, 10) }, row)
        local stroke = uiStyleStroke(row, th, false)

        if isSub then
            local bar = uiMake("Frame", {
                Position = UDim2.fromOffset(7, 8),
                Size = UDim2.new(0, 2, 1, -16),
                BackgroundColor3 = th.Accent,
                BackgroundTransparency = 0.25,
                BorderSizePixel = 0,
            }, row)
            uiMake("UICorner", { CornerRadius = UDim.new(1, 0) }, bar)
        end

        local leftPad = isSub and 17 or 13
        local titleLbl = uiMake("TextLabel", {
            Position = UDim2.fromOffset(leftPad, hasNote and 8 or 0),
            Size = UDim2.new(0.56, -leftPad, 0, hasNote and 18 or 42),
            BackgroundTransparency = 1,
            Text = tostring(name or "Option"),
            Font = Enum.Font.GothamSemibold,
            TextSize = 13,
            TextColor3 = th.Text,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextTruncate = Enum.TextTruncate.AtEnd,
        }, row)

        local noteLbl = nil
        if hasNote then
            noteLbl = uiMake("TextLabel", {
                Position = UDim2.fromOffset(leftPad, 27),
                Size = UDim2.new(0.62, -leftPad, 0, 0),
                AutomaticSize = Enum.AutomaticSize.Y,
                BackgroundTransparency = 1,
                Text = note,
                Font = Enum.Font.Gotham,
                TextSize = 11,
                TextWrapped = true,
                TextColor3 = th.SubText,
                TextXAlignment = Enum.TextXAlignment.Left,
            }, row)
            uiMake("UIPadding", { PaddingBottom = UDim.new(0, 9) }, row)
        end

        uiBindHover(row, function(hover)
            local t = uiCurrentTheme()
            row.BackgroundColor3 = hover and t.SurfaceHover or t.Surface
            stroke.Color = hover and t.Accent or t.Stroke
            stroke.Transparency = hover and 0.55 or 0.45
        end)

        table.insert(lib._themeHooks, function(t)
            row.BackgroundColor3 = t.Surface
            stroke.Color = t.Stroke
            titleLbl.TextColor3 = t.Text
            if noteLbl then
                noteLbl.TextColor3 = t.SubText
            end
        end)

        return row, titleLbl
    end

    buildApexUiLibrary = function()
        local th = uiCurrentTheme()
        local rootGui = uiMake("ScreenGui", {
            Name = HUB.RandomName(),
            ResetOnSpawn = false,
            IgnoreGuiInset = true,
            DisplayOrder = 55,
            ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
        })
        pcall(function()
            rootGui:SetAttribute("ApexEggHubOwned", true)
            rootGui.Parent = HUB.GuiParent()
        end)

        local lib = {
            RootGui = rootGui,
            Theme = HUB.ThemeName,
            ToggleKey = Enum.KeyCode.RightControl,
            Keybinds = {},
            Pinned = {},
            DockOpen = false,
            WaitingKeyFor = nil,
            _themeHooks = {},
            _keyActions = {},
            _pinRegistrars = {},
            _searchItems = {},
            _tabSyncs = {},
        }

        local notify = uiCreateNotifier(rootGui, lib)
        local dock, setPinned, refreshDock = uiCreateQuickDock(rootGui, lib)
        local openPopover, closePopover = uiCreatePopoverHost(rootGui, lib)

        function lib:Notify(title, message, duration)
            notify(title, message, duration)
        end

        function lib:GetTheme()
            return HUB.ThemeName
        end

        function lib:SetTheme(themeName)
            if not HUB.Themes[themeName] then
                return false
            end
            HUB.ThemeName = themeName
            lib.Theme = themeName
            if HUB.UI and HUB.UI.Handles and HUB.UI.Handles["UI Theme"] then
                HUB.Write(HUB.UI.Handles["UI Theme"], themeName, false)
            end
            local cur = uiCurrentTheme()
            for _, hook in ipairs(lib._themeHooks) do
                pcall(hook, cur)
            end
            refreshDock()
            return true
        end

        function lib:SetToggleKey(keyName)
            local clean = tostring(keyName or "")
            pcall(function()
                if Enum.KeyCode[clean] then
                    lib.ToggleKey = Enum.KeyCode[clean]
                    if HUB.UI and HUB.UI.Handles and HUB.UI.Handles["Menu Toggle Key"] then
                        HUB.Write(HUB.UI.Handles["Menu Toggle Key"], clean, false)
                    end
                end
            end)
        end

        function lib:GetKeybinds()
            local out = {}
            for k, v in pairs(lib.Keybinds) do
                out[k] = v
            end
            return out
        end

        function lib:SetKeybinds(map)
            if type(map) ~= "table" then
                return
            end
            table.clear(lib.Keybinds)
            for name, keyName in pairs(map) do
                if type(keyName) == "string" and keyName ~= "" then
                    lib.Keybinds[name] = keyName
                end
            end
            for _, hook in ipairs(lib._themeHooks) do
                pcall(hook, uiCurrentTheme())
            end
        end

        function lib:GetPinned()
            local out = {}
            for k, v in pairs(lib.Pinned) do
                if v == true then
                    out[k] = true
                end
            end
            return out
        end

        function lib:SetPinned(map)
            if type(map) ~= "table" then
                return
            end
            for name, fn in pairs(lib._pinRegistrars) do
                pcall(fn, map[name] == true)
            end
        end

        function lib:Destroy()
            closePopover()
            pcall(function()
                rootGui:Destroy()
            end)
        end

        function lib:Finalize(opt)
            local win = (type(opt) == "table" and opt.Window) or lib.Window
            if win then
                win:SetVisible(true, false)
            end
        end

        local function buildSectionControls(sectionObj, bodyFrame, tabCtx, winCtx, secHeaderCount)
            local function updateActiveCount()
                local secOn = 0
                for _, item in ipairs(sectionObj._toggles) do
                    if item:Get() == true then
                        secOn += 1
                    end
                end
                secHeaderCount.Text = secOn > 0 and (tostring(secOn) .. " ON") or ""
                secHeaderCount.Visible = secOn > 0
                tabCtx.SyncBadge()
                winCtx.SyncActiveHeader()
                refreshDock()
            end

            function sectionObj:CreateToggle(cfg)
                local val = cfg.Default == true
                local row, titleLbl = uiMakeControlRow(bodyFrame, cfg.Name, cfg.Note, cfg.SubOf, lib)
                local pinBtn = uiMake("TextButton", {
                    AnchorPoint = Vector2.new(1, 0.5),
                    Position = UDim2.new(1, -110, 0.5, 0),
                    Size = UDim2.fromOffset(30, 22),
                    BackgroundColor3 = th.Card,
                    Text = "PIN",
                    Font = Enum.Font.GothamBold,
                    TextSize = 9,
                    TextColor3 = th.SubText,
                    AutoButtonColor = false,
                    BorderSizePixel = 0,
                }, row)
                uiMake("UICorner", { CornerRadius = UDim.new(0, 6) }, pinBtn)

                local bindBtn = uiMake("TextButton", {
                    AnchorPoint = Vector2.new(1, 0.5),
                    Position = UDim2.new(1, -60, 0.5, 0),
                    Size = UDim2.fromOffset(44, 22),
                    BackgroundColor3 = th.Card,
                    Text = lib.Keybinds[cfg.Name] and ("[" .. lib.Keybinds[cfg.Name]:sub(1, 4) .. "]") or "Bind",
                    Font = Enum.Font.GothamBold,
                    TextSize = 10,
                    TextColor3 = th.SubText,
                    AutoButtonColor = false,
                    BorderSizePixel = 0,
                }, row)
                uiMake("UICorner", { CornerRadius = UDim.new(0, 6) }, bindBtn)

                local pill = uiMake("TextButton", {
                    AnchorPoint = Vector2.new(1, 0.5),
                    Position = UDim2.new(1, -10, 0.5, 0),
                    Size = UDim2.fromOffset(42, 22),
                    BackgroundColor3 = th.Card,
                    Text = "",
                    AutoButtonColor = false,
                    BorderSizePixel = 0,
                }, row)
                uiMake("UICorner", { CornerRadius = UDim.new(1, 0) }, pill)
                local pillStroke = uiStyleStroke(pill, th, false)
                local knob = uiMake("Frame", {
                    AnchorPoint = Vector2.new(0, 0.5),
                    Position = UDim2.new(0, 3, 0.5, 0),
                    Size = UDim2.fromOffset(16, 16),
                    BackgroundColor3 = Color3.fromRGB(248, 250, 252),
                    BorderSizePixel = 0,
                }, pill)
                uiMake("UICorner", { CornerRadius = UDim.new(1, 0) }, knob)

                local h = { Name = cfg.Name, Kind = "toggle", State = { Value = val }, _row = row }
                local function renderVisual()
                    local t = uiCurrentTheme()
                    pill.BackgroundColor3 = h.State.Value and t.Accent or t.Card
                    pillStroke.Color = h.State.Value and t.Accent or t.Stroke
                    pillStroke.Transparency = h.State.Value and 0.25 or 0.45
                    titleLbl.TextColor3 = h.State.Value and t.Text or (cfg.SubOf and t.SubText or t.Text)
                    uiTween(knob, 0.16, { Position = h.State.Value and UDim2.new(1, -19, 0.5, 0) or UDim2.new(0, 3, 0.5, 0) }, Enum.EasingStyle.Back)
                    local kb = lib.Keybinds[cfg.Name]
                    bindBtn.Text = kb and ("[" .. tostring(kb):sub(1, 4) .. "]") or "Bind"
                    bindBtn.TextColor3 = kb and t.Accent or t.SubText
                    pinBtn.TextColor3 = lib.Pinned[cfg.Name] and t.Accent or t.SubText
                end

                function h:Get() return h.State.Value end
                function h:GetValue() return h.State.Value end
                function h:Set(v, fire)
                    h.State.Value = v == true
                    renderVisual()
                    updateActiveCount()
                    if fire ~= false and cfg.Callback then
                        cfg.Callback(h.State.Value)
                    end
                end

                HUB.Connect(pill.MouseButton1Click, function()
                    h:Set(not h.State.Value, true)
                end)
                HUB.Connect(bindBtn.MouseButton1Click, function()
                    lib.WaitingKeyFor = { Name = cfg.Name, Render = renderVisual, Btn = bindBtn }
                    bindBtn.Text = "..."
                    bindBtn.TextColor3 = uiCurrentTheme().Accent
                end)
                local meta = { Kind = "toggle", Get = function() return h.State.Value end, Set = function(v, f) h:Set(v, f) end }
                lib._keyActions[cfg.Name] = function() h:Set(not h.State.Value, true) end
                lib._pinRegistrars[cfg.Name] = function(p)
                    setPinned(cfg.Name, p, meta)
                    renderVisual()
                end
                HUB.Connect(pinBtn.MouseButton1Click, function()
                    lib._pinRegistrars[cfg.Name](not lib.Pinned[cfg.Name])
                end)

                table.insert(lib._themeHooks, renderVisual)
                table.insert(sectionObj._toggles, h)
                table.insert(lib._searchItems, { Tab = tabCtx.Name, Section = sectionObj.Name, Name = cfg.Name, Row = row })
                renderVisual()
                return h
            end

            function sectionObj:CreateSlider(cfg)
                local minV = tonumber(cfg.Min) or 0
                local maxV = tonumber(cfg.Max) or 100
                local inc = tonumber(cfg.Increment) or 1
                local unit = tostring(cfg.Unit or "")
                local function snap(raw)
                    local n = math.clamp(tonumber(raw) or minV, minV, maxV)
                    local stepped = minV + math.floor((n - minV) / inc + 0.5) * inc
                    if not cfg.AllowDecimals then
                        stepped = math.floor(stepped + 0.5)
                    else
                        stepped = math.floor(stepped * 100 + 0.5) / 100
                    end
                    return math.clamp(stepped, minV, maxV)
                end

                local val = snap(cfg.Default or minV)
                local row = uiMake("Frame", {
                    Size = UDim2.new(1, 0, 0, cfg.Note and 72 or 58),
                    BackgroundColor3 = th.Surface,
                    BackgroundTransparency = cfg.SubOf and 0.38 or 0.14,
                    BorderSizePixel = 0,
                }, bodyFrame)
                uiMake("UICorner", { CornerRadius = UDim.new(0, 9) }, row)
                local stroke = uiStyleStroke(row, th, false)

                local leftPad = cfg.SubOf and 16 or 12
                local titleLbl = uiMake("TextLabel", {
                    Position = UDim2.fromOffset(leftPad, 7),
                    Size = UDim2.new(0.55, -leftPad, 0, 18),
                    BackgroundTransparency = 1,
                    Text = tostring(cfg.Name),
                    Font = Enum.Font.GothamSemibold,
                    TextSize = 13,
                    TextColor3 = th.Text,
                    TextXAlignment = Enum.TextXAlignment.Left,
                }, row)

                local minusBtn = uiMake("TextButton", {
                    AnchorPoint = Vector2.new(1, 0),
                    Position = UDim2.new(1, -112, 0, 6),
                    Size = UDim2.fromOffset(22, 20),
                    BackgroundColor3 = th.Card,
                    Text = "-",
                    Font = Enum.Font.GothamBold,
                    TextSize = 13,
                    TextColor3 = th.SubText,
                    AutoButtonColor = false,
                    BorderSizePixel = 0,
                }, row)
                uiMake("UICorner", { CornerRadius = UDim.new(0, 5) }, minusBtn)

                local valBox = uiMake("TextBox", {
                    AnchorPoint = Vector2.new(1, 0),
                    Position = UDim2.new(1, -36, 0, 6),
                    Size = UDim2.fromOffset(72, 20),
                    BackgroundColor3 = th.Card,
                    Text = tostring(val) .. unit,
                    Font = Enum.Font.GothamBold,
                    TextSize = 11,
                    TextColor3 = th.Accent,
                    ClearTextOnFocus = false,
                    BorderSizePixel = 0,
                }, row)
                uiMake("UICorner", { CornerRadius = UDim.new(0, 5) }, valBox)

                local plusBtn = uiMake("TextButton", {
                    AnchorPoint = Vector2.new(1, 0),
                    Position = UDim2.new(1, -10, 0, 6),
                    Size = UDim2.fromOffset(22, 20),
                    BackgroundColor3 = th.Card,
                    Text = "+",
                    Font = Enum.Font.GothamBold,
                    TextSize = 13,
                    TextColor3 = th.SubText,
                    AutoButtonColor = false,
                    BorderSizePixel = 0,
                }, row)
                uiMake("UICorner", { CornerRadius = UDim.new(0, 5) }, plusBtn)

                if cfg.Note and cfg.Note ~= "" then
                    uiMake("TextLabel", {
                        Position = UDim2.fromOffset(leftPad, 25),
                        Size = UDim2.new(1, -24, 0, 14),
                        BackgroundTransparency = 1,
                        Text = cfg.Note,
                        Font = Enum.Font.Gotham,
                        TextSize = 11,
                        TextColor3 = th.SubText,
                        TextXAlignment = Enum.TextXAlignment.Left,
                        TextTruncate = Enum.TextTruncate.AtEnd,
                    }, row)
                end

                local track = uiMake("Frame", {
                    AnchorPoint = Vector2.new(0, 1),
                    Position = UDim2.new(0, leftPad, 1, -12),
                    Size = UDim2.new(1, -(leftPad + 12), 0, 6),
                    BackgroundColor3 = th.Card,
                    BorderSizePixel = 0,
                }, row)
                uiMake("UICorner", { CornerRadius = UDim.new(1, 0) }, track)
                local fill = uiMake("Frame", {
                    Size = UDim2.fromScale(0, 1),
                    BackgroundColor3 = Color3.new(1, 1, 1),
                    BorderSizePixel = 0,
                }, track)
                uiMake("UICorner", { CornerRadius = UDim.new(1, 0) }, fill)
                local fillGrad = uiMake("UIGradient", { Color = ColorSequence.new(th.Accent, th.Accent2) }, fill)
                local thumb = uiMake("Frame", {
                    AnchorPoint = Vector2.new(0.5, 0.5),
                    Position = UDim2.fromScale(0, 0.5),
                    Size = UDim2.fromOffset(14, 14),
                    BackgroundColor3 = Color3.new(1, 1, 1),
                    BorderSizePixel = 0,
                }, track)
                uiMake("UICorner", { CornerRadius = UDim.new(1, 0) }, thumb)
                local thumbStroke = uiMake("UIStroke", { Thickness = 2, Color = th.Accent, Transparency = 0.15 }, thumb)

                local h = { Name = cfg.Name, Kind = "slider", State = { Value = val }, _row = row }
                local function render()
                    local t = uiCurrentTheme()
                    local ratio = maxV > minV and math.clamp((h.State.Value - minV) / (maxV - minV), 0, 1) or 0
                    fill.Size = UDim2.fromScale(ratio, 1)
                    fillGrad.Color = ColorSequence.new(t.Accent, t.Accent2)
                    thumbStroke.Color = t.Accent
                    thumb.Position = UDim2.fromScale(ratio, 0.5)
                    valBox.Text = tostring(h.State.Value) .. unit
                    valBox.TextColor3 = t.Accent
                    row.BackgroundColor3 = t.Surface
                    stroke.Color = t.Stroke
                    titleLbl.TextColor3 = t.Text
                end

                function h:Get() return h.State.Value end
                function h:GetValue() return h.State.Value end
                function h:Set(v, fire)
                    h.State.Value = snap(v)
                    render()
                    if fire ~= false and cfg.Callback then
                        cfg.Callback(h.State.Value)
                    end
                end

                local sliding = false
                local function applyPointerX(px)
                    local pos = track.AbsolutePosition and track.AbsolutePosition.X or 0
                    local sz = track.AbsoluteSize and track.AbsoluteSize.X or 100
                    local ratio = math.clamp((px - pos) / math.max(1, sz), 0, 1)
                    h:Set(minV + (maxV - minV) * ratio, true)
                end

                HUB.Connect(track.InputBegan, function(inp)
                    if inp and (inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch) then
                        sliding = true
                        applyPointerX(inp.Position.X)
                    end
                end)
                HUB.Connect(UserInputService.InputChanged, function(inp)
                    if sliding and inp and (inp.UserInputType == Enum.UserInputType.MouseMovement or inp.UserInputType == Enum.UserInputType.Touch) then
                        applyPointerX(inp.Position.X)
                    end
                end)
                HUB.Connect(UserInputService.InputEnded, function(inp)
                    if sliding and inp and (inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch) then
                        sliding = false
                    end
                end)
                HUB.Connect(minusBtn.MouseButton1Click, function() h:Set(h.State.Value - inc, true) end)
                HUB.Connect(plusBtn.MouseButton1Click, function() h:Set(h.State.Value + inc, true) end)
                HUB.Connect(valBox.FocusLost, function()
                    local parsed = tonumber((tostring(valBox.Text or ""):gsub("[^%d%.%-]", "")))
                    h:Set(parsed or h.State.Value, true)
                end)

                table.insert(lib._themeHooks, render)
                table.insert(lib._searchItems, { Tab = tabCtx.Name, Section = sectionObj.Name, Name = cfg.Name, Row = row })
                render()
                return h
            end

            local function attachSelect(cfg, isMulti)
                local opts = type(cfg.Options) == "table" and cfg.Options or {}
                local val = isMulti and HUB.NormalizeMulti(cfg.Default) or (cfg.Default or opts[1] or "")
                local row = uiMakeControlRow(bodyFrame, cfg.Name, cfg.Note, cfg.SubOf, lib)

                local dropBtn = uiMake("TextButton", {
                    AnchorPoint = Vector2.new(1, 0.5),
                    Position = UDim2.new(1, -10, 0.5, 0),
                    Size = UDim2.fromOffset(180, 26),
                    BackgroundColor3 = th.Card,
                    Text = "",
                    AutoButtonColor = false,
                    BorderSizePixel = 0,
                }, row)
                uiMake("UICorner", { CornerRadius = UDim.new(0, 7) }, dropBtn)
                local dropStroke = uiStyleStroke(dropBtn, th, false)
                local dropLbl = uiMake("TextLabel", {
                    Position = UDim2.fromOffset(10, 0),
                    Size = UDim2.new(1, -28, 1, 0),
                    BackgroundTransparency = 1,
                    Text = "",
                    Font = Enum.Font.GothamSemibold,
                    TextSize = 12,
                    TextColor3 = th.Accent,
                    TextXAlignment = Enum.TextXAlignment.Left,
                    TextTruncate = Enum.TextTruncate.AtEnd,
                }, dropBtn)
                local arrow = uiMake("TextLabel", {
                    AnchorPoint = Vector2.new(1, 0.5),
                    Position = UDim2.new(1, -8, 0.5, 0),
                    Size = UDim2.fromOffset(14, 14),
                    BackgroundTransparency = 1,
                    Text = "v",
                    Font = Enum.Font.GothamBold,
                    TextSize = 11,
                    TextColor3 = th.SubText,
                }, dropBtn)

                local h = { Name = cfg.Name, Kind = isMulti and "multi" or "dropdown", State = { Value = val }, _row = row }
                local function summaryText()
                    if not isMulti then
                        return tostring(h.State.Value or "")
                    end
                    local picked = {}
                    for k, on in pairs(h.State.Value or {}) do
                        if on == true then
                            table.insert(picked, tostring(k))
                        end
                    end
                    table.sort(picked)
                    if #picked == 0 then
                        return "None"
                    elseif #picked == 1 then
                        return picked[1]
                    elseif #picked == #opts and #opts > 0 then
                        return "All (" .. tostring(#picked) .. ")"
                    end
                    return string.format("%s (+%d)", picked[1], #picked - 1)
                end

                local function render()
                    local t = uiCurrentTheme()
                    dropBtn.BackgroundColor3 = t.Card
                    dropStroke.Color = t.Stroke
                    dropLbl.Text = summaryText()
                    dropLbl.TextColor3 = t.Accent
                    arrow.TextColor3 = t.SubText
                end

                function h:Get() return h.State.Value end
                function h:GetValue() return h.State.Value end
                function h:Set(v, fire)
                    h.State.Value = isMulti and HUB.NormalizeMulti(v) or v
                    render()
                    if fire ~= false and cfg.Callback then
                        cfg.Callback(h.State.Value)
                    end
                end
                function h:SetOptions(newOpts, keepSelection)
                    opts = type(newOpts) == "table" and newOpts or {}
                    if not isMulti and not keepSelection and opts[1] ~= nil then
                        local found = false
                        for _, o in ipairs(opts) do
                            if o == h.State.Value then
                                found = true
                                break
                            end
                        end
                        if not found then
                            h.State.Value = opts[1]
                        end
                    end
                    render()
                end

                HUB.Connect(dropBtn.MouseButton1Click, function()
                    arrow.Text = "^"
                    openPopover(dropBtn, 204, opts, isMulti,
                        function(opt)
                            if isMulti then
                                return type(h.State.Value) == "table" and h.State.Value[opt] == true
                            end
                            return h.State.Value == opt
                        end,
                        function(opt)
                            if isMulti then
                                h.State.Value = type(h.State.Value) == "table" and h.State.Value or {}
                                h.State.Value[opt] = not (h.State.Value[opt] == true) and true or nil
                                render()
                                if cfg.Callback then
                                    cfg.Callback(h.State.Value)
                                end
                            else
                                h:Set(opt, true)
                            end
                        end,
                        function(selectAll)
                            local map = {}
                            if selectAll then
                                for _, o in ipairs(opts) do
                                    map[o] = true
                                end
                            end
                            h:Set(map, true)
                        end,
                        function()
                            arrow.Text = "v"
                        end
                    )
                end)

                table.insert(lib._themeHooks, render)
                table.insert(lib._searchItems, { Tab = tabCtx.Name, Section = sectionObj.Name, Name = cfg.Name, Row = row })
                render()
                return h
            end

            function sectionObj:CreateDropdown(cfg) return attachSelect(cfg, false) end
            function sectionObj:CreateMultiDropdown(cfg) return attachSelect(cfg, true) end

            function sectionObj:CreateButton(cfg)
                local row = uiMakeControlRow(bodyFrame, cfg.Name, cfg.Note, cfg.SubOf, lib)
                local actionText = tostring(cfg.ButtonText or "Run")
                local confirmText = tostring(cfg.ConfirmText or "Done")

                local btn = uiMake("TextButton", {
                    AnchorPoint = Vector2.new(1, 0.5),
                    Position = UDim2.new(1, -10, 0.5, 0),
                    Size = UDim2.fromOffset(116, 28),
                    BackgroundColor3 = Color3.new(1, 1, 1),
                    Text = actionText,
                    Font = Enum.Font.GothamBold,
                    TextSize = 12,
                    TextColor3 = Color3.fromRGB(10, 14, 24),
                    AutoButtonColor = false,
                    BorderSizePixel = 0,
                }, row)
                uiMake("UICorner", { CornerRadius = UDim.new(0, 8) }, btn)
                local btnGrad = uiMake("UIGradient", { Color = ColorSequence.new(th.Accent, th.Accent2) }, btn)

                local h = { Name = cfg.Name, Kind = "button", State = { Value = false }, _row = row }
                local function fireAction()
                    local t = uiCurrentTheme()
                    btn.Text = confirmText .. " OK"
                    btnGrad.Color = ColorSequence.new(t.Success, t.Success)
                    if cfg.Callback then
                        cfg.Callback()
                    end
                    task.delay(1.1, function()
                        if btn and btn.Parent then
                            local curT = uiCurrentTheme()
                            btn.Text = actionText
                            btnGrad.Color = ColorSequence.new(curT.Accent, curT.Accent2)
                        end
                    end)
                end
                function h:Get() return h.State.Value end
                function h:GetValue() return h.State.Value end
                function h:Set() end
                function h:Click() fireAction() end

                HUB.Connect(btn.MouseButton1Click, fireAction)
                lib._keyActions[cfg.Name] = fireAction
                lib._pinRegistrars[cfg.Name] = function(p)
                    setPinned(cfg.Name, p, { Kind = "button", Fire = fireAction })
                end
                table.insert(lib._themeHooks, function(t)
                    btnGrad.Color = ColorSequence.new(t.Accent, t.Accent2)
                end)
                table.insert(lib._searchItems, { Tab = tabCtx.Name, Section = sectionObj.Name, Name = cfg.Name, Row = row })
                return h
            end

            function sectionObj:CreateText(cfg)
                local card = uiMake("Frame", {
                    Size = UDim2.new(1, 0, 0, 32),
                    AutomaticSize = Enum.AutomaticSize.Y,
                    BackgroundColor3 = th.Card,
                    BorderSizePixel = 0,
                }, bodyFrame)
                uiMake("UICorner", { CornerRadius = UDim.new(0, 9) }, card)
                local stroke = uiStyleStroke(card, th, false)
                local bar = uiMake("Frame", {
                    Position = UDim2.fromOffset(0, 0),
                    Size = UDim2.new(0, 3, 1, 0),
                    BackgroundColor3 = th.Accent,
                    BorderSizePixel = 0,
                }, card)
                local lbl = uiMake("TextLabel", {
                    Position = UDim2.fromOffset(12, 8),
                    Size = UDim2.new(1, -22, 0, 0),
                    AutomaticSize = Enum.AutomaticSize.Y,
                    BackgroundTransparency = 1,
                    Text = tostring(cfg.Text or ""),
                    Font = Enum.Font.GothamMedium,
                    TextSize = 12,
                    TextWrapped = true,
                    TextColor3 = th.Text,
                    TextXAlignment = Enum.TextXAlignment.Left,
                }, card)
                uiMake("UIPadding", { PaddingBottom = UDim.new(0, 8) }, card)

                local h = { Name = cfg.Name, Kind = "text", State = { Value = tostring(cfg.Text or "") }, _row = card }
                function h:Get() return h.State.Value end
                function h:GetValue() return h.State.Value end
                function h:Set(txt)
                    local s = tostring(txt or "")
                    h.State.Value = s
                    lbl.Text = s
                end

                table.insert(lib._themeHooks, function(t)
                    card.BackgroundColor3 = t.Card
                    stroke.Color = t.Stroke
                    bar.BackgroundColor3 = t.Accent
                    lbl.TextColor3 = t.Text
                end)
                table.insert(lib._searchItems, { Tab = tabCtx.Name, Section = sectionObj.Name, Name = cfg.Name, Row = card })
                return h
            end

            function sectionObj:CreateInput(cfg)
                local val = tostring(cfg.Default or "")
                local row = uiMakeControlRow(bodyFrame, cfg.Name, cfg.Note, cfg.SubOf, lib)
                local box = uiMake("TextBox", {
                    AnchorPoint = Vector2.new(1, 0.5),
                    Position = UDim2.new(1, -10, 0.5, 0),
                    Size = UDim2.fromOffset(180, 26),
                    BackgroundColor3 = th.Card,
                    Text = val,
                    PlaceholderText = tostring(cfg.Placeholder or "Enter text..."),
                    PlaceholderColor3 = th.SubText,
                    Font = Enum.Font.Gotham,
                    TextSize = 12,
                    TextColor3 = th.Text,
                    ClearTextOnFocus = false,
                    BorderSizePixel = 0,
                }, row)
                uiMake("UICorner", { CornerRadius = UDim.new(0, 7) }, box)
                uiMake("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) }, box)
                local boxStroke = uiStyleStroke(box, th, false)

                local h = { Name = cfg.Name, Kind = "input", State = { Value = val }, _row = row }
                function h:Get() return h.State.Value end
                function h:GetValue() return h.State.Value end
                function h:Set(v, fire)
                    local s = tostring(v or "")
                    h.State.Value = s
                    box.Text = s
                    if fire ~= false and cfg.Callback then
                        cfg.Callback(s)
                    end
                end

                HUB.Connect(box.Focused, function()
                    boxStroke.Color = uiCurrentTheme().Accent
                end)
                HUB.Connect(box:GetPropertyChangedSignal("Text"), function()
                    local maxLen = tonumber(cfg.MaxLength)
                    local txt = tostring(box.Text or "")
                    if maxLen and #txt > maxLen then
                        txt = string.sub(txt, 1, maxLen)
                        box.Text = txt
                    end
                    h.State.Value = txt
                end)
                HUB.Connect(box.FocusLost, function()
                    boxStroke.Color = uiCurrentTheme().Stroke
                    h.State.Value = tostring(box.Text or "")
                    if cfg.Callback then
                        cfg.Callback(h.State.Value)
                    end
                end)

                table.insert(lib._themeHooks, function(t)
                    box.BackgroundColor3 = t.Card
                    boxStroke.Color = t.Stroke
                    box.TextColor3 = t.Text
                    box.PlaceholderColor3 = t.SubText
                end)
                table.insert(lib._searchItems, { Tab = tabCtx.Name, Section = sectionObj.Name, Name = cfg.Name, Row = row })
                return h
            end
        end

        function lib:CreateWindow(cfg)
            local cam = workspace.CurrentCamera
            local vp = cam and cam.ViewportSize or { X = 1280, Y = 720 }
            local baseScale = math.clamp(math.min((vp.X - 36) / 820, (vp.Y - 36) / 548, 1), 0.54, 1)

            local mainFrame = uiMake("Frame", {
                AnchorPoint = Vector2.new(0.5, 0.5),
                Position = UDim2.fromScale(0.5, 0.5),
                Size = UDim2.fromOffset(820, 548),
                BackgroundColor3 = th.Bg,
                BackgroundTransparency = 0.03,
                BorderSizePixel = 0,
                Visible = false,
                ClipsDescendants = true,
            }, rootGui)
            uiMake("UICorner", { CornerRadius = UDim.new(0, 18) }, mainFrame)
            local mainScale = uiMake("UIScale", { Scale = baseScale * 0.92 }, mainFrame)
            local mainStroke = uiStyleStroke(mainFrame, th, true)

            -- Top 2px Luminous Aurora Ribbon
            local topRibbon = uiMake("Frame", {
                Size = UDim2.new(1, 0, 0, 2),
                BackgroundColor3 = Color3.new(1, 1, 1),
                BorderSizePixel = 0,
                ZIndex = 10,
            }, mainFrame)
            local ribbonGrad = uiMake("UIGradient", { Color = ColorSequence.new(th.Accent, th.Accent2) }, topRibbon)

            -- Top Command Header Bar (54px)
            local header = uiMake("Frame", {
                Position = UDim2.fromOffset(0, 2),
                Size = UDim2.new(1, 0, 0, 54),
                BackgroundColor3 = th.Sidebar,
                BorderSizePixel = 0,
            }, mainFrame)
            local headerGlow = uiMake("Frame", {
                Size = UDim2.fromScale(1, 1),
                BackgroundColor3 = Color3.new(1, 1, 1),
                BackgroundTransparency = 0.94,
                BorderSizePixel = 0,
            }, header)
            local headerGlowGrad = uiMake("UIGradient", { Color = ColorSequence.new(th.Accent, th.Accent2) }, headerGlow)
            uiMake("Frame", {
                AnchorPoint = Vector2.new(0, 1),
                Position = UDim2.fromScale(0, 1),
                Size = UDim2.new(1, 0, 0, 1),
                BackgroundColor3 = th.Stroke,
                BackgroundTransparency = 0.35,
                BorderSizePixel = 0,
            }, header)
            uiMakeDraggable(header, mainFrame)

            local logo = uiMake("Frame", {
                Position = UDim2.fromOffset(14, 10),
                Size = UDim2.fromOffset(34, 34),
                BackgroundColor3 = Color3.new(1, 1, 1),
                BorderSizePixel = 0,
            }, header)
            uiMake("UICorner", { CornerRadius = UDim.new(0, 10) }, logo)
            local logoGrad = uiMake("UIGradient", { Rotation = 45, Color = ColorSequence.new(th.Accent, th.Accent2) }, logo)
            uiMake("UIStroke", { Thickness = 1, Color = Color3.new(1, 1, 1), Transparency = 0.65 }, logo)
            local logoMark = uiMake("Frame", {
                AnchorPoint = Vector2.new(0.5, 0.5),
                Position = UDim2.fromScale(0.5, 0.5),
                Size = UDim2.fromOffset(13, 13),
                Rotation = 45,
                BackgroundColor3 = Color3.fromRGB(8, 11, 20),
                BorderSizePixel = 0,
            }, logo)
            uiMake("UICorner", { CornerRadius = UDim.new(0, 3) }, logoMark)

            local winTitle = uiMake("TextLabel", {
                Position = UDim2.fromOffset(56, 8),
                Size = UDim2.fromOffset(162, 18),
                BackgroundTransparency = 1,
                Text = "STEAL AN EGG",
                Font = Enum.Font.GothamBlack,
                TextSize = 15,
                TextColor3 = th.Text,
                TextXAlignment = Enum.TextXAlignment.Left,
            }, header)
            local liveDot = uiMake("Frame", {
                Position = UDim2.fromOffset(57, 31),
                Size = UDim2.fromOffset(6, 6),
                BackgroundColor3 = th.Success,
                BorderSizePixel = 0,
            }, header)
            uiMake("UICorner", { CornerRadius = UDim.new(1, 0) }, liveDot)
            local activeBadge = uiMake("TextLabel", {
                Position = UDim2.fromOffset(67, 26),
                Size = UDim2.fromOffset(152, 16),
                BackgroundTransparency = 1,
                Text = "v" .. HUB.Version .. "  •  0 ON",
                Font = Enum.Font.GothamBold,
                TextSize = 11,
                TextColor3 = th.Accent,
                TextXAlignment = Enum.TextXAlignment.Left,
            }, header)

            local searchBox = uiMake("TextBox", {
                AnchorPoint = Vector2.new(0, 0.5),
                Position = UDim2.new(0, 234, 0.5, 0),
                Size = UDim2.new(1, -448, 0, 32),
                BackgroundColor3 = th.Surface,
                Text = "",
                PlaceholderText = "Quick search commands, farms, shields...",
                PlaceholderColor3 = th.SubText,
                Font = Enum.Font.Gotham,
                TextSize = 12,
                TextColor3 = th.Text,
                ClearTextOnFocus = false,
                BorderSizePixel = 0,
            }, header)
            uiMake("UICorner", { CornerRadius = UDim.new(0, 9) }, searchBox)
            uiMake("UIPadding", { PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 28) }, searchBox)
            local searchStroke = uiStyleStroke(searchBox, th, false)

            local function mkHdrBtn(xOff, txt, width)
                local b = uiMake("TextButton", {
                    AnchorPoint = Vector2.new(1, 0.5),
                    Position = UDim2.new(1, xOff, 0.5, 0),
                    Size = UDim2.fromOffset(width or 32, 32),
                    BackgroundColor3 = th.Surface,
                    Text = txt,
                    Font = Enum.Font.GothamBold,
                    TextSize = width and 10 or 13,
                    TextColor3 = th.Text,
                    AutoButtonColor = false,
                    BorderSizePixel = 0,
                }, header)
                uiMake("UICorner", { CornerRadius = UDim.new(0, 9) }, b)
                uiStyleStroke(b, th, false)
                uiBindHover(b, function(hov)
                    local cur = uiCurrentTheme()
                    b.BackgroundColor3 = hov and cur.SurfaceHover or cur.Surface
                end)
                return b
            end
            local themeBtn = mkHdrBtn(-146, "THEME", 46)
            local dockBtn = mkHdrBtn(-96, "DOCK", 42)
            local minBtn = mkHdrBtn(-52, "-", 32)
            local hideBtn = mkHdrBtn(-14, "X", 32)

            -- Floating Launcher Pill (when minimized)
            local miniPill = uiMake("TextButton", {
                Position = UDim2.new(0.5, -82, 0, 18),
                Size = UDim2.fromOffset(164, 34),
                BackgroundColor3 = th.Bg,
                Text = "APEX  •  v" .. HUB.Version,
                Font = Enum.Font.GothamBlack,
                TextSize = 12,
                TextColor3 = th.Accent,
                AutoButtonColor = false,
                BorderSizePixel = 0,
                Visible = false,
                ZIndex = 60,
            }, rootGui)
            uiMake("UICorner", { CornerRadius = UDim.new(1, 0) }, miniPill)
            uiStyleStroke(miniPill, th, true)
            uiMakeDraggable(miniPill, miniPill)

            -- Navigation Sidebar Rail (188px)
            local sidebar = uiMake("Frame", {
                Position = UDim2.fromOffset(0, 56),
                Size = UDim2.new(0, 188, 1, -56),
                BackgroundColor3 = th.Sidebar,
                BorderSizePixel = 0,
            }, mainFrame)
            uiMake("Frame", {
                AnchorPoint = Vector2.new(1, 0),
                Position = UDim2.fromScale(1, 0),
                Size = UDim2.new(0, 1, 1, 0),
                BackgroundColor3 = th.Stroke,
                BackgroundTransparency = 0.4,
                BorderSizePixel = 0,
            }, sidebar)

            local tabList = uiMake("ScrollingFrame", {
                Position = UDim2.fromOffset(10, 12),
                Size = UDim2.new(1, -20, 1, -86),
                BackgroundTransparency = 1,
                BorderSizePixel = 0,
                ScrollBarThickness = 2,
                AutomaticCanvasSize = Enum.AutomaticSize.Y,
                CanvasSize = UDim2.new(0, 0, 0, 0),
            }, sidebar)
            uiMake("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, tabList)

            local playerCard = uiMake("Frame", {
                AnchorPoint = Vector2.new(0, 1),
                Position = UDim2.new(0, 10, 1, -12),
                Size = UDim2.new(1, -20, 0, 58),
                BackgroundColor3 = th.Card,
                BorderSizePixel = 0,
            }, sidebar)
            uiMake("UICorner", { CornerRadius = UDim.new(0, 12) }, playerCard)
            local playerStroke = uiStyleStroke(playerCard, th, false)
            uiMake("TextLabel", {
                Position = UDim2.fromOffset(11, 8),
                Size = UDim2.new(1, -22, 0, 16),
                BackgroundTransparency = 1,
                Text = localPlayer and localPlayer.DisplayName or "Player",
                Font = Enum.Font.GothamBold,
                TextSize = 12,
                TextColor3 = th.Text,
                TextXAlignment = Enum.TextXAlignment.Left,
                TextTruncate = Enum.TextTruncate.AtEnd,
            }, playerCard)
            local timeLbl = uiMake("TextLabel", {
                Position = UDim2.fromOffset(11, 25),
                Size = UDim2.new(1, -22, 0, 14),
                BackgroundTransparency = 1,
                Text = "Session: 0:00",
                Font = Enum.Font.Gotham,
                TextSize = 11,
                TextColor3 = th.SubText,
                TextXAlignment = Enum.TextXAlignment.Left,
            }, playerCard)
            local shieldHint = uiMake("TextLabel", {
                Position = UDim2.fromOffset(11, 39),
                Size = UDim2.new(1, -22, 0, 13),
                BackgroundTransparency = 1,
                Text = "SHIELD ACTIVE  •  RCtrl",
                Font = Enum.Font.GothamBold,
                TextSize = 9,
                TextColor3 = th.Success,
                TextXAlignment = Enum.TextXAlignment.Left,
            }, playerCard)

            -- Content Area & Global Search View
            local contentArea = uiMake("Frame", {
                Position = UDim2.fromOffset(188, 56),
                Size = UDim2.new(1, -188, 1, -56),
                BackgroundTransparency = 1,
                ClipsDescendants = true,
            }, mainFrame)

            local searchScroll = uiMake("ScrollingFrame", {
                Position = UDim2.fromOffset(14, 12),
                Size = UDim2.new(1, -28, 1, -24),
                BackgroundTransparency = 1,
                BorderSizePixel = 0,
                ScrollBarThickness = 4,
                ScrollBarImageColor3 = th.Accent,
                AutomaticCanvasSize = Enum.AutomaticSize.Y,
                CanvasSize = UDim2.new(0, 0, 0, 0),
                Visible = false,
            }, contentArea)
            uiMake("UIListLayout", { Padding = UDim.new(0, 7), SortOrder = Enum.SortOrder.LayoutOrder }, searchScroll)

            local winObj = {
                MainFrame = mainFrame,
                MainScale = mainScale,
                MiniPill = miniPill,
                BaseScale = baseScale,
                Tabs = {},
                ActiveTab = nil,
                BentoWallet = nil,
                BentoPen = nil,
                BentoCycle = nil,
            }

            function winObj.SyncActiveHeader()
                local total = 0
                for _, tab in ipairs(winObj.Tabs) do
                    for _, sec in ipairs(tab._sections) do
                        for _, tog in ipairs(sec._toggles) do
                            if tog:Get() == true then
                                total += 1
                            end
                        end
                    end
                end
                activeBadge.Text = string.format("v%s  •  %d ON", HUB.Version, total)
                if miniPill.Visible or true then
                    miniPill.Text = string.format("APEX  •  %d ON", total)
                end
            end

            function winObj:SetVisible(visible, minimized)
                closePopover()
                if visible then
                    miniPill.Visible = false
                    mainFrame.Visible = true
                    uiTween(mainScale, 0.2, { Scale = winObj.BaseScale }, Enum.EasingStyle.Back)
                else
                    mainFrame.Visible = false
                    miniPill.Visible = minimized == true
                end
            end

            function winObj:GetDefaultTab()
                return winObj.Tabs[1]
            end

            function winObj:Destroy()
                lib:Destroy()
            end

            local function activateTab(targetTab)
                winObj.ActiveTab = targetTab
                local t = uiCurrentTheme()
                for _, tb in ipairs(winObj.Tabs) do
                    local isAct = tb == targetTab
                    tb._page.Visible = isAct and not searchScroll.Visible
                    tb._btn.BackgroundColor3 = isAct and t.Surface or t.Card
                    tb._btn.BackgroundTransparency = isAct and 0.08 or 0.65
                    tb._bar.Visible = isAct
                    tb._title.TextColor3 = isAct and t.Accent or t.Text
                    if tb._iconBox and tb._syncGlyph then
                        tb._iconBox.BackgroundColor3 = isAct and t.Accent or t.Surface
                        tb._syncGlyph(isAct and Color3.fromRGB(8, 11, 20) or t.SubText)
                    end
                end
            end

            function winObj:CreateTab(tcfg)
                local tabName = tostring(tcfg.Name or "Tab")
                local isBottom = tcfg.Side == "Right"
                local btn = uiMake("TextButton", {
                    Size = UDim2.new(1, 0, 0, 38),
                    BackgroundColor3 = th.Card,
                    BackgroundTransparency = 0.65,
                    Text = "",
                    AutoButtonColor = false,
                    BorderSizePixel = 0,
                    LayoutOrder = isBottom and 900 or (#winObj.Tabs + 1),
                }, tabList)
                uiMake("UICorner", { CornerRadius = UDim.new(0, 10) }, btn)

                local bar = uiMake("Frame", {
                    Position = UDim2.fromOffset(0, 7),
                    Size = UDim2.new(0, 3, 1, -14),
                    BackgroundColor3 = th.Accent,
                    BorderSizePixel = 0,
                    Visible = false,
                }, btn)
                uiMake("UICorner", { CornerRadius = UDim.new(1, 0) }, bar)

                local iconBox = uiMake("Frame", {
                    AnchorPoint = Vector2.new(0, 0.5),
                    Position = UDim2.new(0, 9, 0.5, 0),
                    Size = UDim2.fromOffset(22, 22),
                    BackgroundColor3 = th.Surface,
                    BorderSizePixel = 0,
                    ZIndex = 5,
                }, btn)
                uiMake("UICorner", { CornerRadius = UDim.new(0, 7) }, iconBox)
                local syncGlyph = uiDrawTabGlyph(iconBox, tabName, th.SubText)

                local title = uiMake("TextLabel", {
                    Position = UDim2.fromOffset(38, 0),
                    Size = UDim2.new(1, -68, 1, 0),
                    BackgroundTransparency = 1,
                    Text = tabName == "Discord" and "Info" or tabName,
                    Font = Enum.Font.GothamBold,
                    TextSize = 13,
                    TextColor3 = th.Text,
                    TextXAlignment = Enum.TextXAlignment.Left,
                }, btn)

                local countPill = uiMake("TextLabel", {
                    AnchorPoint = Vector2.new(1, 0.5),
                    Position = UDim2.new(1, -8, 0.5, 0),
                    Size = UDim2.fromOffset(22, 18),
                    BackgroundColor3 = th.Surface,
                    Text = "",
                    Font = Enum.Font.GothamBlack,
                    TextSize = 10,
                    TextColor3 = th.Accent,
                    Visible = false,
                }, btn)
                uiMake("UICorner", { CornerRadius = UDim.new(1, 0) }, countPill)

                local page = uiMake("ScrollingFrame", {
                    Position = UDim2.fromOffset(14, 12),
                    Size = UDim2.new(1, -28, 1, -24),
                    BackgroundTransparency = 1,
                    BorderSizePixel = 0,
                    ScrollBarThickness = 4,
                    ScrollBarImageColor3 = th.Accent,
                    AutomaticCanvasSize = Enum.AutomaticSize.Y,
                    CanvasSize = UDim2.new(0, 0, 0, 0),
                    Visible = false,
                }, contentArea)
                uiMake("UIListLayout", { Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder }, page)

                local tabObj = {
                    Name = tabName,
                    _btn = btn,
                    _bar = bar,
                    _iconBox = iconBox,
                    _syncGlyph = syncGlyph,
                    _title = title,
                    _page = page,
                    _sections = {},
                }

                if tabName == "Farm" then
                    local tele = uiMake("Frame", {
                        Size = UDim2.new(1, 0, 0, 56),
                        BackgroundTransparency = 1,
                        BorderSizePixel = 0,
                        LayoutOrder = 0,
                    }, page)
                    uiMake("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 8) }, tele)

                    local function mkKpi(caption, initVal)
                        local tile = uiMake("Frame", {
                            Size = UDim2.new(0.333, -6, 1, 0),
                            BackgroundColor3 = th.Card,
                            BorderSizePixel = 0,
                        }, tele)
                        uiMake("UICorner", { CornerRadius = UDim.new(0, 11) }, tile)
                        local st = uiStyleStroke(tile, th, false)
                        local cap = uiMake("TextLabel", {
                            Position = UDim2.fromOffset(12, 7),
                            Size = UDim2.new(1, -24, 0, 13),
                            BackgroundTransparency = 1,
                            Text = caption,
                            Font = Enum.Font.GothamBold,
                            TextSize = 10,
                            TextColor3 = th.SubText,
                            TextXAlignment = Enum.TextXAlignment.Left,
                        }, tile)
                        local vLbl = uiMake("TextLabel", {
                            Position = UDim2.fromOffset(12, 23),
                            Size = UDim2.new(1, -24, 0, 22),
                            BackgroundTransparency = 1,
                            Text = initVal,
                            Font = Enum.Font.GothamBlack,
                            TextSize = 13,
                            TextColor3 = th.Accent,
                            TextXAlignment = Enum.TextXAlignment.Left,
                            TextTruncate = Enum.TextTruncate.AtEnd,
                        }, tile)
                        return tile, st, cap, vLbl
                    end
                    local t1, s1, c1, wLbl = mkKpi("WALLET", "$0")
                    local t2, s2, c2, pLbl = mkKpi("PEN SLOTS", "0 / 0 free")
                    local t3, s3, c3, yLbl = mkKpi("WORLD  •  MOVE", "Day  •  Idle")
                    winObj.BentoWallet = wLbl
                    winObj.BentoPen = pLbl
                    winObj.BentoCycle = yLbl
                    winObj.TelemetryLabel = pLbl

                    table.insert(lib._themeHooks, function(t)
                        for _, tup in ipairs({ { t1, s1, c1, wLbl }, { t2, s2, c2, pLbl }, { t3, s3, c3, yLbl } }) do
                            tup[1].BackgroundColor3 = t.Card
                            tup[2].Color = t.Stroke
                            tup[3].TextColor3 = t.SubText
                            tup[4].TextColor3 = t.Accent
                        end
                    end)
                end

                function tabObj.SyncBadge()
                    local on = 0
                    for _, sec in ipairs(tabObj._sections) do
                        for _, tog in ipairs(sec._toggles) do
                            if tog:Get() == true then
                                on += 1
                            end
                        end
                    end
                    countPill.Text = tostring(on)
                    countPill.Visible = on > 0
                end

                function tabObj:CreateSection(scfg)
                    local secName = tostring(scfg.Name or "Section")
                    local expanded = scfg.Expanded ~= false
                    local card = uiMake("Frame", {
                        Size = UDim2.new(1, 0, 0, 38),
                        AutomaticSize = Enum.AutomaticSize.Y,
                        BackgroundColor3 = th.Card,
                        BorderSizePixel = 0,
                        LayoutOrder = #tabObj._sections + 1,
                    }, page)
                    uiMake("UICorner", { CornerRadius = UDim.new(0, 11) }, card)
                    local cardStroke = uiStyleStroke(card, th, false)

                    local headBtn = uiMake("TextButton", {
                        Size = UDim2.new(1, 0, 0, 38),
                        BackgroundTransparency = 1,
                        Text = "",
                        AutoButtonColor = false,
                    }, card)
                    local dot = uiMake("Frame", {
                        AnchorPoint = Vector2.new(0, 0.5),
                        Position = UDim2.new(0, 12, 0.5, 0),
                        Size = UDim2.fromOffset(8, 8),
                        BackgroundColor3 = th.Accent,
                        BorderSizePixel = 0,
                    }, headBtn)
                    uiMake("UICorner", { CornerRadius = UDim.new(1, 0) }, dot)
                    local secTitle = uiMake("TextLabel", {
                        Position = UDim2.fromOffset(28, 0),
                        Size = UDim2.new(1, -110, 1, 0),
                        BackgroundTransparency = 1,
                        Text = secName,
                        Font = Enum.Font.GothamBold,
                        TextSize = 14,
                        TextColor3 = th.Text,
                        TextXAlignment = Enum.TextXAlignment.Left,
                    }, headBtn)
                    local secCount = uiMake("TextLabel", {
                        AnchorPoint = Vector2.new(1, 0.5),
                        Position = UDim2.new(1, -34, 0.5, 0),
                        Size = UDim2.fromOffset(48, 18),
                        BackgroundColor3 = th.Surface,
                        Text = "",
                        Font = Enum.Font.GothamBlack,
                        TextSize = 10,
                        TextColor3 = th.Success,
                        Visible = false,
                    }, headBtn)
                    uiMake("UICorner", { CornerRadius = UDim.new(1, 0) }, secCount)
                    local chev = uiMake("TextLabel", {
                        AnchorPoint = Vector2.new(1, 0.5),
                        Position = UDim2.new(1, -12, 0.5, 0),
                        Size = UDim2.fromOffset(18, 18),
                        BackgroundTransparency = 1,
                        Text = expanded and "-" or "+",
                        Font = Enum.Font.GothamBold,
                        TextSize = 13,
                        TextColor3 = th.SubText,
                    }, headBtn)

                    local body = uiMake("Frame", {
                        Position = UDim2.fromOffset(0, 38),
                        Size = UDim2.new(1, 0, 0, 0),
                        AutomaticSize = Enum.AutomaticSize.Y,
                        BackgroundTransparency = 1,
                        Visible = expanded,
                    }, card)
                    uiMake("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, body)
                    uiMake("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10), PaddingBottom = UDim.new(0, 10) }, body)

                    HUB.Connect(headBtn.MouseButton1Click, function()
                        expanded = not expanded
                        body.Visible = expanded
                        chev.Text = expanded and "-" or "+"
                    end)

                    local secObj = { Name = secName, _toggles = {} }
                    buildSectionControls(secObj, body, tabObj, winObj, secCount)
                    table.insert(lib._themeHooks, function(t)
                        card.BackgroundColor3 = t.Card
                        cardStroke.Color = t.Stroke
                        dot.BackgroundColor3 = t.Accent
                        secTitle.TextColor3 = t.Text
                        secCount.BackgroundColor3 = t.Surface
                        secCount.TextColor3 = t.Success
                        chev.TextColor3 = t.SubText
                    end)
                    table.insert(tabObj._sections, secObj)
                    return secObj
                end

                HUB.Connect(btn.MouseButton1Click, function()
                    searchBox.Text = ""
                    searchScroll.Visible = false
                    activateTab(tabObj)
                end)

                table.insert(lib._themeHooks, function(t)
                    local isAct = winObj.ActiveTab == tabObj
                    btn.BackgroundColor3 = isAct and t.Surface or t.Card
                    bar.BackgroundColor3 = t.Accent
                    title.TextColor3 = isAct and t.Accent or t.Text
                    countPill.BackgroundColor3 = t.Surface
                    countPill.TextColor3 = t.Accent
                    iconBox.BackgroundColor3 = isAct and t.Accent or t.Surface
                    syncGlyph(isAct and Color3.fromRGB(8, 11, 20) or t.SubText)
                end)

                table.insert(winObj.Tabs, tabObj)
                if #winObj.Tabs == 1 or tabName == cfg.DefaultTab then
                    activateTab(tabObj)
                end
                return tabObj
            end

            -- Global Search Filter
            local searchRows = {}
            local function runGlobalSearch()
                local query = string.lower((tostring(searchBox.Text or "")):gsub("^%s+", ""):gsub("%s+$", ""))
                for _, item in ipairs(searchRows) do
                    item.Btn:Destroy()
                end
                table.clear(searchRows)
                if query == "" then
                    searchScroll.Visible = false
                    if winObj.ActiveTab then
                        winObj.ActiveTab._page.Visible = true
                    end
                    return
                end
                if winObj.ActiveTab then
                    winObj.ActiveTab._page.Visible = false
                end
                searchScroll.Visible = true
                local t = uiCurrentTheme()
                for idx, entry in ipairs(lib._searchItems) do
                    local haystack = string.lower(entry.Name .. " " .. entry.Section .. " " .. entry.Tab)
                    if string.find(haystack, query, 1, true) then
                        local jump = uiMake("TextButton", {
                            Size = UDim2.new(1, 0, 0, 36),
                            BackgroundColor3 = t.Card,
                            Text = "",
                            AutoButtonColor = false,
                            BorderSizePixel = 0,
                            LayoutOrder = idx,
                        }, searchScroll)
                        uiMake("UICorner", { CornerRadius = UDim.new(0, 8) }, jump)
                        uiStyleStroke(jump, t, false)
                        uiMake("TextLabel", {
                            Position = UDim2.fromOffset(12, 4),
                            Size = UDim2.new(1, -80, 0, 16),
                            BackgroundTransparency = 1,
                            Text = entry.Name,
                            Font = Enum.Font.GothamBold,
                            TextSize = 12,
                            TextColor3 = t.Text,
                            TextXAlignment = Enum.TextXAlignment.Left,
                        }, jump)
                        uiMake("TextLabel", {
                            Position = UDim2.fromOffset(12, 19),
                            Size = UDim2.new(1, -80, 0, 14),
                            BackgroundTransparency = 1,
                            Text = entry.Tab .. "  ›  " .. entry.Section,
                            Font = Enum.Font.Gotham,
                            TextSize = 10,
                            TextColor3 = t.Accent,
                            TextXAlignment = Enum.TextXAlignment.Left,
                        }, jump)
                        HUB.Connect(jump.MouseButton1Click, function()
                            for _, tb in ipairs(winObj.Tabs) do
                                if tb.Name == entry.Tab then
                                    searchBox.Text = ""
                                    searchScroll.Visible = false
                                    activateTab(tb)
                                    break
                                end
                            end
                        end)
                        table.insert(searchRows, { Btn = jump })
                    end
                end
            end
            HUB.Connect(searchBox:GetPropertyChangedSignal("Text"), runGlobalSearch)

            -- Header Actions
            HUB.Connect(themeBtn.MouseButton1Click, function()
                local curIdx = 1
                for i, tName in ipairs(HUB.ThemeOrder) do
                    if tName == HUB.ThemeName then
                        curIdx = i
                        break
                    end
                end
                local nextName = HUB.ThemeOrder[(curIdx % #HUB.ThemeOrder) + 1]
                lib:SetTheme(nextName)
                notify("Theme", "Switched to " .. nextName, 3)
            end)
            HUB.Connect(dockBtn.MouseButton1Click, function()
                lib.DockOpen = not lib.DockOpen
                refreshDock()
                if not next(lib.Pinned) then
                    notify("Quick Dock", "Click PIN on any Toggle or Button to pin it here", 4)
                end
            end)
            HUB.Connect(minBtn.MouseButton1Click, function()
                winObj:SetVisible(false, true)
            end)
            HUB.Connect(hideBtn.MouseButton1Click, function()
                winObj:SetVisible(false, false)
                notify("Menu Hidden", "Press " .. lib.ToggleKey.Name .. " to reopen", 4)
            end)
            HUB.Connect(miniPill.MouseButton1Click, function()
                winObj:SetVisible(true, false)
            end)

            -- Window-level Theme & Session Telemetry
            table.insert(lib._themeHooks, function(t)
                mainFrame.BackgroundColor3 = t.Bg
                mainStroke.Color = t.Accent
                ribbonGrad.Color = ColorSequence.new(t.Accent, t.Accent2)
                header.BackgroundColor3 = t.Sidebar
                headerGlowGrad.Color = ColorSequence.new(t.Accent, t.Accent2)
                winTitle.TextColor3 = t.Text
                liveDot.BackgroundColor3 = t.Success
                activeBadge.TextColor3 = t.Accent
                searchBox.BackgroundColor3 = t.Surface
                searchBox.TextColor3 = t.Text
                searchBox.PlaceholderColor3 = t.SubText
                searchStroke.Color = t.Stroke
                sidebar.BackgroundColor3 = t.Sidebar
                playerCard.BackgroundColor3 = t.Card
                playerStroke.Color = t.Stroke
                timeLbl.TextColor3 = t.SubText
                shieldHint.TextColor3 = t.Success
                logoGrad.Color = ColorSequence.new(t.Accent, t.Accent2)
                miniPill.BackgroundColor3 = t.Bg
                miniPill.TextColor3 = t.Accent
                for _, b in ipairs({ themeBtn, dockBtn, minBtn, hideBtn }) do
                    b.BackgroundColor3 = t.Surface
                    b.TextColor3 = t.Text
                end
            end)

            local startClock = os.clock()
            HUB.Spawn(function()
                while HUB.Alive and rootGui.Parent do
                    if mainFrame.Visible then
                        timeLbl.Text = "Session: " .. HUB.FormatTime(os.clock() - startClock)
                        local hk = lib.ToggleKey and lib.ToggleKey.Name or "RightControl"
                        shieldHint.Text = "SHIELD ACTIVE  •  " .. hk
                        if HUB.FreePenSlots then
                            local freeSlots, cap, placed, equipped = HUB.FreePenSlots()
                            local owner = HUB.MovementOwner and HUB.MovementOwner() or "Idle"
                            local cycle = HUB.IsNight and (HUB.IsNight() and "Night" or "Day") or "?"
                            if winObj.BentoWallet then
                                winObj.BentoWallet.Text = HUB.FormatMoney(HUB.Money and HUB.Money() or 0)
                            end
                            if winObj.BentoPen then
                                winObj.BentoPen.Text = string.format("%d+%d / %d (%d free)", placed or 0, equipped or 0, cap or 0, freeSlots or 0)
                            end
                            if winObj.BentoCycle then
                                winObj.BentoCycle.Text = string.format("%s  •  %s", cycle, tostring(owner))
                            end
                        end
                    end
                    task.wait(1.0)
                end
            end)

            winObj.SetSessionWindow = true
            lib.Window = winObj
            return winObj
        end

        -- Global Keybind + Menu Toggle Listener
        HUB.Connect(UserInputService.InputBegan, function(inp, processed)
            if not inp or inp.UserInputType ~= Enum.UserInputType.Keyboard then
                return
            end
            if lib.WaitingKeyFor then
                local ctx = lib.WaitingKeyFor
                lib.WaitingKeyFor = nil
                if inp.KeyCode == Enum.KeyCode.Escape or inp.KeyCode == Enum.KeyCode.Backspace then
                    lib.Keybinds[ctx.Name] = nil
                elseif inp.KeyCode and inp.KeyCode ~= Enum.KeyCode.Unknown then
                    lib.Keybinds[ctx.Name] = inp.KeyCode.Name
                end
                pcall(ctx.Render)
                return
            end
            if processed or UserInputService:GetFocusedTextBox() then
                return
            end
            if inp.KeyCode == lib.ToggleKey and lib.Window then
                lib.Window:SetVisible(not lib.Window.MainFrame.Visible, false)
                return
            end
            for name, boundKey in pairs(lib.Keybinds) do
                if inp.KeyCode and inp.KeyCode.Name == boundKey and lib._keyActions[name] then
                    HUB.Safe(lib._keyActions[name])
                end
            end
        end)

        HUB.AddCleanup(function()
            lib:Destroy()
        end)

        return lib
    end
end

HUB.Splash = HUB.ShowSplash()
HUB.Splash.SetProgress(0.2, "Initializing Native Apex UI...", "Building self-contained Glassmorphic engine & themes", "STAGE 1 / 5")

local library = buildApexUiLibrary()
assert(type(library) == "table" and type(library.CreateWindow) == "function" and type(library.Finalize) == "function",
    "Apex UI Engine returned an invalid API.")
HUB.Library = library

local window = library:CreateWindow({
    Name = "Apex Hub - Steal An Egg",
    DefaultTab = "Farm",
})
local defaultTab = window:GetDefaultTab()
HUB.Window = window

HUB.Splash.SetProgress(0.42, "Resolving Game Modules...", "Mapping Assets, Rift, Mutations & Save Signals", "STAGE 2 / 5")

-- ============================================================================
-- UI HELPERS & CONFIG METADATA
-- ============================================================================

local function registerControl(name, kind, handle, callback, defaultVal, skipConfig)
    HUB.UI.Handles[name] = handle
    table.insert(HUB.UI.HandleOrder, name)
    HUB.UI.HandleMeta[name] = {
        Kind = kind,
        Callback = callback,
        Default = defaultVal,
        SkipConfig = skipConfig == true,
    }
    if type(handle) == "table" then
        handle.SaeInitialCallback = callback
    end
end

function HUB.UI.Toggle(section, config)
    local userCallback = config.Callback
    local name = config.Name
    local defaultVal = config.Default
    local skipConfig = config.SkipConfig
    config.SkipConfig = nil
    config.Callback = function(value)
        if userCallback then
            HUB.Safe(userCallback, value)
        end
    end
    local handle = section:CreateToggle(config)
    registerControl(name, "toggle", handle, userCallback, defaultVal, skipConfig)
    return handle
end

function HUB.UI.Slider(section, config)
    local userCallback = config.Callback
    local name = config.Name
    local defaultVal = config.Default
    local skipConfig = config.SkipConfig
    config.SkipConfig = nil
    config.Callback = function(value)
        if userCallback then
            HUB.Safe(userCallback, value)
        end
    end
    local handle = section:CreateSlider(config)
    registerControl(name, "slider", handle, userCallback, defaultVal, skipConfig)
    return handle
end

function HUB.UI.Dropdown(section, config)
    local userCallback = config.Callback
    local name = config.Name
    local defaultVal = config.Default
    local skipConfig = config.SkipConfig
    config.SkipConfig = nil
    config.Callback = function(value)
        if userCallback then
            HUB.Safe(userCallback, value)
        end
    end
    local handle = section:CreateDropdown(config)
    registerControl(name, "dropdown", handle, userCallback, defaultVal, skipConfig)
    return handle
end

function HUB.UI.Multi(section, config)
    local userCallback = config.Callback
    local name = config.Name
    local defaultVal = config.Default
    local skipConfig = config.SkipConfig
    config.SkipConfig = nil
    config.Callback = function(value)
        if userCallback then
            HUB.Safe(userCallback, value)
        end
    end
    local handle = section:CreateMultiDropdown(config)
    registerControl(name, "multi", handle, userCallback, defaultVal, skipConfig)
    return handle
end

function HUB.UI.Button(section, config)
    local userCallback = config.Callback
    config.Callback = function()
        if userCallback then
            HUB.Safe(userCallback)
        end
    end
    local handle = section:CreateButton(config)
    HUB.UI.Handles[config.Name] = handle
    return handle
end

function HUB.UI.Text(section, config)
    local handle = section:CreateText(config)
    HUB.UI.Handles[config.Name] = handle
    return handle
end

function HUB.UI.Input(section, config)
    local userCallback = config.Callback
    local name = config.Name
    local defaultVal = config.Default
    local skipConfig = config.SkipConfig
    config.SkipConfig = nil
    config.Callback = function(value)
        if userCallback then
            HUB.Safe(userCallback, value)
        end
    end
    local handle = section:CreateInput(config)
    registerControl(name, "input", handle, userCallback, defaultVal, skipConfig)
    return handle
end

function HUB.ValueInput(section, config)
    local onValue = config.Callback
    config.Default = tostring(config.Default or "0")
    config.Callback = function(value)
        local number = HUB.ParseNumber(value)
        if onValue then
            onValue(number)
        end
    end
    return HUB.UI.Input(section, config)
end

local statusCache = setmetatable({}, { __mode = "k" })

function HUB.SetStatus(handle, text)
    if not handle then
        return
    end
    local str = tostring(text)
    if statusCache[handle] == str then
        return
    end
    statusCache[handle] = str
    local methods = { "Set", "SetText", "SetValue" }
    for _, method in ipairs(methods) do
        local fn = handle[method]
        if type(fn) == "function" then
            if pcall(fn, handle, str) then
                return
            end
        end
    end
end

-- ============================================================================
-- GAME MODULES & REACTIVE SAVE CACHE
-- ============================================================================

local function requirePath(path)
    local node = ReplicatedStorage
    for _, name in ipairs(path) do
        node = node and node:FindFirstChild(name)
    end
    if not node then
        return nil
    end
    local ok, result = pcall(require, node)
    return ok and result or nil
end

HUB.Require = requirePath

function HUB.InitModules()
    HUB.Modules.EggState = requirePath({ "Client", "EggState" })
    HUB.Modules.ToolGameplayGuard = requirePath({ "Client", "ToolGameplayGuard" })
    HUB.Modules.AreaEggResetWall = requirePath({ "Client", "AreaEggResetWall" })
    HUB.Modules.Assets = requirePath({ "Data", "Assets" })
    HUB.Modules.Areas = requirePath({ "Data", "Areas" })
    HUB.Modules.Bases = requirePath({ "Data", "Bases" })
    HUB.Modules.Treadmills = requirePath({ "Data", "Treadmills" })
    HUB.Modules.Trails = requirePath({ "Data", "Trails" })
    HUB.Modules.BossMastery = requirePath({ "Data", "BossMastery" })
    HUB.Modules.LimitedEgg = requirePath({ "Data", "LimitedEgg" })
    HUB.Modules.BrainrotEgg = requirePath({ "Data", "BrainrotEgg" })
    HUB.Modules.MonsterEgg = requirePath({ "Data", "MonsterEgg" })
    HUB.Modules.Rift = requirePath({ "Data", "Rift" })
    HUB.Modules.Guards = requirePath({ "Data", "Guards" })
    HUB.Modules.Gears = requirePath({ "Data", "Gears" })
    HUB.Modules.AreaEggResetCycle = requirePath({ "Data", "AreaEggResetCycle" })
    HUB.Modules.Mutations = requirePath({ "Shared", "Modules", "Mutations" })
    HUB.Modules.Ragdoll = requirePath({ "Shared", "Modules", "Ragdoll" })
    HUB.Modules.EggRecords = requirePath({ "Shared", "Util", "EggRecords" })
    HUB.Modules.AssetItems = requirePath({ "Shared", "Util", "AssetItems" })
    HUB.Modules.FuseKernel = requirePath({ "Shared", "Util", "FuseKernel" })
    HUB.Modules.AreaEggCycle = requirePath({ "Shared", "Util", "AreaEggCycle" })
    HUB.Modules.AreaEggs = requirePath({ "Shared", "Types", "AreaEggs" })
    HUB.Modules.Save = requirePath({ "Shared", "Save" })

    local save = HUB.Modules.Save
    if type(save) == "table" and (type(save.Get) ~= "function" or type(save.FieldSignal) ~= "function") then
        HUB.Modules.Save = setmetatable({
            Get = type(save.Get) == "function" and save.Get or save.Peek,
            FieldSignal = type(save.FieldSignal) == "function" and save.FieldSignal or save.Watch,
        }, { __index = save })
    end
end

HUB.InitModules()
if HUB.Splash and HUB.Splash.SetProgress then
    HUB.Splash.SetProgress(0.58, "Building Tabs & Automation...", "Setting up Farm, Player, Predictor, Progress & Server", "STAGE 3 / 5")
end

local saveCache = nil
local saveCacheAt = 0

function HUB.InvalidateSave()
    saveCache = nil
    saveCacheAt = 0
end

function HUB.Save()
    local now = os.clock()
    if saveCache and now - saveCacheAt < 0.35 then
        return saveCache
    end
    local saveModule = HUB.Modules.Save
    if type(saveModule) ~= "table" or type(saveModule.Get) ~= "function" then
        return nil
    end
    local ok, result = pcall(saveModule.Get)
    if ok and type(result) == "table" then
        saveCache = result
        saveCacheAt = now
        return result
    end
    return nil
end

function HUB.OnSaveFields(fields, callback)
    local saveModule = HUB.Modules.Save
    if type(saveModule) ~= "table" or type(saveModule.FieldSignal) ~= "function" then
        return
    end
    for _, field in ipairs(fields) do
        local ok, sig = pcall(saveModule.FieldSignal, field)
        if ok and sig and type(sig.Connect) == "function" then
            local cOk, conn = pcall(sig.Connect, sig, callback)
            if cOk and conn then
                table.insert(HUB.Connections, conn)
            end
        end
    end
end

HUB.OnSaveFields({
    "Inventory",
    "EquippedAssets",
    "FusionSlots",
    "FusionLocked",
    "FusionDuration",
    "FusionEggReward",
    "Index",
    "GearInventory",
    "BaseUpgradeLevel",
    "TreadmillUpgradeLevel",
    "TrailInventory",
    "Money",
}, function()
    HUB.InvalidateSave()
end)

-- ============================================================================
-- GAME RECORD, WORLD & GUARD HELPERS
-- ============================================================================

function HUB.Money()
    local save = HUB.Save()
    if save then
        for _, field in ipairs({ "Money", "Cash", "Coins", "Currency", "Balance" }) do
            local value = tonumber(save[field])
            if value then
                return value
            end
        end
    end
    local leaderstats = localPlayer and localPlayer:FindFirstChild("leaderstats")
    if leaderstats then
        for _, field in ipairs({ "Money", "Cash", "Coins" }) do
            local node = leaderstats:FindFirstChild(field)
            if node and tonumber(node.Value) then
                return tonumber(node.Value)
            end
        end
    end
    return 0
end

function HUB.Asset(category)
    local assets = HUB.Modules.Assets
    local directory = type(assets) == "table" and assets.Directory or nil
    if type(directory) ~= "table" then
        return nil
    end
    return directory[tostring(category)]
end

function HUB.RarityNumber(category)
    local asset = HUB.Asset(category)
    local rarity = type(asset) == "table" and asset.Rarity or nil
    if type(rarity) == "table" then
        return tonumber(rarity.RarityNumber or rarity.Rank) or 0
    end
    return 0
end

function HUB.RarityName(category)
    local asset = HUB.Asset(category)
    local rarity = type(asset) == "table" and asset.Rarity or nil
    if type(rarity) == "table" then
        return tostring(rarity.DisplayName or rarity._id or rarity.Name or ("Rarity " .. tostring(HUB.RarityNumber(category))))
    end
    return "Rarity " .. tostring(HUB.RarityNumber(category))
end

function HUB.EggName(category)
    local asset = HUB.Asset(category)
    if type(asset) == "table" then
        return tostring(asset.DisplayName or asset.Name or category)
    end
    return tostring(category)
end

function HUB.AssetInfo(category)
    local id = tostring(category or "")
    local asset = HUB.Asset(id)
    local rarity = type(asset) == "table" and asset.Rarity or nil
    local rarityNum = type(rarity) == "table" and (tonumber(rarity.RarityNumber or rarity.Rank) or 0) or 0
    local rarityName = type(rarity) == "table" and tostring(rarity.DisplayName or rarity._id or rarity.Name or ("Rarity " .. rarityNum)) or "Common"
    local color = type(rarity) == "table" and typeof(rarity.Color) == "Color3" and rarity.Color or Color3.fromHSV(math.clamp(rarityNum / 14, 0, 1) * 0.72, 0.82, 1)
    local hex = string.format("#%02X%02X%02X", math.floor(color.R * 255 + 0.5), math.floor(color.G * 255 + 0.5), math.floor(color.B * 255 + 0.5))
    local eggIcon = type(asset) == "table" and type(asset.Egg) == "table" and asset.Egg.Icon or nil
    return {
        Category = id,
        Name = type(asset) == "table" and tostring(asset.DisplayName or asset.Name or id) or id,
        RarityNumber = rarityNum,
        RarityName = rarityName,
        Color = color,
        Hex = hex,
        EarningRate = type(asset) == "table" and (tonumber(asset.EarningRate) or 0) or 0,
        Icon = type(asset) == "table" and (asset.Icon or eggIcon) or nil,
        EggIcon = eggIcon or (type(asset) == "table" and asset.Icon or nil),
    }
end

function HUB.RecordCategory(record)
    if type(record) ~= "table" then
        return ""
    end
    return tostring(record.AssetCategory or record.Category or "")
end

function HUB.RecordScale(record)
    if type(record) ~= "table" then
        return 1
    end
    return tonumber(record.AssetScale or record.Scale) or 1
end

function HUB.RecordMutations(record)
    if type(record) ~= "table" then
        return {}
    end
    if type(record.Mutations) == "table" and next(record.Mutations) ~= nil then
        return record.Mutations
    end
    if type(record.BaseMutation) == "string" and record.BaseMutation ~= "" then
        return { record.BaseMutation }
    end
    return {}
end

function HUB.EarningsMultiplier(mutations)
    local module = HUB.Modules.Mutations
    if type(module) == "table" and type(module.EarningsFor) == "function" then
        local ok, result = pcall(module.EarningsFor, type(mutations) == "table" and mutations or {})
        if ok and type(result) == "number" then
            return result
        end
    end
    return 1
end

function HUB.ScaleFactor(scale)
    local value = tonumber(scale) or 1
    if value > 5 then
        return (value / 5) ^ 1.2 * 19.637875755794113
    end
    return value ^ 1.85
end

function HUB.EggValue(record)
    if type(record) ~= "table" then
        return 0
    end
    local category = HUB.RecordCategory(record)
    local asset = HUB.Asset(category)
    local rate = type(asset) == "table" and tonumber(asset.EarningRate) or 0
    local scale = HUB.RecordScale(record)
    local mutations = HUB.RecordMutations(record)
    return rate * HUB.ScaleFactor(scale) * HUB.EarningsMultiplier(mutations)
end

function HUB.EggWeight(category, scale)
    local module = HUB.Modules.EggRecords
    if type(module) == "table" and type(module.WeightKgForScale) == "function" then
        local ok, result = pcall(module.WeightKgForScale, category, tonumber(scale) or 1)
        if ok and tonumber(result) then
            return tonumber(result)
        end
    end
    return 0
end

function HUB.SellPrice(record)
    local module = HUB.Modules.EggRecords
    if type(module) == "table" and type(module.SellPrice) == "function" then
        local ok, result = pcall(module.SellPrice, record)
        if ok and tonumber(result) then
            return tonumber(result)
        end
    end
    return 0
end

function HUB.PetSalePrice(record)
    local module = HUB.Modules.AssetItems
    if type(module) == "table" and type(module.SalePrice) == "function" then
        local ok, result = pcall(module.SalePrice, record)
        if ok and tonumber(result) then
            return tonumber(result)
        end
    end
    return math.floor(HUB.EggValue(record) * 100)
end

function HUB.HasMutations(record)
    return next(HUB.RecordMutations(record)) ~= nil
end

function HUB.HasMutation(record, name)
    local mutations = HUB.RecordMutations(record)
    local wanted = string.lower(tostring(name or ""))
    for key, value in pairs(mutations) do
        if string.lower(tostring(key)) == wanted then
            return true
        end
        if type(value) == "string" and string.lower(value) == wanted then
            return true
        end
    end
    return false
end

function HUB.HasAnyMutation(record, names)
    if type(names) ~= "table" then
        return HUB.HasMutation(record, names)
    end
    for _, name in ipairs(names) do
        if HUB.HasMutation(record, name) then
            return true
        end
    end
    return false
end

function HUB.MutationText(mutations)
    if type(mutations) ~= "table" or next(mutations) == nil then
        return ""
    end
    local module = HUB.Modules.Mutations
    local list = {}
    for key, value in pairs(mutations) do
        local id = type(value) == "string" and value or (value == true and type(key) == "string" and key) or nil
        if id and id ~= "" then
            local display = id
            if type(module) == "table" then
                local dir = module.Directory or module.Mutations or module.List
                if type(dir) == "table" and type(dir[id]) == "table" then
                    display = tostring(dir[id].DisplayName or dir[id].Name or id)
                end
            end
            table.insert(list, display)
        end
    end
    table.sort(list)
    return table.concat(list, ", ")
end

function HUB.IsFavorited(record)
    if type(record) ~= "table" then
        return false
    end
    return record.Favourite == true
        or record.Favorite == true
        or record.Favorited == true
        or record.IsFavourite == true
        or record.IsFavorite == true
        or record.IsFavorited == true
end

function HUB.IsNight()
    local module = HUB.Modules.AreaEggCycle
    if type(module) ~= "table" or type(module.IsNightPhase) ~= "function" then
        return false
    end
    local ok, result = pcall(module.IsNightPhase, workspace:GetServerTimeNow())
    return ok and result == true
end

function HUB.SeparationX()
    local world = workspace:FindFirstChild("World") or workspace:FindFirstChild("__OBJECTS")
    local areas = world and world:FindFirstChild("Areas")
    local line = areas and areas:FindFirstChild("SeparationLine")
    return line and line:IsA("BasePart") and line.Position.X or 552
end

function HUB.InsideBase(position)
    if typeof(position) ~= "Vector3" then
        local root = HUB.Root()
        position = root and root.Position or nil
    end
    if not position then
        return false
    end
    return position.X < HUB.SeparationX()
end

function HUB.WallSealed()
    local module = HUB.Modules.AreaEggResetWall
    if type(module) ~= "table" or type(module.IsSealed) ~= "function" then
        return false
    end
    local ok, result = pcall(module.IsSealed)
    return ok and result == true
end

function HUB.NextNightTime()
    local module = HUB.Modules.AreaEggCycle
    if type(module) ~= "table" or type(module.NextNightTime) ~= "function" then
        return nil
    end
    local ok, result = pcall(module.NextNightTime, workspace:GetServerTimeNow())
    return ok and tonumber(result) or nil
end

function HUB.NextResetTime()
    local module = HUB.Modules.AreaEggCycle
    if type(module) ~= "table" or type(module.NextResetTime) ~= "function" then
        return nil
    end
    local ok, result = pcall(module.NextResetTime, workspace:GetServerTimeNow())
    return ok and tonumber(result) or nil
end

function HUB.TimeRemaining(value)
    local number = tonumber(value)
    if not number then
        return "unknown"
    end
    local now = workspace:GetServerTimeNow()
    if number > now then
        return HUB.FormatTime(number - now)
    end
    return HUB.FormatTime(number)
end

function HUB.AreaDisplayName(areaId)
    local areas = HUB.Modules.Areas
    local dir = type(areas) == "table" and (areas.Directory or areas) or nil
    local id = tostring(areaId or "")
    if type(dir) == "table" and id ~= "" and type(dir[id]) == "table" then
        return tostring(dir[id].DisplayName or id)
    end
    return id ~= "" and id or "Field"
end

-- Plot / Pen / Treadmill -----------------------------------------------------

function HUB.OwnPlot()
    local plots = workspace:FindFirstChild("Plots")
    if not plots then
        return nil
    end
    local playerName = string.lower(localPlayer.Name)
    local displayName = string.lower(localPlayer.DisplayName)
    for _, plot in ipairs(plots:GetChildren()) do
        local sign = plot:FindFirstChild("PlotSign")
        sign = sign and sign:FindFirstChild("PlayerPlotSign")
        sign = sign and sign:FindFirstChild("Frame")
        sign = sign and sign:FindFirstChild("PlayerName")
        if sign and sign:IsA("TextLabel") then
            local text = string.lower(sign.Text)
            if text == playerName or text == displayName then
                return plot
            end
        end
    end
    return nil
end

function HUB.PlacedPoints()
    local points = {}
    local eggState = HUB.Modules.EggState
    if type(eggState) ~= "table" or type(eggState.ReadOwnerEggs) ~= "function" then
        return points
    end
    local ok, result = pcall(eggState.ReadOwnerEggs, localPlayer.UserId)
    if not ok or type(result) ~= "table" then
        return points
    end
    for _, record in pairs(result) do
        local placement = type(record) == "table" and record.Placement or nil
        local localCFrame = type(placement) == "table" and placement.LocalCFrame or nil
        if typeof(localCFrame) == "CFrame" then
            table.insert(points, Vector2.new(localCFrame.Position.X, localCFrame.Position.Z))
        end
    end
    return points
end

function HUB.BackpackSlots()
    local slots = {}
    local backpack = localPlayer and localPlayer:FindFirstChildOfClass("Backpack")
    if not backpack then
        return slots
    end
    local index = 0
    for _, child in ipairs(backpack:GetChildren()) do
        local uid = child:GetAttribute("UID")
        if type(uid) == "string" then
            index += 1
            slots[uid] = index
        end
    end
    return slots
end

function HUB.PenAnchor()
    local plot = HUB.OwnPlot()
    if plot then
        local toUpdate = plot:FindFirstChild("ToUpdate")
        local pen = toUpdate and toUpdate:FindFirstChild("StarterPen") or plot:FindFirstChild("CenterPoint")
        if pen then
            local ok, pivot = pcall(function()
                return pen:IsA("Model") and pen:GetPivot() or pen.CFrame
            end)
            if ok and pivot then
                return pivot.Position
            end
        end
        local ok, pivot = pcall(function()
            return plot:GetPivot()
        end)
        if ok and pivot then
            return pivot.Position
        end
    end
    return nil
end

function HUB.Belt()
    local plot = HUB.OwnPlot()
    if not plot then
        return nil
    end
    local bottom = plot:FindFirstChild("TreadmillBottom")
    if bottom and bottom:IsA("BasePart") then
        return bottom
    end
    local renders = workspace:FindFirstChild("__ClientTreadmillRenders")
    local render = renders and renders:FindFirstChild("TreadmillRender_" .. plot.Name)
    local part = render and (render:FindFirstChild("BoundingBoxPart") or (render:IsA("Model") and render.PrimaryPart) or render:FindFirstChildWhichIsA("BasePart"))
    if part and part:IsA("BasePart") then
        return part
    end
    local upgrade = plot:FindFirstChild("TreadmillUpgrade")
    return upgrade and upgrade:FindFirstChildWhichIsA("BasePart") or nil
end

function HUB.OnBelt()
    local belt = HUB.Belt()
    local root = HUB.Root()
    if not belt or not root then
        return false
    end
    local localPosition = belt.CFrame:PointToObjectSpace(root.Position)
    return math.abs(localPosition.X) <= belt.Size.X / 2 + 2.5
        and math.abs(localPosition.Z) <= belt.Size.Z / 2 + 2.5
        and localPosition.Y >= -2
        and localPosition.Y <= belt.Size.Y / 2 + 8
end

function HUB.LeaveBelt()
    HUB.Farm.TreadmillRiding = false
    pcall(function()
        HUB.Invoke("RF/Treadmill/AskDoff")
    end)
    if HUB.OnBelt() then
        local humanoid = HUB.Humanoid()
        if humanoid then
            pcall(function()
                humanoid.Sit = false
                humanoid.Jump = true
                humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
            end)
        end
        local root = HUB.Root()
        if root then
            pcall(function()
                root.CFrame = root.CFrame + Vector3.new(0, 12, 0)
                root.AssemblyLinearVelocity = Vector3.zero
            end)
        end
    end
end

function HUB.StealHome()
    local paths = {
        { "GearGiver_Slap", "Podium" },
        { "World", "Machines", "RiftMachine", "Rift", "Meshes/VoidPortal_Cube.003" },
        { "__OBJECTS", "Machines", "RiftMachine", "Rift", "Meshes/VoidPortal_Cube.003" },
    }
    local offsets = {
        Vector3.new(-16.415, 21.072, -6.106),
        Vector3.new(-26.776, 1.75, 18.665),
        Vector3.new(-26.776, 1.75, 18.665),
    }
    for index, path in ipairs(paths) do
        local node = workspace
        for _, name in ipairs(path) do
            node = node and node:FindFirstChild(name)
        end
        if node and node:IsA("BasePart") then
            return node.CFrame:PointToWorldSpace(offsets[index])
        end
    end
    return Vector3.new(528.7, 70.57, -364.11)
end

-- Egg / Inventory / Rift Snapshots -------------------------------------------

local snapshotCache = nil
local snapshotAt = 0
local snapshotBusy = false

function HUB.ReadLocalFieldEggs()
    local eggState = HUB.Modules.EggState
    if type(eggState) == "table" and type(eggState.ReadFieldEggs) == "function" then
        local ok, result = pcall(eggState.ReadFieldEggs)
        if ok and type(result) == "table" and type(result.Records) == "table" then
            local map = {}
            for _, record in pairs(result.Records) do
                if type(record) == "table" and type(record.Uid) == "string" then
                    map[record.Uid] = record
                end
            end
            return map
        end
    end
    return {}
end

function HUB.Snapshot(force)
    local now = os.clock()
    if not force and snapshotCache and now - snapshotAt < 1.0 then
        return snapshotCache
    end
    if snapshotBusy then
        return snapshotCache or {}
    end
    snapshotBusy = true
    local records = nil

    local eggState = HUB.Modules.EggState
    if type(eggState) == "table" and type(eggState.ReadFieldEggs) == "function" then
        local ok, result = pcall(eggState.ReadFieldEggs)
        if ok and type(result) == "table" and type(result.Records) == "table" and next(result.Records) ~= nil then
            records = result.Records
        end
    end

    if not records or next(records) == nil then
        local ok, result = HUB.Invoke("RF/EggWorld/AskFieldEggSnapshot")
        if ok and type(result) == "table" and type(result.Records) == "table" then
            records = result.Records
        end
    end

    local map = {}
    if type(records) == "table" then
        for _, record in pairs(records) do
            if type(record) == "table" and type(record.Uid) == "string" then
                map[record.Uid] = record
            end
        end
    end

    snapshotCache = map
    snapshotAt = now
    snapshotBusy = false
    return map
end

function HUB.OwnerEggs()
    local eggState = HUB.Modules.EggState
    if type(eggState) ~= "table" or type(eggState.ReadOwnerEggs) ~= "function" then
        return {}
    end
    local ok, result = pcall(eggState.ReadOwnerEggs, localPlayer.UserId)
    if ok and type(result) == "table" then
        return result
    end
    return {}
end

function HUB.InventoryRecords()
    local save = HUB.Save()
    local inventory = type(save) == "table" and save.Inventory or nil
    local records = {}
    if type(inventory) ~= "table" then
        return records
    end
    for key, value in pairs(inventory) do
        if type(value) == "table" then
            local uid = value.Uid or value.uid or value.ID or (type(key) == "string" and key) or nil
            if type(uid) == "string" then
                records[uid] = value
            end
        elseif type(value) == "string" and type(key) == "string" then
            records[key] = { Uid = key }
        elseif value == true and type(key) == "string" then
            records[key] = { Uid = key }
        end
    end
    return records
end

function HUB.EquippedUids(save)
    save = save or HUB.Save()
    local list = {}
    local set = {}
    local equipped = type(save) == "table" and save.EquippedAssets or nil
    if type(equipped) ~= "table" then
        return list, set
    end
    for key, value in pairs(equipped) do
        local uid = nil
        if type(value) == "string" then
            uid = value
        elseif type(value) == "table" then
            uid = value.Uid or value.uid
        elseif value == true and type(key) == "string" then
            uid = key
        end
        if type(uid) == "string" and not set[uid] then
            set[uid] = true
            table.insert(list, uid)
        end
    end
    return list, set
end

function HUB.TopBestPetUids(limit, save)
    save = save or HUB.Save()
    local cap = math.max(1, tonumber(limit) or HUB.Capacity())
    local inv = HUB.InventoryRecords()
    local rows = {}
    for uid, record in pairs(inv) do
        if type(record) == "table" and record.InFuse ~= true then
            table.insert(rows, { Uid = uid, Value = HUB.EggValue(record) })
        end
    end
    table.sort(rows, function(a, b)
        if a.Value ~= b.Value then
            return a.Value > b.Value
        end
        return a.Uid < b.Uid
    end)
    local set = {}
    for i = 1, math.min(cap, #rows) do
        set[rows[i].Uid] = true
    end
    return set
end

function HUB.ReadyToHatch(uid)
    local eggState = HUB.Modules.EggState
    if type(eggState) == "table" and type(eggState.IsReadyToHatch) == "function" then
        local ok, result = pcall(eggState.IsReadyToHatch, uid)
        if ok then
            return result == true
        end
    end
    return false
end

local capCache = nil
local capCacheAt = 0

function HUB.Capacity()
    local save = HUB.Save()
    local bases = HUB.Modules.Bases
    if type(bases) == "table" and type(bases.GetAssetEquipCapacity) == "function" then
        local ok, result = pcall(bases.GetAssetEquipCapacity, tonumber(save and save.BaseUpgradeLevel) or 0)
        if ok and tonumber(result) then
            return math.floor(tonumber(result))
        end
    end
    local now = os.clock()
    if capCache and now - capCacheAt < 25 then
        return capCache
    end
    local ok, result = HUB.Invoke("RF/PenRoster/AskWearLimit")
    if ok and tonumber(result) then
        capCache = math.floor(tonumber(result))
        capCacheAt = now
        return capCache
    end
    return capCache or 30
end

function HUB.PlacedCount()
    local count = 0
    for _, record in pairs(HUB.OwnerEggs()) do
        if type(record) == "table" and record.Placement ~= nil then
            count += 1
        end
    end
    return count
end

function HUB.EquippedCount()
    local list = HUB.EquippedUids()
    return #list
end

function HUB.FreePenSlots()
    local cap = HUB.Capacity()
    local placed = HUB.PlacedCount()
    local equipped = HUB.EquippedCount()
    local freeByCap = math.max(0, cap - placed - equipped)
    local freeByPen = math.max(0, 30 - placed)
    return math.min(freeByCap, freeByPen), cap, placed, equipped
end

-- Rift State & Shortfall -----------------------------------------------------

local riftCache = nil
local riftCacheAt = 0

function HUB.RiftState(force)
    local now = os.clock()
    if not force and riftCache and now - riftCacheAt < 5 then
        return riftCache
    end
    local ok, result = HUB.Invoke("RF/Rift/AskState")
    if ok and type(result) == "table" then
        riftCache = result
        riftCacheAt = now
        return result
    end
    return riftCache
end

function HUB.RiftRequirements(state)
    state = state or HUB.RiftState()
    local requirements = type(state) == "table" and state.Requirements or nil
    if type(requirements) ~= "table" then
        return {}
    end
    local result = {}
    for key, value in pairs(requirements) do
        if type(value) == "string" then
            table.insert(result, value)
        elseif type(value) == "number" and type(key) == "string" then
            for _ = 1, math.max(1, math.floor(value)) do
                table.insert(result, key)
            end
        elseif value == true and type(key) == "string" then
            table.insert(result, key)
        elseif type(value) == "table" then
            local cat = value.AssetCategory or value.Category or value.EggCategory
            local amt = math.max(1, math.floor(tonumber(value.Count or value.Amount or value.Quantity) or 1))
            if type(cat) == "string" then
                for _ = 1, amt do
                    table.insert(result, cat)
                end
            end
        end
    end
    return result
end

function HUB.RiftCategories()
    local result = {}
    for _, cat in ipairs(HUB.RiftRequirements()) do
        result[cat] = true
    end
    return result
end

-- Returns category -> missing count considering already-hatched tradable inventory
function HUB.RiftShortfall(includePlaced, includeBag)
    local state = HUB.RiftState()
    local counts = {}
    if type(state) ~= "table" or state.Unlocked == false then
        return counts
    end
    for _, cat in ipairs(HUB.RiftRequirements(state)) do
        counts[cat] = (counts[cat] or 0) + 1
    end
    if next(counts) == nil then
        return counts
    end

    local save = HUB.Save()
    local _, equipped = HUB.EquippedUids(save)
    for uid, record in pairs(HUB.InventoryRecords()) do
        if type(record) == "table" and record.InFuse ~= true and not HUB.IsFavorited(record) and not equipped[uid] then
            local cat = HUB.RecordCategory(record)
            if (counts[cat] or 0) > 0 then
                counts[cat] -= 1
            end
        end
    end

    if includePlaced or includeBag then
        for _, record in pairs(HUB.OwnerEggs()) do
            if type(record) == "table" then
                local isPlaced = record.Placement ~= nil
                if (isPlaced and includePlaced) or (not isPlaced and includeBag) then
                    local cat = HUB.RecordCategory(record)
                    if (counts[cat] or 0) > 0 then
                        counts[cat] -= 1
                    end
                end
            end
        end
    end

    for cat, n in pairs(counts) do
        if n <= 0 then
            counts[cat] = nil
        end
    end
    return counts
end

function HUB.IndexHas(category)
    local save = HUB.Save()
    local index = type(save) == "table" and save.Index or nil
    if type(index) ~= "table" then
        return false
    end
    if index[category] == true then
        return true
    end
    for key, value in pairs(index) do
        if key == category or value == category then
            return true
        end
        if type(value) == "table" and (value[category] == true or value.Id == category or value.AssetId == category) then
            return true
        end
    end
    return false
end

-- Real Guard Scanner (GuardAreas + fallback) ---------------------------------

local guardCache = {}
local guardCacheAt = 0

function HUB.GetGuards(force)
    local now = os.clock()
    if not force and now - guardCacheAt < 0.35 then
        return guardCache
    end
    guardCacheAt = now
    local list = {}
    local seen = {}

    local function addGuard(model, areaName)
        if not model or seen[model] then
            return
        end
        seen[model] = true
        local root = model:FindFirstChild("HumanoidRootPart")
            or model:FindFirstChild("Head")
            or (model:IsA("Model") and model.PrimaryPart)
            or model:FindFirstChildWhichIsA("BasePart")
        local pos = nil
        if root and root:IsA("BasePart") then
            pos = root.Position
        else
            local ok, pivot = pcall(function()
                return model:IsA("Model") and model:GetPivot().Position or model.Position
            end)
            if ok and typeof(pivot) == "Vector3" then
                pos = pivot
            end
        end
        if not pos then
            return
        end
        local state = tostring(model:GetAttribute("GuardState") or "Awake")
        local targetPlayer = model:GetAttribute("TargetPlayer")
        local wakeTarget = model:GetAttribute("WakeTargetPlayer")
        local vel = (root and root:IsA("BasePart") and root.AssemblyLinearVelocity) or Vector3.zero
        table.insert(list, {
            Model = model,
            Part = root,
            Position = pos,
            Velocity = vel,
            AreaId = tostring(areaName or model:GetAttribute("AreaId") or ""),
            State = state,
            TargetPlayer = targetPlayer,
            WakeTargetPlayer = wakeTarget,
        })
    end

    local world = workspace:FindFirstChild("World") or workspace:FindFirstChild("__OBJECTS")
    local areas = world and world:FindFirstChild("Areas")
    local guardAreas = areas and areas:FindFirstChild("GuardAreas")
    if guardAreas then
        for _, areaFolder in ipairs(guardAreas:GetChildren()) do
            local guard = areaFolder:FindFirstChild("Guard")
            if guard then
                addGuard(guard, areaFolder.Name)
            end
            for _, child in ipairs(areaFolder:GetChildren()) do
                if child ~= guard and (child:GetAttribute("GuardState") ~= nil or string.find(string.lower(child.Name), "guard", 1, true)) then
                    addGuard(child, areaFolder.Name)
                end
            end
        end
    end

    for _, child in ipairs(workspace:GetChildren()) do
        if not seen[child] then
            local name = string.lower(child.Name)
            if child:GetAttribute("GuardState") ~= nil or string.find(name, "guard", 1, true) or string.find(name, "security", 1, true) then
                local humanoid = child:FindFirstChildOfClass("Humanoid") or child:FindFirstChild("Humanoid", true)
                if humanoid then
                    addGuard(child, child:GetAttribute("AreaId"))
                end
            end
        end
    end

    guardCache = list
    return list
end

function HUB.NearGuard(position, radius, includeSleeping)
    radius = tonumber(radius) or 28
    local myId = tostring(localPlayer.UserId)
    for _, guard in ipairs(HUB.GetGuards()) do
        local dist = (guard.Position - position).Magnitude
        local predDist = math.huge
        if guard.State == "Chasing" and typeof(guard.Velocity) == "Vector3" then
            local flatVel = Vector3.new(guard.Velocity.X, 0, guard.Velocity.Z)
            if flatVel.Magnitude > 1 then
                predDist = ((guard.Position + flatVel * 0.45) - position).Magnitude
            end
        end
        if math.min(dist, predDist) <= radius then
            local targetingMe = tostring(guard.TargetPlayer) == myId or tostring(guard.WakeTargetPlayer) == myId
            if includeSleeping or guard.State ~= "Sleeping" or targetingMe then
                return true, guard
            end
        end
    end
    return false, nil
end

-- ============================================================================
-- FEATURE STATE TABLES & LOOP SCHEDULER
-- ============================================================================

HUB.Farm = HUB.Farm or {}
HUB.Farm.TreadmillStay = true
HUB.Farm.TreadmillRiding = false

HUB.Farm.Hatch = HUB.Farm.Hatch or {
    Batch = 4,
    Blacklist = {},
    NotifyMin = 0,
    WebhookNotify = false,
    MinRarity = 0,
    MinValue = 0,
    Priority = "Highest Value",
    Categories = {},
}
HUB.Farm.Place = HUB.Farm.Place or {
    RiftFirst = false,
    Rule = "Always",
    Order = "Highest Value",
    GridOrder = "Random",
    LastSteal = 0,
    Rarities = {},
    Categories = {},
    MinValue = 0,
}
HUB.Farm.Sell = HUB.Farm.Sell or {
    MaxRarity = 0,
    BelowValue = 0,
    KeepMutated = true,
    KeepFavorited = true,
    KeepReady = true,
    BlacklistNames = {},
    BlacklistCategories = {},
    Rule = "Rarity Only",
}
HUB.Farm.SellPets = HUB.Farm.SellPets or {
    Rule = "Rarity Only",
    MaxRarity = 0,
    BelowValue = 0,
    KeepMutated = true,
    KeepFavorited = true,
    KeepBest = true,
    BlacklistNames = {},
    BlacklistCategories = {},
}
HUB.Farm.Fuse = HUB.Farm.Fuse or {
    Priority = "Lowest Rarity First",
    DuplicatesOnly = false,
    KeepMutated = true,
    KeepBest = true,
    PetsToUse = "Lowest To Highest",
    MaxRarity = 0,
    Categories = {},
    EjectIncomplete = true,
    Busy = false,
}
HUB.Farm.Favorite = HUB.Farm.Favorite or {
    Mode = "All Rules",
    MinRarity = 0,
    MinValue = 0,
    RequireMutation = false,
    Names = {},
    Mutations = {},
    Species = {},
    Equipped = false,
    UnfavoriteEquipped = false,
    LastFavoriteEquipped = 0,
    LastUnfavoriteEquipped = 0,
}
HUB.Farm.Rift = HUB.Farm.Rift or {
    TradeIn = true,
    Refresh = false,
    Claim = true,
    PlaceRecipe = false,
    HatchRecipe = false,
    Priority = "Lowest Value",
    MaxRarity = 0,
    ProtectMutated = true,
}
HUB.Farm.Boss = HUB.Farm.Boss or {
    Items = { MutationConsumable = true },
    Keep = 0,
    FracturedUid = "",
    AutoFractured = false,
    LastFractured = 0,
    NextFracturedAt = 0,
    FracturedMinRarity = 0,
    FracturedMinValue = 0,
    FracturedPriority = "Highest Value",
    FracturedCategories = {},
    FracturedSkipMutated = false,
}
HUB.Farm.Scramble = HUB.Farm.Scramble or {
    Discover = true,
    Lost = false,
    Shop = false,
    Vault = false,
    MaxPrice = 1000,
    ShopItems = {
        limitedtimeexperimentpet = true,
        nibbles013 = true,
        mutationconsumable = true,
    },
    SampleGoal = 0,
    HuntDrones = false,
    CollectDrops = true,
    HuntPriority = "Nearest",
    DroneTypes = {},
    HuntTravel = "Tween",
    HuntSpeed = 400,
    SwapWeapons = false,
    DroneDistance = 16,
    MainHold = 0.3,
    ScramblerHold = 0.4,
    ScrambledMutation = false,
    ScrambledMinRarity = 0,
    ScrambledMinValue = 0,
    ScrambledPriority = "Highest Value",
    ScrambledCategories = {},
    ScrambledSkipMutated = true,
    AutoBuyScrambled = false,
    LastHunt = 0,
    NextScrambledAt = 0,
    Snapshot = nil,
    SnapshotAt = 0,
    Drones = {},
    Drops = {},
    LastDropCollect = 0,
}

HUB.LoopSpecs = HUB.LoopSpecs or {}
HUB.LoopState = HUB.LoopState or setmetatable({}, { __mode = "k" })

function HUB.ToggleLoop(handle, interval, step)
    if not handle then
        return
    end
    HUB.LoopSpecs[handle] = { Interval = interval, Step = step }
    local state = HUB.LoopState[handle]
    if not state then
        state = { Generation = 0, Running = false }
        HUB.LoopState[handle] = state
    end

    state.Generation += 1
    local generation = state.Generation

    if not HUB.Enabled(handle) then
        state.Running = false
        return
    end

    state.Running = true
    HUB.Spawn(function()
        while HUB.Alive and state.Generation == generation and HUB.Enabled(handle) do
            local ok, err = pcall(step)
            if not ok then
                HUB.Log("feature loop error:", err)
            end
            task.wait(interval)
        end
        if state.Generation == generation then
            state.Running = false
        end
    end)
end

-- ============================================================================
-- DROPDOWN / OPTION LIST HELPERS
-- ============================================================================

function HUB.RarityList()
    local labels = { "Any" }
    local map = { Any = 0 }
    local directory = HUB.Modules.Assets and HUB.Modules.Assets.Directory
    if type(directory) ~= "table" then
        return labels, map
    end
    local names = {}
    for category in pairs(directory) do
        local number = HUB.RarityNumber(category)
        if number > 0 and names[number] == nil then
            names[number] = HUB.RarityName(category)
        end
    end
    local numbers = {}
    for number in pairs(names) do
        table.insert(numbers, number)
    end
    table.sort(numbers)
    for _, number in ipairs(numbers) do
        local label = string.format("%d - %s", number, names[number])
        table.insert(labels, label)
        map[label] = number
    end
    return labels, map
end

function HUB.PickMaxRarityLabel(options, map, cap)
    local bestLabel, bestNum = nil, 0
    local lowestLabel, lowestNum = nil, math.huge
    for _, label in ipairs(options or {}) do
        local num = (map and map[label]) or 0
        if num > 0 then
            if num <= cap and num > bestNum then
                bestNum = num
                bestLabel = label
            end
            if num < lowestNum then
                lowestNum = num
                lowestLabel = label
            end
        end
    end
    return bestLabel or lowestLabel or (options and options[1]) or "Any"
end

function HUB.SpeciesList()
    local labels = {}
    local map = {}
    local directory = HUB.Modules.Assets and HUB.Modules.Assets.Directory
    if type(directory) ~= "table" then
        return labels, map
    end
    local rows = {}
    for category, asset in pairs(directory) do
        if type(asset) == "table" then
            local name = HUB.EggName(category)
            local label = string.format("%s [%s]", name, HUB.RarityName(category))
            table.insert(rows, { Label = label, Category = tostring(category), Name = name, Rarity = HUB.RarityNumber(category) })
        end
    end
    table.sort(rows, function(a, b)
        if a.Rarity ~= b.Rarity then
            return a.Rarity > b.Rarity
        end
        return a.Name < b.Name
    end)
    for _, row in ipairs(rows) do
        local label = row.Label
        if map[label] ~= nil then
            label = string.format("%s (%s)", label, row.Category)
        end
        table.insert(labels, label)
        map[label] = row.Category
    end
    return labels, map
end

function HUB.MutationOptions()
    local labels = {}
    local map = {}
    local module = HUB.Modules.Mutations
    if type(module) ~= "table" then
        return labels, map
    end

    local source = nil
    if type(module.All) == "function" then
        local ok, result = pcall(module.All)
        if ok then
            source = result
        end
    end
    source = source or module.Directory or module.List or module.Mutations

    if type(source) == "table" then
        for key, value in pairs(source) do
            local id, label = nil, nil
            if type(value) == "string" then
                id, label = value, value
            elseif type(value) == "table" then
                id = value.Id or value._id or value.Name or (type(key) == "string" and key) or nil
                label = value.DisplayName or value.Name or value.Id or id
            elseif value == true and type(key) == "string" then
                id, label = key, key
            end
            if type(id) == "string" and type(label) == "string" then
                table.insert(labels, label)
                map[label] = id
            end
        end
    end

    table.sort(labels)
    return labels, map
end

function HUB.AreaOptions()
    return {
        "Forest",
        "Desert",
        "Snow",
        "Lake",
        "Jungle",
        "Volcano",
        "Prehistoric",
        "Cosmic",
        "Abyss Ocean",
        "Cherry Blossom",
        "Light Dark",
        "Titan Temple",
    }
end

function HUB.PriorityOptions()
    return { "Highest Value", "Best Rarity", "Biggest Weight", "Best Mutation", "Lowest Value", "Closest" }
end

function HUB.FindPrompt(position, promptName, radius, matchUid)
    if typeof(position) ~= "Vector3" then
        return nil
    end
    radius = tonumber(radius) or 18
    local bestPrompt, bestPart, bestDist = nil, nil, radius

    for _, child in ipairs(workspace:GetChildren()) do
        if child.Name == "SmartPromptPart" and child:IsA("BasePart") then
            local prompt = child:FindFirstChild(promptName)
            if prompt and prompt:IsA("ProximityPrompt") then
                local dist = (child.Position - position).Magnitude
                if dist < bestDist then
                    bestDist = dist
                    bestPrompt = prompt
                    bestPart = child
                end
            end
        end
    end

    if bestPrompt and bestPart and type(matchUid) == "string" then
        local holder = workspace:FindFirstChild("AreaEggSlotsClient")
        if holder then
            local promptFlat = Vector3.new(bestPart.Position.X, 0, bestPart.Position.Z)
            local targetFlat = Vector3.new(position.X, 0, position.Z)
            local targetDist = (promptFlat - targetFlat).Magnitude
            for _, child in ipairs(holder:GetChildren()) do
                if child:IsA("Model") and child.Name ~= matchUid then
                    local ok, pivot = pcall(function()
                        return child:GetPivot().Position
                    end)
                    if ok and typeof(pivot) == "Vector3" then
                        local otherDist = (promptFlat - Vector3.new(pivot.X, 0, pivot.Z)).Magnitude
                        if otherDist + 1.5 < targetDist then
                            return nil, nil
                        end
                    end
                end
            end
        end
    end

    return bestPrompt, bestPart
end

function HUB.IsRagdolled()
    local module = HUB.Modules.Ragdoll
    local character = localPlayer and localPlayer.Character
    if type(module) == "table" and type(module.IsRagdolled) == "function" then
        local ok, result = pcall(module.IsRagdolled, character)
        if ok and result == true then
            return true
        end
    end
    if not (HUB.Char and HUB.Char.AntiRagdoll) then
        local untilTime = localPlayer and tonumber(localPlayer:GetAttribute("RagdollEndTime"))
        if untilTime and untilTime > workspace:GetServerTimeNow() then
            return true
        end
    end
    local humanoid = HUB.Humanoid()
    if humanoid then
        local state = humanoid:GetState()
        return state == Enum.HumanoidStateType.Physics
            or state == Enum.HumanoidStateType.Ragdoll
            or state == Enum.HumanoidStateType.FallingDown
    end
    return false
end

function HUB.WaitFor(predicate, timeout, interval)
    local deadline = os.clock() + (tonumber(timeout) or 5)
    while HUB.Alive and os.clock() < deadline do
        local ok, result = pcall(predicate)
        if ok and result then
            return true, result
        end
        task.wait(tonumber(interval) or 0.05)
    end
    return false
end

-- ============================================================================
-- MOVEMENT ARBITRATOR & PHYSICS FLIGHT
-- ============================================================================

HUB.Movement = HUB.Movement or {
    Owner = nil,
    Since = 0,
    Priorities = {
        antiguard = 100,
        steal = 80,
        scramble = 70,
        place = 60,
        mutation = 50,
        combat = 40,
        treadmill = 10,
    },
    Shields = {},
}

function HUB.MovementOwner()
    local m = HUB.Movement
    if m.Owner and os.clock() - m.Since > 35 then
        m.Owner = nil
    end
    return m.Owner
end

function HUB.ClaimMovement(owner)
    local m = HUB.Movement
    local current = HUB.MovementOwner()
    if current == nil or current == owner then
        m.Owner = owner
        m.Since = os.clock()
        if owner ~= "treadmill" and (HUB.Farm.TreadmillRiding or HUB.OnBelt()) then
            HUB.LeaveBelt()
        end
        return true
    end
    local myPrio = m.Priorities[owner] or 0
    local curPrio = m.Priorities[current] or 0
    if myPrio > curPrio then
        m.Owner = owner
        m.Since = os.clock()
        if owner ~= "treadmill" and (HUB.Farm.TreadmillRiding or HUB.OnBelt()) then
            HUB.LeaveBelt()
        end
        return true
    end
    return false
end

function HUB.ReleaseMovement(owner)
    local m = HUB.Movement
    if owner == nil or m.Owner == owner then
        m.Owner = nil
        m.Since = 0
        if HUB.FlightActive then
            HUB.EndFlight()
        end
    end
    HUB.SetShield(owner, false)
    HUB.ReleaseBelt(owner)
end

HUB.Movement.LastUgiScan = HUB.Movement.LastUgiScan or 0
HUB.Movement.BeltOwners = HUB.Movement.BeltOwners or {}
HUB.Movement.HeldBeltParts = HUB.Movement.HeldBeltParts or {}
HUB.Movement.GodEnabled = HUB.Movement.GodEnabled or false
HUB.Movement.GodPartOriginals = HUB.Movement.GodPartOriginals or setmetatable({}, { __mode = "k" })
HUB.Movement.ShieldMethod = HUB.Movement.ShieldMethod or "Hybrid (Both)"
HUB.Movement.SwapRecord = HUB.Movement.SwapRecord or nil
HUB.Movement.GodBreakJoints = HUB.Movement.GodBreakJoints

function HUB.Grounded()
    local hum = HUB.Humanoid()
    if not hum then
        return false
    end
    local okMat, mat = pcall(function()
        return hum.FloorMaterial
    end)
    if okMat and mat and mat ~= Enum.Material.Air then
        return true
    end
    local okState, st = pcall(function()
        return hum:GetState()
    end)
    if okState and (st == Enum.HumanoidStateType.Running or st == Enum.HumanoidStateType.RunningNoPhysics or st == Enum.HumanoidStateType.Landed) then
        return true
    end
    return false
end

local function getPlayerControls()
    local ok, ctrl = pcall(function()
        local ps = localPlayer and localPlayer:FindFirstChild("PlayerScripts")
        local pm = ps and ps:FindFirstChild("PlayerModule")
        return pm and require(pm):GetControls() or nil
    end)
    return ok and ctrl or nil
end

function HUB.UndoSwap()
    local rec = HUB.Movement.SwapRecord
    if not rec then
        return false
    end
    HUB.Movement.SwapRecord = nil
    if rec.Conns then
        for _, conn in ipairs(rec.Conns) do
            pcall(function()
                conn:Disconnect()
            end)
        end
    end
    local char = rec.Char
    local orig = rec.OrigHum
    local clone = rec.CloneHum
    if orig and char and char.Parent then
        pcall(function()
            if clone then
                orig.Health = math.max(orig.Health or 0, clone.Health or 0)
            end
            if orig.Parent ~= char then
                orig.Parent = char
            end
        end)
        if type(HUB.ApplyAntiDeath) == "function" then
            HUB.ApplyAntiDeath(orig)
        end
        local ctrl = getPlayerControls()
        if ctrl then
            pcall(function()
                ctrl.humanoid = orig
            end)
        end
        local cam = workspace.CurrentCamera
        if cam and clone and cam.CameraSubject == clone then
            pcall(function()
                cam.CameraSubject = orig
            end)
        end
    end
    if clone then
        pcall(function()
            clone:Destroy()
        end)
    end
    return true
end

local function applyHumanoidSwap()
    local char = localPlayer and localPlayer.Character
    local orig = char and char:FindFirstChildOfClass("Humanoid") or nil
    if not char or not orig or (tonumber(orig.Health) or 0) <= 0 then
        return false
    end
    local existing = HUB.Movement.SwapRecord
    if existing and existing.Char == char and existing.CloneHum == orig and existing.OrigHum then
        return true
    elseif existing then
        HUB.UndoSwap()
    end

    local okArch, prevArch = pcall(function()
        local a = orig.Archivable
        orig.Archivable = true
        return a
    end)
    local okClone, clone = pcall(function()
        return orig:Clone()
    end)
    if okArch then
        pcall(function()
            orig.Archivable = prevArch
        end)
    end
    if not okClone or not clone then
        return false
    end

    local conns = {}
    pcall(function()
        clone.Name = orig.Name
        clone.BreakJointsOnDeath = false
        clone:SetStateEnabled(Enum.HumanoidStateType.Dead, false)
        clone.Parent = char
    end)

    -- Mirror animations between cloned controller humanoid and original animator
    local origAnim = orig:FindFirstChildOfClass("Animator")
    local cloneAnim = clone:FindFirstChildOfClass("Animator")
    if cloneAnim and origAnim and type(cloneAnim.AnimationPlayed) ~= "nil" then
        local okAnimConn, c = pcall(function()
            return cloneAnim.AnimationPlayed:Connect(function(track)
                if track and track.Animation and origAnim then
                    pcall(function()
                        local t = origAnim:LoadAnimation(track.Animation)
                        if t then t:Play() end
                    end)
                end
            end)
        end)
        if okAnimConn and c then
            table.insert(conns, c)
        end
    end

    pcall(function()
        orig.Parent = nil
    end)
    local ctrl = getPlayerControls()
    if ctrl then
        pcall(function()
            ctrl.humanoid = clone
        end)
    end
    local cam = workspace.CurrentCamera
    if cam then
        pcall(function()
            cam.CameraSubject = clone
        end)
    end

    HUB.Movement.SwapRecord = {
        Char = char,
        OrigHum = orig,
        CloneHum = clone,
        Conns = conns,
    }
    if type(HUB.ApplyAntiDeath) == "function" then
        HUB.ApplyAntiDeath(clone)
    end
    return true
end

function HUB.DisableUgiMonitor(force)
    if type(getconnections) ~= "function" then
        return 0
    end
    local now = os.clock()
    if not force and (now - (HUB.Movement.LastUgiScan or 0)) < 1.5 then
        return 0
    end
    HUB.Movement.LastUgiScan = now

    local function isUgiConnection(fn)
        if type(debug) == "table" and type(debug.info) == "function" then
            local ok, src, name = pcall(debug.info, fn, "sn")
            if ok and (string.find(tostring(src or ""), "UGI", 1, true) or string.find(tostring(name or ""), "UGI", 1, true)) then
                return true
            end
        end
        local infoFn = type(getinfo) == "function" and getinfo
            or (type(debug) == "table" and type(debug.getinfo) == "function" and debug.getinfo)
            or nil
        if infoFn then
            local ok, info = pcall(infoFn, fn)
            if ok and type(info) == "table" then
                local src = tostring(info.source or info.short_src or "")
                local name = tostring(info.name or "")
                if string.find(src, "UGI", 1, true) or string.find(name, "UGI", 1, true) then
                    return true
                end
            end
        end
        return false
    end

    local signals = {}
    if RunService.Heartbeat then table.insert(signals, RunService.Heartbeat) end
    if RunService.PreSimulation then table.insert(signals, RunService.PreSimulation) end
    if RunService.PostSimulation then table.insert(signals, RunService.PostSimulation) end

    local disabled = 0
    for _, sig in ipairs(signals) do
        local ok, conns = pcall(getconnections, sig)
        if ok and type(conns) == "table" then
            for _, conn in ipairs(conns) do
                local fn = conn and conn.Function
                if type(fn) == "function" and isUgiConnection(fn) then
                    local dOk = pcall(function()
                        if type(conn.Disable) == "function" then
                            conn:Disable()
                        elseif type(conn.Disconnect) == "function" then
                            conn:Disconnect()
                        end
                    end)
                    if dOk then
                        disabled += 1
                    end
                end
            end
        end
    end
    return disabled
end

function HUB.SetShield(owner, active)
    if not owner then
        table.clear(HUB.Movement.Shields)
        HUB.UndoSwap()
        return
    end
    if active then
        HUB.Movement.Shields[owner] = true
    else
        HUB.Movement.Shields[owner] = nil
    end

    local shielded = next(HUB.Movement.Shields) ~= nil
    local method = HUB.Movement.ShieldMethod or "Hybrid (Both)"
    if shielded then
        if method == "Disable Monitor" or method == "Hybrid (Both)" then
            HUB.DisableUgiMonitor(false)
        end
        if method == "Humanoid Swap" or method == "Hybrid (Both)" then
            applyHumanoidSwap()
        end
    else
        HUB.UndoSwap()
    end
end

function HUB.IsShielded()
    return next(HUB.Movement.Shields) ~= nil
end

local function collectBeltParts()
    local parts = {}
    local seen = {}
    local function addNode(node)
        if not node then
            return
        end
        if node:IsA("BasePart") then
            if not seen[node] then
                seen[node] = true
                table.insert(parts, node)
            end
        elseif node.GetDescendants then
            for _, desc in ipairs(node:GetDescendants()) do
                if desc:IsA("BasePart") and not seen[desc] then
                    seen[desc] = true
                    table.insert(parts, desc)
                end
            end
        end
    end

    local belt = type(HUB.Belt) == "function" and HUB.Belt() or nil
    addNode(belt)
    local plot = type(HUB.OwnPlot) == "function" and HUB.OwnPlot() or nil
    if plot and plot.GetDescendants then
        for _, desc in ipairs(plot:GetDescendants()) do
            if desc:IsA("BasePart") and not seen[desc] then
                local lower = string.lower(desc.Name)
                if string.find(lower, "belt", 1, true) or string.find(lower, "treadmill", 1, true) then
                    seen[desc] = true
                    table.insert(parts, desc)
                end
            end
        end
    end
    return parts
end

function HUB.HoldBelt(owner)
    local key = owner or "default"
    HUB.Movement.BeltOwners[key] = true
    if HUB.Farm and (HUB.Farm.TreadmillRiding or HUB.OnBelt()) then
        HUB.LeaveBelt()
    end
    if #HUB.Movement.HeldBeltParts == 0 then
        for _, part in ipairs(collectBeltParts()) do
            local snap = {
                Part = part,
                CanTouch = part.CanTouch,
                CanCollide = part.CanCollide,
                CFrame = part.CFrame,
            }
            table.insert(HUB.Movement.HeldBeltParts, snap)
            pcall(function()
                part.CanTouch = false
                part.CanCollide = false
                part.CFrame = snap.CFrame - Vector3.new(0, 120, 0)
            end)
        end
    end
end

function HUB.ReleaseBelt(owner)
    if owner == nil then
        table.clear(HUB.Movement.BeltOwners)
    else
        HUB.Movement.BeltOwners[owner] = nil
    end
    if next(HUB.Movement.BeltOwners) ~= nil then
        return
    end
    for _, snap in ipairs(HUB.Movement.HeldBeltParts) do
        if snap.Part and snap.Part.Parent then
            pcall(function()
                snap.Part.CFrame = snap.CFrame
                snap.Part.CanTouch = snap.CanTouch
                snap.Part.CanCollide = snap.CanCollide
            end)
        end
    end
    table.clear(HUB.Movement.HeldBeltParts)
end

function HUB.GodMode(enable)
    local want = enable == true
    HUB.Movement.GodEnabled = want
    local hum = HUB.Humanoid()
    local char = localPlayer and localPlayer.Character
    local states = {
        Enum.HumanoidStateType.FallingDown,
        Enum.HumanoidStateType.Ragdoll,
        Enum.HumanoidStateType.Physics,
        Enum.HumanoidStateType.GettingUp,
        Enum.HumanoidStateType.Seated,
        Enum.HumanoidStateType.PlatformStanding,
    }
    if want then
        HUB.DisableUgiMonitor(false)
        if hum then
            if HUB.Movement.GodBreakJoints == nil then
                pcall(function()
                    HUB.Movement.GodBreakJoints = hum.BreakJointsOnDeath
                end)
            end
            pcall(function()
                hum.BreakJointsOnDeath = false
                for _, st in ipairs(states) do
                    hum:SetStateEnabled(st, false)
                end
            end)
        end
        if char then
            for _, part in ipairs(char:GetDescendants()) do
                if part:IsA("BasePart") then
                    if HUB.Movement.GodPartOriginals[part] == nil then
                        HUB.Movement.GodPartOriginals[part] = part.CanCollide
                    end
                    pcall(function()
                        part.CanCollide = false
                    end)
                end
            end
        end
    else
        for part, orig in pairs(HUB.Movement.GodPartOriginals) do
            if part and part.Parent then
                pcall(function()
                    part.CanCollide = orig
                end)
            end
        end
        table.clear(HUB.Movement.GodPartOriginals)
        local prevBreak = HUB.Movement.GodBreakJoints
        HUB.Movement.GodBreakJoints = nil
        if hum then
            local antiRagdoll = HUB.Char and HUB.Char.AntiRagdoll == true
            local antiDeath = HUB.Char and HUB.Char.AntiDeath == true
            pcall(function()
                if not antiRagdoll then
                    hum:SetStateEnabled(Enum.HumanoidStateType.FallingDown, true)
                    hum:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, true)
                    hum:SetStateEnabled(Enum.HumanoidStateType.Physics, true)
                end
                hum:SetStateEnabled(Enum.HumanoidStateType.GettingUp, true)
                hum:SetStateEnabled(Enum.HumanoidStateType.Seated, true)
                hum:SetStateEnabled(Enum.HumanoidStateType.PlatformStanding, true)
                if not antiDeath and prevBreak ~= nil then
                    hum.BreakJointsOnDeath = prevBreak
                end
            end)
        end
    end
end

function HUB.BeginFlight()
    HUB.FlightActive = true
    HUB.DisableUgiMonitor(true)
    HUB.GodMode(true)
    local hum = HUB.Humanoid()
    if hum then
        pcall(function()
            hum.PlatformStand = true
        end)
    end
    local root = HUB.Root()
    if root then
        pcall(function()
            root.AssemblyLinearVelocity = Vector3.zero
            root.AssemblyAngularVelocity = Vector3.zero
        end)
    end
end

function HUB.EndFlight()
    HUB.FlightActive = false
    local root = HUB.Root()
    if root then
        pcall(function()
            root.AssemblyLinearVelocity = Vector3.zero
            root.AssemblyAngularVelocity = Vector3.zero
        end)
    end
    HUB.GodMode(false)
    HUB.ReleaseBelt("fly")
    local hum = HUB.Humanoid()
    if hum then
        pcall(function()
            hum.PlatformStand = false
        end)
    end
end

HUB.AddCleanup(function()
    HUB.EndFlight()
    HUB.UndoSwap()
    HUB.ReleaseBelt(nil)
end)

local function flySegment(goal, speed, timeout, shouldStop, trackFn, arriveRadius)
    local root = HUB.Root()
    if not root or typeof(goal) ~= "Vector3" then
        return false, "no_root"
    end
    speed = math.clamp(tonumber(speed) or 260, 10, 1000)
    arriveRadius = tonumber(arriveRadius) or 2.2
    local stepSignal = RunService.PreSimulation or RunService.Heartbeat
    local deadline = os.clock() + (tonumber(timeout) or 20)
    local lastDist = (goal - root.Position).Magnitude
    local stuckTimer = 0

    while HUB.Alive and os.clock() < deadline do
        if HUB.AntiGuard and HUB.AntiGuard.Busy and HUB.Movement.Owner ~= "antiguard" then
            stepSignal:Wait()
            continue
        end
        if shouldStop then
            local stopReason = shouldStop()
            if stopReason then
                return false, type(stopReason) == "string" and stopReason or "stopped"
            end
        end

        local currentRoot = HUB.Root()
        if not currentRoot then
            return false, "respawned"
        end

        if trackFn then
            local ok, tracked = pcall(trackFn)
            if ok and typeof(tracked) == "Vector3" then
                goal = tracked
            end
        end

        local hum = HUB.Humanoid()
        if hum and not hum.PlatformStand then
            pcall(function()
                hum.PlatformStand = true
            end)
        end
        HUB.DisableUgiMonitor(false)

        local dt = math.clamp(stepSignal:Wait(), 0.004166666666666667, 0.05)
        if not currentRoot.Parent then
            return false, "respawned"
        end

        local delta = goal - currentRoot.Position
        local distance = delta.Magnitude
        if distance <= arriveRadius then
            pcall(function()
                currentRoot.AssemblyLinearVelocity = Vector3.zero
                currentRoot.AssemblyAngularVelocity = Vector3.zero
            end)
            return true, "arrived"
        end

        local dir = delta.Unit
        stuckTimer += dt
        if stuckTimer >= 0.4 then
            local progress = lastDist - distance
            if progress < -15 then
                -- Brief settle on sudden server pullback instead of fighting with extra teleports
                task.wait(0.06)
            elseif math.abs(progress) < speed * 0.1 then
                local nudge = math.min(distance, 4.5)
                pcall(function()
                    currentRoot.CFrame = CFrame.new(currentRoot.Position + dir * nudge) * currentRoot.CFrame.Rotation
                end)
            end
            lastDist = distance
            stuckTimer = 0
        end

        -- Pure physics velocity driven during PreSimulation with gravity compensation (no per-frame CFrame fighting)
        local moveSpeed = math.min(speed, distance / math.max(dt * 1.5, 0.025))
        local vel = dir * moveSpeed + Vector3.new(0, workspace.Gravity * dt * 0.5, 0)
        pcall(function()
            currentRoot.AssemblyLinearVelocity = vel
            currentRoot.AssemblyAngularVelocity = Vector3.zero
        end)
    end
    return false, "timeout"
end

function HUB.FlyTo(target, speed, timeout, shouldStop, options)
    if typeof(target) ~= "Vector3" then
        return false, "invalid"
    end
    local root = HUB.Root()
    if not root then
        return false, "no_root"
    end
    options = type(options) == "table" and options or {}

    local startedFlight = not HUB.FlightActive
    local holdKey = (not options.AllowBelt and startedFlight) and "fly" or nil
    if holdKey then
        HUB.HoldBelt(holdKey)
    end
    if startedFlight then
        HUB.BeginFlight()
    end

    local okRun, resOk, resReason = pcall(function()
        local arcHeight = tonumber(options.ArcHeight) or 0
        if not options.SkipLineCheck and not options.Track and arcHeight <= 0 then
            local splitX = HUB.SeparationX()
            if (root.Position.X < splitX) ~= (target.X < splitX) then
                local gate = HUB.StealHome()
                if gate and (gate - root.Position).Magnitude > 10 and (gate - target).Magnitude > 10 then
                    local okGate, reasonGate = flySegment(gate + Vector3.new(0, 3, 0), speed, timeout, shouldStop, nil, options.ArriveRadius)
                    if not okGate then
                        return false, reasonGate
                    end
                    root = HUB.Root()
                    if not root then
                        return false, "no_root"
                    end
                end
            end
        end

        if arcHeight > 0 and (target - root.Position).Magnitude > 24 then
            local startPos = root.Position
            local cruiseY = math.max(startPos.Y, target.Y) + arcHeight
            local climbPos = Vector3.new(
                startPos.X + (target.X - startPos.X) * 0.25,
                startPos.Y + (cruiseY - startPos.Y) * 0.70,
                startPos.Z + (target.Z - startPos.Z) * 0.25
            )
            local over = Vector3.new(target.X, cruiseY, target.Z)
            local okClimb, reasonClimb = flySegment(climbPos, speed, timeout, shouldStop, nil, 4)
            if not okClimb then
                return false, reasonClimb
            end
            local okCruise, reasonCruise = flySegment(over, speed, timeout, shouldStop, nil, 4)
            if not okCruise then
                return false, reasonCruise
            end
        end

        return flySegment(target, speed, timeout, shouldStop, options.Track, options.ArriveRadius)
    end)

    if startedFlight and not options.KeepFlight then
        HUB.EndFlight()
    end
    if holdKey and not options.KeepFlight then
        HUB.ReleaseBelt(holdKey)
    end
    if not okRun then
        return false, "error"
    end
    return resOk, resReason
end

-- Carrying state & weld inspection --------------------------------------------

HUB.Carry = HUB.Carry or { Carrying = false, Uid = nil, AreaId = nil, GuardDisabled = false }

function HUB.CarryingUid()
    if HUB.Carry.Carrying and type(HUB.Carry.Uid) == "string" then
        return HUB.Carry.Uid
    end
    local character = localPlayer and localPlayer.Character
    local tool = character and character:FindFirstChildWhichIsA("Tool")
    if tool then
        local uid = tool:GetAttribute("UID") or tool:GetAttribute("Uid") or tool:GetAttribute("EggUid")
        if type(uid) == "string" then
            return uid
        end
    end
    return nil
end

function HUB.IsEggCarriedByOther(uid)
    if type(uid) ~= "string" or uid == "" then
        return false
    end
    local holder = workspace:FindFirstChild("AreaEggSlotsClient")
    local node = workspace:FindFirstChild(uid) or (holder and holder:FindFirstChild(uid))
    if not node then
        return false
    end
    local myChar = localPlayer and localPlayer.Character
    local function belongsToOtherPlayer(part)
        local cur = part
        while cur and cur ~= workspace do
            local plr = Players:GetPlayerFromCharacter(cur)
            if plr then
                return cur ~= myChar and plr ~= localPlayer
            end
            cur = cur.Parent
        end
        return false
    end
    local items = node:GetDescendants()
    table.insert(items, node)
    for _, inst in ipairs(items) do
        if inst:IsA("JointInstance") or inst:IsA("WeldConstraint") or inst:IsA("RigidConstraint") then
            if (inst.Part0 and belongsToOtherPlayer(inst.Part0)) or (inst.Part1 and belongsToOtherPlayer(inst.Part1)) then
                return true
            end
        end
    end
    return false
end

HUB.StealQueue = HUB.StealQueue or {
    Priority = {},
    Skipped = {},
    NextSeq = 0,
    ForcedUid = nil,
    LastWallSealed = nil,
}

function HUB.PrioritizeSteal(uid, once)
    if type(uid) ~= "string" or uid == "" then
        return false
    end
    local q = HUB.StealQueue
    q.Skipped[uid] = nil
    if HUB.Farm and HUB.Farm.Steal and HUB.Farm.Steal.Blacklist then
        HUB.Farm.Steal.Blacklist[uid] = nil
    end
    q.NextSeq += 1
    q.Priority[uid] = { Seq = q.NextSeq, Once = once == true }
    if type(HUB.RefreshStealPanel) == "function" then
        pcall(HUB.RefreshStealPanel)
    end
    return true
end

function HUB.CancelSteal(uid, toggleUnskip)
    if type(uid) ~= "string" or uid == "" then
        return false
    end
    local q = HUB.StealQueue
    q.Priority[uid] = nil
    if q.ForcedUid == uid then
        q.ForcedUid = nil
    end
    if toggleUnskip and q.Skipped[uid] then
        q.Skipped[uid] = nil
    else
        q.Skipped[uid] = true
    end
    if HUB.CarryingUid() == uid then
        HUB.DropCarriedEgg()
    end
    if type(HUB.RefreshStealPanel) == "function" then
        pcall(HUB.RefreshStealPanel)
    end
    return true
end

function HUB.StealNow(uid)
    if type(uid) ~= "string" or uid == "" then
        return false
    end
    local q = HUB.StealQueue
    q.ForcedUid = uid
    HUB.PrioritizeSteal(uid, true)
    HUB.Spawn(HUB.StealPass, true)
    return true
end

function HUB.ClearStealQueue()
    local q = HUB.StealQueue
    table.clear(q.Priority)
    table.clear(q.Skipped)
    q.ForcedUid = nil
    if HUB.Farm and HUB.Farm.Steal and HUB.Farm.Steal.Blacklist then
        table.clear(HUB.Farm.Steal.Blacklist)
    end
    if type(HUB.RefreshStealPanel) == "function" then
        pcall(HUB.RefreshStealPanel)
    end
end

function HUB.DropCarriedEgg()
    local eggState = HUB.Modules.EggState
    if type(eggState) == "table" and type(eggState.DropFieldEgg) == "function" then
        pcall(eggState.DropFieldEgg, "PlayerRequest")
    end
end

function HUB.DropAtSafeZone()
    if HUB.FlightActive then
        HUB.EndFlight()
    end
    task.wait(0.2)
    if HUB.CarryingUid() then
        HUB.DropCarriedEgg()
    end
end

function HUB.FlyHomeAndDrop(speed, highArc, shouldStop)
    local carried = HUB.CarryingUid()
    if not carried then
        return true
    end
    HUB.HoldBelt("steal")
    local home = HUB.StealHome()
    if home and HUB.DistanceTo(home) > 8 then
        local arc = highArc and 34 or 0
        HUB.FlyTo(home + Vector3.new(0, 3, 0), speed or 260, 28, function()
            if HUB.CarryingUid() == nil then
                return "dropped"
            end
            return shouldStop and shouldStop() or false
        end, { ArcHeight = arc, SkipLineCheck = arc > 0, KeepFlight = true })
    end
    HUB.DropAtSafeZone()
    HUB.ReleaseBelt("steal")
    return HUB.WaitFor(function()
        return HUB.CarryingUid() == nil
    end, 2)
end

do
    local eggState = HUB.Modules.EggState
    local signal = type(eggState) == "table" and eggState.CarryChanged or nil
    if signal and type(signal.Connect) == "function" then
        pcall(function()
            local conn = signal:Connect(function(info)
                local carrying = type(info) == "table" and info.IsCarrying == true
                HUB.Carry.Carrying = carrying
                HUB.Carry.Uid = carrying and info.Uid or nil
                HUB.Carry.AreaId = carrying and info.AreaId or nil
                HUB.Carry.GuardDisabled = carrying and info.GuardDisabled == true or false
                if carrying and HUB.AntiGuard and type(HUB.AntiGuard.OnCarry) == "function" then
                    pcall(HUB.AntiGuard.OnCarry, info)
                end
            end)
            if conn then
                table.insert(HUB.Connections, conn)
            end
        end)
    end
end

-- ============================================================================
-- DISCORD WEBHOOK TRANSPORT (Rich Embeds, Thumbnail API, 429 Retry)
-- ============================================================================

HUB.Webhook = HUB.Webhook or {
    Url = "",
    Queue = {},
    Sending = false,
    Egg = false,
    Hatch = false,
    Rift = false,
    Fuse = false,
    MinRarity = 0,
    PingEveryone = false,
    LastError = "",
    Icons = {},
    Avatar = nil,
    Pngs = {},
    Logo = "",
}

do
    for _, path in ipairs({ "ApexEggHub/SAE_Webhook.txt", "ChilliLibrary/SAE_Webhook.txt" }) do
        local ok, data = pcall(function()
            return readfile(path)
        end)
        if ok and type(data) == "string" and data ~= "" then
            HUB.Webhook.Url = (data:gsub("%s+", ""))
            break
        end
    end
end

function HUB.HttpRequest(options)
    local requestFn = nil
    if typeof(syn) == "table" and type(syn.request) == "function" then
        requestFn = syn.request
    elseif typeof(http) == "table" and type(http.request) == "function" then
        requestFn = http.request
    elseif type(http_request) == "function" then
        requestFn = http_request
    elseif type(request) == "function" then
        requestFn = request
    end
    if not requestFn then
        return false, "No executor HTTP request function found"
    end
    local ok, result = pcall(requestFn, options)
    if not ok then
        return false, tostring(result)
    end
    return true, result
end

function HUB.ValidWebhookUrl(url)
    if type(url) ~= "string" then
        return false
    end
    local clean = url:gsub("%s+", "")
    for _, host in ipairs({ "discord%.com", "discordapp%.com", "ptb%.discord%.com", "canary%.discord%.com" }) do
        if string.match(clean, "^https://" .. host .. "/api/webhooks/%d+/[%w%-_]+$") then
            return true
        end
    end
    return string.match(clean, "^https?://[%w%.%-]+/api/webhooks/%d+/[%w%-_]+") ~= nil
end

function HUB.SaveWebhook(url)
    HUB.Webhook.Url = tostring(url or ""):gsub("%s+", "")
    if type(makefolder) == "function" then
        pcall(makefolder, "ApexEggHub")
    end
    if type(writefile) == "function" then
        pcall(writefile, "ApexEggHub/SAE_Webhook.txt", HUB.Webhook.Url)
    end
end

local function fetchThumbnailJson(url)
    local ok, res = HUB.HttpRequest({ Url = url, Method = "GET" })
    if not ok or type(res) ~= "table" or tonumber(res.StatusCode) ~= 200 then
        return nil
    end
    local decOk, decoded = pcall(HttpService.JSONDecode, HttpService, tostring(res.Body or res.body or ""))
    if not decOk or type(decoded) ~= "table" then
        return nil
    end
    local entry = type(decoded.data) == "table" and decoded.data[1] or nil
    if type(entry) == "table" and entry.state == "Completed" and type(entry.imageUrl) == "string" and entry.imageUrl ~= "" then
        return entry.imageUrl
    end
    return nil
end

function HUB.WebhookAvatar()
    if HUB.Webhook.Avatar == nil then
        HUB.Webhook.Avatar = fetchThumbnailJson(
            "https://thumbnails.roblox.com/v1/users/avatar-headshot?userIds=" .. localPlayer.UserId .. "&size=150x150&format=Png&isCircular=false"
        ) or false
    end
    return HUB.Webhook.Avatar or nil
end

function HUB.WebhookAssetIcon(assetId)
    if not assetId then
        return nil
    end
    if HUB.Webhook.Icons[assetId] == nil then
        HUB.Webhook.Icons[assetId] = fetchThumbnailJson(
            "https://thumbnails.roblox.com/v1/assets?assetIds=" .. tostring(assetId) .. "&returnPolicy=PlaceHolder&size=420x420&format=Png&isCircular=false"
        ) or false
    end
    return HUB.Webhook.Icons[assetId] or nil
end

function HUB.WebhookEnqueue(payload)
    local hook = HUB.Webhook
    if not HUB.ValidWebhookUrl(hook.Url) then
        return false
    end
    if hook.PingEveryone then
        payload.content = payload.content and ("@everyone\n" .. payload.content) or "@everyone"
    end
    table.insert(hook.Queue, { Payload = payload, Tries = 0 })
    if hook.Sending then
        return true
    end
    hook.Sending = true
    HUB.Spawn(function()
        while HUB.Alive and #hook.Queue > 0 do
            local item = table.remove(hook.Queue, 1)
            local ok, res = HUB.HttpRequest({
                Url = hook.Url,
                Method = "POST",
                Headers = { ["Content-Type"] = "application/json" },
                Body = HttpService:JSONEncode(item.Payload),
            })
            local code = ok and type(res) == "table" and tonumber(res.StatusCode) or nil
            if code == 429 and item.Tries < 3 then
                item.Tries += 1
                table.insert(hook.Queue, 1, item)
                task.wait(3)
            elseif not ok or (code and code >= 400) then
                hook.LastError = ok and ("HTTP " .. tostring(code)) or tostring(res)
                HUB.Log("webhook failed:", hook.LastError)
            end
            task.wait(1.1)
        end
        hook.Sending = false
    end)
    return true
end

function HUB.WebhookSend(content)
    if type(content) ~= "string" or content == "" then
        return false
    end
    return HUB.WebhookEnqueue({
        username = "Apex Hub - Steal An Egg",
        avatar_url = HUB.Webhook.Logo ~= "" and HUB.Webhook.Logo or nil,
        content = content,
    })
end

function HUB.WebhookEmbedEgg(title, category, scale, mutations, areaId, useEggIcon)
    local info = HUB.AssetInfo(category)
    local scaleNum = tonumber(scale) or 1
    local muts = type(mutations) == "table" and mutations or {}
    local income = info.EarningRate * HUB.ScaleFactor(scaleNum) * HUB.EarningsMultiplier(muts)
    local weight = HUB.EggWeight(info.Category, scaleNum)
    local mutText = HUB.MutationText(muts)
    local dot = "  \194\183  "
    local isSecret = string.upper(info.RarityName) == "SECRET"
    local colorInt = isSecret and 13686498 or (
        math.floor(info.Color.R * 255 + 0.5) * 65536
        + math.floor(info.Color.G * 255 + 0.5) * 256
        + math.floor(info.Color.B * 255 + 0.5)
    )
    local sizeLine = string.format("x%.2f", scaleNum)
    if weight > 0 then
        sizeLine ..= dot .. HUB.FormatWeight(weight)
    end
    local lines = {
        "**" .. info.Name .. "**" .. dot .. info.RarityName,
        "**Value:** " .. HUB.FormatRate(income),
        "**Size:** " .. sizeLine,
        "**Mutation:** " .. (mutText ~= "" and mutText or "None"),
        "**Area:** " .. HUB.AreaDisplayName(areaId),
    }

    local embed = {
        author = { name = localPlayer.DisplayName .. " (@" .. localPlayer.Name .. ")", icon_url = HUB.WebhookAvatar() },
        title = title,
        description = table.concat(lines, "\n"),
        color = colorInt,
        footer = { text = "Apex Hub v" .. HUB.Version .. dot .. "Steal An Egg", icon_url = HUB.Webhook.Logo ~= "" and HUB.Webhook.Logo or nil },
        timestamp = DateTime.now():ToIsoDate(),
    }

    local rawIcon = useEggIcon and info.EggIcon or info.Icon
    local assetId = tonumber(string.match(tostring(rawIcon or ""), "(%d+)"))
    if assetId then
        local thumb = HUB.WebhookAssetIcon(assetId)
        if thumb then
            embed.thumbnail = { url = thumb }
        end
    end

    return HUB.WebhookEnqueue({
        username = "Apex Hub - Steal An Egg",
        avatar_url = HUB.Webhook.Logo ~= "" and HUB.Webhook.Logo or nil,
        embeds = { embed },
    })
end

-- ============================================================================
-- TABS (Original structure preserved)
-- ============================================================================

do
    HUB.UI.Tabs.Farm = window:CreateTab({ Name = "Farm", SectionsExpanded = true })
    HUB.UI.Tabs.Player = window:CreateTab({ Name = "Player", SectionsExpanded = true })
    HUB.UI.Tabs.Predictor = window:CreateTab({ Name = "Predictor", SectionsExpanded = true })
    HUB.UI.Tabs.Progress = window:CreateTab({ Name = "Progress", SectionsExpanded = true })
    HUB.UI.Tabs.Server = window:CreateTab({ Name = "Server", SectionsExpanded = true })
    HUB.UI.Tabs.Misc = window:CreateTab({ Name = "Misc", SectionsExpanded = true })
    HUB.UI.Tabs.Discord = window:CreateTab({ Name = "Discord", Side = "Right", SectionsExpanded = true })
end

-- Create Dr Scramble Event first inside Farm to preserve exact section order
do
    local section = HUB.UI.Tabs.Farm:CreateSection({ Name = "Dr Scramble Event", Expanded = false })
    HUB.UI.Sections.Scramble = section
end

-- ============================================================================
-- FARM: AUTO STEAL & ANTI GUARD V1
-- ============================================================================

HUB.AntiGuard = HUB.AntiGuard or {
    Enabled = false,
    PanelShown = false,
    Busy = false,
    BusySince = 0,
    HitArms = 0,
    HitArmedAt = 0,
    Radius = 28,
    Gui = nil,
    Render = nil,
}

do
    local tab = HUB.UI.Tabs.Farm
    local section = tab:CreateSection({ Name = "Auto Steal", Expanded = true })
    HUB.UI.Sections.AutoSteal = section

    local rarityOptions, rarityMap = HUB.RarityList()
    local steal = {
        Areas = {},
        MinRarity = 0,
        MinValue = 0,
        OnlyMutated = false,
        Priority = "Highest Value",
        Blacklist = {},
        MissingRift = false,
        MissingIndex = false,
        DynamicSwap = true,
        HighArcReturn = true,
        TargetCategories = {},
        TweenSpeed = 400,
        AntiGuard = false,
        Active = false,
        LastFinishedAt = 0,
        CarryTarget = nil,
    }
    HUB.Farm.Steal = steal

    HUB.UI.Text(section, {
        Name = "Steal Status",
        Text = "Idle",
    })

    local stealToggle
    stealToggle = HUB.UI.Toggle(section, {
        Name = "Auto Steal",
        Note = "Fly to field eggs, bypass guards, carry them home and drop them",
        Default = false,
        Callback = function()
            if stealToggle then
                HUB.ToggleLoop(stealToggle, 0.35, HUB.StealPass)
            end
        end,
    })

    HUB.UI.Multi(section, {
        Name = "Target Areas",
        Note = "Leave everything selected to steal from every area",
        Options = HUB.AreaOptions(),
        Default = HUB.AreaOptions(),
        Callback = function(value)
            steal.Areas = HUB.NormalizeMulti(value)
        end,
    })

    local speciesOptions, speciesMap = HUB.SpeciesList()
    HUB.UI.Multi(section, {
        Name = "Target Specific Eggs",
        Note = "Leave empty to steal every species",
        Options = speciesOptions,
        Default = {},
        Callback = function(value)
            local selected = HUB.NormalizeMulti(value)
            local categories = {}
            for label in pairs(selected) do
                local category = speciesMap[label]
                if category then
                    categories[category] = true
                end
            end
            steal.TargetCategories = categories
        end,
    })

    HUB.UI.Dropdown(section, {
        Name = "Min Rarity",
        Note = "Steal eggs of this rarity and every rarity above it",
        Options = rarityOptions,
        Default = rarityOptions[1],
        Callback = function(value)
            steal.MinRarity = rarityMap[HUB.DropdownValue(value, "Any")] or 0
        end,
    })

    HUB.ValueInput(section, {
        Name = "Min Steal Value",
        Note = "Skip eggs worth less than this. Type 250k, 50m or 1.5b",
        Default = "0",
        Callback = function(value)
            steal.MinValue = value
        end,
    })

    HUB.UI.Toggle(section, {
        Name = "Steal Only Mutated",
        Note = "Ignore unmutated field eggs",
        Default = false,
        Callback = function(value)
            steal.OnlyMutated = value == true
        end,
    })

    HUB.UI.Dropdown(section, {
        Name = "Steal Priority",
        Options = HUB.PriorityOptions(),
        Default = "Highest Value",
        Callback = function(value)
            steal.Priority = HUB.DropdownValue(value, "Highest Value")
        end,
    })

    HUB.UI.Slider(section, {
        Name = "Tween Speed",
        Note = "Flight speed used while stealing",
        Min = 100,
        Max = 1000,
        Default = 400,
        Increment = 10,
        Unit = "studs/s",
        Callback = function(value)
            steal.TweenSpeed = math.clamp(tonumber(value) or 400, 100, 1000)
        end,
    })

    local antiGuardToggle
    antiGuardToggle = HUB.UI.Toggle(section, {
        Name = "Anti Guard V1",
        Note = "Skip eggs near awake guards and perform guard-slip evasion on pickup",
        Default = false,
        Callback = function(value)
            local enabled = value == true
            steal.AntiGuard = enabled
            HUB.AntiGuard.Enabled = enabled
            if HUB.AntiGuard.SetPanelVisible then
                HUB.AntiGuard.SetPanelVisible(enabled)
            end
        end,
    })

    HUB.UI.Slider(section, {
        Name = "Anti Guard Radius",
        Min = 10,
        Max = 60,
        Default = 28,
        Increment = 2,
        Unit = "studs",
        SubOf = antiGuardToggle,
        Callback = function(value)
            HUB.AntiGuard.Radius = math.clamp(tonumber(value) or 28, 10, 60)
        end,
    })

    HUB.UI.Toggle(section, {
        Name = "Steal Missing Rift Eggs",
        Note = "Prioritise eggs that satisfy the remaining rift shortfall",
        Default = false,
        Callback = function(value)
            steal.MissingRift = value == true
        end,
    })

    HUB.UI.Toggle(section, {
        Name = "Steal Missing Index Eggs",
        Note = "Prioritise egg species that are still missing from your codex",
        Default = false,
        Callback = function(value)
            steal.MissingIndex = value == true
        end,
    })

    HUB.UI.Toggle(section, {
        Name = "Dynamic Target Swap",
        Note = "Switch mid-run if a strictly higher-value egg becomes free",
        Default = true,
        Callback = function(value)
            steal.DynamicSwap = value == true
        end,
    })

    HUB.UI.Toggle(section, {
        Name = "Smart High-Arc Return",
        Note = "Fly above ground obstacles & guards when bringing an egg home",
        Default = true,
        Callback = function(value)
            steal.HighArcReturn = value == true
        end,
    })

    HUB.UI.Button(section, {
        Name = "Steal Now",
        ButtonText = "Steal",
        ConfirmText = "Started",
        Callback = function()
            HUB.Spawn(HUB.StealPass, true)
        end,
    })

    HUB.UI.Toggle(section, {
        Name = "Steal Panel",
        Note = "Floating VIP browser for live field eggs with Steal, #1 Priority and Skip controls",
        Default = false,
        Callback = function(value)
            if type(HUB.SetStealPanelVisible) == "function" then
                HUB.SetStealPanelVisible(value == true)
            end
        end,
    })

    HUB.UI.Button(section, {
        Name = "Clear Steal Queue",
        ButtonText = "Clear",
        ConfirmText = "Cleared",
        Callback = function()
            HUB.ClearStealQueue()
            HUB.SetStatus(HUB.UI.Handles["Steal Status"], "Cleared steal priority queue & skip list")
        end,
    })
end

-- VIP Floating Steal Target Panel --------------------------------------------

do
    local sp = {
        Gui = nil,
        Frame = nil,
        Scroll = nil,
        CountLbl = nil,
        EmptyLbl = nil,
        Rows = {},
        AccentBar = nil,
        Border = nil,
        Header = nil,
        TitleLbl = nil,
        Visible = false,
        NextRefresh = 0,
    }
    HUB.StealPanel = sp

    local function spTheme()
        return HUB.Themes[HUB.ThemeName] or HUB.Themes["Abyss Cyan"]
    end

    function HUB.EnsureStealPanel()
        if sp.Gui and sp.Gui.Parent then
            return sp.Gui
        end
        local theme = spTheme()
        local gui = Instance.new("ScreenGui")
        gui.Name = HUB.RandomName()
        gui.ResetOnSpawn = false
        gui.IgnoreGuiInset = true
        gui.DisplayOrder = 46
        gui.Enabled = false
        gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

        local card = Instance.new("Frame", gui)
        card.Name = "StealPanelCard"
        card.AnchorPoint = Vector2.new(1, 0.5)
        card.Position = UDim2.new(1, -18, 0.52, 0)
        card.Size = UDim2.fromOffset(308, 286)
        card.BackgroundColor3 = theme.Bg
        card.BackgroundTransparency = 0.06
        card.BorderSizePixel = 0
        card.Active = true
        card.ClipsDescendants = true
        Instance.new("UICorner", card).CornerRadius = UDim.new(0, 14)

        local border = Instance.new("UIStroke", card)
        border.Thickness = 1.2
        border.Color = theme.Stroke
        sp.Border = border

        local accentBar = Instance.new("Frame", card)
        accentBar.Size = UDim2.new(1, 0, 0, 3)
        accentBar.BackgroundColor3 = Color3.new(1, 1, 1)
        accentBar.BorderSizePixel = 0
        local grad = Instance.new("UIGradient", accentBar)
        grad.Color = ColorSequence.new(theme.Accent, theme.Accent2)
        sp.AccentBar = grad

        local header = Instance.new("Frame", card)
        header.Position = UDim2.fromOffset(0, 3)
        header.Size = UDim2.new(1, 0, 0, 36)
        header.BackgroundColor3 = theme.Surface
        header.BackgroundTransparency = 0.2
        header.BorderSizePixel = 0
        sp.Header = header

        local title = Instance.new("TextLabel", header)
        title.BackgroundTransparency = 1
        title.Position = UDim2.fromOffset(12, 0)
        title.Size = UDim2.new(1, -138, 1, 0)
        title.Font = Enum.Font.GothamBlack
        title.TextSize = 12
        title.TextXAlignment = Enum.TextXAlignment.Left
        title.TextColor3 = theme.Text
        title.Text = "STEAL TARGETS"
        sp.TitleLbl = title

        local countLbl = Instance.new("TextLabel", header)
        countLbl.AnchorPoint = Vector2.new(1, 0.5)
        countLbl.Position = UDim2.new(1, -78, 0.5, 0)
        countLbl.Size = UDim2.fromOffset(48, 20)
        countLbl.BackgroundColor3 = theme.Bg
        countLbl.BorderSizePixel = 0
        countLbl.Font = Enum.Font.GothamBold
        countLbl.TextSize = 10
        countLbl.TextColor3 = theme.Accent
        countLbl.Text = "0 LIVE"
        Instance.new("UICorner", countLbl).CornerRadius = UDim.new(0, 6)
        sp.CountLbl = countLbl

        local clrBtn = Instance.new("TextButton", header)
        clrBtn.AnchorPoint = Vector2.new(1, 0.5)
        clrBtn.Position = UDim2.new(1, -34, 0.5, 0)
        clrBtn.Size = UDim2.fromOffset(40, 22)
        clrBtn.BackgroundColor3 = theme.Bg
        clrBtn.BorderSizePixel = 0
        clrBtn.Font = Enum.Font.GothamBold
        clrBtn.TextSize = 10
        clrBtn.TextColor3 = theme.SubText
        clrBtn.Text = "Reset"
        clrBtn.AutoButtonColor = false
        Instance.new("UICorner", clrBtn).CornerRadius = UDim.new(0, 6)
        HUB.Connect(clrBtn.MouseButton1Click, function()
            HUB.ClearStealQueue()
        end)

        local closeBtn = Instance.new("TextButton", header)
        closeBtn.AnchorPoint = Vector2.new(1, 0.5)
        closeBtn.Position = UDim2.new(1, -8, 0.5, 0)
        closeBtn.Size = UDim2.fromOffset(22, 22)
        closeBtn.BackgroundColor3 = theme.Bg
        closeBtn.BorderSizePixel = 0
        closeBtn.Font = Enum.Font.GothamBold
        closeBtn.TextSize = 11
        closeBtn.TextColor3 = theme.SubText
        closeBtn.Text = "X"
        closeBtn.AutoButtonColor = false
        Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(0, 6)
        HUB.Connect(closeBtn.MouseButton1Click, function()
            HUB.SetStealPanelVisible(false)
            if HUB.UI.Handles["Steal Panel"] then
                HUB.Write(HUB.UI.Handles["Steal Panel"], false, false)
            end
        end)

        -- Draggable header
        local dragging, dragStart, startPos = false, nil, nil
        HUB.Connect(header.InputBegan, function(inp)
            if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
                dragging = true
                dragStart = Vector2.new(inp.Position.X, inp.Position.Y)
                startPos = card.Position
            end
        end)
        HUB.Connect(UserInputService.InputChanged, function(inp)
            if dragging and (inp.UserInputType == Enum.UserInputType.MouseMovement or inp.UserInputType == Enum.UserInputType.Touch) then
                local delta = Vector2.new(inp.Position.X, inp.Position.Y) - dragStart
                card.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
            end
        end)
        HUB.Connect(UserInputService.InputEnded, function(inp)
            if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
                dragging = false
            end
        end)

        local scroll = Instance.new("ScrollingFrame", card)
        scroll.Position = UDim2.fromOffset(8, 44)
        scroll.Size = UDim2.new(1, -16, 1, -52)
        scroll.BackgroundTransparency = 1
        scroll.BorderSizePixel = 0
        scroll.ScrollBarThickness = 3
        scroll.CanvasSize = UDim2.fromOffset(0, 0)
        local layout = Instance.new("UIListLayout", scroll)
        layout.Padding = UDim.new(0, 5)
        layout.SortOrder = Enum.SortOrder.LayoutOrder
        sp.Scroll = scroll

        local emptyLbl = Instance.new("TextLabel", card)
        emptyLbl.AnchorPoint = Vector2.new(0.5, 0.5)
        emptyLbl.Position = UDim2.new(0.5, 0, 0.55, 0)
        emptyLbl.Size = UDim2.new(1, -24, 0, 28)
        emptyLbl.BackgroundTransparency = 1
        emptyLbl.Font = Enum.Font.Gotham
        emptyLbl.TextSize = 12
        emptyLbl.TextColor3 = theme.SubText
        emptyLbl.Text = "No matching field eggs right now"
        emptyLbl.Visible = false
        sp.EmptyLbl = emptyLbl

        sp.Frame = card
        sp.Gui = gui
        pcall(function()
            gui:SetAttribute("ApexEggHubOwned", true)
            gui.Parent = HUB.GuiParent()
        end)
        return gui
    end

    local function buildRow(index, parent, theme)
        local row = Instance.new("Frame", parent)
        row.Size = UDim2.new(1, -4, 0, 38)
        row.BackgroundColor3 = theme.Surface
        row.BorderSizePixel = 0
        row.LayoutOrder = index
        Instance.new("UICorner", row).CornerRadius = UDim.new(0, 8)
        local st = Instance.new("UIStroke", row)
        st.Thickness = 1
        st.Color = theme.Stroke

        local nameLbl = Instance.new("TextLabel", row)
        nameLbl.BackgroundTransparency = 1
        nameLbl.Position = UDim2.fromOffset(8, 3)
        nameLbl.Size = UDim2.new(1, -138, 0, 16)
        nameLbl.Font = Enum.Font.GothamBold
        nameLbl.TextSize = 11
        nameLbl.TextXAlignment = Enum.TextXAlignment.Left
        nameLbl.TextTruncate = Enum.TextTruncate.AtEnd
        nameLbl.TextColor3 = theme.Text

        local infoLbl = Instance.new("TextLabel", row)
        infoLbl.BackgroundTransparency = 1
        infoLbl.Position = UDim2.fromOffset(8, 19)
        infoLbl.Size = UDim2.new(1, -138, 0, 14)
        infoLbl.Font = Enum.Font.Gotham
        infoLbl.TextSize = 10
        infoLbl.TextXAlignment = Enum.TextXAlignment.Left
        infoLbl.TextTruncate = Enum.TextTruncate.AtEnd
        infoLbl.TextColor3 = theme.SubText

        local function mkBtn(xOff, w, txt, bgColor, textColor)
            local b = Instance.new("TextButton", row)
            b.AnchorPoint = Vector2.new(1, 0.5)
            b.Position = UDim2.new(1, xOff, 0.5, 0)
            b.Size = UDim2.fromOffset(w, 24)
            b.BackgroundColor3 = bgColor
            b.BorderSizePixel = 0
            b.Font = Enum.Font.GothamBold
            b.TextSize = 10
            b.TextColor3 = textColor
            b.Text = txt
            b.AutoButtonColor = false
            Instance.new("UICorner", b).CornerRadius = UDim.new(0, 6)
            return b
        end

        local stealBtn = mkBtn(-82, 44, "Steal", theme.Accent, Color3.fromRGB(10, 12, 18))
        local prioBtn = mkBtn(-44, 34, "#1", theme.Bg, theme.Text)
        local skipBtn = mkBtn(-6, 34, "Skip", theme.Bg, theme.SubText)

        local rec = {
            Frame = row,
            Stroke = st,
            NameLbl = nameLbl,
            InfoLbl = infoLbl,
            StealBtn = stealBtn,
            PrioBtn = prioBtn,
            SkipBtn = skipBtn,
            Uid = nil,
        }
        HUB.Connect(stealBtn.MouseButton1Click, function()
            if rec.Uid then
                HUB.StealNow(rec.Uid)
            end
        end)
        HUB.Connect(prioBtn.MouseButton1Click, function()
            if rec.Uid then
                if HUB.StealQueue.Priority[rec.Uid] then
                    HUB.StealQueue.Priority[rec.Uid] = nil
                    HUB.RefreshStealPanel()
                else
                    HUB.PrioritizeSteal(rec.Uid, false)
                end
            end
        end)
        HUB.Connect(skipBtn.MouseButton1Click, function()
            if rec.Uid then
                HUB.CancelSteal(rec.Uid, false)
            end
        end)
        sp.Rows[index] = rec
        return rec
    end

    function HUB.RefreshStealPanel(forceSnap)
        local gui = sp.Gui
        if not gui or not gui.Enabled then
            return 0
        end
        local theme = spTheme()
        if sp.Frame then sp.Frame.BackgroundColor3 = theme.Bg end
        if sp.Border then sp.Border.Color = theme.Stroke end
        if sp.Header then sp.Header.BackgroundColor3 = theme.Surface end
        if sp.TitleLbl then sp.TitleLbl.TextColor3 = theme.Text end
        if sp.AccentBar then sp.AccentBar.Color = ColorSequence.new(theme.Accent, theme.Accent2) end

        local _, list = HUB.PickStealTarget(forceSnap == true)
        list = list or {}
        local shown = math.min(#list, 14)
        sp.CountLbl.Text = string.format("%d LIVE", #list)
        sp.EmptyLbl.Visible = (shown == 0)
        sp.Scroll.CanvasSize = UDim2.fromOffset(0, shown * 43)

        for i = 1, shown do
            local entry = list[i]
            local row = sp.Rows[i] or buildRow(i, sp.Scroll, theme)
            row.Uid = entry.Uid
            row.Frame.Visible = true
            row.Frame.BackgroundColor3 = theme.Surface
            local isQueued = HUB.StealQueue.Priority[entry.Uid] ~= nil
            row.Stroke.Color = isQueued and theme.Accent or theme.Stroke
            row.NameLbl.Text = string.format("#%d %s", i, HUB.EggName(entry.Category))
            row.NameLbl.TextColor3 = theme.Text
            row.InfoLbl.Text = string.format("%s | %s | %dm", HUB.FormatRate(entry.Value), entry.AreaId, math.floor(entry.Distance or 0))
            row.InfoLbl.TextColor3 = theme.SubText
            row.StealBtn.BackgroundColor3 = theme.Accent
            row.PrioBtn.BackgroundColor3 = isQueued and theme.Accent2 or theme.Bg
            row.PrioBtn.TextColor3 = isQueued and Color3.fromRGB(10, 12, 18) or theme.Text
        end
        for i = shown + 1, #sp.Rows do
            sp.Rows[i].Uid = nil
            sp.Rows[i].Frame.Visible = false
        end
        return shown
    end

    function HUB.SetStealPanelVisible(show)
        sp.Visible = show == true
        local gui = sp.Visible and HUB.EnsureStealPanel() or sp.Gui
        if gui then
            gui.Enabled = sp.Visible
            if sp.Visible then
                HUB.RefreshStealPanel(true)
            end
        end
    end

    HUB.Connect(RunService.Heartbeat, function()
        if not sp.Visible or not sp.Gui or not sp.Gui.Enabled then
            return
        end
        local now = os.clock()
        if now >= sp.NextRefresh then
            sp.NextRefresh = now + 0.5
            HUB.RefreshStealPanel(false)
        end
    end)

    HUB.AddCleanup(function()
        sp.Visible = false
        if sp.Gui then
            pcall(function()
                sp.Gui:Destroy()
            end)
        end
        sp.Gui = nil
        table.clear(sp.Rows)
    end)
end

-- Anti Guard V1 engine + floating pill toggle card ---------------------------

do
    local ag = HUB.AntiGuard
    local gui, pillBtn, knob, knobGrad, ringStroke, cardStrokeGrad, iconScale

    local function vecFromLine(offsetDist, pos)
        local world = workspace:FindFirstChild("World") or workspace:FindFirstChild("__OBJECTS")
        local areas = world and world:FindFirstChild("Areas")
        local line = areas and areas:FindFirstChild("SeparationLine")
        if line and line:IsA("BasePart") then
            local cf = line.CFrame
            local cross = Vector3.new(0, 1, 0):Cross(line.Size.X >= line.Size.Z and cf.RightVector or cf.LookVector)
            local flat = Vector3.new(cross.X, 0, cross.Z)
            if flat.Magnitude > 0.001 then
                local unit = flat.Unit
                local side = ((pos - cf.Position):Dot(unit) >= 0) and -unit or unit
                local p = cf.Position + side * (offsetDist or 8)
                return Vector3.new(p.X, pos.Y + 0.5, p.Z)
            end
        end
        return HUB.StealHome()
    end

    local function pivotChar(char, root, pos, rot)
        local cf = CFrame.new(pos) * rot
        pcall(function()
            char:PivotTo(cf)
        end)
        if (root.Position - pos).Magnitude > 3 then
            pcall(function()
                root.CFrame = cf
            end)
        end
        for _, desc in ipairs(char:GetDescendants()) do
            if desc:IsA("BasePart") then
                pcall(function()
                    desc.AssemblyLinearVelocity = Vector3.zero
                    desc.AssemblyAngularVelocity = Vector3.zero
                end)
            end
        end
    end

    local function buildPill()
        if gui and gui.Parent then
            return
        end
        gui = Instance.new("ScreenGui")
        gui.Name = HUB.RandomName()
        gui.ResetOnSpawn = false
        gui.IgnoreGuiInset = true
        gui.DisplayOrder = 40
        gui.Enabled = false

        local card = Instance.new("Frame")
        card.AnchorPoint = Vector2.new(0.5, 1)
        card.Position = UDim2.new(0.5, 0, 1, -100)
        card.Size = UDim2.fromOffset(220, 50)
        card.BackgroundColor3 = Color3.fromRGB(16, 16, 22)
        card.BorderSizePixel = 0
        card.Active = true
        card.Parent = gui
        Instance.new("UICorner", card).CornerRadius = UDim.new(0, 14)

        local stroke = Instance.new("UIStroke", card)
        stroke.Thickness = 1.5
        stroke.Color = Color3.new(1, 1, 1)
        cardStrokeGrad = Instance.new("UIGradient", stroke)
        cardStrokeGrad.Color = ColorSequence.new(Color3.fromRGB(48, 46, 56), Color3.fromRGB(48, 46, 56))

        local badge = Instance.new("Frame", card)
        badge.AnchorPoint = Vector2.new(0, 0.5)
        badge.Position = UDim2.new(0, 10, 0.5, 0)
        badge.Size = UDim2.fromOffset(32, 32)
        badge.BackgroundColor3 = Color3.fromRGB(28, 26, 34)
        badge.BorderSizePixel = 0
        Instance.new("UICorner", badge).CornerRadius = UDim.new(0, 10)
        ringStroke = Instance.new("UIStroke", badge)
        ringStroke.Thickness = 1.5
        ringStroke.Color = Color3.fromRGB(70, 70, 82)
        iconScale = Instance.new("UIScale", badge)

        local lbl1 = Instance.new("TextLabel", card)
        lbl1.BackgroundTransparency = 1
        lbl1.Position = UDim2.new(0, 50, 0, 6)
        lbl1.Size = UDim2.new(1, -106, 0, 15)
        lbl1.Font = Enum.Font.GothamBold
        lbl1.TextSize = 12
        lbl1.TextXAlignment = Enum.TextXAlignment.Left
        lbl1.TextColor3 = Color3.fromRGB(56, 189, 248)
        lbl1.Text = "Apex Engine"

        local lbl2 = Instance.new("TextLabel", card)
        lbl2.BackgroundTransparency = 1
        lbl2.Position = UDim2.new(0, 50, 0, 21)
        lbl2.Size = UDim2.new(1, -106, 0, 20)
        lbl2.Font = Enum.Font.GothamBlack
        lbl2.TextSize = 14
        lbl2.TextXAlignment = Enum.TextXAlignment.Left
        lbl2.TextColor3 = Color3.fromRGB(240, 238, 244)
        lbl2.Text = "Anti Guard V1"

        pillBtn = Instance.new("TextButton", card)
        pillBtn.AnchorPoint = Vector2.new(1, 0.5)
        pillBtn.Position = UDim2.new(1, -10, 0.5, 0)
        pillBtn.Size = UDim2.fromOffset(42, 22)
        pillBtn.BackgroundColor3 = Color3.new(1, 1, 1)
        pillBtn.AutoButtonColor = false
        pillBtn.Text = ""
        Instance.new("UICorner", pillBtn).CornerRadius = UDim.new(1, 0)
        knobGrad = Instance.new("UIGradient", pillBtn)
        knobGrad.Color = ColorSequence.new(Color3.fromRGB(58, 56, 66), Color3.fromRGB(58, 56, 66))

        knob = Instance.new("Frame", pillBtn)
        knob.AnchorPoint = Vector2.new(0, 0.5)
        knob.Position = UDim2.new(0, 3, 0.5, 0)
        knob.Size = UDim2.fromOffset(16, 16)
        knob.BackgroundColor3 = Color3.fromRGB(245, 245, 250)
        knob.BorderSizePixel = 0
        Instance.new("UICorner", knob).CornerRadius = UDim.new(1, 0)

        -- Drag support
        local dragging, dragStart, startPos = false, nil, nil
        HUB.Connect(card.InputBegan, function(inp)
            if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
                dragging = true
                dragStart = Vector2.new(inp.Position.X, inp.Position.Y)
                startPos = card.Position
            end
        end)
        HUB.Connect(UserInputService.InputChanged, function(inp)
            if dragging and (inp.UserInputType == Enum.UserInputType.MouseMovement or inp.UserInputType == Enum.UserInputType.Touch) then
                local delta = Vector2.new(inp.Position.X, inp.Position.Y) - dragStart
                card.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
            end
        end)
        HUB.Connect(UserInputService.InputEnded, function(inp)
            if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
                dragging = false
            end
        end)

        HUB.Connect(pillBtn.MouseButton1Click, function()
            local nextState = not ag.Enabled
            ag.Enabled = nextState
            HUB.Farm.Steal.AntiGuard = nextState
            HUB.Write(HUB.UI.Handles["Anti Guard V1"], nextState, false)
            if ag.Render then
                ag.Render()
            end
        end)

        pcall(function()
            gui.Parent = HUB.GuiParent()
        end)
        ag.Gui = gui
        HUB.AddCleanup(function()
            if gui then
                pcall(function()
                    gui:Destroy()
                end)
            end
        end)
    end

    ag.Render = function()
        if not gui then
            return
        end
        if ag.Enabled then
            knobGrad.Color = ColorSequence.new(Color3.fromRGB(255, 72, 72), Color3.fromRGB(255, 150, 60))
            cardStrokeGrad.Color = ColorSequence.new(Color3.fromRGB(255, 72, 72), Color3.fromRGB(255, 150, 60))
            ringStroke.Color = ag.Busy and Color3.fromRGB(255, 190, 70) or Color3.fromRGB(80, 220, 140)
            pcall(function()
                TweenService:Create(knob, TweenInfo.new(0.2, Enum.EasingStyle.Back), { Position = UDim2.new(1, -19, 0.5, 0) }):Play()
            end)
        else
            knobGrad.Color = ColorSequence.new(Color3.fromRGB(58, 56, 66), Color3.fromRGB(58, 56, 66))
            cardStrokeGrad.Color = ColorSequence.new(Color3.fromRGB(48, 46, 56), Color3.fromRGB(48, 46, 56))
            ringStroke.Color = Color3.fromRGB(58, 56, 66)
            pcall(function()
                TweenService:Create(knob, TweenInfo.new(0.2, Enum.EasingStyle.Back), { Position = UDim2.new(0, 3, 0.5, 0) }):Play()
            end)
        end
    end

    ag.SetPanelVisible = function(visible)
        if visible then
            buildPill()
            if gui then
                gui.Enabled = true
            end
            ag.Render()
        elseif gui then
            gui.Enabled = false
        end
    end

    ag.RunSlip = function(areaId)
        if not ag.Enabled or ag.Busy or not HUB.ClaimMovement("antiguard") then
            return
        end
        local char = localPlayer and localPlayer.Character
        local root = HUB.Root()
        local hum = HUB.Humanoid()
        if not char or not root or not hum or hum.Health <= 0 then
            HUB.ReleaseMovement("antiguard")
            return
        end

        ag.Busy = true
        ag.BusySince = os.clock()
        HUB.HoldBelt("antiguard")
        HUB.GodMode(true)
        if ag.Render then
            ag.Render()
        end

        local ok = pcall(function()
            local startPos = root.Position
            local areaClean = string.lower(tostring(areaId or "")):gsub("[^%a]", "")
            local isLightDark = areaClean == "lightdark"
            local home = HUB.StealHome()
            local hopTarget = isLightDark and (vecFromLine(8, startPos) + Vector3.new(-90, 45, -35)) or home
            local prevPlatformStand = hum.PlatformStand

            if isLightDark then
                hum.PlatformStand = true
                local agStepSignal = RunService.PreSimulation or RunService.Heartbeat
                local times = { 0.1, 0.33, 0.56 }
                local started = os.clock()
                for _, t in ipairs(times) do
                    while HUB.Alive and os.clock() - started < t do
                        agStepSignal:Wait()
                    end
                    pivotChar(char, root, hopTarget, CFrame.new())
                    agStepSignal:Wait()
                end
                while HUB.Alive and os.clock() - started < 0.75 do
                    agStepSignal:Wait()
                end
                pivotChar(char, root, startPos, CFrame.new())
                while HUB.Alive and os.clock() - started < 0.8 do
                    agStepSignal:Wait()
                end
            else
                local hops = 6
                for _ = 1, hops do
                    if not HUB.Alive or not root.Parent then
                        break
                    end
                    pivotChar(char, root, hopTarget, CFrame.new())
                    task.wait(0.05)
                end
                pivotChar(char, root, startPos, CFrame.new())
                task.wait(0.15)
            end

            pcall(function()
                hum.PlatformStand = prevPlatformStand
            end)
        end)

        HUB.GodMode(false)
        HUB.ReleaseBelt("antiguard")
        if not ok then
            pcall(function()
                local hum2 = HUB.Humanoid()
                if hum2 then
                    hum2.PlatformStand = false
                end
            end)
        end

        ag.Busy = false
        HUB.ReleaseMovement("antiguard")
        if ag.Render then
            ag.Render()
        end
    end

    ag.OnCarry = function(info)
        if not ag.Enabled then
            return
        end
        if type(info) == "table" and info.GuardDisabled == true then
            return
        end
        if HUB.Farm.Steal.Active then
            -- Auto Steal handles high-arc escape itself unless manually triggered
            return
        end
        HUB.Spawn(ag.RunSlip, type(info) == "table" and info.AreaId or nil)
    end
end

function HUB.OwnedUidSet()
    local set = {}
    for uid in pairs(HUB.OwnerEggs()) do
        set[uid] = true
    end
    return set
end

function HUB.PickStealTarget(forceRefresh)
    local snapshot = HUB.Snapshot(forceRefresh == true)
    local steal = HUB.Farm.Steal
    local q = HUB.StealQueue
    local sealedNow = HUB.WallSealed()
    if q.LastWallSealed == false and sealedNow == true then
        table.clear(q.Priority)
        table.clear(q.Skipped)
        q.ForcedUid = nil
        table.clear(steal.Blacklist)
    else
        for uid in pairs(q.Priority) do
            if not snapshot[uid] then
                q.Priority[uid] = nil
            end
        end
        for uid in pairs(q.Skipped) do
            if not snapshot[uid] then
                q.Skipped[uid] = nil
            end
        end
    end
    q.LastWallSealed = sealedNow

    local owned = HUB.OwnedUidSet()
    local now = os.clock()
    local candidates = {}
    local riftShortfall = steal.MissingRift and HUB.RiftShortfall(true, true) or {}
    local specificCategories = steal.TargetCategories or {}
    local specificActive = next(specificCategories) ~= nil
    local agRadius = HUB.AntiGuard.Radius or 28

    for uid, record in pairs(snapshot) do
        if type(record) == "table" and typeof(record.BottomCFrame) == "CFrame" and not owned[uid] then
            local forced = q.ForcedUid == uid
            local prioEntry = q.Priority[uid]
            local skipped = q.Skipped[uid] == true and not forced
            local carriedOther = HUB.IsEggCarriedByOther(uid)
            local category = HUB.RecordCategory(record)
            local state = tostring(record.State or "")
            local eligible = (state == "Slot" or state == "Dropped") and not skipped and not carriedOther
            local blacklisted = not forced and (steal.Blacklist[uid] or 0) > now
            local areaAllowed = next(steal.Areas) == nil or steal.Areas[tostring(record.AreaId)] == true
            local rarity = HUB.RarityNumber(category)
            local value = HUB.EggValue(record)
            local mutated = HUB.HasMutations(record)
            local bypassFilters = forced or prioEntry ~= nil

            if not bypassFilters then
                if specificActive and not specificCategories[category] then
                    eligible = false
                end
                if steal.OnlyMutated and not mutated then
                    eligible = false
                end
                if not areaAllowed or rarity < steal.MinRarity or value < steal.MinValue then
                    eligible = false
                end
            end
            if not forced and steal.AntiGuard and HUB.NearGuard(record.BottomCFrame.Position, agRadius, false) then
                eligible = false
            end

            if eligible and not blacklisted then
                local boost = 0
                if steal.MissingRift and (riftShortfall[category] or 0) > 0 then
                    boost += 2
                end
                if steal.MissingIndex and not HUB.IndexHas(category) then
                    boost += 1
                end
                table.insert(candidates, {
                    Uid = uid,
                    Category = category,
                    Rarity = rarity,
                    Value = value,
                    Scale = HUB.RecordScale(record),
                    Weight = HUB.EggWeight(category, HUB.RecordScale(record)),
                    Mutation = HUB.EarningsMultiplier(HUB.RecordMutations(record)),
                    Mutations = HUB.RecordMutations(record),
                    AreaId = tostring(record.AreaId or ""),
                    CFrame = record.BottomCFrame,
                    State = state,
                    Boost = boost,
                    Forced = forced,
                    QueueSeq = prioEntry and prioEntry.Seq or 0,
                    Distance = HUB.DistanceTo(record.BottomCFrame.Position),
                })
            end
        end
    end

    table.sort(candidates, function(a, b)
        if a.Forced ~= b.Forced then
            return a.Forced
        end
        if a.QueueSeq ~= b.QueueSeq then
            return a.QueueSeq > b.QueueSeq
        end
        if a.Boost ~= b.Boost then
            return a.Boost > b.Boost
        end
        local priority = steal.Priority
        if priority == "Best Rarity" then
            if a.Rarity ~= b.Rarity then
                return a.Rarity > b.Rarity
            end
            return a.Value > b.Value
        elseif priority == "Biggest Weight" then
            if a.Weight ~= b.Weight then
                return a.Weight > b.Weight
            end
            return a.Value > b.Value
        elseif priority == "Best Mutation" then
            if a.Mutation ~= b.Mutation then
                return a.Mutation > b.Mutation
            end
            return a.Value > b.Value
        elseif priority == "Lowest Value" then
            return a.Value < b.Value
        elseif priority == "Closest" then
            return a.Distance < b.Distance
        end
        return a.Value > b.Value
    end)

    return candidates[1], candidates
end

local function resolveFieldEggPosition(uid, fallbackPos)
    local holder = workspace:FindFirstChild("AreaEggSlotsClient")
    local node = workspace:FindFirstChild(uid) or (holder and holder:FindFirstChild(uid))
    if node then
        local ok, pivot = pcall(function()
            return node:IsA("Model") and node:GetPivot().Position or node.Position
        end)
        if ok and typeof(pivot) == "Vector3" then
            return pivot
        end
    end
    return fallbackPos
end

local function grabEgg(uid, position, speed, shouldStop)
    local eggState = HUB.Modules.EggState
    local starterPrefix = "FirstAreaEgg_" .. tostring(localPlayer.UserId)
    local starterSlot = string.sub(uid, 1, #starterPrefix) == starterPrefix and string.match(uid, "_([%w ]+:Slot_%d+)$") or nil

    if starterSlot and type(eggState) == "table" and type(eggState.CarryFieldEgg) == "function" then
        pcall(eggState.CarryFieldEgg, uid, starterSlot)
        if HUB.WaitFor(function()
            return HUB.CarryingUid() ~= nil
        end, 0.9) then
            return true
        end
    end

    local deadline = os.clock() + 1.8
    local misses = 0
    while HUB.Alive and os.clock() < deadline do
        if shouldStop and shouldStop() then
            return false
        end
        if HUB.CarryingUid() then
            return true
        end
        local livePos = resolveFieldEggPosition(uid, position)
        if HUB.DistanceTo(livePos) > 10 then
            HUB.FlyTo(livePos + Vector3.new(0, 2.5, 0), speed, 2.5, shouldStop, { SkipLineCheck = true, KeepFlight = true })
        end

        local prompt = HUB.FindPrompt(livePos, "CarryAreaEgg", 18, uid)
        if prompt then
            misses = 0
            pcall(function()
                prompt.HoldDuration = 0
            end)
            if type(fireproximityprompt) == "function" then
                pcall(fireproximityprompt, prompt)
            end
        else
            misses += 1
            if type(eggState) == "table" and type(eggState.CarryFieldEgg) == "function" then
                pcall(eggState.CarryFieldEgg, uid)
            end
            if misses >= 5 then
                break
            end
        end
        task.wait(0.08)
    end
    return HUB.CarryingUid() ~= nil
end

function HUB.StealPass(manual)
    local toggle = HUB.UI.Handles["Auto Steal"]
    if not manual and not HUB.Enabled(toggle) then
        return
    end
    if HUB.IsRagdolled() then
        HUB.SetStatus(HUB.UI.Handles["Steal Status"], "Waiting for ragdoll to end")
        return
    end

    local steal = HUB.Farm.Steal
    local stop = function()
        if not manual and not HUB.Enabled(toggle) then
            return "stopped"
        end
        return false
    end

    if HUB.CarryingUid() then
        if not HUB.ClaimMovement("steal") then
            return
        end
        steal.Active = true
        HUB.SetShield("steal", true)
        HUB.SetStatus(HUB.UI.Handles["Steal Status"], "Flying home with an egg")
        HUB.FlyHomeAndDrop(steal.TweenSpeed, steal.HighArcReturn, stop)
        HUB.ReleaseMovement("steal")
        steal.Active = false
        return
    end

    if HUB.WallSealed() then
        local resetAt = HUB.NextResetTime()
        local msg = resetAt and ("Wall sealed - resets in " .. HUB.TimeRemaining(resetAt)) or "Reset wall is sealed"
        HUB.SetStatus(HUB.UI.Handles["Steal Status"], msg)
        return
    end

    local target = HUB.PickStealTarget(true)
    if not target then
        HUB.SetStatus(HUB.UI.Handles["Steal Status"], "No matching field eggs")
        return
    end

    if not HUB.ClaimMovement("steal") then
        HUB.SetStatus(HUB.UI.Handles["Steal Status"], "Waiting for higher-priority movement")
        return
    end

    steal.Active = true
    HUB.SetShield("steal", true)
    HUB.HoldBelt("steal")
    HUB.BeginFlight()

    local ok = pcall(function()
        local hum = HUB.Humanoid()
        local char = localPlayer and localPlayer.Character
        if hum and char and char:FindFirstChildWhichIsA("Tool") then
            pcall(function()
                hum:UnequipTools()
            end)
        end

        HUB.SetStatus(HUB.UI.Handles["Steal Status"], string.format(
            "Stealing %s - %s - %s",
            HUB.EggName(target.Category),
            HUB.FormatRate(target.Value),
            target.AreaId
        ))

        local position = target.CFrame.Position
        local function makeEggTracker(uid, fallbackPos)
            local lastPos = resolveFieldEggPosition(uid, fallbackPos)
            local lastAt = os.clock()
            local smoothVel = Vector3.zero
            return function()
                local cur = resolveFieldEggPosition(uid, lastPos)
                local now = os.clock()
                local dt = now - lastAt
                if dt > 0.008 then
                    local inst = (cur - lastPos) / dt
                    if inst.Magnitude < 250 then
                        smoothVel = smoothVel:Lerp(inst, 0.3)
                    end
                    lastPos = cur
                    lastAt = now
                end
                local lead = math.clamp(localPlayer:GetNetworkPing() + 0.06, 0.04, 0.25)
                return cur + smoothVel * lead + Vector3.new(0, 2.5, 0)
            end
        end

        local function stabilizeCharacterParts()
            local c = localPlayer and localPlayer.Character
            local r = HUB.Root()
            if not c or not r then
                return
            end
            for _, part in ipairs(c:GetChildren()) do
                if part:IsA("BasePart") and part ~= r and (part.Position - r.Position).Magnitude > 10 then
                    pcall(function()
                        part.CFrame = r.CFrame
                        part.AssemblyAngularVelocity = Vector3.zero
                    end)
                end
            end
        end

        if HUB.DistanceTo(position) > 6 then
            local reached = HUB.FlyTo(position + Vector3.new(0, 2.5, 0), steal.TweenSpeed, 20, stop, {
                Track = target.State == "Dropped" and makeEggTracker(target.Uid, position) or nil,
                KeepFlight = true,
            })
            if not reached then
                steal.Blacklist[target.Uid] = os.clock() + 5
                if HUB.StealQueue.ForcedUid == target.Uid then HUB.StealQueue.ForcedUid = nil end
                HUB.SetStatus(HUB.UI.Handles["Steal Status"], "Could not reach the egg")
                return
            end
        end

        if not grabEgg(target.Uid, position, steal.TweenSpeed, stop) then
            steal.Blacklist[target.Uid] = os.clock() + 4
            if HUB.StealQueue.ForcedUid == target.Uid then HUB.StealQueue.ForcedUid = nil end
            HUB.SetStatus(HUB.UI.Handles["Steal Status"], "Carry failed, trying another egg")
            return
        end
        stabilizeCharacterParts()
        if HUB.StealQueue.ForcedUid == target.Uid then HUB.StealQueue.ForcedUid = nil end
        local qEntry = HUB.StealQueue.Priority[target.Uid]
        if qEntry and qEntry.Once then
            HUB.StealQueue.Priority[target.Uid] = nil
        end

        -- Trigger guard-aware ForestStrike & high-altitude return arc if nearby guard is active
        local guardThreat = false
        if steal.AntiGuard and not HUB.Carry.GuardDisabled then
            pcall(function()
                if target.AreaId == "Forest" then
                    local world = workspace:FindFirstChild("World") or workspace:FindFirstChild("__OBJECTS")
                    local guardAreas = world and world:FindFirstChild("Areas") and world.Areas:FindFirstChild("GuardAreas")
                    local areaFolder = guardAreas and guardAreas:FindFirstChild(target.AreaId)
                    local guard = areaFolder and areaFolder:FindFirstChild("Guard")
                    local guardRoot = guard and guard:FindFirstChild("HumanoidRootPart")
                    if guardRoot then
                        HUB.Fire("RE/GuardPatrol/ForestStrike", { EggUid = target.Uid, GuardCFrame = guardRoot.CFrame })
                    end
                end
                local curRoot = HUB.Root()
                if curRoot and HUB.NearGuard(curRoot.Position, (HUB.AntiGuard.Radius or 28) + 8, false) then
                    guardThreat = true
                end
            end)
        end

        HUB.Farm.Place.LastSteal = os.clock()
        steal.LastFinishedAt = os.clock()

        if HUB.Webhook.Egg and target.Rarity >= (HUB.Webhook.MinRarity or 0) then
            HUB.WebhookEmbedEgg("Egg Stolen", target.Category, target.Scale, target.Mutations, target.AreaId, true)
        end

        local swapTarget = nil
        local arcHeight = (steal.HighArcReturn or guardThreat) and (guardThreat and 46 or 34) or 0
        local arrivedHome = HUB.FlyTo(HUB.StealHome() + Vector3.new(0, 3, 0), steal.TweenSpeed, 25, function()
            if HUB.CarryingUid() == nil then
                return "dropped"
            end
            if steal.DynamicSwap then
                local better = HUB.PickStealTarget(false)
                if better and better.Uid ~= target.Uid and better.Value > target.Value * 1.25 and better.State == "Dropped" then
                    swapTarget = better
                    return "swap"
                end
            end
            return stop()
        end, { ArcHeight = arcHeight, SkipLineCheck = true, KeepFlight = true })

        if swapTarget then
            HUB.DropAtSafeZone()
            HUB.SetStatus(HUB.UI.Handles["Steal Status"], "Swapping to higher-value egg: " .. HUB.EggName(swapTarget.Category))
            return
        end

        if not arrivedHome and HUB.CarryingUid() == nil then
            -- Egg was knocked free mid-flight: try immediate recovery once
            local droppedPos = resolveFieldEggPosition(target.Uid, nil)
            if droppedPos and not HUB.IsRagdolled() then
                HUB.SetStatus(HUB.UI.Handles["Steal Status"], "Recovering dropped egg")
                if grabEgg(target.Uid, droppedPos, steal.TweenSpeed, stop) then
                    HUB.FlyHomeAndDrop(steal.TweenSpeed, steal.HighArcReturn, stop)
                end
            end
        elseif HUB.CarryingUid() then
            HUB.DropAtSafeZone()
            HUB.WaitFor(function()
                return HUB.CarryingUid() == nil
            end, 2)
            HUB.SetStatus(HUB.UI.Handles["Steal Status"], "Delivered " .. HUB.EggName(target.Category))
        end
    end)

    steal.Active = false
    if HUB.FlightActive then
        HUB.EndFlight()
    end
    HUB.ReleaseMovement("steal")
    if not ok then
        HUB.SetStatus(HUB.UI.Handles["Steal Status"], "Steal pass interrupted")
    end
end

-- ============================================================================
-- FARM: AUTO PLACE EGG
-- ============================================================================

do
    local tab = HUB.UI.Tabs.Farm
    local section = tab:CreateSection({ Name = "Auto Place Egg", Expanded = false })
    HUB.UI.Sections.AutoPlace = section

    HUB.UI.Text(section, {
        Name = "Pen Status",
        Text = "Pen status unknown",
    })

    local placeToggle
    placeToggle = HUB.UI.Toggle(section, {
        Name = "Auto Place Egg",
        Note = "Wear bag eggs, place them on the pen grid and doff the tool",
        Default = false,
        Callback = function()
            if placeToggle then
                HUB.ToggleLoop(placeToggle, 1.1, HUB.PlacePass)
            end
        end,
    })

    HUB.UI.Toggle(section, {
        Name = "Place Rift Eggs First",
        Note = "Place eggs that satisfy the current rift shortfall before other eggs",
        Default = false,
        Callback = function(value)
            HUB.Farm.Place.RiftFirst = value == true
        end,
    })

    HUB.UI.Dropdown(section, {
        Name = "Place Egg Rule",
        Options = { "Always", "Steal Idle", "After Steal", "Night Only" },
        Default = "Always",
        Callback = function(value)
            HUB.Farm.Place.Rule = HUB.DropdownValue(value, "Always")
        end,
    })

    HUB.UI.Dropdown(section, {
        Name = "Place Egg Order",
        Options = { "Highest Value", "Biggest Size", "Smallest Size", "Backpack Order" },
        Default = "Highest Value",
        Callback = function(value)
            HUB.Farm.Place.Order = HUB.DropdownValue(value, "Highest Value")
        end,
    })

    HUB.UI.Dropdown(section, {
        Name = "Place Grid Order",
        Options = { "Random", "Center Out", "Front To Back", "Back To Front" },
        Default = "Random",
        Callback = function(value)
            HUB.Farm.Place.GridOrder = HUB.DropdownValue(value, "Random")
        end,
    })

    local placeRarityOptions, placeRarityMap = HUB.RarityList()
    HUB.UI.Multi(section, {
        Name = "Place Rarities",
        Note = "Leave empty to place every rarity",
        Options = placeRarityOptions,
        Default = {},
        Callback = function(value)
            local selected = HUB.NormalizeMulti(value)
            local rarities = {}
            for label in pairs(selected) do
                local number = placeRarityMap[label]
                if number and number > 0 then
                    rarities[number] = true
                end
            end
            HUB.Farm.Place.Rarities = rarities
        end,
    })

    local placeSpeciesOptions, placeSpeciesMap = HUB.SpeciesList()
    HUB.UI.Multi(section, {
        Name = "Place Specific Eggs",
        Note = "Leave empty to place every species",
        Options = placeSpeciesOptions,
        Default = {},
        Callback = function(value)
            local selected = HUB.NormalizeMulti(value)
            local categories = {}
            for label in pairs(selected) do
                local cat = placeSpeciesMap[label]
                if cat then
                    categories[cat] = true
                end
            end
            HUB.Farm.Place.Categories = categories
        end,
    })

    HUB.ValueInput(section, {
        Name = "Min Place Value",
        Note = "Skip bag eggs worth less than this (0 = off)",
        Default = "0",
        Callback = function(value)
            HUB.Farm.Place.MinValue = value
        end,
    })

    HUB.UI.Button(section, {
        Name = "Place Eggs Now",
        ButtonText = "Place",
        ConfirmText = "Placed",
        Callback = function()
            HUB.Spawn(HUB.PlacePass, true)
        end,
    })
end

function HUB.GridPoints(points, order)
    local result = {}
    for x = -24, 8, 4 do
        for z = 4, 30, 4 do
            local candidate = Vector2.new(x, z)
            local clear = true
            for _, point in ipairs(points) do
                if (point - candidate).Magnitude < 5 then
                    clear = false
                    break
                end
            end
            if clear then
                table.insert(result, CFrame.new(x, -0.5, z))
            end
        end
    end

    if order == "Center Out" then
        table.sort(result, function(a, b)
            local aDist = (a.Position.X + 8) ^ 2 + (a.Position.Z - 17) ^ 2
            local bDist = (b.Position.X + 8) ^ 2 + (b.Position.Z - 17) ^ 2
            return aDist < bDist
        end)
    elseif order == "Front To Back" then
        table.sort(result, function(a, b)
            if a.Position.Z ~= b.Position.Z then
                return a.Position.Z < b.Position.Z
            end
            return a.Position.X < b.Position.X
        end)
    elseif order == "Back To Front" then
        table.sort(result, function(a, b)
            if a.Position.Z ~= b.Position.Z then
                return a.Position.Z > b.Position.Z
            end
            return a.Position.X > b.Position.X
        end)
    else
        local random = Random.new()
        for index = #result, 2, -1 do
            local other = random:NextInteger(1, index)
            result[index], result[other] = result[other], result[index]
        end
    end
    return result
end

function HUB.UpdatePenStatus()
    local freeSlots, cap, placed, equipped = HUB.FreePenSlots()
    local bagCount = 0
    for _, record in pairs(HUB.OwnerEggs()) do
        if type(record) == "table" and record.Placement == nil then
            bagCount += 1
        end
    end
    HUB.SetStatus(HUB.UI.Handles["Pen Status"], string.format(
        "Placed %d/30 | Equipped %d/%d (%d free) | Bag: %d",
        placed,
        equipped,
        cap,
        freeSlots,
        bagCount
    ))
    return freeSlots, cap, placed, equipped, bagCount
end

function HUB.PlacePass(manual)
    local toggle = HUB.UI.Handles["Auto Place Egg"]
    if not manual and not HUB.Enabled(toggle) then
        return
    end
    if HUB.IsRagdolled() then
        HUB.SetStatus(HUB.UI.Handles["Pen Status"], "Waiting for ragdoll to end")
        return
    end

    local freeSlots, cap, placed, equipped = HUB.FreePenSlots()
    local place = HUB.Farm.Place
    local wantRiftPlace = place.RiftFirst or HUB.Farm.Rift.PlaceRecipe
    local shortfall = wantRiftPlace and HUB.RiftShortfall(true, false) or {}

    local eggs = {}
    for uid, record in pairs(HUB.OwnerEggs()) do
        if type(record) == "table" and record.Placement == nil then
            local cat = HUB.RecordCategory(record)
            local isRiftNeeded = (shortfall[cat] or 0) > 0
            local rarity = HUB.RarityNumber(cat)
            local val = HUB.EggValue(record)
            local rarityOk = next(place.Rarities) == nil or place.Rarities[rarity] == true
            local catOk = next(place.Categories) == nil or place.Categories[cat] == true
            local valOk = (place.MinValue or 0) <= 0 or val >= place.MinValue
            if isRiftNeeded or (rarityOk and catOk and valOk) then
                if isRiftNeeded then
                    shortfall[cat] -= 1
                end
                table.insert(eggs, {
                    Uid = uid,
                    Record = record,
                    Value = val,
                    Scale = HUB.RecordScale(record),
                    Rift = isRiftNeeded,
                })
            end
        end
    end

    if #eggs == 0 then
        HUB.UpdatePenStatus()
        return
    end

    if not manual then
        local rule = place.Rule
        local allowed = true
        if rule == "Steal Idle" then
            allowed = not HUB.Farm.Steal.Active and HUB.CarryingUid() == nil
        elseif rule == "After Steal" then
            allowed = (place.LastSteal or 0) > 0 and os.clock() - place.LastSteal <= 12
        elseif rule == "Night Only" then
            allowed = HUB.IsNight()
        end
        if not allowed then
            HUB.SetStatus(HUB.UI.Handles["Pen Status"], "Waiting for place rule: " .. tostring(rule))
            return
        end
    end

    if freeSlots <= 0 then
        HUB.SetStatus(HUB.UI.Handles["Pen Status"], string.format(
            "Pen capacity full (%d placed + %d equipped / %d)",
            placed,
            equipped,
            cap
        ))
        return
    end

    if not HUB.ClaimMovement("place") then
        HUB.SetStatus(HUB.UI.Handles["Pen Status"], "Waiting for movement lock")
        return
    end

    local backpackSlots = place.Order == "Backpack Order" and HUB.BackpackSlots() or nil
    table.sort(eggs, function(a, b)
        if a.Rift ~= b.Rift then
            return a.Rift
        end
        if place.Order == "Highest Value" and a.Value ~= b.Value then
            return a.Value > b.Value
        elseif place.Order == "Smallest Size" and a.Scale ~= b.Scale then
            return a.Scale < b.Scale
        elseif place.Order == "Backpack Order" then
            local aSlot = backpackSlots and backpackSlots[a.Uid] or math.huge
            local bSlot = backpackSlots and backpackSlots[b.Uid] or math.huge
            if aSlot ~= bSlot then
                return aSlot < bSlot
            end
        end
        if a.Scale ~= b.Scale then
            return a.Scale > b.Scale
        end
        return a.Uid < b.Uid
    end)

    local placedNow = 0
    HUB.HoldBelt("place")
    pcall(function()
        local anchor = HUB.PenAnchor()
        if not anchor then
            HUB.SetStatus(HUB.UI.Handles["Pen Status"], "Could not find your pen")
            return
        end

        if HUB.DistanceTo(anchor) > 14 then
            HUB.SetStatus(HUB.UI.Handles["Pen Status"], "Flying to the pen")
            HUB.FlyTo(anchor + Vector3.new(0, 3, 0), 220, 25, function()
                return not manual and not HUB.Enabled(toggle)
            end)
        end

        local points = HUB.PlacedPoints()
        local eggState = HUB.Modules.EggState
        local remaining = freeSlots

        for _, egg in ipairs(eggs) do
            if (not manual and not HUB.Enabled(toggle)) or remaining <= 0 then
                break
            end
            if type(eggState) == "table" and type(eggState.WearEggTool) == "function" then
                local wornOk, wornResult = pcall(eggState.WearEggTool, egg.Uid)
                if wornOk and wornResult ~= false then
                    task.wait(0.1)
                    local grid = HUB.GridPoints(points, place.GridOrder)
                    local failStreak = 0
                    for _, cframe in ipairs(grid) do
                        local ok, result = HUB.Invoke("RF/EggWorld/AskPlaceEgg", {
                            Uid = egg.Uid,
                            LocalCFrame = cframe,
                        })
                        if HUB.Success(ok, result) then
                            table.insert(points, Vector2.new(cframe.Position.X, cframe.Position.Z))
                            placedNow += 1
                            remaining -= 1
                            failStreak = 0
                            break
                        end
                        failStreak += 1
                        if failStreak >= 6 then
                            break
                        end
                        task.wait(0.03)
                    end
                end
            end
        end

        if type(eggState) == "table" and type(eggState.DoffEggTool) == "function" then
            pcall(eggState.DoffEggTool)
        end
    end)

    if placedNow > 0 then
        HUB.InvalidateSave()
    end
    HUB.ReleaseMovement("place")
    local _, latestCap, latestPlaced, latestEquipped = HUB.FreePenSlots()
    HUB.SetStatus(HUB.UI.Handles["Pen Status"], string.format(
        "Placed %d this pass | %d pen + %d eq / %d cap",
        placedNow,
        latestPlaced,
        latestEquipped,
        latestCap
    ))
end

-- ============================================================================
-- FARM: AUTO TREADMILL
-- ============================================================================

do
    local tab = HUB.UI.Tabs.Farm
    local section = tab:CreateSection({ Name = "Auto Treadmill", Expanded = false })
    HUB.UI.Sections.AutoTreadmill = section

    HUB.UI.Text(section, {
        Name = "Treadmill Status",
        Text = "Idle",
    })

    local treadmillToggle
    treadmillToggle = HUB.UI.Toggle(section, {
        Name = "Auto Treadmill",
        Note = "Stand on your treadmill and keep the still bonus active",
        Default = false,
        Callback = function(value)
            if not value and HUB.Farm.TreadmillRiding then
                HUB.LeaveBelt()
            end
            if treadmillToggle then
                HUB.ToggleLoop(treadmillToggle, 2.0, HUB.TreadmillPass)
            end
        end,
    })

    HUB.UI.Toggle(section, {
        Name = "Stay On Treadmill",
        Note = "Fly back whenever you leave the belt and nothing higher-priority runs",
        Default = true,
        Callback = function(value)
            HUB.Farm.TreadmillStay = value == true
        end,
    })
end

function HUB.TreadmillPass()
    local toggle = HUB.UI.Handles["Auto Treadmill"]
    if not HUB.Enabled(toggle) then
        return
    end
    if HUB.IsRagdolled() then
        HUB.SetStatus(HUB.UI.Handles["Treadmill Status"], "Waiting for ragdoll to end")
        return
    end

    local owner = HUB.MovementOwner()
    if owner ~= nil and owner ~= "treadmill" then
        HUB.SetStatus(HUB.UI.Handles["Treadmill Status"], "Yielding to " .. tostring(owner))
        return
    end

    local belt = HUB.Belt()
    if not belt then
        HUB.SetStatus(HUB.UI.Handles["Treadmill Status"], "Could not find your treadmill")
        return
    end

    local onBelt = HUB.OnBelt()
    if not onBelt then
        if not HUB.Farm.TreadmillStay then
            HUB.SetStatus(HUB.UI.Handles["Treadmill Status"], "Off belt (Stay On Treadmill is off)")
            return
        end
        if not HUB.ClaimMovement("treadmill") then
            return
        end
        local target = belt.Position + Vector3.new(0, belt.Size.Y / 2 + 3, 0)
        HUB.SetStatus(HUB.UI.Handles["Treadmill Status"], "Flying to the treadmill")
        HUB.FlyTo(target, 180, 20, function()
            return not HUB.Enabled(toggle) or (HUB.MovementOwner() ~= "treadmill" and HUB.MovementOwner() ~= nil)
        end)
        HUB.ReleaseMovement("treadmill")
        onBelt = HUB.OnBelt()
    end

    if onBelt then
        local ok, result = HUB.Invoke("RF/Treadmill/AskWearStill")
        local riding = HUB.Success(ok, result)
        HUB.Farm.TreadmillRiding = riding
        local save = HUB.Save()
        local lvl = tonumber(save and (save.TreadmillUpgradeLevel or save.TreadmillLevel)) or 0
        HUB.SetStatus(HUB.UI.Handles["Treadmill Status"], riding
            and string.format("Treadmill active (Lv.%d)", lvl)
            or "Treadmill rejected the request")
    else
        HUB.SetStatus(HUB.UI.Handles["Treadmill Status"], "Not on the belt yet")
    end
end

-- ============================================================================
-- FARM: AUTO HATCH & EQUIP
-- ============================================================================

do
    local tab = HUB.UI.Tabs.Farm
    local section = tab:CreateSection({ Name = "Auto Hatch & Equip", Expanded = false })
    HUB.UI.Sections.AutoHatch = section

    HUB.UI.Text(section, {
        Name = "Hatch Status",
        Text = "Idle",
    })

    local hatchToggle
    hatchToggle = HUB.UI.Toggle(section, {
        Name = "Auto Hatch",
        Note = "Hatch every placed egg that is ready",
        Default = false,
        Callback = function()
            if hatchToggle then
                HUB.ToggleLoop(hatchToggle, 0.55, HUB.HatchPass)
            end
        end,
    })

    HUB.UI.Slider(section, {
        Name = "Hatch Batch",
        Note = "How many ready eggs to hatch per pass",
        Min = 1,
        Max = 12,
        Default = 4,
        Increment = 1,
        Callback = function(value)
            HUB.Farm.Hatch.Batch = math.floor(tonumber(value) or 4)
        end,
    })

    HUB.UI.Dropdown(section, {
        Name = "Hatch Priority",
        Options = { "Highest Value", "Best Rarity", "Lowest Value" },
        Default = "Highest Value",
        Callback = function(value)
            HUB.Farm.Hatch.Priority = HUB.DropdownValue(value, "Highest Value")
        end,
    })

    local hatchRarityOptions, hatchRarityMap = HUB.RarityList()
    HUB.UI.Dropdown(section, {
        Name = "Hatch Min Rarity",
        Options = hatchRarityOptions,
        Default = hatchRarityOptions[1],
        Callback = function(value)
            HUB.Farm.Hatch.MinRarity = hatchRarityMap[HUB.DropdownValue(value, "Any")] or 0
        end,
    })

    HUB.ValueInput(section, {
        Name = "Min Hatch Value",
        Note = "Skip placed eggs worth less than this (0 = off)",
        Default = "0",
        Callback = function(value)
            HUB.Farm.Hatch.MinValue = value
        end,
    })

    local hatchSpeciesOptions, hatchSpeciesMap = HUB.SpeciesList()
    HUB.UI.Multi(section, {
        Name = "Hatch Specific Eggs",
        Note = "Leave empty to hatch every ready species",
        Options = hatchSpeciesOptions,
        Default = {},
        Callback = function(value)
            local selected = HUB.NormalizeMulti(value)
            local categories = {}
            for label in pairs(selected) do
                local category = hatchSpeciesMap[label]
                if category then
                    categories[category] = true
                end
            end
            HUB.Farm.Hatch.Categories = categories
        end,
    })

    local equipToggle
    equipToggle = HUB.UI.Toggle(section, {
        Name = "Auto Equip Best",
        Note = "Wear your highest earning pets whenever a better set appears",
        Default = false,
        Callback = function()
            HUB.Farm.EquipDirty = true
            if equipToggle then
                HUB.ToggleLoop(equipToggle, 3.5, HUB.EquipPass)
            end
        end,
    })

    local rarityOptions, rarityMap = HUB.RarityList()
    HUB.UI.Dropdown(section, {
        Name = "Hatch Notify Rarity",
        Note = "Notify when a hatched egg reaches this rarity",
        Options = rarityOptions,
        Default = rarityOptions[1],
        Callback = function(value)
            HUB.Farm.Hatch.NotifyMin = rarityMap[HUB.DropdownValue(value, "Any")] or 0
        end,
    })
end

HUB.Farm.EquipLast = 0
HUB.Farm.EquipDirty = true

HUB.OnSaveFields({ "Inventory", "EquippedAssets" }, function()
    HUB.Farm.EquipDirty = true
end)

function HUB.HatchPass()
    local toggle = HUB.UI.Handles["Auto Hatch"]
    local riftHatchOnly = HUB.Farm.Rift.HatchRecipe == true
    local autoHatchOn = HUB.Enabled(toggle)
    if not autoHatchOn and not riftHatchOnly then
        return
    end

    local hatch = HUB.Farm.Hatch
    local now = os.clock()
    local shortfall = riftHatchOnly and HUB.RiftShortfall(false, false) or {}
    local candidates = {}

    for uid, record in pairs(HUB.OwnerEggs()) do
        if type(record) == "table"
            and record.Placement ~= nil
            and (hatch.Blacklist[uid] or 0) <= now
            and HUB.ReadyToHatch(uid)
        then
            local category = HUB.RecordCategory(record)
            local rarity = HUB.RarityNumber(category)
            local value = HUB.EggValue(record)
            local neededForRift = (shortfall[category] or 0) > 0
            local categoryAllowed = next(hatch.Categories) == nil or hatch.Categories[category] == true
            local minValOk = (hatch.MinValue or 0) <= 0 or value >= hatch.MinValue

            if (neededForRift and riftHatchOnly) or (autoHatchOn and categoryAllowed and rarity >= hatch.MinRarity and minValOk) then
                if neededForRift then
                    shortfall[category] -= 1
                end
                table.insert(candidates, {
                    Uid = uid,
                    Category = category,
                    Value = value,
                    Scale = HUB.RecordScale(record),
                    Mutations = HUB.RecordMutations(record),
                    Rarity = rarity,
                    Rift = neededForRift,
                })
            end
        end
    end

    if #candidates == 0 then
        if autoHatchOn then
            HUB.SetStatus(HUB.UI.Handles["Hatch Status"], "No ready eggs to hatch")
        end
        return
    end

    table.sort(candidates, function(a, b)
        if a.Rift ~= b.Rift then
            return a.Rift
        end
        if hatch.Priority == "Best Rarity" then
            if a.Rarity ~= b.Rarity then
                return a.Rarity > b.Rarity
            end
            return a.Value > b.Value
        elseif hatch.Priority == "Lowest Value" then
            return a.Value < b.Value
        end
        return a.Value > b.Value
    end)

    local limit = math.clamp(math.floor(tonumber(hatch.Batch) or 4), 1, #candidates)
    local hatched = 0

    for index = 1, limit do
        if not autoHatchOn and not HUB.Farm.Rift.HatchRecipe then
            break
        end
        local candidate = candidates[index]
        HUB.SetStatus(HUB.UI.Handles["Hatch Status"], "Hatching " .. HUB.EggName(candidate.Category))

        local ok, result = HUB.Invoke("RF/EggWorld/AskHatch", candidate.Uid)
        if not HUB.Success(ok, result) then
            hatch.Blacklist[candidate.Uid] = os.clock() + 4
        else
            task.wait(0.32)
            local finishOk, finishResult = HUB.Invoke("RF/EggWorld/AskFinishHatch", candidate.Uid)
            if HUB.Success(finishOk, finishResult) then
                hatched += 1
                HUB.InvalidateSave()
                HUB.Farm.EquipDirty = true
                if candidate.Rarity >= hatch.NotifyMin and hatch.NotifyMin > 0 then
                    HUB.Notify("Rare Hatch", string.format(
                        "%s (%s) - %s",
                        HUB.EggName(candidate.Category),
                        HUB.RarityName(candidate.Category),
                        HUB.FormatRate(candidate.Value)
                    ), 5)
                end
                if HUB.Webhook.Hatch and candidate.Rarity >= (HUB.Webhook.MinRarity or 0) then
                    HUB.WebhookEmbedEgg("Egg Hatched", candidate.Category, candidate.Scale, candidate.Mutations, "Pen", false)
                end
            else
                hatch.Blacklist[candidate.Uid] = os.clock() + 4
            end
        end
        task.wait(0.06)
    end

    HUB.SetStatus(HUB.UI.Handles["Hatch Status"], string.format("Hatched %d egg(s) this pass", hatched))
end

function HUB.EquipPass()
    local toggle = HUB.UI.Handles["Auto Equip Best"]
    if not HUB.Enabled(toggle) then
        return
    end
    local now = os.clock()
    if now - HUB.Farm.EquipLast < 4 then
        return
    end

    local save = HUB.Save()
    if type(save) ~= "table" then
        return
    end

    local _, equipped = HUB.EquippedUids(save)
    local cap = HUB.Capacity()
    local topSet = HUB.TopBestPetUids(cap, save)
    local betterMissing = false
    for uid in pairs(topSet) do
        if not equipped[uid] then
            betterMissing = true
            break
        end
    end

    if not betterMissing and not HUB.Farm.EquipDirty then
        return
    end

    local ok, status = HUB.Invoke("RF/Haul/FetchWearBestStatus")
    if ok and status ~= false and status ~= nil then
        local wearOk, wearResult = HUB.Invoke("RF/Haul/WearBest")
        if HUB.Success(wearOk, wearResult) then
            HUB.Farm.EquipLast = now
            HUB.Farm.EquipDirty = false
            HUB.InvalidateSave()
            HUB.SetStatus(HUB.UI.Handles["Hatch Status"], "Wore the best earning set")
        else
            HUB.Farm.EquipLast = now
            HUB.SetStatus(HUB.UI.Handles["Hatch Status"], "Wear best was rejected")
        end
    else
        HUB.Farm.EquipDirty = false
    end
end

-- ============================================================================
-- FARM: AUTO SELL
-- ============================================================================

do
    local tab = HUB.UI.Tabs.Farm
    local section = tab:CreateSection({ Name = "Auto Sell", Expanded = false })
    HUB.UI.Sections.AutoSell = section

    HUB.UI.Text(section, {
        Name = "Sell Status",
        Text = "Idle",
    })

    HUB.UI.Text(section, {
        Name = "Egg Sell Preview",
        Text = "Egg matches - 0 eggs ($0)",
    })

    local sellToggle
    sellToggle = HUB.UI.Toggle(section, {
        Name = "Auto Sell Egg",
        Note = "Sell bag eggs that match your sell rules",
        Default = false,
        Callback = function()
            if sellToggle then
                HUB.ToggleLoop(sellToggle, 2.5, HUB.SellPass)
            end
        end,
    })

    HUB.UI.Dropdown(section, {
        Name = "Sell Egg Rule",
        Options = { "Rarity Only", "Value Only", "Rarity And Value", "Rarity Or Value", "Duplicates Only" },
        Default = "Rarity Only",
        Callback = function(value)
            HUB.Farm.Sell.Rule = HUB.DropdownValue(value, "Rarity Only")
        end,
    })

    local rarityOptions, rarityMap = HUB.RarityList()
    local eggMaxLabel = HUB.PickMaxRarityLabel(rarityOptions, rarityMap, 3)
    HUB.Farm.Sell.MaxRarity = rarityMap[eggMaxLabel] or 0

    HUB.UI.Dropdown(section, {
        Name = "Egg Max Rarity",
        Note = "Only sell eggs at or below this rarity. Any = no rarity cap",
        Options = rarityOptions,
        Default = eggMaxLabel,
        Callback = function(value)
            HUB.Farm.Sell.MaxRarity = rarityMap[HUB.DropdownValue(value, "Any")] or 0
        end,
    })

    HUB.ValueInput(section, {
        Name = "Sell Below Value",
        Note = "Only sell eggs worth less than this. 0 = no value cap",
        Default = "0",
        Callback = function(value)
            HUB.Farm.Sell.BelowValue = value
        end,
    })

    HUB.UI.Toggle(section, {
        Name = "Keep Mutated Eggs",
        Default = true,
        Callback = function(value)
            HUB.Farm.Sell.KeepMutated = value == true
        end,
    })

    HUB.UI.Toggle(section, {
        Name = "Keep Favorited",
        Default = true,
        Callback = function(value)
            HUB.Farm.Sell.KeepFavorited = value == true
            HUB.Farm.SellPets.KeepFavorited = value == true
        end,
    })

    HUB.UI.Toggle(section, {
        Name = "Keep Ready Eggs",
        Note = "Do not sell eggs that Auto Hatch can process",
        Default = true,
        Callback = function(value)
            HUB.Farm.Sell.KeepReady = value == true
        end,
    })

    local speciesOptions, speciesMap = HUB.SpeciesList()
    HUB.UI.Multi(section, {
        Name = "Blacklist Sell Eggs",
        Note = "Species that are never sold as eggs",
        Options = speciesOptions,
        Default = {},
        Callback = function(value)
            local selected = HUB.NormalizeMulti(value)
            local categories = {}
            for label in pairs(selected) do
                local category = speciesMap[label]
                if category then
                    categories[category] = true
                end
            end
            HUB.Farm.Sell.BlacklistCategories = categories
        end,
    })

    HUB.UI.Input(section, {
        Name = "Never Sell Egg Names",
        Note = "Comma separated egg names, e.g. Dragon, Phoenix",
        Placeholder = "Dragon, Phoenix",
        Default = "",
        Callback = function(value)
            local names = {}
            for name in string.gmatch(tostring(value or ""), "[^,]+") do
                local clean = string.lower((name:gsub("^%s+", ""):gsub("%s+$", "")))
                if clean ~= "" then
                    names[clean] = true
                end
            end
            HUB.Farm.Sell.BlacklistNames = names
        end,
    })

    HUB.UI.Button(section, {
        Name = "Sell Eggs Now",
        ButtonText = "Sell Eggs",
        ConfirmText = "Selling",
        Callback = function()
            HUB.Spawn(HUB.SellPass, true)
        end,
    })

    HUB.UI.Text(section, {
        Name = "Pet Sell Preview",
        Text = "Pet matches - 0 pets ($0)",
    })

    local petToggle
    petToggle = HUB.UI.Toggle(section, {
        Name = "Auto Sell Pet",
        Note = "Sell hatched pets that match your sell rules",
        Default = false,
        Callback = function()
            if petToggle then
                HUB.ToggleLoop(petToggle, 2.5, HUB.SellPetPass)
            end
        end,
    })

    HUB.UI.Dropdown(section, {
        Name = "Sell Pet Rule",
        Options = { "Rarity Only", "Value Only", "Rarity And Value", "Rarity Or Value", "Duplicates Only" },
        Default = "Rarity Only",
        Callback = function(value)
            HUB.Farm.SellPets.Rule = HUB.DropdownValue(value, "Rarity Only")
        end,
    })

    local petMaxLabel = HUB.PickMaxRarityLabel(rarityOptions, rarityMap, 3)
    HUB.Farm.SellPets.MaxRarity = rarityMap[petMaxLabel] or 0

    HUB.UI.Dropdown(section, {
        Name = "Pet Max Rarity",
        Note = "Only sell pets at or below this rarity. Any = no rarity cap",
        Options = rarityOptions,
        Default = petMaxLabel,
        Callback = function(value)
            HUB.Farm.SellPets.MaxRarity = rarityMap[HUB.DropdownValue(value, "Any")] or 0
        end,
    })

    HUB.ValueInput(section, {
        Name = "Pet Sell Value",
        Note = "Only sell pets worth less than this. 0 = no value cap",
        Default = "0",
        Callback = function(value)
            HUB.Farm.SellPets.BelowValue = value
        end,
    })

    HUB.UI.Toggle(section, {
        Name = "Keep Mutated Pets",
        Default = true,
        Callback = function(value)
            HUB.Farm.SellPets.KeepMutated = value == true
        end,
    })

    HUB.UI.Toggle(section, {
        Name = "Keep Best Pets",
        Note = "Protect your top earning pets (up to equip capacity) from selling",
        Default = true,
        Callback = function(value)
            HUB.Farm.SellPets.KeepBest = value == true
        end,
    })

    HUB.UI.Multi(section, {
        Name = "Blacklist Sell Pets",
        Note = "Species that are never sold as pets",
        Options = speciesOptions,
        Default = {},
        Callback = function(value)
            local selected = HUB.NormalizeMulti(value)
            local categories = {}
            for label in pairs(selected) do
                local category = speciesMap[label]
                if category then
                    categories[category] = true
                end
            end
            HUB.Farm.SellPets.BlacklistCategories = categories
        end,
    })

    HUB.UI.Input(section, {
        Name = "Never Sell Pet Names",
        Note = "Comma separated pet names to keep forever",
        Placeholder = "Dragon, Phoenix",
        Default = "",
        Callback = function(value)
            local names = {}
            for name in string.gmatch(tostring(value or ""), "[^,]+") do
                local clean = string.lower((name:gsub("^%s+", ""):gsub("%s+$", "")))
                if clean ~= "" then
                    names[clean] = true
                end
            end
            HUB.Farm.SellPets.BlacklistNames = names
        end,
    })

    HUB.UI.Button(section, {
        Name = "Sell Pets Now",
        ButtonText = "Sell Pets",
        ConfirmText = "Selling",
        Callback = function()
            HUB.Spawn(HUB.SellPetPass, true)
        end,
    })
end

function HUB.NameBlacklisted(category, namesTable)
    if type(namesTable) ~= "table" or next(namesTable) == nil then
        return false
    end
    local label = string.lower(HUB.EggName(category))
    local id = string.lower(tostring(category))
    for name in pairs(namesTable) do
        if label == name or id == name or string.find(label, name, 1, true) then
            return true
        end
    end
    return false
end

local function matchSellRule(rule, rarity, value, maxRarity, belowValue, dupIndex)
    local rarityMatch = maxRarity <= 0 or rarity <= maxRarity
    local valueMatch = belowValue > 0 and value < belowValue
    if rule == "Value Only" then
        return valueMatch
    elseif rule == "Rarity And Value" then
        return rarityMatch and valueMatch
    elseif rule == "Rarity Or Value" then
        return rarityMatch or valueMatch
    elseif rule == "Duplicates Only" then
        return (dupIndex or 1) > 1 and rarityMatch and (belowValue <= 0 or valueMatch)
    end
    return rarityMatch
end

function HUB.CollectSellEggs()
    local rules = HUB.Farm.Sell
    local carrying = HUB.CarryingUid()
    local bagEggs = HUB.OwnerEggs()
    local byCat = {}

    for uid, record in pairs(bagEggs) do
        if type(record) == "table" and record.Placement == nil and uid ~= carrying then
            local cat = HUB.RecordCategory(record)
            byCat[cat] = byCat[cat] or {}
            table.insert(byCat[cat], { Uid = uid, Record = record, Value = HUB.EggValue(record) })
        end
    end
    for _, list in pairs(byCat) do
        table.sort(list, function(a, b)
            return a.Value > b.Value
        end)
    end

    local list = {}
    local total = 0
    for _, catList in pairs(byCat) do
        for idx, item in ipairs(catList) do
            local record = item.Record
            local cat = HUB.RecordCategory(record)
            local rarity = HUB.RarityNumber(cat)
            local keep = false
            if rules.KeepFavorited and HUB.IsFavorited(record) then
                keep = true
            elseif rules.KeepMutated and HUB.HasMutations(record) then
                keep = true
            elseif rules.KeepReady and HUB.ReadyToHatch(item.Uid) then
                keep = true
            elseif HUB.NameBlacklisted(cat, rules.BlacklistNames) then
                keep = true
            elseif rules.BlacklistCategories and rules.BlacklistCategories[cat] then
                keep = true
            elseif not matchSellRule(rules.Rule, rarity, item.Value, rules.MaxRarity, rules.BelowValue, idx) then
                keep = true
            end
            if not keep then
                table.insert(list, item.Uid)
                total += HUB.SellPrice(record)
            end
        end
    end
    return list, total
end

function HUB.CollectSellPets()
    local rules = HUB.Farm.SellPets
    local save = HUB.Save()
    local inventory = HUB.InventoryRecords()
    if next(inventory) == nil then
        return {}, 0
    end

    local _, equipped = HUB.EquippedUids(save)
    local topBest = rules.KeepBest and HUB.TopBestPetUids(HUB.Capacity(), save) or {}
    local slotSet = HUB.FusionSlotData(save)
    local locked = HUB.FusionLockedSet(save)
    local byCat = {}

    for uid, record in pairs(inventory) do
        if type(record) == "table" then
            local cat = HUB.RecordCategory(record)
            byCat[cat] = byCat[cat] or {}
            table.insert(byCat[cat], { Uid = uid, Record = record, Value = HUB.EggValue(record) })
        end
    end
    for _, list in pairs(byCat) do
        table.sort(list, function(a, b)
            return a.Value > b.Value
        end)
    end

    local list = {}
    local total = 0
    for _, catList in pairs(byCat) do
        for idx, item in ipairs(catList) do
            local uid = item.Uid
            local record = item.Record
            local cat = HUB.RecordCategory(record)
            local rarity = HUB.RarityNumber(cat)
            local keep = false
            if equipped[uid] ~= nil or slotSet[uid] or locked[uid] or record.InFuse == true or topBest[uid] then
                keep = true
            elseif rules.KeepFavorited and HUB.IsFavorited(record) then
                keep = true
            elseif rules.KeepMutated and HUB.HasMutations(record) then
                keep = true
            elseif HUB.NameBlacklisted(cat, rules.BlacklistNames) then
                keep = true
            elseif rules.BlacklistCategories and rules.BlacklistCategories[cat] then
                keep = true
            elseif not matchSellRule(rules.Rule, rarity, item.Value, rules.MaxRarity, rules.BelowValue, idx) then
                keep = true
            end
            if not keep then
                table.insert(list, uid)
                total += HUB.PetSalePrice(record)
            end
        end
    end
    return list, total
end

local function fireSellBatches(eggUids, assetUids)
    local totalEggs = #eggUids
    local totalAssets = #assetUids
    local maxLen = math.max(totalEggs, totalAssets)
    local idx = 1
    while idx <= maxLen do
        local eBatch, aBatch = {}, {}
        for i = idx, idx + 49 do
            if eggUids[i] then
                table.insert(eBatch, eggUids[i])
            end
            if assetUids[i] then
                table.insert(aBatch, assetUids[i])
            end
        end
        local ok = HUB.Fire("RE/PetSatchel/SellSelection", { Eggs = eBatch, Assets = aBatch })
        if not ok then
            return false
        end
        idx += 50
        if idx <= maxLen then
            task.wait(0.28)
        end
    end
    return true
end

function HUB.SellPass(manual)
    local toggle = HUB.UI.Handles["Auto Sell Egg"]
    if not manual and not HUB.Enabled(toggle) then
        return
    end
    local batch, total = HUB.CollectSellEggs()
    HUB.SetStatus(HUB.UI.Handles["Egg Sell Preview"], string.format(
        "Egg matches - %d egg(s) (%s)",
        #batch,
        HUB.FormatMoney(total)
    ))
    if #batch == 0 then
        HUB.SetStatus(HUB.UI.Handles["Sell Status"], "No eggs matched the sell rules")
        return
    end
    HUB.SetStatus(HUB.UI.Handles["Sell Status"], string.format("Selling %d egg(s) (%s)", #batch, HUB.FormatMoney(total)))
    if fireSellBatches(batch, {}) then
        task.wait(0.25)
        HUB.InvalidateSave()
        HUB.SetStatus(HUB.UI.Handles["Sell Status"], string.format("Sold %d egg(s)", #batch))
    else
        HUB.SetStatus(HUB.UI.Handles["Sell Status"], "Egg sell request failed")
    end
end

function HUB.SellPetPass(manual)
    local toggle = HUB.UI.Handles["Auto Sell Pet"]
    if not manual and not HUB.Enabled(toggle) then
        return
    end
    local batch, total = HUB.CollectSellPets()
    HUB.SetStatus(HUB.UI.Handles["Pet Sell Preview"], string.format(
        "Pet matches - %d pet(s) (%s)",
        #batch,
        HUB.FormatMoney(total)
    ))
    if #batch == 0 then
        HUB.SetStatus(HUB.UI.Handles["Sell Status"], "No pets matched the sell rules")
        return
    end
    HUB.SetStatus(HUB.UI.Handles["Sell Status"], string.format("Selling %d pet(s) (%s)", #batch, HUB.FormatMoney(total)))
    if fireSellBatches({}, batch) then
        task.wait(0.25)
        HUB.InvalidateSave()
        HUB.SetStatus(HUB.UI.Handles["Sell Status"], string.format("Sold %d pet(s)", #batch))
    else
        HUB.SetStatus(HUB.UI.Handles["Sell Status"], "Pet sell request failed")
    end
end

-- ============================================================================
-- FARM: AUTO FUSE MACHINE
-- ============================================================================

do
    local tab = HUB.UI.Tabs.Farm
    local section = tab:CreateSection({ Name = "Auto Fuse Machine", Expanded = false })
    HUB.UI.Sections.AutoFuse = section

    HUB.UI.Text(section, {
        Name = "Fuse Status",
        Text = "Idle",
    })

    HUB.UI.Text(section, {
        Name = "Fuse Preview",
        Text = "Machine is empty",
    })

    local fuseToggle
    fuseToggle = HUB.UI.Toggle(section, {
        Name = "Auto Fuse Machine",
        Note = "Load fodder pets, start the fuse and reveal the result",
        Default = false,
        Callback = function()
            if fuseToggle then
                HUB.ToggleLoop(fuseToggle, 1.5, HUB.FusePass)
            end
        end,
    })

    HUB.UI.Dropdown(section, {
        Name = "Fuse Priority Mode",
        Note = "Which pets are used as fusion fodder",
        Options = { "Lowest Rarity First", "Highest Rarity First", "Most Copies First", "Lowest Value First" },
        Default = "Lowest Rarity First",
        Callback = function(value)
            HUB.Farm.Fuse.Priority = HUB.DropdownValue(value, "Lowest Rarity First")
        end,
    })

    HUB.UI.Dropdown(section, {
        Name = "Pets To Use",
        Note = "Order used to pick pets inside the chosen species",
        Options = { "Lowest To Highest", "Highest To Lowest" },
        Default = "Lowest To Highest",
        Callback = function(value)
            HUB.Farm.Fuse.PetsToUse = HUB.DropdownValue(value, "Lowest To Highest")
        end,
    })

    local fuseRarityOptions, fuseRarityMap = HUB.RarityList()
    local fuseMaxLabel = HUB.PickMaxRarityLabel(fuseRarityOptions, fuseRarityMap, 6)
    HUB.Farm.Fuse.MaxRarity = fuseRarityMap[fuseMaxLabel] or 0

    HUB.UI.Dropdown(section, {
        Name = "Max Rarity to Fuse",
        Options = fuseRarityOptions,
        Default = fuseMaxLabel,
        Callback = function(value)
            HUB.Farm.Fuse.MaxRarity = fuseRarityMap[HUB.DropdownValue(value, "Any")] or 0
        end,
    })

    local fuseSpeciesOptions, fuseSpeciesMap = HUB.SpeciesList()
    HUB.UI.Multi(section, {
        Name = "Specific Species to Fuse",
        Note = "Leave empty to use every species",
        Options = fuseSpeciesOptions,
        Default = {},
        Callback = function(value)
            local selected = HUB.NormalizeMulti(value)
            local categories = {}
            for label in pairs(selected) do
                local category = fuseSpeciesMap[label]
                if category then
                    categories[category] = true
                end
            end
            HUB.Farm.Fuse.Categories = categories
        end,
    })

    HUB.UI.Toggle(section, {
        Name = "Fuse Duplicates Only",
        Note = "Only use pets you own at least 4 copies of (or 2+)",
        Default = false,
        Callback = function(value)
            HUB.Farm.Fuse.DuplicatesOnly = value == true
        end,
    })

    HUB.UI.Toggle(section, {
        Name = "Skip Mutated Pets",
        Note = "Never use mutated pets as fusion fodder",
        Default = true,
        Callback = function(value)
            HUB.Farm.Fuse.KeepMutated = value == true
        end,
    })

    HUB.UI.Toggle(section, {
        Name = "Keep Best Pets (Fuse)",
        Note = "Protect your top earning pets from being consumed",
        Default = true,
        Callback = function(value)
            HUB.Farm.Fuse.KeepBest = value == true
        end,
    })

    HUB.UI.Toggle(section, {
        Name = "Eject Incomplete Slots",
        Note = "Eject loaded fodder when there is not enough to finish a fuse",
        Default = true,
        Callback = function(value)
            HUB.Farm.Fuse.EjectIncomplete = value == true
        end,
    })

    HUB.UI.Button(section, {
        Name = "Fuse Now",
        ButtonText = "Fuse",
        ConfirmText = "Fusing",
        Callback = function()
            HUB.Spawn(HUB.FusePass, true)
        end,
    })
end

function HUB.FusionSlotData(save)
    local slots = type(save) == "table" and save.FusionSlots or nil
    local set, list = {}, {}
    if type(slots) ~= "table" then
        return set, list
    end
    for i = 1, 3 do
        local v = slots[i]
        if type(v) == "string" and not set[v] then
            set[v] = true
            table.insert(list, v)
        elseif type(v) == "table" and type(v.Uid or v.uid) == "string" then
            local uid = v.Uid or v.uid
            if not set[uid] then
                set[uid] = true
                table.insert(list, uid)
            end
        end
    end
    for key, value in pairs(slots) do
        local uid = type(value) == "string" and value
            or (type(value) == "table" and (value.Uid or value.uid))
            or (value == true and type(key) == "string" and key)
            or nil
        if type(uid) == "string" and not set[uid] then
            set[uid] = true
            table.insert(list, uid)
        end
    end
    return set, list
end

function HUB.FusionLockedSet(save)
    local locked = type(save) == "table" and save.FusionLocked or nil
    local set = {}
    if type(locked) ~= "table" then
        return set
    end
    for key, value in pairs(locked) do
        if type(value) == "string" then
            set[value] = true
        elseif value == true and type(key) == "string" then
            set[key] = true
        elseif type(value) == "table" and type(value.Uid) == "string" then
            set[value.Uid] = true
        end
    end
    return set
end

function HUB.FuseRequired()
    local kernel = HUB.Modules.FuseKernel
    if type(kernel) == "table" then
        for _, field in ipairs({ "SlotCount", "RequiredPets", "Required", "PetCount", "Slots" }) do
            local value = tonumber(kernel[field])
            if value and value > 0 then
                return math.floor(value)
            end
        end
    end
    return 3
end

function HUB.FusePass(manual)
    local toggle = HUB.UI.Handles["Auto Fuse Machine"]
    if not manual and not HUB.Enabled(toggle) then
        return
    end
    local fuse = HUB.Farm.Fuse
    if fuse.Busy then
        return
    end

    local save = HUB.Save()
    if type(save) ~= "table" then
        HUB.SetStatus(HUB.UI.Handles["Fuse Status"], "Waiting for save data")
        return
    end

    if save.FusionEggReward then
        local ok, result = HUB.Invoke("RF/Fusery/FinishReveal")
        if HUB.Success(ok, result) then
            HUB.InvalidateSave()
            HUB.SetStatus(HUB.UI.Handles["Fuse Status"], "Revealed the fusion reward")
            HUB.Notify("Fusion", "Fusion reward revealed!", 5)
            if HUB.Webhook.Fuse then
                if type(result) == "table" and (result.AssetCategory or result.Category) then
                    HUB.WebhookEmbedEgg("Fusion Reward Revealed", result.AssetCategory or result.Category, result.AssetScale or result.Scale or 1, result.Mutations or {}, "Fusion", false)
                else
                    HUB.WebhookSend("**Fusion Complete**\nA fusion reward was revealed.")
                end
            end
        else
            HUB.SetStatus(HUB.UI.Handles["Fuse Status"], "Could not reveal the fusion reward")
        end
        return
    end

    if save.FusionLocked == true then
        local dur = tonumber(save.FusionDuration) or 0
        local rem = dur > 1e9 and (dur - workspace:GetServerTimeNow()) or dur
        if rem <= 0 then
            local ok, result = HUB.Invoke("RF/Fusery/FinishReveal")
            if HUB.Success(ok, result) then
                HUB.InvalidateSave()
                HUB.SetStatus(HUB.UI.Handles["Fuse Status"], "Fusion finished & revealed")
                return
            end
        end
        HUB.SetStatus(HUB.UI.Handles["Fuse Status"], rem > 0 and ("Fusing - " .. HUB.FormatTime(rem) .. " left") or "Fusing - waiting for egg")
        return
    end

    local slotSet, slotList = HUB.FusionSlotData(save)
    local locked = HUB.FusionLockedSet(save)
    local required = HUB.FuseRequired()

    if #slotList >= required then
        fuse.Busy = true
        HUB.SetStatus(HUB.UI.Handles["Fuse Status"], "Starting the fuse")
        local ok, result = HUB.Invoke("RF/Fusery/BeginFuse")
        if HUB.Success(ok, result) then
            HUB.InvalidateSave()
            task.wait(0.6)
            local latestSave = HUB.Save()
            if latestSave and latestSave.FusionEggReward then
                local revealOk, revealResult = HUB.Invoke("RF/Fusery/FinishReveal")
                if HUB.Success(revealOk, revealResult) then
                    HUB.InvalidateSave()
                    HUB.SetStatus(HUB.UI.Handles["Fuse Status"], "Fusion complete")
                    HUB.Notify("Fusion", "Fusion completed!", 5)
                end
            else
                HUB.SetStatus(HUB.UI.Handles["Fuse Status"], "Fuse started - waiting for timer")
            end
        else
            HUB.SetStatus(HUB.UI.Handles["Fuse Status"], "Fuse rejected, ejecting fodder")
            for _, uid in ipairs(slotList) do
                if not locked[uid] then
                    pcall(HUB.Invoke, "RF/Fusery/EjectPet", uid)
                    task.wait(0.15)
                end
            end
            HUB.InvalidateSave()
        end
        fuse.Busy = false
        return
    end

    local inventory = HUB.InventoryRecords()
    local _, equipped = HUB.EquippedUids(save)
    local topBest = fuse.KeepBest and HUB.TopBestPetUids(HUB.Capacity(), save) or {}

    local function eligibleRecord(uid, record, allowLoadedSlot)
        if type(record) ~= "table" or locked[uid] or equipped[uid] ~= nil or topBest[uid] then
            return false
        end
        if not allowLoadedSlot and slotSet[uid] then
            return false
        end
        if record.InFuse == true or HUB.IsFavorited(record) then
            return false
        end
        if fuse.KeepMutated and HUB.HasMutations(record) then
            return false
        end
        local category = HUB.RecordCategory(record)
        if next(fuse.Categories) ~= nil and not fuse.Categories[category] then
            return false
        end
        local rarity = HUB.RarityNumber(category)
        if fuse.MaxRarity > 0 and rarity > fuse.MaxRarity then
            return false
        end
        return true
    end

    local groups = {}
    for uid, record in pairs(inventory) do
        if not slotSet[uid] and eligibleRecord(uid, record, false) then
            local category = HUB.RecordCategory(record)
            groups[category] = groups[category] or {}
            table.insert(groups[category], {
                Uid = uid,
                Value = HUB.EggValue(record),
                Rarity = HUB.RarityNumber(category),
                Scale = HUB.RecordScale(record),
            })
        end
    end

    if fuse.DuplicatesOnly then
        for category, list in pairs(groups) do
            if #list <= required then
                -- Keep at least 1 copy when DuplicatesOnly is enabled
                groups[category] = nil
            else
                table.remove(list, 1)
            end
        end
    end

    local function ejectSlots(reason)
        for _, uid in ipairs(slotList) do
            if not locked[uid] then
                pcall(HUB.Invoke, "RF/Fusery/EjectPet", uid)
                task.wait(0.15)
            end
        end
        HUB.InvalidateSave()
        HUB.SetStatus(HUB.UI.Handles["Fuse Status"], reason)
    end

    local function sortGroup(list)
        table.sort(list, function(a, b)
            if a.Value ~= b.Value then
                if fuse.PetsToUse == "Highest To Lowest" then
                    return a.Value > b.Value
                end
                return a.Value < b.Value
            end
            return a.Uid < b.Uid
        end)
    end

    local needed = required - #slotList
    local pool = nil
    local chosenCat = nil

    if #slotList > 0 then
        local slotCategory = nil
        local slotsValid = true
        for _, uid in ipairs(slotList) do
            local record = inventory[uid]
            local category = type(record) == "table" and HUB.RecordCategory(record) or nil
            if not category or not eligibleRecord(uid, record, true) then
                slotsValid = false
                break
            end
            if slotCategory == nil then
                slotCategory = category
            elseif slotCategory ~= category then
                slotsValid = false
                break
            end
        end

        if not slotsValid then
            if fuse.EjectIncomplete then
                ejectSlots("Ejected incompatible fusion slots")
            else
                HUB.SetStatus(HUB.UI.Handles["Fuse Status"], "Fusion slots cannot finish a fuse")
            end
            return
        end

        pool = groups[slotCategory] or {}
        chosenCat = slotCategory
        if #pool < needed then
            if fuse.EjectIncomplete then
                ejectSlots("Ejected incomplete fusion slots")
            else
                HUB.SetStatus(HUB.UI.Handles["Fuse Status"], string.format(
                    "Waiting for %d more %s",
                    math.max(0, needed - #pool),
                    HUB.EggName(slotCategory)
                ))
            end
            return
        end
    else
        local bestCategory = nil
        local bestScore = nil

        local function betterScore(a, b)
            for idx = 1, math.max(#a, #b) do
                local l, r = a[idx] or 0, b[idx] or 0
                if l ~= r then
                    return l < r
                end
            end
            return false
        end

        for category, list in pairs(groups) do
            if #list >= required then
                local rarity = list[1].Rarity
                local total = 0
                for _, entry in ipairs(list) do
                    total += entry.Value
                end
                local key
                if fuse.Priority == "Highest Rarity First" then
                    key = { -rarity, -#list }
                elseif fuse.Priority == "Most Copies First" then
                    key = { -#list, rarity }
                elseif fuse.Priority == "Lowest Value First" then
                    key = { total / #list, rarity }
                else
                    key = { rarity, -#list }
                end
                if not bestScore or betterScore(key, bestScore) or (not betterScore(bestScore, key) and category < bestCategory) then
                    bestCategory = category
                    bestScore = key
                end
            end
        end

        if not bestCategory then
            HUB.SetStatus(HUB.UI.Handles["Fuse Status"], "No 3 matching pets available to fuse")
            HUB.SetStatus(HUB.UI.Handles["Fuse Preview"], "No eligible 3-pet set")
            return
        end

        pool = groups[bestCategory]
        chosenCat = bestCategory
    end

    sortGroup(pool)
    HUB.SetStatus(HUB.UI.Handles["Fuse Preview"], string.format(
        "Next fuse: 3x %s (%s)",
        HUB.EggName(chosenCat),
        HUB.RarityName(chosenCat)
    ))

    local loaded = 0
    for index = 1, math.min(needed, #pool) do
        if not manual and not HUB.Enabled(toggle) then
            break
        end
        local candidate = pool[index]
        local ok, result = HUB.Invoke("RF/Fusery/LoadPet", candidate.Uid)
        if HUB.Success(ok, result) then
            loaded += 1
            task.wait(0.25)
        else
            break
        end
    end

    HUB.InvalidateSave()
    HUB.SetStatus(HUB.UI.Handles["Fuse Status"], string.format(
        "Loaded %d fodder pet(s) - %d/%d slots",
        loaded,
        #slotList + loaded,
        required
    ))
end

-- ============================================================================
-- FARM: AUTO FAVORITE
-- ============================================================================

do
    local tab = HUB.UI.Tabs.Farm
    local section = tab:CreateSection({ Name = "Auto Favorite", Expanded = false })
    HUB.UI.Sections.AutoFavorite = section

    HUB.UI.Text(section, {
        Name = "Favorite Status",
        Text = "Idle",
    })

    HUB.UI.Text(section, {
        Name = "Favorite Preview",
        Text = "Favorite matches - 0 pets",
    })

    local favoriteToggle
    favoriteToggle = HUB.UI.Toggle(section, {
        Name = "Auto Favorite Pet",
        Note = "Favorite pets that match your rules so they cannot be sold or fused",
        Default = false,
        Callback = function()
            if favoriteToggle then
                HUB.ToggleLoop(favoriteToggle, 3.5, HUB.FavoritePass)
            end
        end,
    })

    HUB.UI.Dropdown(section, {
        Name = "Favorite Rule",
        Options = { "All Rules", "Any Rule" },
        Default = "All Rules",
        Callback = function(value)
            HUB.Farm.Favorite.Mode = HUB.DropdownValue(value, "All Rules")
        end,
    })

    local rarityOptions, rarityMap = HUB.RarityList()
    HUB.UI.Dropdown(section, {
        Name = "Favorite Min Rarity",
        Options = rarityOptions,
        Default = rarityOptions[1],
        Callback = function(value)
            HUB.Farm.Favorite.MinRarity = rarityMap[HUB.DropdownValue(value, "Any")] or 0
        end,
    })

    HUB.ValueInput(section, {
        Name = "Favorite Min Value",
        Note = "0 disables this rule",
        Default = "0",
        Callback = function(value)
            HUB.Farm.Favorite.MinValue = value
        end,
    })

    HUB.UI.Toggle(section, {
        Name = "Require Mutation",
        Default = false,
        Callback = function(value)
            HUB.Farm.Favorite.RequireMutation = value == true
        end,
    })

    local mutationOptions, mutationMap = HUB.MutationOptions()
    HUB.UI.Multi(section, {
        Name = "Favorite Mutations",
        Note = "Favorite pets that have any of these mutations",
        Options = mutationOptions,
        Default = {},
        Callback = function(value)
            local selected = HUB.NormalizeMulti(value)
            local mutations = {}
            for label in pairs(selected) do
                local id = mutationMap[label]
                if id then
                    mutations[id] = true
                end
            end
            HUB.Farm.Favorite.Mutations = mutations
        end,
    })

    local favoriteSpeciesOptions, favoriteSpeciesMap = HUB.SpeciesList()
    HUB.UI.Multi(section, {
        Name = "Always Favorite Species",
        Note = "Always favorite these species regardless of other rules",
        Options = favoriteSpeciesOptions,
        Default = {},
        Callback = function(value)
            local selected = HUB.NormalizeMulti(value)
            local species = {}
            for label in pairs(selected) do
                local category = favoriteSpeciesMap[label]
                if category then
                    species[category] = true
                end
            end
            HUB.Farm.Favorite.Species = species
        end,
    })

    HUB.UI.Input(section, {
        Name = "Always Favorite Names",
        Note = "Comma separated names that are always favorited",
        Placeholder = "Dragon, Phoenix",
        Default = "",
        Callback = function(value)
            local names = {}
            for name in string.gmatch(tostring(value or ""), "[^,]+") do
                local clean = string.lower((name:gsub("^%s+", ""):gsub("%s+$", "")))
                if clean ~= "" then
                    names[clean] = true
                end
            end
            HUB.Farm.Favorite.Names = names
        end,
    })

    HUB.UI.Toggle(section, {
        Name = "Auto Favorite Equipped",
        Note = "Also favorite every currently equipped pet",
        Default = false,
        Callback = function(value)
            HUB.Farm.Favorite.Equipped = value == true
        end,
    })

    HUB.UI.Toggle(section, {
        Name = "Auto Unfavorite Equipped",
        Note = "Unfavorite equipped pets so they can be sold or fused",
        Default = false,
        Callback = function(value)
            HUB.Farm.Favorite.UnfavoriteEquipped = value == true
        end,
    })

    HUB.UI.Button(section, {
        Name = "Favorite Equipped Now",
        ButtonText = "Favorite",
        ConfirmText = "Favorited",
        Callback = function()
            HUB.Spawn(function()
                local equipped = HUB.EquippedUids()
                local count = 0
                for _, uid in ipairs(equipped) do
                    if HUB.FavoriteWrite(uid, true) then
                        count += 1
                    end
                    task.wait(0.03)
                end
                HUB.InvalidateSave()
                HUB.Notify("Favorite", string.format("Favorited %d equipped pet(s)", count), 5)
            end)
        end,
    })

    HUB.UI.Button(section, {
        Name = "Unfavorite Equipped Now",
        ButtonText = "Unfavorite",
        ConfirmText = "Unfavorited",
        Callback = function()
            HUB.Spawn(function()
                local equipped = HUB.EquippedUids()
                local count = 0
                for _, uid in ipairs(equipped) do
                    if HUB.FavoriteWrite(uid, false) then
                        count += 1
                    end
                    task.wait(0.03)
                end
                HUB.InvalidateSave()
                HUB.Notify("Favorite", string.format("Unfavorited %d equipped pet(s)", count), 5)
            end)
        end,
    })

    HUB.UI.Button(section, {
        Name = "Favorite Pets Now",
        ButtonText = "Favorite",
        ConfirmText = "Favorited",
        Callback = function()
            HUB.Spawn(HUB.FavoritePass, true)
        end,
    })
end

function HUB.FavoriteWrite(uid, state)
    local remote = HUB.GetRemote("RE/PetSatchel/WriteFavourite")
    if remote and remote:IsA("RemoteFunction") then
        local ok = pcall(function()
            remote:InvokeServer(uid, state)
        end)
        return ok
    end
    return HUB.Fire("RE/PetSatchel/WriteFavourite", uid, state)
end

function HUB.FavoriteMatch(record)
    local rules = HUB.Farm.Favorite
    local category = HUB.RecordCategory(record)
    local rarity = HUB.RarityNumber(category)
    local value = HUB.EggValue(record)
    local name = string.lower(HUB.EggName(category))

    -- Override lists always match immediately without constraining All Rules
    if next(rules.Species) ~= nil and rules.Species[category] then
        return true
    end
    if next(rules.Names) ~= nil then
        for wanted in pairs(rules.Names) do
            if name == wanted or string.find(name, wanted, 1, true) then
                return true
            end
        end
    end

    local active = 0
    local matched = 0

    if rules.MinRarity > 0 then
        active += 1
        if rarity >= rules.MinRarity then
            matched += 1
        end
    end
    if rules.MinValue > 0 then
        active += 1
        if value >= rules.MinValue then
            matched += 1
        end
    end
    if rules.RequireMutation then
        active += 1
        if HUB.HasMutations(record) then
            matched += 1
        end
    end
    if next(rules.Mutations) ~= nil then
        active += 1
        for id in pairs(rules.Mutations) do
            if HUB.HasMutation(record, id) then
                matched += 1
                break
            end
        end
    end

    if active == 0 then
        if next(rules.Species) ~= nil or next(rules.Names) ~= nil then
            return false
        end
        return false, "No favorite rules are set"
    end
    if rules.Mode == "Any Rule" then
        return matched > 0
    end
    return matched >= active
end

function HUB.FavoritePass(manual)
    local toggle = HUB.UI.Handles["Auto Favorite Pet"]
    if not manual and not HUB.Enabled(toggle) then
        return
    end

    local records = HUB.InventoryRecords()
    if next(records) == nil then
        records = HUB.OwnerEggs()
    end

    local matches = {}
    local reasonMsg = nil
    for uid, record in pairs(records) do
        if type(record) == "table" and not HUB.IsFavorited(record) then
            local should, reason = HUB.FavoriteMatch(record)
            if should then
                table.insert(matches, uid)
            elseif reason then
                reasonMsg = reason
            end
        end
    end

    HUB.SetStatus(HUB.UI.Handles["Favorite Preview"], string.format("Favorite matches - %d pet(s)", #matches))

    local favorites = 0
    for _, uid in ipairs(matches) do
        if HUB.FavoriteWrite(uid, true) then
            favorites += 1
        end
        task.wait(0.03)
    end

    local now = os.clock()
    if HUB.Farm.Favorite.UnfavoriteEquipped and now - (HUB.Farm.Favorite.LastUnfavoriteEquipped or 0) > 20 then
        local equipped = HUB.EquippedUids()
        if #equipped > 0 then
            local removed = 0
            for _, uid in ipairs(equipped) do
                if HUB.FavoriteWrite(uid, false) then
                    removed += 1
                end
                task.wait(0.03)
            end
            HUB.Farm.Favorite.LastUnfavoriteEquipped = now
            if removed > 0 then
                HUB.SetStatus(HUB.UI.Handles["Favorite Status"], string.format("Unfavorited %d equipped pet(s)", removed))
            end
        end
    elseif HUB.Farm.Favorite.Equipped and now - (HUB.Farm.Favorite.LastFavoriteEquipped or 0) > 20 then
        local equipped = HUB.EquippedUids()
        if #equipped > 0 then
            for _, uid in ipairs(equipped) do
                HUB.FavoriteWrite(uid, true)
                task.wait(0.03)
            end
            HUB.Farm.Favorite.LastFavoriteEquipped = now
        end
    end

    if favorites > 0 then
        HUB.InvalidateSave()
        HUB.SetStatus(HUB.UI.Handles["Favorite Status"], string.format("Favorited %d pet(s)", favorites))
    elseif reasonMsg then
        HUB.SetStatus(HUB.UI.Handles["Favorite Status"], reasonMsg)
    else
        HUB.SetStatus(HUB.UI.Handles["Favorite Status"], "All matching pets are already favorited")
    end
end

-- ============================================================================
-- FARM: AUTO RIFT & BOSS
-- ============================================================================

do
    local tab = HUB.UI.Tabs.Farm
    local section = tab:CreateSection({ Name = "Auto Rift & Boss", Expanded = false })
    HUB.UI.Sections.AutoRift = section

    HUB.UI.Text(section, {
        Name = "Rift Status",
        Text = "Idle",
    })

    local riftToggle
    riftToggle = HUB.UI.Toggle(section, {
        Name = "Auto Rift Sacrifice",
        Note = "Trade required hatched pets, reroll recipe and claim rift rewards",
        Default = false,
        Callback = function()
            if riftToggle then
                HUB.ToggleLoop(riftToggle, 4, HUB.RiftPass)
            end
        end,
    })

    HUB.UI.Toggle(section, {
        Name = "Rift Auto Trade-In",
        Default = true,
        Callback = function(value)
            HUB.Farm.Rift.TradeIn = value == true
        end,
    })

    HUB.UI.Toggle(section, {
        Name = "Auto Reroll Rift Recipe",
        Default = false,
        Callback = function(value)
            HUB.Farm.Rift.Refresh = value == true
        end,
    })

    HUB.UI.Toggle(section, {
        Name = "Rift Auto Claim",
        Default = true,
        Callback = function(value)
            HUB.Farm.Rift.Claim = value == true
        end,
    })

    HUB.UI.Toggle(section, {
        Name = "Place Rift Recipe Eggs",
        Note = "Automatically prioritize placing bag eggs required by the Rift",
        Default = false,
        Callback = function(value)
            HUB.Farm.Rift.PlaceRecipe = value == true
        end,
    })

    HUB.UI.Toggle(section, {
        Name = "Hatch Rift Recipe Eggs",
        Note = "Automatically hatch ready pen eggs needed for the Rift recipe",
        Default = false,
        Callback = function(value)
            HUB.Farm.Rift.HatchRecipe = value == true
            if value and HUB.UI.Handles["Auto Hatch"] then
                HUB.ToggleLoop(HUB.UI.Handles["Auto Hatch"], 0.55, HUB.HatchPass)
            end
        end,
    })

    HUB.UI.Dropdown(section, {
        Name = "Rift Trade Priority",
        Note = "Which pets are sacrificed when a requirement matches several",
        Options = { "Lowest Value", "Highest Value", "Lowest Rarity", "Highest Rarity" },
        Default = "Lowest Value",
        Callback = function(value)
            HUB.Farm.Rift.Priority = HUB.DropdownValue(value, "Lowest Value")
        end,
    })

    local riftRarityOptions, riftRarityMap = HUB.RarityList()
    HUB.UI.Dropdown(section, {
        Name = "Rift Max Rarity",
        Note = "Never sacrifice pets above this rarity. Any = no cap",
        Options = riftRarityOptions,
        Default = riftRarityOptions[1],
        Callback = function(value)
            HUB.Farm.Rift.MaxRarity = riftRarityMap[HUB.DropdownValue(value, "Any")] or 0
        end,
    })

    HUB.UI.Toggle(section, {
        Name = "Rift Protect Mutated",
        Note = "Keep mutated pets out of rift sacrifices",
        Default = true,
        Callback = function(value)
            HUB.Farm.Rift.ProtectMutated = value == true
        end,
    })

    HUB.UI.Button(section, {
        Name = "Rift Now",
        ButtonText = "Rift",
        ConfirmText = "Working",
        Callback = function()
            HUB.Spawn(HUB.RiftPass, true)
        end,
    })

    HUB.UI.Text(section, {
        Name = "Boss Shop Status",
        Text = "Open the boss shop to read your tokens",
    })

    local bossToggle
    bossToggle = HUB.UI.Toggle(section, {
        Name = "Auto Buy Boss Shop",
        Note = "Spend boss tokens on the selected shop items",
        Default = false,
        Callback = function()
            if bossToggle then
                HUB.ToggleLoop(bossToggle, 6, HUB.BossPass)
            end
        end,
    })

    local bossShopMap = {
        ["Mutation Consumable"] = "MutationConsumable",
        ["2x Cash Booster"] = "CashBooster",
        ["2x Treadmill Booster"] = "TreadmillBooster",
        ["1.25x Speed"] = "SpeedBoost",
    }
    HUB.UI.Multi(section, {
        Name = "Boss Shop Items",
        Options = { "Mutation Consumable", "2x Cash Booster", "2x Treadmill Booster", "1.25x Speed" },
        Default = { "Mutation Consumable" },
        Callback = function(value)
            local selected = HUB.NormalizeMulti(value)
            local items = {}
            for label in pairs(selected) do
                local id = bossShopMap[label]
                if id then
                    items[id] = true
                end
            end
            HUB.Farm.Boss.Items = items
        end,
    })

    HUB.UI.Slider(section, {
        Name = "Keep Boss Tokens",
        Note = "Stop buying once the balance would drop below this value",
        Min = 0,
        Max = 20000,
        Default = 0,
        Increment = 50,
        Callback = function(value)
            HUB.Farm.Boss.Keep = math.floor(tonumber(value) or 0)
        end,
    })

    HUB.UI.Button(section, {
        Name = "Buy Boss Items Now",
        ButtonText = "Buy",
        ConfirmText = "Bought",
        Callback = function()
            HUB.Spawn(HUB.BossPass, true)
        end,
    })

    HUB.UI.Text(section, {
        Name = "Mutation Status",
        Text = "Fractured mutation idle",
    })

    local fracturedToggle
    fracturedToggle = HUB.UI.Toggle(section, {
        Name = "Auto Use Fractured Mutation",
        Note = "Use a MutationConsumable on your highest value placed egg without Fractured",
        Default = false,
        Callback = function()
            if fracturedToggle then
                HUB.ToggleLoop(fracturedToggle, 8, HUB.FracturedPass)
            end
        end,
    })

    local fracturedRarityOptions, fracturedRarityMap = HUB.RarityList()
    HUB.UI.Dropdown(section, {
        Name = "Mutation Min Rarity",
        Options = fracturedRarityOptions,
        Default = fracturedRarityOptions[1],
        Callback = function(value)
            HUB.Farm.Boss.FracturedMinRarity = fracturedRarityMap[HUB.DropdownValue(value, "Any")] or 0
        end,
    })

    HUB.ValueInput(section, {
        Name = "Min Mutation Value",
        Note = "Skip eggs worth less than this for Fractured (0 = off)",
        Default = "0",
        Callback = function(value)
            HUB.Farm.Boss.FracturedMinValue = value
        end,
    })

    HUB.UI.Dropdown(section, {
        Name = "Mutation Priority",
        Note = "Which placed egg receives the next Fractured mutation",
        Options = { "Highest Value", "Best Rarity", "Lowest Value", "Worst Rarity" },
        Default = "Highest Value",
        Callback = function(value)
            HUB.Farm.Boss.FracturedPriority = HUB.DropdownValue(value, "Highest Value")
        end,
    })

    local fracturedSpeciesOptions, fracturedSpeciesMap = HUB.SpeciesList()
    HUB.UI.Multi(section, {
        Name = "Mutation Target Eggs",
        Note = "Leave empty to allow every species",
        Options = fracturedSpeciesOptions,
        Default = {},
        Callback = function(value)
            local selected = HUB.NormalizeMulti(value)
            local categories = {}
            for label in pairs(selected) do
                local category = fracturedSpeciesMap[label]
                if category then
                    categories[category] = true
                end
            end
            HUB.Farm.Boss.FracturedCategories = categories
        end,
    })

    HUB.UI.Toggle(section, {
        Name = "Fractured Skip Mutated",
        Note = "Only put Fractured on eggs that have no other mutation",
        Default = false,
        Callback = function(value)
            HUB.Farm.Boss.FracturedSkipMutated = value == true
        end,
    })

    HUB.UI.Input(section, {
        Name = "Fractured Egg UID",
        Note = "Paste the UID of the egg that should receive the Fractured mutation",
        Placeholder = "Egg UID",
        Default = "",
        Callback = function(value)
            HUB.Farm.Boss.FracturedUid = tostring(value or "")
        end,
    })

    HUB.UI.Button(section, {
        Name = "Apply Fractured Mutation",
        ButtonText = "Apply",
        ConfirmText = "Applied",
        Callback = function()
            HUB.Spawn(function()
                local uid = HUB.Farm.Boss.FracturedUid
                if not uid or uid == "" then
                    HUB.Notify("Fractured", "Paste an egg UID first", 5)
                    return
                end
                if not HUB.HoldMutationConsumable() then
                    HUB.Notify("Fractured", "A Mutation Consumable is required", 5)
                    return
                end
                local ok, result = HUB.Invoke("RF/BossMastery/AskUseMutationConsumable", uid)
                if ok and type(result) == "table" then
                    HUB.Notify("Fractured", tostring(result.Message or result.Success or "Request sent"), 6)
                else
                    HUB.Notify("Fractured", ok and "Request sent" or tostring(result), 6)
                end
                HUB.InvalidateSave()
            end)
        end,
    })
end

function HUB.RiftTradeUids(state)
    local reqs = HUB.RiftRequirements(state)
    if #reqs == 0 then
        return nil, "No active recipe"
    end

    local rules = HUB.Farm.Rift
    local save = HUB.Save()
    local _, equipped = HUB.EquippedUids(save)
    local slotSet = HUB.FusionSlotData(save)
    local byCategory = {}

    for uid, record in pairs(HUB.InventoryRecords()) do
        if type(record) == "table"
            and record.InFuse ~= true
            and not equipped[uid]
            and not slotSet[uid]
            and not HUB.IsFavorited(record)
        then
            local cat = HUB.RecordCategory(record)
            local rarity = HUB.RarityNumber(cat)
            local protected = rules.ProtectMutated and HUB.HasMutations(record)
            local capped = rules.MaxRarity > 0 and rarity > rules.MaxRarity
            if not protected and not capped then
                byCategory[cat] = byCategory[cat] or {}
                table.insert(byCategory[cat], {
                    Uid = uid,
                    Value = HUB.EggValue(record),
                    Rarity = rarity,
                })
            end
        end
    end

    for _, list in pairs(byCategory) do
        table.sort(list, function(a, b)
            local priority = rules.Priority
            if priority == "Highest Value" then
                return a.Value > b.Value
            elseif priority == "Lowest Rarity" then
                if a.Rarity ~= b.Rarity then
                    return a.Rarity < b.Rarity
                end
                return a.Value < b.Value
            elseif priority == "Highest Rarity" then
                if a.Rarity ~= b.Rarity then
                    return a.Rarity > b.Rarity
                end
                return a.Value > b.Value
            end
            return a.Value < b.Value
        end)
    end

    local used = {}
    local chosen = {}
    for _, reqCat in ipairs(reqs) do
        local list = byCategory[reqCat] or {}
        local picked = nil
        for _, entry in ipairs(list) do
            if not used[entry.Uid] then
                picked = entry
                break
            end
        end
        if not picked then
            return nil, "Missing " .. HUB.EggName(reqCat)
        end
        used[picked.Uid] = true
        table.insert(chosen, picked.Uid)
    end

    return chosen, nil
end

function HUB.RiftPass(manual)
    local toggle = HUB.UI.Handles["Auto Rift Sacrifice"]
    if not manual and not HUB.Enabled(toggle) then
        return
    end

    local state = HUB.RiftState(true)
    if type(state) ~= "table" then
        HUB.SetStatus(HUB.UI.Handles["Rift Status"], "Rift state is unavailable")
        return
    end
    if state.Unlocked == false then
        HUB.SetStatus(HUB.UI.Handles["Rift Status"], "Rift is locked on this account")
        return
    end

    local options = HUB.Farm.Rift
    local banner = tostring(state.BannerDisplayName or state.BannerId or "Rift")
    local rotation = tonumber(state.SecondsUntilRotation) or 0

    if options.Claim and state.PendingReward then
        local ok, result = HUB.Invoke("RF/Rift/AskFinishReveal")
        if HUB.Success(ok, result) then
            HUB.SetStatus(HUB.UI.Handles["Rift Status"], "Claimed the rift reward")
            HUB.Notify("Rift", "Rift reward claimed!", 5)
            if HUB.Webhook.Rift then
                if type(result) == "table" and (result.AssetCategory or result.Category) then
                    HUB.WebhookEmbedEgg("Rift Reward Claimed", result.AssetCategory or result.Category, result.AssetScale or result.Scale or 1, result.Mutations or {}, banner, false)
                else
                    HUB.WebhookSend(string.format("**Rift Reward Claimed**\n%s", banner))
                end
            end
            HUB.RiftState(true)
            return
        end
    end

    local uids, missingReason = HUB.RiftTradeUids(state)
    if not uids then
        if options.Refresh and (tonumber(state.FreeRefreshesRemaining) or 0) > 0 then
            HUB.Invoke("RF/Rift/AskRefresh")
            HUB.SetStatus(HUB.UI.Handles["Rift Status"], "Used a free rift refresh (" .. tostring(missingReason) .. ")")
            HUB.RiftState(true)
            return
        end
    elseif options.TradeIn and #uids > 0 then
        local ok, result = HUB.Invoke("RF/Rift/AskTradeIn", uids)
        if HUB.Success(ok, result) then
            HUB.InvalidateSave()
            HUB.SetStatus(HUB.UI.Handles["Rift Status"], string.format("Sacrificed %d pet(s) to %s", #uids, banner))
            HUB.RiftState(true)
            return
        end
    end

    local reqNames = {}
    for _, req in ipairs(HUB.RiftRequirements(state)) do
        table.insert(reqNames, HUB.EggName(req))
    end
    HUB.SetStatus(HUB.UI.Handles["Rift Status"], string.format(
        "%s - needs [%s] - rotates %s - pity %s/%s (%s)",
        banner,
        #reqNames > 0 and table.concat(reqNames, ", ") or "none",
        HUB.FormatTime(rotation),
        tostring(state.PityCount or 0),
        tostring(state.PityThreshold or 0),
        missingReason or "ready"
    ))
end

function HUB.BossTokens()
    local gui = localPlayer and localPlayer:FindFirstChild("PlayerGui")
    local shop = gui and gui:FindFirstChild("BossShop", true)
    local amount = shop and shop:FindFirstChild("Amount", true)
    if amount and amount:IsA("TextLabel") then
        local clean = string.gsub(tostring(amount.Text), "[^%d]", "")
        return tonumber(clean)
    end
    return nil
end

function HUB.BossPrice(id)
    local module = HUB.Modules.BossMastery
    if type(module) == "table" and type(module.GetShopPrice) == "function" then
        local ok, result = pcall(module.GetShopPrice, id)
        if ok and tonumber(result) then
            return tonumber(result)
        end
    end
    if type(module) == "table" and type(module.ShopProducts) == "table" then
        for _, product in pairs(module.ShopProducts) do
            if type(product) == "table"
                and (product.Id == id or product.ProductId == id or product.ItemId == id)
                and tonumber(product.Price)
            then
                return tonumber(product.Price)
            end
        end
    end
    local prices = {
        MutationConsumable = 400,
        CashBooster = 175,
        TreadmillBooster = 200,
        SpeedBoost = 225,
    }
    return prices[id] or 0
end

function HUB.BossPass(manual)
    local toggle = HUB.UI.Handles["Auto Buy Boss Shop"]
    if not manual and not HUB.Enabled(toggle) then
        return
    end

    local tokens = HUB.BossTokens()
    if not tokens then
        HUB.SetStatus(HUB.UI.Handles["Boss Shop Status"], "Boss shop closed - open Boss Shop UI to read tokens")
        return
    end

    local boss = HUB.Farm.Boss
    local spent = 0
    for id in pairs(boss.Items) do
        local price = HUB.BossPrice(id)
        local bought = 0
        while price > 0 and bought < 25 do
            local current = HUB.BossTokens() or tokens
            if current - price < boss.Keep then
                break
            end
            local ok, result = HUB.Invoke("RF/BossMastery/AskBuyShopItem", id)
            if not HUB.Success(ok, result) then
                break
            end
            bought += 1
            spent += price
            tokens = current - price
            task.wait(0.45)
        end
    end

    HUB.InvalidateSave()
    local latest = HUB.BossTokens() or tokens
    if spent > 0 then
        HUB.SetStatus(HUB.UI.Handles["Boss Shop Status"], string.format("Spent %d tokens - %d left", spent, latest))
    else
        HUB.SetStatus(HUB.UI.Handles["Boss Shop Status"], string.format("%d tokens available", latest))
    end
end

function HUB.FindMutationTool(wantScrambled)
    local function isConsumable(tool)
        if not tool or not tool:IsA("Tool") then
            return false
        end
        local name = string.lower(tool.Name)
        local itemType = string.lower(tostring(tool:GetAttribute("ItemType") or ""))
        local mutation = string.find(name, "mutation", 1, true) ~= nil
            or string.find(itemType, "mutation", 1, true) ~= nil
            or tool:GetAttribute("MutationId") ~= nil
        if not mutation then
            return false
        end
        local mutationId = tostring(tool:GetAttribute("MutationId") or tool:GetAttribute("MutationTemplate") or "")
        local scrambled = string.find(name, "scrambl", 1, true) ~= nil
            or string.find(itemType, "scrambl", 1, true) ~= nil
            or mutationId == "Scrambled"
        if wantScrambled then
            return scrambled
        end
        if scrambled then
            return false
        end
        if mutationId ~= "" then
            return mutationId == "Boss" or mutationId == "Fractured"
        end
        return string.find(name, "fractured", 1, true) ~= nil
            or string.find(name, "mutation consumable", 1, true) ~= nil
            or string.find(itemType, "mutationconsumable", 1, true) ~= nil
    end

    local character = localPlayer and localPlayer.Character
    if character then
        for _, child in ipairs(character:GetChildren()) do
            if isConsumable(child) then
                return child
            end
        end
    end
    local backpack = localPlayer and (localPlayer:FindFirstChildOfClass("Backpack") or localPlayer:FindFirstChild("Backpack"))
    if backpack then
        for _, child in ipairs(backpack:GetChildren()) do
            if isConsumable(child) then
                return child
            end
        end
    end
    return nil
end

function HUB.HoldMutationTool(wantScrambled)
    local tool = HUB.FindMutationTool(wantScrambled)
    local character = localPlayer and localPlayer.Character
    local humanoid = HUB.Humanoid()
    if not tool or not character or not humanoid then
        return false
    end
    if tool.Parent ~= character then
        pcall(function()
            humanoid:EquipTool(tool)
        end)
        HUB.WaitFor(function()
            return tool.Parent == character
        end, 2)
    end
    return tool.Parent == character
end

function HUB.FindMutationConsumable()
    return HUB.FindMutationTool(false)
end

function HUB.HoldMutationConsumable()
    return HUB.HoldMutationTool(false)
end

local function applyMutationPass(config)
    local toggle = HUB.UI.Handles[config.ToggleName]
    if not HUB.Enabled(toggle) then
        return
    end
    if os.clock() < (config.GetCooldown() or 0) then
        return
    end
    if not HUB.FindMutationTool(config.WantScrambled) then
        if config.OnMissingTool and config.OnMissingTool() then
            return
        end
        HUB.SetStatus(HUB.UI.Handles[config.StatusName], config.MissingText)
        return
    end

    local target = nil
    for uid, record in pairs(HUB.OwnerEggs()) do
        if type(record) == "table" and record.Placement ~= nil then
            local cat = HUB.RecordCategory(record)
            local rarity = HUB.RarityNumber(cat)
            local val = HUB.EggValue(record)
            local aliases = config.MutationAliases or config.MutationName
            local eligible = not HUB.HasAnyMutation(record, aliases)
            if config.SkipMutated and HUB.HasMutations(record) then
                eligible = false
            end
            if config.MinRarity > 0 and rarity < config.MinRarity then
                eligible = false
            end
            if config.MinValue > 0 and val < config.MinValue then
                eligible = false
            end
            if next(config.Categories) ~= nil and not config.Categories[cat] then
                eligible = false
            end

            if eligible then
                local size = HUB.RecordScale(record)
                local entry = { Uid = uid, Record = record, Value = val, Rarity = rarity, Size = size }
                if not target then
                    target = entry
                else
                    local better = false
                    if config.Priority == "Best Rarity" then
                        better = rarity > target.Rarity or (rarity == target.Rarity and val > target.Value)
                    elseif config.Priority == "Biggest Size" then
                        better = size > target.Size or (size == target.Size and val > target.Value)
                    elseif config.Priority == "Lowest Value" then
                        better = val < target.Value
                    elseif config.Priority == "Worst Rarity" then
                        better = rarity < target.Rarity or (rarity == target.Rarity and val < target.Value)
                    else
                        better = val > target.Value
                    end
                    if better then
                        target = entry
                    end
                end
            end
        end
    end

    if not target then
        HUB.SetStatus(HUB.UI.Handles[config.StatusName], config.NoTargetText)
        return
    end

    if not HUB.ClaimMovement("mutation") then
        return
    end

    pcall(function()
        local pos = resolveFieldEggPosition(target.Uid, HUB.PenAnchor())
        if pos and HUB.DistanceTo(pos) > 12 then
            HUB.SetStatus(HUB.UI.Handles[config.StatusName], "Flying to " .. HUB.EggName(HUB.RecordCategory(target.Record)))
            if not HUB.FlyTo(pos + Vector3.new(0, 3, 0), 220, 25, function()
                return not HUB.Enabled(toggle)
            end) then
                config.SetCooldown(os.clock() + 3)
                return
            end
        end
        if not HUB.HoldMutationTool(config.WantScrambled) then
            config.SetCooldown(os.clock() + 3)
            return
        end
        HUB.SetStatus(HUB.UI.Handles[config.StatusName], string.format(
            "Applying %s to %s",
            config.MutationName,
            HUB.EggName(HUB.RecordCategory(target.Record))
        ))
        local ok, result = HUB.Invoke("RF/BossMastery/AskUseMutationConsumable", target.Uid)
        if ok and type(result) == "table" and result.Success == true then
            HUB.Notify(config.MutationName, config.MutationName .. " applied to " .. HUB.EggName(HUB.RecordCategory(target.Record)), 5)
            config.SetCooldown(os.clock() + 1)
        else
            local msg = (ok and type(result) == "table" and tostring(result.Message or "Failed")) or tostring(result)
            HUB.SetStatus(HUB.UI.Handles[config.StatusName], msg)
            config.SetCooldown(os.clock() + 3)
        end
    end)

    HUB.ReleaseMovement("mutation")
    HUB.InvalidateSave()
end

function HUB.FracturedPass()
    local rules = HUB.Farm.Boss
    applyMutationPass({
        ToggleName = "Auto Use Fractured Mutation",
        StatusName = "Mutation Status",
        MutationName = "Fractured",
        MutationAliases = { "Fractured", "Boss" },
        WantScrambled = false,
        MissingText = "No MutationConsumable found",
        NoTargetText = "No placed egg matches Fractured rules",
        SkipMutated = rules.FracturedSkipMutated,
        MinRarity = rules.FracturedMinRarity,
        MinValue = rules.FracturedMinValue,
        Categories = rules.FracturedCategories,
        Priority = rules.FracturedPriority,
        GetCooldown = function()
            return rules.NextFracturedAt
        end,
        SetCooldown = function(t)
            rules.NextFracturedAt = t
        end,
    })
end

-- ============================================================================
-- FARM: DR SCRAMBLE EVENT (Real-time Network Events + Drone & Drop Hunting)
-- ============================================================================

do
    local section = HUB.UI.Sections.Scramble

    HUB.UI.Text(section, {
        Name = "Scramble Status",
        Text = "Idle",
    })

    HUB.UI.Text(section, {
        Name = "Lost Parts Status",
        Text = "Checking lost parts...",
    })

    local scrambleToggle
    scrambleToggle = HUB.UI.Toggle(section, {
        Name = "Auto Dr Scramble",
        Note = "Discover samples, claim lost parts, open vault and buy shop items",
        Default = false,
        Callback = function()
            if scrambleToggle then
                HUB.ToggleLoop(scrambleToggle, 4, HUB.ScramblePass)
            end
        end,
    })

    HUB.UI.Toggle(section, {
        Name = "Scramble Discover",
        Default = true,
        Callback = function(value)
            HUB.Farm.Scramble.Discover = value == true
        end,
    })

    local huntToggle
    huntToggle = HUB.UI.Toggle(section, {
        Name = "Auto Hunt Drones",
        Note = "Track event drones & collect dropped Samples / Drone Parts",
        Default = false,
        Callback = function()
            if huntToggle then
                HUB.ToggleLoop(huntToggle, 0.25, HUB.ScrambleHuntPass)
            end
        end,
    })

    HUB.UI.Toggle(section, {
        Name = "Auto Collect Drops",
        Note = "Pick up dropped Samples and Drone Parts automatically",
        Default = true,
        SubOf = huntToggle,
        Callback = function(value)
            HUB.Farm.Scramble.CollectDrops = value == true
        end,
    })

    HUB.UI.Dropdown(section, {
        Name = "Hunt Priority",
        Options = { "Nearest", "Rare First", "Most HP First" },
        Default = "Nearest",
        SubOf = huntToggle,
        Callback = function(value)
            HUB.Farm.Scramble.HuntPriority = HUB.DropdownValue(value, "Nearest")
        end,
    })

    HUB.UI.Multi(section, {
        Name = "Drone Types",
        Options = { "Scrap Drone", "Reactor Drone", "Augmented Drone" },
        Default = { "Scrap Drone", "Reactor Drone", "Augmented Drone" },
        SubOf = huntToggle,
        Callback = function(value)
            local selected = HUB.NormalizeMulti(value)
            local tiers = {}
            if selected["Scrap Drone"] then
                tiers.ScrapDrone = true
            end
            if selected["Reactor Drone"] then
                tiers.ReactorDrone = true
            end
            if selected["Augmented Drone"] then
                tiers.AugmentedDrone = true
            end
            HUB.Farm.Scramble.DroneTypes = tiers
        end,
    })

    HUB.UI.Dropdown(section, {
        Name = "Hunt Travel Method",
        Note = "Teleport only to drones within 110 studs, farther ones are tweened",
        Options = { "Tween", "Teleport" },
        Default = "Tween",
        SubOf = huntToggle,
        Callback = function(value)
            HUB.Farm.Scramble.HuntTravel = HUB.DropdownValue(value, "Tween")
        end,
    })

    HUB.UI.Slider(section, {
        Name = "Hunt Tween Speed",
        Min = 100,
        Max = 1000,
        Default = 400,
        Increment = 10,
        Unit = "studs/s",
        SubOf = huntToggle,
        Callback = function(value)
            HUB.Farm.Scramble.HuntSpeed = math.clamp(tonumber(value) or 400, 100, 1000)
        end,
    })

    local swapToggle
    swapToggle = HUB.UI.Toggle(section, {
        Name = "Swap Two Weapons",
        Note = "Alternate between the Scrambler and your main weapon while hunting",
        Default = false,
        SubOf = huntToggle,
        Callback = function(value)
            HUB.Farm.Scramble.SwapWeapons = value == true
        end,
    })

    HUB.UI.Slider(section, {
        Name = "Drone Distance",
        Min = 2,
        Max = 60,
        Default = 16,
        Increment = 0.1,
        AllowDecimals = true,
        Unit = "studs",
        SubOf = swapToggle,
        Callback = function(value)
            HUB.Farm.Scramble.DroneDistance = math.clamp(tonumber(value) or 16, 2, 60)
        end,
    })

    HUB.UI.Slider(section, {
        Name = "Main Weapon Hold",
        Min = 0,
        Max = 1.5,
        Default = 0.3,
        Increment = 0.01,
        AllowDecimals = true,
        Unit = "s",
        SubOf = swapToggle,
        Callback = function(value)
            HUB.Farm.Scramble.MainHold = math.clamp(tonumber(value) or 0.3, 0, 1.5)
        end,
    })

    HUB.UI.Slider(section, {
        Name = "Scrambler Hold",
        Min = 0,
        Max = 1.5,
        Default = 0.4,
        Increment = 0.01,
        AllowDecimals = true,
        Unit = "s",
        SubOf = swapToggle,
        Callback = function(value)
            HUB.Farm.Scramble.ScramblerHold = math.clamp(tonumber(value) or 0.4, 0, 1.5)
        end,
    })

    HUB.UI.Toggle(section, {
        Name = "Auto Collect Lost Parts",
        Default = false,
        Callback = function(value)
            HUB.Farm.Scramble.Lost = value == true
        end,
    })

    HUB.UI.Toggle(section, {
        Name = "Auto Open Vault",
        Note = "Open the vault once all 5 parts (lost + drone parts) are collected",
        Default = false,
        Callback = function(value)
            HUB.Farm.Scramble.Vault = value == true
        end,
    })

    local shopToggle
    shopToggle = HUB.UI.Toggle(section, {
        Name = "Auto Buy Scramble Shop",
        Default = false,
        Callback = function(value)
            HUB.Farm.Scramble.Shop = value == true
        end,
    })

    HUB.ValueInput(section, {
        Name = "Scramble Max Price",
        Default = "1000",
        SubOf = shopToggle,
        Callback = function(value)
            HUB.Farm.Scramble.MaxPrice = value
        end,
    })

    local scrambleShopMap = {
        ["Experiment #001"] = "LimitedTimeExperimentPet",
        ["Nibbles #013"] = "Nibbles013",
        ["Scrambled Mutation"] = "MutationConsumable",
        ["2x Cash Booster"] = "CashBooster",
        ["1.25x Speed"] = "SpeedBoost",
        ["2x Treadmill Booster"] = "TreadmillBooster",
    }
    HUB.UI.Multi(section, {
        Name = "Scramble Shop Items",
        Note = "Buy the picked items with Samples",
        Options = {
            "Experiment #001",
            "Nibbles #013",
            "Scrambled Mutation",
            "2x Cash Booster",
            "1.25x Speed",
            "2x Treadmill Booster",
        },
        Default = { "Experiment #001", "Nibbles #013", "Scrambled Mutation" },
        SubOf = shopToggle,
        Callback = function(value)
            local selected = HUB.NormalizeMulti(value)
            local items = {}
            for label in pairs(selected) do
                local id = scrambleShopMap[label]
                if id then
                    items[string.lower(id)] = true
                end
            end
            HUB.Farm.Scramble.ShopItems = items
        end,
    })

    HUB.UI.Slider(section, {
        Name = "Keep Samples",
        Note = "Stop buying once Samples would drop below this amount",
        Min = 0,
        Max = 10000,
        Default = 0,
        Increment = 25,
        SubOf = shopToggle,
        Callback = function(value)
            HUB.Farm.Scramble.SampleGoal = math.max(0, math.floor(tonumber(value) or 0))
        end,
    })

    HUB.UI.Text(section, {
        Name = "Scrambled Status",
        Text = "Scrambled mutation idle",
    })

    local scrambledToggle
    scrambledToggle = HUB.UI.Toggle(section, {
        Name = "Auto Use Scrambled Mutation",
        Note = "Apply a Scrambled Mutation Consumable to an eligible placed egg",
        Default = false,
        Callback = function()
            if scrambledToggle then
                HUB.ToggleLoop(scrambledToggle, 8, HUB.ScrambledPass)
            end
        end,
    })

    local scrambledRarityOptions, scrambledRarityMap = HUB.RarityList()
    HUB.UI.Dropdown(section, {
        Name = "Scrambled Min Rarity",
        Note = "Only eggs of this rarity and above are used",
        Options = scrambledRarityOptions,
        Default = scrambledRarityOptions[1],
        SubOf = scrambledToggle,
        Callback = function(value)
            HUB.Farm.Scramble.ScrambledMinRarity = scrambledRarityMap[HUB.DropdownValue(value, "Any")] or 0
        end,
    })

    HUB.ValueInput(section, {
        Name = "Scrambled Min Value",
        Note = "Skip eggs worth less than this (0 = off)",
        Default = "0",
        SubOf = scrambledToggle,
        Callback = function(value)
            HUB.Farm.Scramble.ScrambledMinValue = value
        end,
    })

    HUB.UI.Dropdown(section, {
        Name = "Scrambled Priority",
        Note = "Which egg gets the consumable first",
        Options = { "Highest Value", "Best Rarity", "Biggest Size" },
        Default = "Highest Value",
        SubOf = scrambledToggle,
        Callback = function(value)
            HUB.Farm.Scramble.ScrambledPriority = HUB.DropdownValue(value, "Highest Value")
        end,
    })

    local scrambledSpeciesOptions, scrambledSpeciesMap = HUB.SpeciesList()
    HUB.UI.Multi(section, {
        Name = "Scrambled Target Eggs",
        Note = "Only use the consumable on these eggs (empty = all)",
        Options = scrambledSpeciesOptions,
        Default = {},
        SubOf = scrambledToggle,
        Callback = function(value)
            local selected = HUB.NormalizeMulti(value)
            local categories = {}
            for label in pairs(selected) do
                local category = scrambledSpeciesMap[label]
                if category then
                    categories[category] = true
                end
            end
            HUB.Farm.Scramble.ScrambledCategories = categories
        end,
    })

    HUB.UI.Toggle(section, {
        Name = "Auto Buy Scrambled",
        Note = "Buy another Scrambled from the event shop when you run out",
        Default = false,
        SubOf = scrambledToggle,
        Callback = function(value)
            HUB.Farm.Scramble.AutoBuyScrambled = value == true
        end,
    })

    HUB.UI.Button(section, {
        Name = "Buy Scramble Mutation",
        ButtonText = "Buy",
        ConfirmText = "Bought",
        Callback = function()
            HUB.Spawn(function()
                local bought = HUB.ScrambleBuyKeyword("mutation")
                HUB.Notify("Scramble", bought and "Bought a mutation shop item" or "No affordable mutation item found", 5)
            end)
        end,
    })

    HUB.UI.Button(section, {
        Name = "Buy Scramble Tool",
        ButtonText = "Buy",
        ConfirmText = "Bought",
        Callback = function()
            HUB.Spawn(function()
                local bought = HUB.ScrambleBuyKeyword("tool")
                HUB.Notify("Scramble", bought and "Bought a tool shop item" or "No affordable tool item found", 5)
            end)
        end,
    })

    HUB.UI.Button(section, {
        Name = "Scramble Now",
        ButtonText = "Scramble",
        ConfirmText = "Working",
        Callback = function()
            HUB.Spawn(HUB.ScramblePass, true)
        end,
    })

    HUB.UI.Button(section, {
        Name = "Go To Secret Cave",
        ButtonText = "Teleport",
        ConfirmText = "Teleported",
        Callback = function()
            HUB.Spawn(function()
                local zones = workspace:FindFirstChild("SecretZones")
                local cave = zones and zones:FindFirstChild("Cave")
                local teleporter = cave and cave:FindFirstChild("Teleporter")
                local root = HUB.Root()
                if not teleporter or not root then
                    HUB.Notify("Secret Cave", "Teleporter not found", 5)
                    return
                end
                local ok, pivot = pcall(function()
                    return teleporter:IsA("Model") and teleporter:GetPivot() or teleporter.CFrame
                end)
                if ok and pivot then
                    root.CFrame = pivot + Vector3.new(0, 4, 0)
                    HUB.Notify("Secret Cave", "Teleported", 4)
                end
            end)
        end,
    })
end

-- Real-time Scramble RemoteEvent hooks ---------------------------------------

do
    local sc = HUB.Farm.Scramble
    local function extractVec(v)
        if typeof(v) == "CFrame" then
            return v.Position
        elseif typeof(v) == "Vector3" then
            return v
        end
        return nil
    end
    local function acceptOwner(entry)
        return type(entry) == "table" and (entry.OwnerUserId == nil or tonumber(entry.OwnerUserId) == localPlayer.UserId)
    end
    local function hookScramble(name, fn)
        local re = HUB.GetRemote(name)
        if re and re:IsA("RemoteEvent") then
            HUB.Connect(re.OnClientEvent, function(...)
                pcall(fn, ...)
            end)
        end
    end

    hookScramble("RE/Scramble/Drones", function(msg)
        if type(msg) ~= "table" then
            return
        end
        for _, up in pairs(type(msg.Upserts) == "table" and msg.Upserts or {}) do
            if type(up) == "table" and up.Id ~= nil and acceptOwner(up) then
                local id = tostring(up.Id)
                local attrs = type(up.Attributes) == "table" and up.Attributes or {}
                local cur = sc.Drones[id] or { Id = id }
                cur.Position = extractVec(up.CFrame) or cur.Position
                cur.Health = tonumber(up.Health) or cur.Health or 1
                cur.Tier = tostring(attrs.ScrambleTier or cur.Tier or "")
                cur.Area = tostring(attrs.ScrambleArea or cur.Area or "")
                cur.Seen = os.clock()
                sc.Drones[id] = cur
            end
        end
        for k, v in pairs(type(msg.Removed) == "table" and msg.Removed or {}) do
            sc.Drones[tostring(type(v) == "string" and v or k)] = nil
        end
    end)

    hookScramble("RE/Scramble/Effect", function(kind, pos, data)
        if kind ~= "Hit" or type(data) ~= "table" or data.DroneId == nil then
            return
        end
        local drone = sc.Drones[tostring(data.DroneId)]
        if not drone then
            return
        end
        drone.Position = extractVec(pos) or drone.Position
        drone.Health = (tonumber(drone.Health) or 1) - (tonumber(data.Amount) or 1)
        if type(data.Motion) == "string" and string.find(data.Motion, "\"Death\"", 1, true) then
            drone.Health = 0
        end
        if drone.Health <= 0 then
            sc.Drones[drone.Id] = nil
        end
    end)

    hookScramble("RE/Scramble/Drops", function(drops)
        for _, drop in pairs(type(drops) == "table" and drops or {}) do
            if type(drop) == "table" and drop.Id ~= nil and acceptOwner(drop) then
                local pos = extractVec(drop.Position) or extractVec(drop.Origin)
                if pos then
                    sc.Drops[tostring(drop.Id)] = {
                        Position = pos,
                        Radius = tonumber(drop.Radius) or 6,
                        ExpiresAt = tonumber(drop.ExpiresAt),
                        Kind = drop.Kind,
                    }
                end
            end
        end
    end)

    hookScramble("RE/Scramble/RemoveDrops", function(drops)
        for k, v in pairs(type(drops) == "table" and drops or {}) do
            sc.Drops[tostring(type(v) == "string" and v or k)] = nil
        end
    end)

    hookScramble("RE/Scramble/State", function(state)
        if type(state) ~= "table" then
            return
        end
        if state.Patch == true and type(sc.Snapshot) == "table" then
            for k, v in pairs(state) do
                if k ~= "Patch" then
                    sc.Snapshot[k] = v
                end
            end
        elseif type(state.State) == "table" or state.Enabled ~= nil then
            sc.Snapshot = state
        end
        sc.SnapshotAt = os.clock()
    end)
end

function HUB.ScrambleSnapshot(force)
    local cache = HUB.Farm.Scramble
    local now = os.clock()
    if not force and cache.Snapshot and now - cache.SnapshotAt < 4 then
        return cache.Snapshot
    end
    local ok, result = HUB.Invoke("RF/Scramble/Request", "Snapshot")
    if ok and type(result) == "table" then
        cache.Snapshot = result
        cache.SnapshotAt = now
        return result
    end
    return cache.Snapshot
end

function HUB.ScrambleCountLostParts(snapshot)
    local count = 0
    if type(snapshot) == "table" then
        local lost = snapshot.LostParts or snapshot.FoundLostParts
        if type(lost) == "table" then
            for _, v in pairs(lost) do
                if v == true or type(v) == "string" then
                    count += 1
                end
            end
            return count
        elseif type(lost) == "number" then
            return lost
        end
    end
    return 0
end

function HUB.ScrambleLostParts()
    local event = workspace:FindFirstChild("DrScrambleEvent")
    if not event then
        HUB.SetStatus(HUB.UI.Handles["Lost Parts Status"], "DrScrambleEvent not in workspace")
        return false
    end
    local claimed = false
    local remaining = 0
    for _, name in ipairs({ "LostPart1", "LostPart2" }) do
        local part = event:FindFirstChild(name)
        local prompt = part and part:FindFirstChild("ClaimLostPart", true)
        if prompt and prompt:IsA("ProximityPrompt") and prompt.Enabled ~= false then
            remaining += 1
            if HUB.ClaimMovement("scramble") then
                local ok, pivot = pcall(function()
                    return part:IsA("Model") and part:GetPivot() or part.CFrame
                end)
                if ok and pivot then
                    if HUB.DistanceTo(pivot.Position) > 8 then
                        HUB.FlyTo(pivot.Position + Vector3.new(0, 3, 0), 240, 18)
                    end
                    pcall(function()
                        prompt.HoldDuration = 0
                    end)
                    if type(fireproximityprompt) == "function" then
                        pcall(fireproximityprompt, prompt)
                        claimed = true
                    end
                end
                HUB.ReleaseMovement("scramble")
            end
        end
    end
    HUB.SetStatus(HUB.UI.Handles["Lost Parts Status"], remaining > 0
        and string.format("%d lost part(s) remaining on map", remaining)
        or "All map lost parts collected")
    return claimed
end

function HUB.ScrambleShopPass(snapshot)
    local options = HUB.Farm.Scramble
    local shop = type(snapshot) == "table" and snapshot.Shop or nil
    if type(shop) ~= "table" then
        return false
    end
    local purchases = type(snapshot.ShopPurchases) == "table" and snapshot.ShopPurchases or {}
    local sequence = snapshot.ShopSequence
    local samples = tonumber(snapshot.Samples) or (type(snapshot.Samples) == "table" and #snapshot.Samples) or 0
    local keep = tonumber(options.SampleGoal) or 0
    local boughtAny = false

    for key, item in pairs(shop) do
        if type(item) == "table" then
            local id = item.Id or item.id or key
            local label = tostring(item.Label or item.Name or "")
            local price = tonumber(item.Price or item.Cost) or 0
            local limit = tonumber(item.PurchaseLimit) or math.huge
            local bought = tonumber(purchases[id]) or 0
            local allowed = next(options.ShopItems) == nil
                or options.ShopItems[string.lower(tostring(id))] == true
                or options.ShopItems[string.lower(label)] == true
            if type(id) == "string" and allowed and price <= options.MaxPrice and bought < limit and (samples - price >= keep) then
                local ok, result = HUB.Invoke("RF/Scramble/Request", "Shop", id, {
                    Quote = item.Quote,
                    Sequence = sequence,
                })
                if HUB.Success(ok, result) then
                    samples -= price
                    boughtAny = true
                    task.wait(0.2)
                end
            end
        end
    end
    return boughtAny
end

function HUB.ScrambleBuyKeyword(keyword)
    local options = HUB.Farm.Scramble
    local snapshot = HUB.ScrambleSnapshot(true)
    local shop = type(snapshot) == "table" and snapshot.Shop or nil
    if type(shop) ~= "table" then
        return false
    end
    local purchases = type(snapshot.ShopPurchases) == "table" and snapshot.ShopPurchases or {}
    local sequence = snapshot.ShopSequence
    local wanted = string.lower(tostring(keyword or ""))

    for key, item in pairs(shop) do
        if type(item) == "table" then
            local id = item.Id or item.id or key
            local label = tostring(item.Label or item.Name or id)
            local price = tonumber(item.Price or item.Cost) or 0
            local limit = tonumber(item.PurchaseLimit) or math.huge
            local bought = tonumber(purchases[id]) or 0
            local matches = string.find(string.lower(tostring(id)), wanted, 1, true) ~= nil
                or string.find(string.lower(label), wanted, 1, true) ~= nil
            if matches and price <= options.MaxPrice and bought < limit then
                local ok, result = HUB.Invoke("RF/Scramble/Request", "Shop", id, {
                    Quote = item.Quote,
                    Sequence = sequence,
                })
                if HUB.Success(ok, result) then
                    HUB.Farm.Scramble.SnapshotAt = 0
                    return true
                end
            end
        end
    end
    return false
end

local gcPersonalDronesTable = nil
local gcPersonalDronesAt = 0

function HUB.ScrambleDrones()
    local sc = HUB.Farm.Scramble
    local drones = sc.Drones
    local now = os.clock()

    -- Fast 15s-cached PersonalDrones GC table lookup (when remotes haven't pushed yet)
    if (not gcPersonalDronesTable or next(gcPersonalDronesTable) == nil)
        and now - gcPersonalDronesAt >= 15
        and type(getgc) == "function"
        and type(debug) == "table"
        and type(debug.info) == "function"
        and type(debug.getupvalues) == "function"
    then
        gcPersonalDronesAt = now
        local gcOk, gc = pcall(getgc, false)
        for _, fn in ipairs(gcOk and type(gc) == "table" and gc or {}) do
            if type(fn) == "function" then
                local ok, src = pcall(debug.info, fn, "s")
                if ok and type(src) == "string" and string.find(src, "PersonalDrones", 1, true) then
                    local ok2, ups = pcall(debug.getupvalues, fn)
                    if ok2 and type(ups) == "table" then
                        for _, up in pairs(ups) do
                            if type(up) == "table" then
                                local _, sample = next(up)
                                if type(sample) == "table" and sample.OwnerUserId ~= nil and sample.CFrame ~= nil then
                                    gcPersonalDronesTable = up
                                    break
                                end
                            end
                        end
                    end
                    if gcPersonalDronesTable then
                        break
                    end
                end
            end
        end
    end

    if type(gcPersonalDronesTable) == "table" then
        for key, entry in pairs(gcPersonalDronesTable) do
            if type(entry) == "table" and (entry.OwnerUserId == nil or tonumber(entry.OwnerUserId) == localPlayer.UserId) then
                local id = tostring(entry.Id or key)
                local attrs = type(entry.Attributes) == "table" and entry.Attributes or {}
                local pos = typeof(entry.CFrame) == "CFrame" and entry.CFrame.Position or (typeof(entry.CFrame) == "Vector3" and entry.CFrame or nil)
                local hp = tonumber(entry.Health) or 1
                if attrs.DroneState == "Death" then
                    hp = 0
                end
                if hp > 0 and pos then
                    drones[id] = drones[id] or { Id = id }
                    drones[id].Position = pos
                    drones[id].Health = math.min(hp, tonumber(drones[id].Health) or hp)
                    drones[id].Tier = tostring(attrs.ScrambleTier or drones[id].Tier or "")
                    drones[id].Area = tostring(attrs.ScrambleArea or drones[id].Area or "")
                    drones[id].Model = entry
                else
                    drones[id] = nil
                end
            end
        end
    end

    local visuals = workspace:FindFirstChild("ScrambleLocalVisuals")
    if visuals then
        for _, child in ipairs(visuals:GetChildren()) do
            if child:IsA("Model") and string.sub(child.Name, 1, 14) == "PersonalDrone_" then
                local id = child:GetAttribute("ScrambleDroneId")
                if id ~= nil then
                    local key = tostring(id)
                    if child:GetAttribute("DroneState") == "Death" then
                        drones[key] = nil
                    else
                        local ok, pivot = pcall(function()
                            return child:GetPivot().Position
                        end)
                        drones[key] = drones[key] or { Id = key }
                        if ok and pivot then
                            drones[key].Position = pivot
                        end
                        drones[key].Health = tonumber(child:GetAttribute("Health")) or drones[key].Health or 1
                        drones[key].Tier = tostring(child:GetAttribute("ScrambleTier") or drones[key].Tier or "")
                        drones[key].Area = tostring(child:GetAttribute("ScrambleArea") or drones[key].Area or "")
                    end
                end
            end
        end
    end

    for id, d in pairs(drones) do
        if (tonumber(d.Health) or 0) <= 0 then
            drones[id] = nil
        end
    end
    return drones
end

function HUB.ScrambleHitbox(drone)
    local visuals = workspace:FindFirstChild("ScrambleLocalVisuals")
    if visuals then
        local model = visuals:FindFirstChild("PersonalDrone_" .. tostring(drone.Id))
        if model then
            local hitbox = model:FindFirstChild("Hitbox")
            if hitbox and hitbox:IsA("BasePart") then
                return hitbox.Position
            end
            if model.PrimaryPart then
                return model.PrimaryPart.Position
            end
        end
    end
    return drone.Position
end

function HUB.ScrambleTargets()
    local options = HUB.Farm.Scramble
    local root = HUB.Root()
    local list = {}
    local selected = options.DroneTypes or {}
    local anySelected = next(selected) ~= nil
    for _, drone in pairs(HUB.ScrambleDrones()) do
        local pos = HUB.ScrambleHitbox(drone)
        if pos and (not anySelected or drone.Tier == "" or selected[drone.Tier] == true) then
            table.insert(list, {
                Drone = drone,
                Position = pos,
                Distance = root and (pos - root.Position).Magnitude or 0,
                Health = tonumber(drone.Health) or 1,
                Tier = tostring(drone.Tier or ""),
            })
        end
    end
    local priority = options.HuntPriority
    table.sort(list, function(a, b)
        if priority == "Rare First" then
            local function rank(t)
                return t == "AugmentedDrone" and 1 or (t == "ReactorDrone" and 2 or 3)
            end
            local rA, rB = rank(a.Tier), rank(b.Tier)
            if rA ~= rB then
                return rA < rB
            end
        elseif priority == "Most HP First" then
            if a.Health ~= b.Health then
                return a.Health > b.Health
            end
        end
        return a.Distance < b.Distance
    end)
    return list
end

function HUB.ScrambleTool()
    local function scan(container)
        if not container then
            return nil
        end
        for _, child in ipairs(container:GetChildren()) do
            if child:IsA("Tool") then
                local name = string.lower(child.Name)
                local itemType = string.lower(tostring(child:GetAttribute("ItemType") or ""))
                if string.find(name, "scrambl", 1, true) or string.find(itemType, "scrambler", 1, true) then
                    return child
                end
            end
        end
        return nil
    end
    return scan(localPlayer and localPlayer.Character) or scan(localPlayer and localPlayer:FindFirstChildOfClass("Backpack"))
end

function HUB.EquipTool(tool)
    local character = localPlayer and localPlayer.Character
    local humanoid = HUB.Humanoid()
    if not tool or not character or not humanoid then
        return false
    end
    if tool.Parent ~= character then
        pcall(function()
            humanoid:EquipTool(tool)
        end)
        HUB.WaitFor(function()
            return tool.Parent == character
        end, 1.5)
    end
    return tool.Parent == character
end

function HUB.ScrambleCollectDropsPass()
    local options = HUB.Farm.Scramble
    if not options.CollectDrops then
        return false
    end
    local root = HUB.Root()
    if not root then
        return false
    end
    local nowServer = workspace:GetServerTimeNow()
    local nowClock = os.clock()
    local bestId, bestDrop, bestScore = nil, nil, math.huge
    for id, drop in pairs(options.Drops) do
        if drop.ExpiresAt and drop.ExpiresAt < nowServer then
            options.Drops[id] = nil
        elseif not drop.RetryAfter or nowClock >= drop.RetryAfter then
            local score = (drop.Position - root.Position).Magnitude
            if drop.Kind == "Part" then
                score -= 100000
            end
            if score < bestScore then
                bestScore = score
                bestId = id
                bestDrop = drop
            end
        end
    end
    if not bestDrop then
        return false
    end
    HUB.SetStatus(HUB.UI.Handles["Scramble Status"], bestDrop.Kind == "Part" and "Picking up Drone Part drop" or "Picking up Sample drop")
    HUB.FlyTo(bestDrop.Position + Vector3.new(0, 2.5, 0), options.HuntSpeed, 6, function()
        return options.Drops[bestId] == nil
    end)
    task.wait(0.15)
    if HUB.DistanceTo(bestDrop.Position) <= 10 then
        options.Drops[bestId] = nil
    elseif options.Drops[bestId] then
        options.Drops[bestId].RetryAfter = os.clock() + 1.0
    end
    return true
end

function HUB.ScrambleHuntPass()
    local toggle = HUB.UI.Handles["Auto Hunt Drones"]
    if not HUB.Enabled(toggle) then
        return
    end
    local options = HUB.Farm.Scramble
    local targets = HUB.ScrambleTargets()

    if #targets == 0 then
        if next(options.Drops) ~= nil and options.CollectDrops and HUB.ClaimMovement("scramble") then
            pcall(HUB.ScrambleCollectDropsPass)
            HUB.ReleaseMovement("scramble")
            return
        end
        HUB.SetStatus(HUB.UI.Handles["Scramble Status"], "No matching drones or drops")
        return
    end

    if not HUB.ClaimMovement("scramble") then
        return
    end

    pcall(function()
        -- Prioritize Part drops or expiring drops before chasing next drone
        if options.CollectDrops and next(options.Drops) ~= nil then
            local nowS = workspace:GetServerTimeNow()
            for _, drop in pairs(options.Drops) do
                if drop.Kind == "Part" or (drop.ExpiresAt and drop.ExpiresAt - nowS < 20) then
                    HUB.ScrambleCollectDropsPass()
                    break
                end
            end
        end

        local entry = targets[1]
        local position = entry.Position
        local distance = entry.Distance
        local root = HUB.Root()
        if not root then
            return
        end

        if distance > options.DroneDistance then
            if options.HuntTravel == "Teleport" and distance <= 110 then
                pcall(function()
                    root.CFrame = CFrame.new(position + Vector3.new(0, 2, 0))
                end)
            else
                local speed = math.clamp(tonumber(options.HuntSpeed) or 400, 100, 1000)
                local timeout = math.clamp(distance / speed + 2, 2, 12)
                HUB.FlyTo(position + Vector3.new(0, 2, 0), speed, timeout, function()
                    local curRoot = HUB.Root()
                    local live = HUB.ScrambleHitbox(entry.Drone)
                    return not HUB.Enabled(toggle) or not curRoot or not live or (live - curRoot.Position).Magnitude <= options.DroneDistance
                end, {
                    Track = function()
                        local live = HUB.ScrambleHitbox(entry.Drone)
                        return live and (live + Vector3.new(0, 2, 0)) or nil
                    end,
                })
            end
        end

        local weapon
        if options.SwapWeapons and ((tonumber(options.LastHunt) or 0) % 2 == 1) then
            weapon = HUB.FindBat() or HUB.ScrambleTool()
        else
            weapon = HUB.ScrambleTool() or HUB.FindBat()
        end
        if not weapon or not HUB.EquipTool(weapon) then
            HUB.SetStatus(HUB.UI.Handles["Scramble Status"], "No Scrambler or main weapon found")
            return
        end

        local isScrambler = string.find(string.lower(weapon.Name), "scrambl", 1, true) ~= nil
        local hold = isScrambler and (tonumber(options.ScramblerHold) or 0.4) or (tonumber(options.MainHold) or 0.3)
        local swings = 0
        for _ = 1, 3 do
            if not HUB.Enabled(toggle) then
                break
            end
            local curRoot = HUB.Root()
            local live = HUB.ScrambleHitbox(entry.Drone)
            if not curRoot or not live or (live - curRoot.Position).Magnitude > options.DroneDistance + 6 then
                break
            end
            pcall(function()
                curRoot.CFrame = CFrame.lookAt(curRoot.Position, Vector3.new(live.X, curRoot.Position.Y, live.Z))
                weapon:Activate()
            end)
            task.defer(function()
                pcall(function()
                    weapon:Deactivate()
                end)
            end)
            swings += 1
            task.wait(math.max(0.05, hold))
        end

        options.LastHunt = (tonumber(options.LastHunt) or 0) + 1
        HUB.SetStatus(HUB.UI.Handles["Scramble Status"], string.format(
            "Smashing %s - %d HP - %dm",
            entry.Tier ~= "" and entry.Tier or "Drone",
            math.max(0, math.floor(entry.Health)),
            math.floor(distance)
        ))
    end)

    HUB.ReleaseMovement("scramble")
end

function HUB.BuyScrambled()
    return HUB.ScrambleBuyKeyword("scrambl")
end

function HUB.ScrambledPass()
    local rules = HUB.Farm.Scramble
    applyMutationPass({
        ToggleName = "Auto Use Scrambled Mutation",
        StatusName = "Scrambled Status",
        MutationName = "Scrambled",
        WantScrambled = true,
        MissingText = "No Scrambled consumable found",
        NoTargetText = "No placed egg matches Scrambled rules",
        SkipMutated = rules.ScrambledSkipMutated,
        MinRarity = rules.ScrambledMinRarity,
        MinValue = rules.ScrambledMinValue,
        Categories = rules.ScrambledCategories,
        Priority = rules.ScrambledPriority,
        GetCooldown = function()
            return rules.NextScrambledAt
        end,
        SetCooldown = function(t)
            rules.NextScrambledAt = t
        end,
        OnMissingTool = function()
            if rules.AutoBuyScrambled and HUB.BuyScrambled() then
                HUB.SetStatus(HUB.UI.Handles["Scrambled Status"], "Bought a Scrambled consumable")
                return true
            end
            return false
        end,
    })
end

local SCRAMBLE_CAVE_ENTRY = Vector3.new(2125.7, 73.1, -295.4)

local function scrambleFindPos(event, nodeNames, fallbackPos)
    if event then
        for _, name in ipairs(nodeNames) do
            local node = event:FindFirstChild(name, true)
            if node then
                local ok, pivot = pcall(function()
                    if node:IsA("BasePart") then
                        return node.Position
                    elseif node:IsA("Model") then
                        return node:GetPivot().Position
                    end
                    return nil
                end)
                if ok and typeof(pivot) == "Vector3" then
                    return pivot
                end
            end
        end
    end
    return fallbackPos
end

local function scrambleRadius(key, fallbackRadius)
    local sharedMod = HUB.Require({ "Data", "Scramble" })
        or HUB.Require({ "Shared", "Scramble" })
        or HUB.Require({ "Shared", "Modules", "Scramble" })
    local inter = type(sharedMod) == "table" and type(sharedMod.Interactions) == "table" and sharedMod.Interactions or nil
    local val = inter and tonumber(inter[key])
    return (val and val > 0) and val or fallbackRadius
end

local function scrambleFlyInCave(targetPos, interactRadius, shouldStop)
    local event = workspace:FindFirstChild("DrScrambleEvent")
    local entryPos = scrambleFindPos(event, { "Entry", "CaveEntry", "Entrance" }, SCRAMBLE_CAVE_ENTRY)
    local radius = math.max(4, (tonumber(interactRadius) or 12) * 0.75)

    if not HUB.ClaimMovement("scramble") then
        return false
    end
    local ok = pcall(function()
        local goal = targetPos or entryPos
        local root = HUB.Root()
        if root and (root.Position - goal).Magnitude > radius then
            if (root.Position - entryPos).Magnitude > 65 and (goal - entryPos).Magnitude < 120 then
                HUB.FlyTo(entryPos + Vector3.new(0, 3, 0), 260, 18, shouldStop, { SkipLineCheck = true })
            end
            HUB.FlyTo(goal + Vector3.new(0, 2.5, 0), 240, 18, shouldStop, {
                SkipLineCheck = true,
                ArriveRadius = math.min(radius, 6),
            })
        end
    end)
    HUB.ReleaseMovement("scramble")
    return ok
end

function HUB.ScramblePass(manual)
    local toggle = HUB.UI.Handles["Auto Dr Scramble"]
    if not manual and not HUB.Enabled(toggle) then
        return
    end

    local options = HUB.Farm.Scramble
    local snapshot = HUB.ScrambleSnapshot(true)
    if type(snapshot) ~= "table" then
        HUB.SetStatus(HUB.UI.Handles["Scramble Status"], "Event snapshot is unavailable")
        return
    end
    if snapshot.Enabled == false then
        HUB.SetStatus(HUB.UI.Handles["Scramble Status"], "Dr Scramble event is not active")
        return
    end

    local samples = tonumber(snapshot.Samples) or (type(snapshot.Samples) == "table" and #snapshot.Samples) or 0
    local lostCount = HUB.ScrambleCountLostParts(snapshot)
    local droneParts = tonumber(snapshot.DroneParts) or 0
    local totalParts = tonumber(snapshot.TotalParts) or (lostCount + droneParts)

    HUB.SetStatus(HUB.UI.Handles["Scramble Status"], string.format(
        "Samples: %d | Parts: %d/5 | Ends: %s",
        samples,
        totalParts,
        HUB.TimeRemaining(snapshot.EventEndsAt)
    ))

    local stopFn = function()
        return not manual and not HUB.Enabled(toggle)
    end
    local event = workspace:FindFirstChild("DrScrambleEvent")

    if options.Discover and snapshot.Discovered ~= true then
        local npcPos = scrambleFindPos(event, { "EscapedExperiment", "DrScramble" }, SCRAMBLE_CAVE_ENTRY)
        local npcRadius = scrambleRadius("NpcRadius", 12)
        if scrambleFlyInCave(npcPos, npcRadius, stopFn) then
            local okD, resD = HUB.Invoke("RF/Scramble/Request", "Discover")
            if HUB.Success(okD, resD) then
                HUB.Farm.Scramble.SnapshotAt = 0
            end
        end
    end
    if options.Vault and totalParts >= 5 then
        local vaultPos = scrambleFindPos(event, { "ExperimentVault", "Vault" }, SCRAMBLE_CAVE_ENTRY)
        local vaultRadius = scrambleRadius("VaultRadius", 12)
        if scrambleFlyInCave(vaultPos, vaultRadius, stopFn) then
            local okV, resV = HUB.Invoke("RF/Scramble/Request", "Vault")
            if HUB.Success(okV, resV) then
                HUB.Farm.Scramble.SnapshotAt = 0
            end
        end
    end
    if options.Lost then
        HUB.ScrambleLostParts()
    end
    if options.Shop and HUB.ScrambleShopPass(snapshot) then
        HUB.Farm.Scramble.SnapshotAt = 0
        HUB.SetStatus(HUB.UI.Handles["Scramble Status"], "Bought scramble shop item(s)")
    end
end

-- ============================================================================
-- PLAYER: ESP (Highlights + Real GuardAreas + Scramble Drops + Min Value)
-- ============================================================================

HUB.ESP = HUB.ESP or {
    Options = {
        Name = true,
        Rarity = true,
        Value = true,
        Mutation = false,
        Distance = false,
        Eggs = false,
        Guards = false,
        LostParts = false,
        ScrambleDrops = false,
        Players = false,
    },
    Labels = {},
    Highlights = {},
    MaxDistance = 500,
    BaseTextSize = 14,
    EggSize = 0.75,
    PlayerSize = 0.75,
    GuardSize = 0.75,
    FixedSize = false,
    HighlightsEnabled = true,
    MinRarity = 0,
    MinValue = 0,
    OwnBase = true,
    PlayerInfo = { Name = true, Health = false, Distance = false, Tool = true },
    Gui = nil,
    HighlightFolder = nil,
    Snapshot = {},
    SnapshotAt = 0,
}

do
    local gui = Instance.new("ScreenGui")
    gui.Name = HUB.RandomName()
    gui.ResetOnSpawn = false
    gui.IgnoreGuiInset = true
    gui.DisplayOrder = 999
    gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    local ok = pcall(function()
        gui.Parent = HUB.GuiParent()
    end)
    if not ok then
        gui:Destroy()
        gui = nil
    end
    HUB.ESP.Gui = gui

    local folder = Instance.new("Folder")
    folder.Name = HUB.RandomName()
    pcall(function()
        folder.Parent = gui or HUB.GuiParent()
    end)
    HUB.ESP.HighlightFolder = folder

    HUB.AddCleanup(function()
        if gui then
            pcall(function()
                gui:Destroy()
            end)
        end
        if folder then
            pcall(function()
                folder:Destroy()
            end)
        end
    end)
end

function HUB.ESP.Label(index)
    local labels = HUB.ESP.Labels
    local label = labels[index]
    if label then
        return label
    end
    if not HUB.ESP.Gui then
        return nil
    end
    label = Instance.new("TextLabel")
    label.Name = "ESP_" .. index
    label.BackgroundTransparency = 1
    label.BorderSizePixel = 0
    label.Font = Enum.Font.GothamBold
    label.TextSize = HUB.ESP.BaseTextSize or 14
    label.TextColor3 = Color3.new(1, 1, 1)
    label.TextStrokeTransparency = 0.3
    label.TextStrokeColor3 = Color3.new(0, 0, 0)
    label.TextXAlignment = Enum.TextXAlignment.Center
    label.Size = UDim2.new(0, 360, 0, 18)
    label.AnchorPoint = Vector2.new(0.5, 1)
    label.Visible = false
    label.Parent = HUB.ESP.Gui
    labels[index] = label
    return label
end

function HUB.ESP.SetHighlight(adornee, color)
    if not HUB.ESP.HighlightsEnabled or not HUB.ESP.HighlightFolder or not adornee then
        return
    end
    local hl = HUB.ESP.Highlights[adornee]
    if not hl or not hl.Parent then
        hl = Instance.new("Highlight")
        hl.Name = HUB.RandomName()
        hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
        hl.FillTransparency = 0.76
        hl.OutlineTransparency = 0.04
        hl.Adornee = adornee
        hl.Parent = HUB.ESP.HighlightFolder
        HUB.ESP.Highlights[adornee] = hl
    end
    hl.FillColor = color
    hl.OutlineColor = color
    hl.Enabled = true
end

function HUB.ESP.PruneHighlights(seen)
    for adornee, hl in pairs(HUB.ESP.Highlights) do
        if not seen[adornee] or not adornee.Parent then
            HUB.ESP.Highlights[adornee] = nil
            pcall(function()
                hl:Destroy()
            end)
        end
    end
end

function HUB.ESP.Color(rarity)
    local info = HUB.AssetInfo(nil)
    local number = tonumber(rarity) or 0
    local hue = math.clamp(number / 14, 0, 1) * 0.72
    return Color3.fromHSV(hue, 0.82, 1) or info.Color
end

function HUB.ESP.EggText(record, distance)
    local options = HUB.ESP.Options
    local category = HUB.RecordCategory(record)
    local parts = {}
    if options.Name ~= false then
        table.insert(parts, HUB.EggName(category))
    end
    if options.Rarity then
        table.insert(parts, HUB.RarityName(category))
    end
    if options.Value then
        table.insert(parts, HUB.FormatRate(HUB.EggValue(record)))
    end
    if options.Mutation and HUB.HasMutations(record) then
        local mutText = HUB.MutationText(HUB.RecordMutations(record))
        table.insert(parts, mutText ~= "" and mutText or "MUTATED")
    end
    if options.Distance then
        table.insert(parts, string.format("%dm", math.floor(distance)))
    end
    if #parts == 0 then
        table.insert(parts, HUB.EggName(category))
    end
    return table.concat(parts, " | ")
end

do
    local guardColors = {
        Sleeping = Color3.fromRGB(90, 235, 145),
        Waking = Color3.fromRGB(255, 205, 70),
        Chasing = Color3.fromRGB(255, 75, 75),
    }

    local function guardStatusText(guard, distance)
        local state = guard.State
        local detail = state
        if state == "Waking" then
            detail = "Waking Up"
        elseif state == "Chasing" then
            local tid = tostring(guard.TargetPlayer or "")
            if tid == tostring(localPlayer.UserId) then
                detail = "Chasing You!"
            else
                local p = tonumber(tid) and Players:GetPlayerByUserId(tonumber(tid))
                detail = p and ("Chasing " .. p.DisplayName) or "Chasing"
            end
        end
        local prefix = guard.AreaId ~= "" and (guard.AreaId .. " Guard") or "Guard"
        return string.format("%s | %s | %dm", prefix, detail, math.floor(distance))
    end

    HUB.Connect(RunService.RenderStepped, function()
        local esp = HUB.ESP
        local options = esp.Options
        local active = options.Eggs or options.Guards or options.LostParts or options.ScrambleDrops or options.Players
        if not active or not esp.Gui then
            for _, label in ipairs(esp.Labels) do
                label.Visible = false
            end
            HUB.ESP.PruneHighlights({})
            return
        end

        local camera = workspace.CurrentCamera
        if not camera then
            return
        end

        local index = 0
        local maxDistance = esp.MaxDistance
        local seenAdornees = {}

        local function draw(position, text, color, baseSize, adornee)
            if adornee and esp.HighlightsEnabled then
                seenAdornees[adornee] = true
                HUB.ESP.SetHighlight(adornee, color)
            end
            if not text or text == "" then
                return
            end
            local screen, onScreen = camera:WorldToViewportPoint(position)
            if onScreen and screen.Z > 0 then
                index += 1
                local label = HUB.ESP.Label(index)
                if label then
                    local distance = HUB.DistanceTo(position)
                    local size = (esp.BaseTextSize or 14) * (baseSize or 1)
                    if not esp.FixedSize then
                        local factor = math.clamp(1 - distance / math.max(1, maxDistance) * 0.65, 0.5, 1)
                        size = size * factor
                    end
                    label.Position = UDim2.fromOffset(screen.X, screen.Y)
                    label.Text = text
                    label.TextColor3 = color
                    label.TextSize = math.max(7, math.floor(size + 0.5))
                    label.Visible = true
                end
            end
        end

        if options.Eggs then
            local holder = workspace:FindFirstChild("AreaEggSlotsClient")
            for uid, record in pairs(esp.Snapshot or {}) do
                if typeof(record.BottomCFrame) == "CFrame" then
                    local cat = HUB.RecordCategory(record)
                    local rarity = HUB.RarityNumber(cat)
                    local val = HUB.EggValue(record)
                    local ownerId = record.OwnerUserId or record.UserId or record.OwnerId
                    local ownerName = tostring(record.Owner or record.OwnerName or "")
                    local own = ownerId == localPlayer.UserId
                        or ownerName == localPlayer.Name
                        or ownerName == localPlayer.DisplayName
                    if rarity >= esp.MinRarity and val >= (esp.MinValue or 0) and (esp.OwnBase or not own) then
                        local position = record.BottomCFrame.Position + Vector3.new(0, 2.5, 0)
                        local distance = HUB.DistanceTo(position)
                        if distance <= maxDistance then
                            local model = holder and holder:FindFirstChild(uid)
                            draw(position, HUB.ESP.EggText(record, distance), HUB.AssetInfo(cat).Color, esp.EggSize, model)
                        end
                    end
                end
            end
        end

        if options.Guards then
            for _, guard in ipairs(HUB.GetGuards()) do
                local distance = HUB.DistanceTo(guard.Position)
                if distance <= maxDistance then
                    local color = guardColors[guard.State] or Color3.fromRGB(255, 145, 70)
                    draw(guard.Position + Vector3.new(0, 4, 0), guardStatusText(guard, distance), color, esp.GuardSize, guard.Model)
                end
            end
        end

        if options.LostParts then
            local event = workspace:FindFirstChild("DrScrambleEvent")
            if event then
                local labels = { LostPart1 = "Mechanical Gear", LostPart2 = "Wiring Harness" }
                for name, display in pairs(labels) do
                    local part = event:FindFirstChild(name)
                    if part then
                        local prompt = part:FindFirstChild("ClaimLostPart", true)
                        local collected = not prompt or prompt.Enabled == false
                        local ok, pivot = pcall(function()
                            return part:IsA("Model") and part:GetPivot().Position or part.Position
                        end)
                        if ok and typeof(pivot) == "Vector3" then
                            local distance = HUB.DistanceTo(pivot)
                            if distance <= maxDistance then
                                local color = collected and Color3.fromRGB(110, 255, 155) or Color3.fromRGB(255, 216, 61)
                                local text = collected and (display .. " | Collected") or string.format("%s | %dm", display, math.floor(distance))
                                draw(pivot + Vector3.new(0, 3.5, 0), text, color, esp.EggSize, part)
                            end
                        end
                    end
                end
            end
        end

        if options.ScrambleDrops then
            for _, drone in pairs(HUB.Farm.Scramble.Drones or {}) do
                local pos = HUB.ScrambleHitbox(drone)
                if pos then
                    local dist = HUB.DistanceTo(pos)
                    if dist <= maxDistance then
                        local txt = string.format("%s | %d HP | %dm", drone.Tier ~= "" and drone.Tier or "Drone", math.floor(drone.Health or 0), math.floor(dist))
                        draw(pos + Vector3.new(0, 3, 0), txt, Color3.fromRGB(255, 130, 230), esp.EggSize, nil)
                    end
                end
            end
            for _, drop in pairs(HUB.Farm.Scramble.Drops or {}) do
                if drop.Position then
                    local dist = HUB.DistanceTo(drop.Position)
                    if dist <= maxDistance then
                        local isPart = drop.Kind == "Part"
                        draw(drop.Position + Vector3.new(0, 2, 0), (isPart and "Drone Part" or "Sample Drop") .. " | " .. math.floor(dist) .. "m", isPart and Color3.fromRGB(255, 220, 80) or Color3.fromRGB(100, 240, 255), esp.EggSize, nil)
                    end
                end
            end
        end

        if options.Players then
            for _, player in ipairs(Players:GetPlayers()) do
                if player ~= localPlayer then
                    local character = player.Character
                    local root = character and character:FindFirstChild("HumanoidRootPart")
                    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
                    if root and humanoid and humanoid.Health > 0 then
                        local distance = HUB.DistanceTo(root.Position)
                        if distance <= maxDistance then
                            local info = esp.PlayerInfo or {}
                            local parts = {}
                            if info.Name ~= false then
                                table.insert(parts, player.DisplayName)
                            end
                            if info.Health then
                                table.insert(parts, string.format("%d HP", math.floor(humanoid.Health)))
                            end
                            if info.Distance then
                                table.insert(parts, string.format("%dm", math.floor(distance)))
                            end
                            if info.Tool then
                                local held = character:FindFirstChildWhichIsA("Tool")
                                if held then
                                    table.insert(parts, held.Name)
                                end
                            end
                            local text = #parts > 0 and table.concat(parts, " | ") or player.DisplayName
                            draw(root.Position + Vector3.new(0, 3.8, 0), text, Color3.fromRGB(120, 200, 255), esp.PlayerSize, character)
                        end
                    end
                end
            end
        end

        for i = index + 1, #esp.Labels do
            esp.Labels[i].Visible = false
        end
        HUB.ESP.PruneHighlights(seenAdornees)
    end)
end

HUB.Spawn(function()
    while HUB.Alive do
        task.wait(1.0)
        if HUB.ESP.Options.Eggs then
            local localSnap = HUB.ReadLocalFieldEggs()
            if next(localSnap) ~= nil then
                HUB.ESP.Snapshot = localSnap
            else
                local ok, snap = pcall(HUB.Snapshot, true)
                if ok and type(snap) == "table" then
                    HUB.ESP.Snapshot = snap
                end
            end
        end
    end
end)

do
    local tab = HUB.UI.Tabs.Player
    local section = tab:CreateSection({ Name = "ESP", Expanded = false })
    HUB.UI.Sections.ESP = section

    HUB.UI.Toggle(section, {
        Name = "ESP Eggs",
        Note = "Draw every field egg with its value, rarity and 3D highlight",
        Default = false,
        Callback = function(value)
            HUB.ESP.Options.Eggs = value == true
            if value then
                HUB.Spawn(function()
                    local localSnap = HUB.ReadLocalFieldEggs()
                    if next(localSnap) ~= nil then
                        HUB.ESP.Snapshot = localSnap
                    else
                        local ok, snap = pcall(HUB.Snapshot, true)
                        if ok and type(snap) == "table" then
                            HUB.ESP.Snapshot = snap
                        end
                    end
                end)
            end
        end,
    })

    HUB.UI.Toggle(section, {
        Name = "ESP Guards",
        Note = "Show GuardAreas guards color-coded by Sleeping / Waking / Chasing",
        Default = false,
        Callback = function(value)
            HUB.ESP.Options.Guards = value == true
        end,
    })

    HUB.UI.Toggle(section, {
        Name = "ESP Lost Parts",
        Default = false,
        Callback = function(value)
            HUB.ESP.Options.LostParts = value == true
        end,
    })

    HUB.UI.Toggle(section, {
        Name = "ESP Scramble Drops",
        Note = "Highlight active Dr Scramble drones, Samples & Drone Parts",
        Default = false,
        Callback = function(value)
            HUB.ESP.Options.ScrambleDrops = value == true
        end,
    })

    HUB.UI.Toggle(section, {
        Name = "ESP Players",
        Default = false,
        Callback = function(value)
            HUB.ESP.Options.Players = value == true
        end,
    })

    HUB.UI.Toggle(section, {
        Name = "ESP Highlights",
        Note = "Render AlwaysOnTop 3D outlines around highlighted objects",
        Default = true,
        Callback = function(value)
            HUB.ESP.HighlightsEnabled = value == true
            if not value then
                HUB.ESP.PruneHighlights({})
            end
        end,
    })

    HUB.UI.Toggle(section, {
        Name = "ESP Fixed Size",
        Note = "Keep label size constant instead of scaling with distance",
        Default = false,
        Callback = function(value)
            HUB.ESP.FixedSize = value == true
        end,
    })

    HUB.UI.Toggle(section, {
        Name = "ESP Own Base Eggs",
        Note = "Include eggs placed on your own plot",
        Default = true,
        Callback = function(value)
            HUB.ESP.OwnBase = value == true
        end,
    })

    HUB.UI.Multi(section, {
        Name = "ESP Show Info",
        Options = { "Name", "Rarity", "Value", "Mutation", "Distance" },
        Default = { "Name", "Rarity", "Value" },
        Callback = function(value)
            local selected = HUB.NormalizeMulti(value)
            HUB.ESP.Options.Name = selected.Name == true
            HUB.ESP.Options.Rarity = selected.Rarity == true
            HUB.ESP.Options.Value = selected.Value == true
            HUB.ESP.Options.Mutation = selected.Mutation == true
            HUB.ESP.Options.Distance = selected.Distance == true
        end,
    })

    HUB.UI.Multi(section, {
        Name = "ESP Player Info",
        Options = { "Name", "Health", "Distance", "Held Tool" },
        Default = { "Name", "Held Tool" },
        Callback = function(value)
            local selected = HUB.NormalizeMulti(value)
            HUB.ESP.PlayerInfo = {
                Name = selected.Name == true,
                Health = selected.Health == true,
                Distance = selected.Distance == true,
                Tool = selected["Held Tool"] == true,
            }
        end,
    })

    local espRarityOptions, espRarityMap = HUB.RarityList()
    local espDefaultRarityLabel = espRarityOptions[1]
    for _, label in ipairs(espRarityOptions) do
        if espRarityMap[label] == 5 then
            espDefaultRarityLabel = label
            break
        end
    end
    HUB.ESP.MinRarity = espRarityMap[espDefaultRarityLabel] or 0

    HUB.UI.Dropdown(section, {
        Name = "ESP Min Rarity",
        Options = espRarityOptions,
        Default = espDefaultRarityLabel,
        Callback = function(value)
            HUB.ESP.MinRarity = espRarityMap[HUB.DropdownValue(value, "Any")] or 0
        end,
    })

    HUB.ValueInput(section, {
        Name = "Min ESP Value",
        Note = "Hide eggs worth less than this $/s (0 = off)",
        Default = "0",
        Callback = function(value)
            HUB.ESP.MinValue = value
        end,
    })

    HUB.UI.Slider(section, {
        Name = "ESP Max Distance",
        Min = 50,
        Max = 2000,
        Default = 500,
        Increment = 50,
        Unit = "m",
        Callback = function(value)
            HUB.ESP.MaxDistance = tonumber(value) or 500
        end,
    })

    HUB.UI.Slider(section, {
        Name = "ESP Text Size",
        Note = "Base label text size before the per-type size scale",
        Min = 8,
        Max = 30,
        Default = 14,
        Increment = 1,
        Unit = "px",
        Callback = function(value)
            HUB.ESP.BaseTextSize = math.floor(tonumber(value) or 14)
        end,
    })

    HUB.UI.Slider(section, {
        Name = "ESP Egg Size",
        Min = 50,
        Max = 200,
        Default = 75,
        Increment = 5,
        Unit = "%",
        Callback = function(value)
            HUB.ESP.EggSize = math.clamp((tonumber(value) or 75) / 100, 0.5, 2)
        end,
    })

    HUB.UI.Slider(section, {
        Name = "ESP Player Size",
        Min = 50,
        Max = 200,
        Default = 75,
        Increment = 5,
        Unit = "%",
        Callback = function(value)
            HUB.ESP.PlayerSize = math.clamp((tonumber(value) or 75) / 100, 0.5, 2)
        end,
    })

    HUB.UI.Slider(section, {
        Name = "ESP Guard Size",
        Min = 50,
        Max = 200,
        Default = 75,
        Increment = 5,
        Unit = "%",
        Callback = function(value)
            HUB.ESP.GuardSize = math.clamp((tonumber(value) or 75) / 100, 0.5, 2)
        end,
    })
end

-- ============================================================================
-- PLAYER: MOVEMENT (Enforced Speed/Jump + Clean Noclip + Anti-Void)
-- ============================================================================

HUB.Move = HUB.Move or {
    SpeedEnabled = false,
    SpeedForced = false,
    SpeedValue = 350,
    JumpEnabled = false,
    JumpValue = 50,
    FlySpeed = 120,
    BaseWalk = nil,
    BaseJump = nil,
    InfiniteJump = false,
    Fly = false,
    Noclip = false,
    AntiVoid = true,
    CollideOriginals = setmetatable({}, { __mode = "k" }),
}

function HUB.RestoreWalkSpeed()
    local humanoid = HUB.Humanoid()
    if humanoid and HUB.Move.BaseWalk then
        pcall(function()
            humanoid.WalkSpeed = HUB.Move.BaseWalk
        end)
    end
    HUB.Move.BaseWalk = nil
end

function HUB.RestoreJumpPower()
    local humanoid = HUB.Humanoid()
    if humanoid and HUB.Move.BaseJump then
        pcall(function()
            humanoid.JumpPower = HUB.Move.BaseJump
            humanoid.UseJumpPower = true
        end)
    end
    HUB.Move.BaseJump = nil
end

local applyingSpeedJump = false
function HUB.ApplySpeedJump()
    if applyingSpeedJump then
        return
    end
    local humanoid = HUB.Humanoid()
    if not humanoid then
        return
    end
    applyingSpeedJump = true
    -- Speed Boost uses PreSimulation velocity rather than mutating WalkSpeed to avoid anti-cheat resets & flight interference.
    if HUB.Move.JumpEnabled then
        HUB.DisableUgiMonitor(false)
        if not HUB.Move.BaseJump then
            HUB.Move.BaseJump = humanoid.JumpPower
        end
        local desiredJump = HUB.Move.BaseJump + HUB.Move.JumpValue
        if not humanoid.UseJumpPower or math.abs(humanoid.JumpPower - desiredJump) > 0.5 then
            pcall(function()
                humanoid.UseJumpPower = true
                humanoid.JumpPower = desiredJump
            end)
        end
    end
    applyingSpeedJump = false
end

function HUB.RestoreNoclip()
    for part, orig in pairs(HUB.Move.CollideOriginals) do
        if part and part.Parent then
            pcall(function()
                part.CanCollide = orig
            end)
        end
    end
    table.clear(HUB.Move.CollideOriginals)
end

local manualFlyActive = false
local speedVelActive = false

HUB.AddCleanup(function()
    HUB.Move.Fly = false
    HUB.Move.Noclip = false
    HUB.Move.SpeedEnabled = false
    HUB.Move.SpeedForced = false
    HUB.Move.JumpEnabled = false
    manualFlyActive = false
    speedVelActive = false
    HUB.RestoreWalkSpeed()
    HUB.RestoreJumpPower()
    HUB.RestoreNoclip()
    HUB.GodMode(false)
    HUB.ReleaseBelt("fly")
    local hum = HUB.Humanoid()
    if hum then
        pcall(function()
            hum.PlatformStand = false
        end)
    end
end)

HUB.Connect(RunService.PreSimulation or RunService.Heartbeat, function(dt)
    dt = math.clamp(tonumber(dt) or 0.016, 0.004166666666666667, 0.05)

    if HUB.Move.Fly and not HUB.FlightActive then
        local root = HUB.Root()
        local humanoid = HUB.Humanoid()
        if root and humanoid then
            if not manualFlyActive then
                manualFlyActive = true
                HUB.SetShield("fly", true)
                HUB.GodMode(true)
            end
            humanoid.PlatformStand = true
            local camera = workspace.CurrentCamera
            local direction = Vector3.zero
            if camera then
                if UserInputService:IsKeyDown(Enum.KeyCode.W) then
                    direction += camera.CFrame.LookVector
                end
                if UserInputService:IsKeyDown(Enum.KeyCode.S) then
                    direction -= camera.CFrame.LookVector
                end
                if UserInputService:IsKeyDown(Enum.KeyCode.D) then
                    direction += camera.CFrame.RightVector
                end
                if UserInputService:IsKeyDown(Enum.KeyCode.A) then
                    direction -= camera.CFrame.RightVector
                end
            end
            if UserInputService:IsKeyDown(Enum.KeyCode.Space) then
                direction += Vector3.yAxis
            end
            if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then
                direction -= Vector3.yAxis
            end
            local gravityComp = Vector3.new(0, workspace.Gravity * dt * 0.5, 0)
            local vel = direction.Magnitude > 0 and (direction.Unit * HUB.Move.FlySpeed + gravityComp) or gravityComp
            pcall(function()
                root.AssemblyLinearVelocity = vel
                root.AssemblyAngularVelocity = Vector3.zero
            end)
        end
    elseif manualFlyActive then
        manualFlyActive = false
        HUB.SetShield("fly", false)
        if not HUB.FlightActive then
            HUB.EndFlight()
        end
    end

    local speedAllowed = (HUB.Move.SpeedEnabled or HUB.Move.SpeedForced)
        and not HUB.FlightActive
        and not HUB.Move.Fly
        and not (HUB.Farm and HUB.Farm.Steal and HUB.Farm.Steal.Active)
        and not (HUB.Farm and HUB.Farm.TreadmillRiding)
        and not HUB.IsRagdolled()

    if speedAllowed then
        local root = HUB.Root()
        local hum = HUB.Humanoid()
        if root and hum and not hum.PlatformStand and not hum.Sit and hum.MoveDirection.Magnitude > 0.001 then
            local flat = Vector3.new(hum.MoveDirection.X, 0, hum.MoveDirection.Z)
            if flat.Magnitude > 0.001 then
                speedVelActive = true
                local curVel = root.AssemblyLinearVelocity
                pcall(function()
                    root.AssemblyLinearVelocity = flat.Unit * HUB.Move.SpeedValue + Vector3.new(0, curVel.Y, 0)
                end)
            end
        elseif speedVelActive and root then
            speedVelActive = false
            local curVel = root.AssemblyLinearVelocity
            pcall(function()
                root.AssemblyLinearVelocity = Vector3.new(0, curVel.Y, 0)
            end)
        end
    elseif speedVelActive then
        speedVelActive = false
        local root = HUB.Root()
        if root and not HUB.FlightActive and not HUB.Move.Fly then
            local curVel = root.AssemblyLinearVelocity
            pcall(function()
                root.AssemblyLinearVelocity = Vector3.new(0, curVel.Y, 0)
            end)
        end
    end
end)

HUB.Connect(RunService.Heartbeat, function()
    HUB.ApplySpeedJump()

    if HUB.Move.AntiVoid and not HUB.FlightActive then
        local root = HUB.Root()
        if root and (root.Position.Y < -50 or root.Position.Y > 1500) then
            local safe = HUB.StealHome()
            pcall(function()
                root.CFrame = CFrame.new(safe + Vector3.new(0, 6, 0))
                root.AssemblyLinearVelocity = Vector3.zero
                root.AssemblyAngularVelocity = Vector3.zero
            end)
        end
    end
end)

local noclipWasActive = false
HUB.Connect(RunService.Stepped, function()
    if not (HUB.Move.Noclip or HUB.Movement.GodEnabled) then
        if noclipWasActive then
            noclipWasActive = false
            HUB.RestoreNoclip()
        end
        return
    end
    noclipWasActive = true
    local character = localPlayer and localPlayer.Character
    if not character then
        return
    end
    for _, part in ipairs(character:GetDescendants()) do
        if part:IsA("BasePart") then
            if HUB.Move.CollideOriginals[part] == nil then
                HUB.Move.CollideOriginals[part] = part.CanCollide
            end
            part.CanCollide = false
        end
    end
end)

HUB.Connect(localPlayer.CharacterAdded, function(character)
    HUB.Move.BaseWalk = nil
    HUB.Move.BaseJump = nil
    manualFlyActive = false
    speedVelActive = false
    HUB.UndoSwap()
    table.clear(HUB.Move.CollideOriginals)
    table.clear(HUB.Movement.GodPartOriginals)
    if HUB.Char and HUB.Char.TrapOriginals then
        table.clear(HUB.Char.TrapOriginals)
    end
    task.defer(function()
        local hum = character:WaitForChild("Humanoid", 10)
        if hum then
            HUB.Connect(hum:GetPropertyChangedSignal("JumpPower"), HUB.ApplySpeedJump)
            HUB.ApplySpeedJump()
            if HUB.Char and HUB.Char.AntiRagdoll then
                pcall(function()
                    hum:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, false)
                    hum:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)
                    hum:SetStateEnabled(Enum.HumanoidStateType.Physics, false)
                end)
            end
            if type(HUB.ApplyAntiDeath) == "function" then
                HUB.ApplyAntiDeath(hum)
            end
        end
    end)
end)

HUB.Connect(UserInputService.JumpRequest, function()
    if not HUB.Move.InfiniteJump then
        return
    end
    local humanoid = HUB.Humanoid()
    if humanoid then
        pcall(function()
            humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
        end)
    end
end)

do
    local tab = HUB.UI.Tabs.Player
    local section = tab:CreateSection({ Name = "Movement", Expanded = true })
    HUB.UI.Sections.Movement = section

    HUB.UI.Text(section, {
        Name = "Movement Status",
        Text = "Movement ready",
    })

    HUB.UI.Toggle(section, {
        Name = "Speed Boost",
        Note = "Smooth PreSimulation velocity boost while walking (auto-pauses while flying or stealing)",
        Default = false,
        Callback = function(value)
            HUB.Move.SpeedEnabled = value == true
            if not value then
                HUB.RestoreWalkSpeed()
            end
        end,
    })

    HUB.UI.Slider(section, {
        Name = "Boost Speed",
        Min = 20,
        Max = 1000,
        Default = 350,
        Increment = 5,
        Unit = "studs/s",
        Callback = function(value)
            HUB.Move.SpeedValue = math.clamp(tonumber(value) or 350, 20, 1000)
        end,
    })

    HUB.UI.Toggle(section, {
        Name = "Jump Boost",
        Default = false,
        Callback = function(value)
            local active = value == true
            HUB.Move.JumpEnabled = active
            HUB.SetShield("jump_boost", active)
            if active then
                HUB.ApplySpeedJump()
            else
                HUB.RestoreJumpPower()
            end
        end,
    })

    HUB.UI.Slider(section, {
        Name = "Boost Jump",
        Min = 0,
        Max = 200,
        Default = 50,
        Increment = 5,
        Callback = function(value)
            HUB.Move.JumpValue = tonumber(value) or 50
            HUB.ApplySpeedJump()
        end,
    })

    HUB.UI.Toggle(section, {
        Name = "Infinite Jump",
        Note = "Press space again while airborne (with anti-cheat shield)",
        Default = false,
        Callback = function(value)
            local active = value == true
            HUB.Move.InfiniteJump = active
            HUB.SetShield("jump", active)
        end,
    })

    HUB.UI.Dropdown(section, {
        Name = "Anti-Cheat Shield",
        Note = "Protection used during flight, auto steal and infinite jump",
        Options = { "Hybrid (Both)", "Disable Monitor", "Humanoid Swap" },
        Default = "Hybrid (Both)",
        Callback = function(value)
            local method = HUB.DropdownValue(value, "Hybrid (Both)")
            HUB.Movement.ShieldMethod = method
            if HUB.IsShielded() then
                if method == "Disable Monitor" then
                    HUB.UndoSwap()
                    HUB.DisableUgiMonitor(true)
                elseif method == "Humanoid Swap" or method == "Hybrid (Both)" then
                    HUB.SetShield("__refresh", true)
                    HUB.SetShield("__refresh", false)
                end
            end
        end,
    })

    HUB.UI.Toggle(section, {
        Name = "Fly",
        Note = "WASD to move, Space up, Left Ctrl down (PreSimulation velocity)",
        Default = false,
        Callback = function(value)
            HUB.Move.Fly = value == true
            if not value and not HUB.FlightActive then
                manualFlyActive = false
                HUB.EndFlight()
            end
        end,
    })

    HUB.UI.Slider(section, {
        Name = "Fly Speed",
        Min = 20,
        Max = 500,
        Default = 120,
        Increment = 10,
        Callback = function(value)
            HUB.Move.FlySpeed = tonumber(value) or 120
        end,
    })

    HUB.UI.Toggle(section, {
        Name = "Noclip",
        Note = "Walk through walls without breaking accessory collisions on disable",
        Default = false,
        Callback = function(value)
            local active = value == true
            HUB.Move.Noclip = active
            HUB.SetShield("noclip", active)
            if not active then
                HUB.RestoreNoclip()
            end
        end,
    })

    HUB.UI.Toggle(section, {
        Name = "Anti Void",
        Note = "Teleport back to safe ground if you fall under the map",
        Default = true,
        Callback = function(value)
            HUB.Move.AntiVoid = value == true
        end,
    })

    HUB.UI.Button(section, {
        Name = "Reset Movement",
        ButtonText = "Reset",
        ConfirmText = "Reset",
        Callback = function()
            HUB.Move.Fly = false
            HUB.Move.Noclip = false
            HUB.Move.InfiniteJump = false
            HUB.Move.SpeedEnabled = false
            HUB.Move.JumpEnabled = false
            HUB.Write(HUB.UI.Handles["Speed Boost"], false, false)
            HUB.Write(HUB.UI.Handles["Jump Boost"], false, false)
            HUB.Write(HUB.UI.Handles["Fly"], false, false)
            HUB.Write(HUB.UI.Handles["Noclip"], false, false)
            HUB.Write(HUB.UI.Handles["Infinite Jump"], false, false)
            HUB.SetShield(nil, false)
            HUB.RestoreWalkSpeed()
            HUB.RestoreJumpPower()
            HUB.RestoreNoclip()
            local humanoid = HUB.Humanoid()
            if humanoid then
                humanoid.PlatformStand = false
            end
            HUB.SetStatus(HUB.UI.Handles["Movement Status"], "Movement restored")
        end,
    })
end

-- ============================================================================
-- PLAYER: CHARACTER (Anti Death, Anti Ragdoll V2, Anti Trap, True Invis)
-- ============================================================================

HUB.Char = HUB.Char or {
    AntiDeath = true,
    AntiRagdoll = true,
    AntiFling = true,
    AntiTrap = true,
    InstantPrompts = true,
    Invisibility = false,
    TrapOriginals = setmetatable({}, { __mode = "k" }),
    PromptOriginals = setmetatable({}, { __mode = "k" }),
    RagdollBoostUntil = 0,
    InvisBusy = false,
    InvisPaused = false,
}

do
    local hookedHums = setmetatable({}, { __mode = "k" })

    local function healHum(hum)
        if not hum or not HUB.Char.AntiDeath or HUB.Char.InvisPaused then
            return
        end
        pcall(function()
            hum.BreakJointsOnDeath = false
            hum.RequiresNeck = false
            hum:SetStateEnabled(Enum.HumanoidStateType.Dead, false)
            local maxHp = tonumber(hum.MaxHealth) or 100
            local hp = tonumber(hum.Health) or 0
            if maxHp > 0 and hp > 0 and hp < maxHp then
                hum.Health = maxHp
            end
        end)
    end

    function HUB.ApplyAntiDeath(hum)
        hum = hum or HUB.Humanoid()
        if not hum then
            return
        end
        if not HUB.Char.AntiDeath then
            pcall(function()
                hum:SetStateEnabled(Enum.HumanoidStateType.Dead, true)
                hum.BreakJointsOnDeath = true
            end)
            return
        end
        healHum(hum)
        if not hookedHums[hum] then
            hookedHums[hum] = true
            if type(hum.HealthChanged) == "table" or typeof(hum.HealthChanged) == "RBXScriptSignal" then
                HUB.Connect(hum.HealthChanged, function(hp)
                    if HUB.Char.AntiDeath and not HUB.Char.InvisPaused and (tonumber(hp) or 0) > 0 then
                        healHum(hum)
                    end
                end)
            end
            HUB.Connect(hum:GetPropertyChangedSignal("MaxHealth"), function()
                healHum(hum)
            end)
            if hum.StateChanged then
                HUB.Connect(hum.StateChanged, function(_, newState)
                    if HUB.Char.AntiDeath and not HUB.Char.InvisPaused and newState == Enum.HumanoidStateType.Dead then
                        healHum(hum)
                        pcall(function()
                            hum:ChangeState(Enum.HumanoidStateType.Running)
                        end)
                    end
                end)
            end
        end
    end

    HUB.ApplyAntiDeath(HUB.Humanoid())
end

do
    local ragdollJoints = {
        BallSocketConstraint = true,
        NoCollisionConstraint = true,
        HingeConstraint = true,
    }
    local ragdollStates = {
        [Enum.HumanoidStateType.Physics] = true,
        [Enum.HumanoidStateType.Ragdoll] = true,
        [Enum.HumanoidStateType.FallingDown] = true,
    }
    local cachedControls = nil

    local function getControls()
        if cachedControls then
            return cachedControls
        end
        local ok, result = pcall(function()
            return require(localPlayer:WaitForChild("PlayerScripts", 3):WaitForChild("PlayerModule", 3)):GetControls()
        end)
        if ok then
            cachedControls = result
        end
        return cachedControls
    end

    local function cleanRagdoll(char, hum)
        if not char or not hum then
            return
        end
        local root = char:FindFirstChild("HumanoidRootPart")
        if root and root:IsA("BasePart") then
            local vel = root.AssemblyLinearVelocity
            local horiz = Vector3.new(vel.X, 0, vel.Z)
            local cap = hum.WalkSpeed + 5
            if horiz.Magnitude > cap or vel.Y > 0 then
                local clamped = horiz.Magnitude > cap and (horiz.Unit * cap) or horiz
                pcall(function()
                    root.AssemblyLinearVelocity = Vector3.new(clamped.X, math.min(vel.Y, 0), clamped.Z)
                end)
            end
        end

        local ragMod = HUB.Modules.Ragdoll
        if type(ragMod) == "table" then
            if type(ragMod.ClearClientRagdoll) == "function" then
                pcall(ragMod.ClearClientRagdoll)
            end
            if type(ragMod.Unragdoll) == "function" then
                pcall(ragMod.Unragdoll, char)
            end
        end

        for _, desc in ipairs(char:GetDescendants()) do
            if ragdollJoints[desc.ClassName] or (desc:IsA("Constraint") and string.find(string.lower(desc.Name), "ragdoll", 1, true)) then
                pcall(function()
                    desc:Destroy()
                end)
            elseif (desc:IsA("Motor6D") or desc:IsA("AnimationConstraint")) and not desc.Enabled then
                pcall(function()
                    desc.Enabled = true
                end)
            end
        end

        if ragdollStates[hum:GetState()] then
            pcall(function()
                hum:ChangeState(Enum.HumanoidStateType.Running)
            end)
        end
        pcall(function()
            hum:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, false)
            hum:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)
            hum:SetStateEnabled(Enum.HumanoidStateType.Physics, false)
            if localPlayer and tonumber(localPlayer:GetAttribute("RagdollEndTime")) and tonumber(localPlayer:GetAttribute("RagdollEndTime")) > 0 then
                localPlayer:SetAttribute("RagdollEndTime", 0)
            end
        end)
        if hum.PlatformStand and not HUB.Move.Fly then
            pcall(function()
                hum.PlatformStand = false
            end)
        end

        local ctrl = getControls()
        if ctrl and ctrl.controlsEnabled == false then
            pcall(function()
                ctrl:Enable()
            end)
        end
        local cam = workspace.CurrentCamera
        if cam and cam.CameraSubject ~= hum then
            pcall(function()
                cam.CameraSubject = hum
            end)
        end
    end

    local ragMod = HUB.Modules.Ragdoll
    if type(ragMod) == "table" and typeof(ragMod.ClientRagdollRemote) == "Instance" and ragMod.ClientRagdollRemote:IsA("RemoteEvent") then
        HUB.Connect(ragMod.ClientRagdollRemote.OnClientEvent, function()
            if HUB.Char.AntiRagdoll and not HUB.AntiGuard.Busy then
                HUB.Char.RagdollBoostUntil = os.clock() + 0.5
                local char = localPlayer.Character
                local hum = HUB.Humanoid()
                cleanRagdoll(char, hum)
            end
        end)
    end

    HUB.Connect(localPlayer:GetAttributeChangedSignal("RagdollEndTime"), function()
        if HUB.Char.AntiRagdoll and not HUB.AntiGuard.Busy then
            HUB.Char.RagdollBoostUntil = os.clock() + 0.5
        end
    end)

    HUB.Connect(RunService.Heartbeat, function()
        if HUB.AntiGuard.Busy then
            return
        end
        local char = localPlayer and localPlayer.Character
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        if not char or not hum or hum.Health <= 0 then
            return
        end

        if HUB.Char.AntiDeath and not HUB.Char.InvisPaused then
            HUB.ApplyAntiDeath(hum)
        end

        if HUB.Char.AntiFling and not HUB.Move.Fly and not HUB.MovementOwner() then
            local root = char:FindFirstChild("HumanoidRootPart")
            if root and root:IsA("BasePart") then
                local vel = root.AssemblyLinearVelocity
                local horiz = Vector3.new(vel.X, 0, vel.Z)
                local maxH = math.max(hum.WalkSpeed + 45, 75)
                local maxY = math.max(95, (hum.JumpPower or 50) * 1.45)
                if horiz.Magnitude > maxH or vel.Y > maxY then
                    local clamped = horiz.Magnitude > maxH and (horiz.Unit * maxH) or horiz
                    pcall(function()
                        root.AssemblyLinearVelocity = Vector3.new(clamped.X, math.min(vel.Y, maxY), clamped.Z)
                        root.AssemblyAngularVelocity = Vector3.zero
                    end)
                elseif root.AssemblyAngularVelocity.Magnitude > 14 then
                    pcall(function()
                        root.AssemblyAngularVelocity = Vector3.zero
                    end)
                end
            end
        end

        if not HUB.Char.AntiRagdoll then
            return
        end

        local now = os.clock()
        local needsClean = now <= (HUB.Char.RagdollBoostUntil or 0)
            or ragdollStates[hum:GetState()]
            or (hum.PlatformStand and not HUB.Move.Fly)
            or HUB.IsRagdolled()

        if not needsClean then
            for _, child in ipairs(char:GetDescendants()) do
                if ragdollJoints[child.ClassName] then
                    needsClean = true
                    break
                end
            end
        end

        if needsClean then
            HUB.Char.RagdollBoostUntil = math.max(HUB.Char.RagdollBoostUntil or 0, now + 0.4)
            cleanRagdoll(char, hum)
        end
    end)
end

local function disableTrapInst(trap)
    if not trap then
        return
    end
    local owner = trap:GetAttribute("Owner")
    if owner == localPlayer.Name or owner == localPlayer.UserId then
        return
    end
    if trap:IsA("BasePart") then
        if HUB.Char.TrapOriginals[trap] == nil then
            HUB.Char.TrapOriginals[trap] = trap.CanTouch
        end
        trap.CanTouch = false
    end
    for _, part in ipairs(trap:GetDescendants()) do
        if part:IsA("BasePart") then
            if HUB.Char.TrapOriginals[part] == nil then
                HUB.Char.TrapOriginals[part] = part.CanTouch
            end
            part.CanTouch = false
        end
    end
end

if type(CollectionService.GetInstanceAddedSignal) == "function" then
    HUB.Connect(CollectionService:GetInstanceAddedSignal("PlacedTrap"), function(trap)
        if HUB.Enabled(HUB.UI.Handles["Anti Trap"]) then
            disableTrapInst(trap)
        end
    end)
end

function HUB.AntiTrapPass()
    local toggle = HUB.UI.Handles["Anti Trap"]
    if not HUB.Enabled(toggle) then
        for part, original in pairs(HUB.Char.TrapOriginals) do
            if part and part.Parent then
                pcall(function()
                    part.CanTouch = original
                end)
            end
        end
        table.clear(HUB.Char.TrapOriginals)
        return
    end

    for _, trap in ipairs(CollectionService:GetTagged("PlacedTrap")) do
        disableTrapInst(trap)
    end
end

HUB.Connect(ProximityPromptService.PromptShown, function(prompt)
    if not prompt or not prompt:IsA("ProximityPrompt") or prompt.Name == "ClaimLostPart" then
        return
    end
    if HUB.Char.InstantPrompts then
        if HUB.Char.PromptOriginals[prompt] == nil then
            HUB.Char.PromptOriginals[prompt] = prompt.HoldDuration
        end
        pcall(function()
            prompt.HoldDuration = 0
        end)
    elseif HUB.Char.PromptOriginals[prompt] ~= nil then
        pcall(function()
            prompt.HoldDuration = HUB.Char.PromptOriginals[prompt]
        end)
    end
end)

-- True Rig Invisibility (server rig break + RightWrist/RightHand proxy)
do
    local function applyInvisVisual(char)
        if not char then
            return
        end
        for _, part in ipairs(char:GetDescendants()) do
            if part:IsA("BasePart") or part:IsA("Decal") then
                pcall(function()
                    part.LocalTransparencyModifier = HUB.Char.Invisibility and 0.65 or 0
                end)
            end
        end
    end

    local function applyRigInvisibility(char)
        if not char or not HUB.Char.Invisibility or char:GetAttribute("InvisApplied") == true then
            return
        end
        local root = char:WaitForChild("HumanoidRootPart", 5)
        local hum = char:WaitForChild("Humanoid", 5)
        if not root or not hum or hum.Health <= 0 then
            return
        end

        local hipHeight = hum.HipHeight
        HUB.Char.InvisPaused = true
        if type(replicatesignal) == "function" then
            pcall(function()
                if hum.ServerBreakJoints then
                    replicatesignal(hum.ServerBreakJoints)
                end
            end)
        end
        task.wait(0.12)
        if not HUB.Char.Invisibility or char.Parent == nil then
            HUB.Char.InvisPaused = false
            return
        end

        local wrist = Instance.new("Motor6D")
        wrist.Name = "RightWrist"
        wrist.C0 = CFrame.new(1.2, 0, 0)
        wrist.C1 = CFrame.new()
        wrist.Part0 = root
        wrist.Parent = root

        local hand = Instance.new("Part")
        hand.Name = "RightHand"
        hand.Size = Vector3.new(0.2, 0.2, 0.2)
        hand.Transparency = 1
        hand.CanCollide = false
        hand.CanTouch = false
        hand.CanQuery = false
        hand.Massless = true
        hand.CFrame = root.CFrame * wrist.C0
        wrist.Part1 = hand
        hand.Parent = char

        pcall(function()
            hum.HipHeight = hipHeight
        end)
        char:SetAttribute("InvisApplied", true)
        applyInvisVisual(char)
        HUB.Fire("RE/RigSync/AskRigWipe")
        HUB.Char.InvisPaused = false
    end

    HUB.Connect(localPlayer.CharacterAdded, function(char)
        if HUB.Char.Invisibility then
            HUB.Spawn(applyRigInvisibility, char)
        end
    end)

    HUB.Connect(RunService.Heartbeat, function()
        if not HUB.Char.Invisibility then
            return
        end
        local char = localPlayer and localPlayer.Character
        if not char or char:GetAttribute("InvisApplied") ~= true then
            return
        end
        local rightHand = char:FindFirstChild("RightHand")
        local tool = char:FindFirstChildWhichIsA("Tool")
        local handle = tool and tool:FindFirstChild("Handle")
        if rightHand and handle and handle:IsA("BasePart") then
            local offset = CFrame.new()
            for _, child in ipairs(rightHand:GetChildren()) do
                if child:IsA("JointInstance") and child.Name == "RightGrip" and child.Part1 == handle then
                    offset = child.C0 * child.C1:Inverse()
                    if child.Enabled then
                        child.Enabled = false
                    end
                end
            end
            pcall(function()
                handle.CFrame = rightHand.CFrame * offset
                handle.AssemblyLinearVelocity = Vector3.zero
                handle.AssemblyAngularVelocity = Vector3.zero
            end)
        end

        local hum = char:FindFirstChildOfClass("Humanoid")
        local root = char:FindFirstChild("HumanoidRootPart")
        if hum and root and hum.Health > 0 and not hum.Sit and not hum.PlatformStand and not HUB.Farm.Steal.Active and not HUB.Move.Fly then
            local moveDir = hum.MoveDirection
            local flat = Vector3.new(moveDir.X, 0, moveDir.Z)
            if flat.Magnitude > 0.01 then
                pcall(function()
                    hum.AutoRotate = false
                    root.CFrame = CFrame.lookAt(root.Position, root.Position + flat.Unit)
                end)
            end
        end
    end)

    function HUB.SetInvisibility(enabled)
        if enabled and HUB.Enabled(HUB.UI.Handles["Auto Swing"]) then
            HUB.Write(HUB.UI.Handles["Invisibility"], false, false)
            HUB.Notify("Invisibility", "Turn off Auto Swing first - both cannot run at the same time", 5)
            return
        end
        HUB.Char.Invisibility = enabled
        HUB.Move.SpeedForced = enabled
        local char = localPlayer and localPlayer.Character
        if enabled then
            if char then
                HUB.Spawn(applyRigInvisibility, char)
            end
            HUB.SetStatus(HUB.UI.Handles["Character Status"], "Invisibility active")
        else
            if char then
                char:SetAttribute("InvisApplied", nil)
                local root = char:FindFirstChild("HumanoidRootPart")
                local wrist = root and root:FindFirstChild("RightWrist")
                if wrist then
                    pcall(function()
                        wrist:Destroy()
                    end)
                end
                local rightHand = char:FindFirstChild("RightHand")
                if rightHand then
                    for _, child in ipairs(rightHand:GetChildren()) do
                        if child:IsA("JointInstance") and child.Name == "RightGrip" then
                            pcall(function()
                                child.Enabled = true
                            end)
                        end
                    end
                    pcall(function()
                        rightHand:Destroy()
                    end)
                end
                applyInvisVisual(char)
                local hum = char:FindFirstChildOfClass("Humanoid")
                if hum then
                    pcall(function()
                        hum.AutoRotate = true
                    end)
                end
            end
            if not HUB.Move.SpeedEnabled then
                HUB.RestoreWalkSpeed()
            end
            HUB.SetStatus(HUB.UI.Handles["Character Status"], "Invisibility disabled")
        end
    end
end

do
    local tab = HUB.UI.Tabs.Player
    local section = tab:CreateSection({ Name = "Character", Expanded = false })
    HUB.UI.Sections.Character = section

    HUB.UI.Text(section, {
        Name = "Character Status",
        Text = "Character ready",
    })

    HUB.UI.Toggle(section, {
        Name = "Anti Death / Auto Heal",
        Note = "Locks Dead state off, disables BreakJointsOnDeath, restores HP while not invis",
        Default = true,
        Callback = function(value)
            HUB.Char.AntiDeath = value == true
            HUB.ApplyAntiDeath(HUB.Humanoid())
        end,
    })

    HUB.UI.Toggle(section, {
        Name = "Anti Ragdoll",
        Note = "Blocks ragdoll states, clears joints, restores Motor6Ds & controls",
        Default = true,
        Callback = function(value)
            HUB.Char.AntiRagdoll = value == true
            local hum = HUB.Humanoid()
            if hum then
                pcall(function()
                    local allow = not HUB.Char.AntiRagdoll
                    hum:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, allow)
                    hum:SetStateEnabled(Enum.HumanoidStateType.FallingDown, allow)
                    hum:SetStateEnabled(Enum.HumanoidStateType.Physics, allow)
                end)
            end
        end,
    })

    HUB.UI.Toggle(section, {
        Name = "Anti Fling & Knockback",
        Note = "Clamps sudden enemy knockback/fling spikes automatically",
        Default = true,
        Callback = function(value)
            HUB.Char.AntiFling = value == true
        end,
    })

    local trapToggle
    trapToggle = HUB.UI.Toggle(section, {
        Name = "Anti Trap",
        Note = "Disable other players' placed traps",
        Default = true,
        Callback = function(value)
            if value then
                HUB.ToggleLoop(trapToggle, 0.5, HUB.AntiTrapPass)
            else
                HUB.AntiTrapPass()
            end
        end,
    })

    HUB.UI.Toggle(section, {
        Name = "Instant Prompts",
        Note = "Set every proximity prompt hold time to zero",
        Default = true,
        Callback = function(value)
            HUB.Char.InstantPrompts = value == true
        end,
    })

    HUB.UI.Toggle(section, {
        Name = "Invisibility",
        Note = "Makes your character invisible with RightWrist/RightHand rig proxy",
        Default = false,
        Callback = function(value)
            HUB.SetInvisibility(value == true)
        end,
    })
end

-- ============================================================================
-- PLAYER: COMBAT (Adaptive Predictive Chase + Ping Comp + UCB1 Lead + Wall Avoid)
-- ============================================================================

HUB.Combat = HUB.Combat or {
    Mode = "Nearest",
    Target = "",
    LabelToName = {},
    Picker = nil,
    Range = 25,
    Delay = 0.2,
    LastSwing = 0,
    LastFire = 0,
    Trace = 0,
    AutoEquip = true,
    HitAura = false,
    Chase = false,
    ChaseSpeed = 400,
    ChaseMax = 750,
    Lead = 0.15,
    Sweep = 5,
    WallAvoid = true,
    QuickBar2 = false,
    Tracks = {},
    Holders = {},
    Pending = {},
    Stats = {
        { Hits = 0, Shots = 0 },
        { Hits = 0, Shots = 0 },
        { Hits = 0, Shots = 0 },
    },
    LeadOffsets = { -0.05, 0.05, 0.16 },
}

function HUB.IsBat(tool)
    if not tool or not tool:IsA("Tool") then
        return false
    end
    if tool:GetAttribute("IsBat") == true then
        return true
    end
    local gear = tool:GetAttribute("GearName") or tool.Name
    local lower = string.lower(tostring(gear))
    for _, pattern in ipairs({ "bat", "katana", "axe", "staff", "club", "hammer", "sword", "blade" }) do
        if string.find(lower, pattern, 1, true) then
            return true
        end
    end
    return false
end

function HUB.FindBat()
    local character = localPlayer and localPlayer.Character
    if character then
        for _, child in ipairs(character:GetChildren()) do
            if HUB.IsBat(child) then
                return child
            end
        end
    end
    local backpack = localPlayer and (localPlayer:FindFirstChildOfClass("Backpack") or localPlayer:FindFirstChild("Backpack"))
    if backpack then
        for _, child in ipairs(backpack:GetChildren()) do
            if HUB.IsBat(child) then
                return child
            end
        end
    end
    return nil
end

function HUB.CombatPlayerOptions()
    local list = {}
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= localPlayer then
            table.insert(list, p)
        end
    end
    table.sort(list, function(a, b)
        return string.lower(a.DisplayName) < string.lower(b.DisplayName)
    end)
    local counts = {}
    for _, p in ipairs(list) do
        counts[p.DisplayName] = (counts[p.DisplayName] or 0) + 1
    end
    local labels, map = {}, {}
    for _, p in ipairs(list) do
        local label = counts[p.DisplayName] > 1 and string.format("%s (@%s)", p.DisplayName, p.Name) or p.DisplayName
        table.insert(labels, label)
        map[label] = p.Name
    end
    if #labels == 0 then
        labels[1] = "No other players"
    end
    return labels, map
end

function HUB.RefreshCombatHolders()
    local holders = {}
    local field = HUB.ReadLocalFieldEggs()
    for uid, rec in pairs(field) do
        if rec.State == "Carried" then
            local model = workspace:FindFirstChild(uid)
            if model then
                for _, desc in ipairs(model:GetDescendants()) do
                    if desc:IsA("JointInstance") or desc:IsA("WeldConstraint") or desc:IsA("RigidConstraint") then
                        local ok, p0, p1 = pcall(function()
                            return desc.Part0, desc.Part1
                        end)
                        if ok then
                            for _, part in ipairs({ p0, p1 }) do
                                if typeof(part) == "Instance" and not part:IsDescendantOf(model) then
                                    local char = part:FindFirstAncestorOfClass("Model")
                                    local pl = char and (Players:GetPlayerFromCharacter(char) or Players:FindFirstChild(char.Name))
                                    if pl and pl ~= localPlayer and pl:IsA("Player") then
                                        holders[pl] = true
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= localPlayer and not holders[p] and p.Character then
            local tool = p.Character:FindFirstChildWhichIsA("Tool")
            if tool and (tool:GetAttribute("UID") or tool:GetAttribute("Uid") or tool:GetAttribute("EggUid")) then
                holders[p] = true
            end
        end
    end
    HUB.Combat.Holders = holders
end

function HUB.CombatEligible(player, targetRoot)
    if not player or player == localPlayer or not targetRoot then
        return false
    end
    local character = player.Character
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    if not humanoid or humanoid.Health <= 0 then
        return false
    end
    if character:GetAttribute("IsTrapped") == true then
        return false
    end
    if player:GetAttribute("InBossArena") == true or character:GetAttribute("InBossArena") == true then
        return false
    end
    local now = workspace:GetServerTimeNow()
    local ragdollEnd = tonumber(player:GetAttribute("RagdollEndTime")) or tonumber(character:GetAttribute("RagdollEndTime")) or 0
    if ragdollEnd > now then
        return false
    end
    return not HUB.InsideBase(targetRoot.Position)
end

local function trackVelocity(key, part)
    local tracks = HUB.Combat.Tracks
    local track = tracks[key]
    if not track then
        track = { Samples = {}, Smooth = Vector3.zero }
        tracks[key] = track
    end
    local now = os.clock()
    table.insert(track.Samples, { Time = now, Position = part.Position })
    while #track.Samples > 2 and now - track.Samples[1].Time > 0.25 do
        table.remove(track.Samples, 1)
    end
    local vel = part.AssemblyLinearVelocity or Vector3.zero
    local oldest = track.Samples[1]
    local dt = now - oldest.Time
    if dt >= 0.03 then
        local derived = (part.Position - oldest.Position) / dt
        if derived.Magnitude <= 1500 and vel.Magnitude <= derived.Magnitude * 1.4 then
            vel = derived
        end
    end
    local flat = Vector3.new(vel.X, 0, vel.Z)
    track.Smooth = track.Smooth:Lerp(flat, 0.28)
    return vel, track.Smooth
end

local function chooseBanditLead()
    local total = 0
    for _, st in ipairs(HUB.Combat.Stats) do
        total += st.Shots
    end
    local bestIdx, bestScore = 1, -math.huge
    for i, st in ipairs(HUB.Combat.Stats) do
        local score = (st.Hits + 1) / (st.Shots + 2) + math.sqrt(2 * math.log(total + 2) / (st.Shots + 1)) * 0.35
        if score > bestScore then
            bestScore = score
            bestIdx = i
        end
    end
    return bestIdx, HUB.Combat.LeadOffsets[bestIdx]
end

local function updateBanditOutcomes()
    local now = os.clock()
    for i = #HUB.Combat.Pending, 1, -1 do
        local p = HUB.Combat.Pending[i]
        local stat = HUB.Combat.Stats[p.Option]
        local ragNow = tonumber(p.Target:GetAttribute("RagdollEndTime")) or 0
        if ragNow > p.RagBefore + 0.01 then
            stat.Hits += 1
            stat.Shots += 1
            table.remove(HUB.Combat.Pending, i)
        elseif now - p.At > p.Wait then
            stat.Shots += 1
            table.remove(HUB.Combat.Pending, i)
        end
    end
end

local wallRayParams = RaycastParams.new()
wallRayParams.FilterType = Enum.RaycastFilterType.Exclude
wallRayParams.IgnoreWater = true

local function keepOffWalls(fromPos, toPos)
    if not HUB.Combat.WallAvoid then
        return toPos
    end
    local delta = toPos - fromPos
    if delta.Magnitude < 0.1 then
        return toPos
    end
    local ignore = {}
    for _, p in ipairs(Players:GetPlayers()) do
        if p.Character then
            table.insert(ignore, p.Character)
        end
    end
    wallRayParams.FilterDescendantsInstances = ignore
    local hit = workspace:Raycast(fromPos, delta, wallRayParams)
    if hit then
        return hit.Position + hit.Normal * 2.2
    end
    return toPos
end

function HUB.CombatTarget()
    local mode = HUB.Combat.Mode
    local range = HUB.Combat.Range
    local root = HUB.Root()
    if not root then
        return nil
    end

    if mode == "Specific Player" then
        local player = Players:FindFirstChild(HUB.Combat.Target)
        if player and player ~= localPlayer then
            local targetRoot = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
            if targetRoot and HUB.CombatEligible(player, targetRoot) and (targetRoot.Position - root.Position).Magnitude <= range then
                return player
            end
        end
        return nil
    end

    if mode == "Egg Holders" then
        HUB.RefreshCombatHolders()
    end

    local best, bestDist = nil, math.huge
    for _, player in ipairs(Players:GetPlayers()) do
        local targetRoot = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
        if targetRoot and HUB.CombatEligible(player, targetRoot) then
            local dist = (targetRoot.Position - root.Position).Magnitude
            if dist <= range and (mode ~= "Egg Holders" or HUB.Combat.Holders[player]) and dist < bestDist then
                best = player
                bestDist = dist
            end
        end
    end
    return best
end

function HUB.CombatTargets(range)
    local list = {}
    local root = HUB.Root()
    if not root then
        return list
    end
    for _, player in ipairs(Players:GetPlayers()) do
        local targetRoot = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
        if targetRoot and HUB.CombatEligible(player, targetRoot) then
            local dist = (targetRoot.Position - root.Position).Magnitude
            if dist <= range then
                table.insert(list, { Player = player, Distance = dist, Part = targetRoot })
            end
        end
    end
    table.sort(list, function(a, b)
        return a.Distance < b.Distance
    end)
    return list
end

function HUB.CombatNearestPlayer(maxDistance)
    if HUB.Combat.Mode == "Specific Player" then
        local p = Players:FindFirstChild(HUB.Combat.Target)
        local r = p and p.Character and p.Character:FindFirstChild("HumanoidRootPart")
        if r and HUB.CombatEligible(p, r) then
            return p
        end
        return nil
    elseif HUB.Combat.Mode == "Egg Holders" then
        HUB.RefreshCombatHolders()
        local root = HUB.Root()
        local best, bestD = nil, maxDistance or 500
        if root then
            for p in pairs(HUB.Combat.Holders) do
                local r = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
                if r and HUB.CombatEligible(p, r) then
                    local d = (r.Position - root.Position).Magnitude
                    if d < bestD then
                        bestD = d
                        best = p
                    end
                end
            end
        end
        return best
    end
    local list = HUB.CombatTargets(maxDistance or 500)
    return list[1] and list[1].Player or nil
end

function HUB.CombatPass(manual)
    local toggle = HUB.UI.Handles["Auto Swing"]
    if not manual and not HUB.Enabled(toggle) then
        return
    end
    if workspace:GetAttribute("PvPDisabled") == true then
        HUB.SetStatus(HUB.UI.Handles["Combat Status"], "PvP is disabled in this area")
        return
    end
    if HUB.Char.Invisibility then
        HUB.SetStatus(HUB.UI.Handles["Combat Status"], "Disabled while Invisibility is on")
        return
    end

    updateBanditOutcomes()
    local tool = HUB.FindBat()
    if not tool then
        HUB.SetStatus(HUB.UI.Handles["Combat Status"], "No bat found in backpack")
        return
    end

    local character = localPlayer and localPlayer.Character
    local humanoid = HUB.Humanoid()
    if tool.Parent ~= character then
        if HUB.Combat.AutoEquip and humanoid then
            pcall(function()
                humanoid:EquipTool(tool)
            end)
            task.wait(0.12)
        else
            HUB.SetStatus(HUB.UI.Handles["Combat Status"], "Equip your bat first")
            return
        end
    end

    local cooldown = tonumber(tool:GetAttribute("CooldownEndTime"))
    local ping = math.clamp(localPlayer:GetNetworkPing(), 0, 1)
    if cooldown and cooldown - ping * 0.5 > workspace:GetServerTimeNow() then
        return
    end
    if os.clock() - HUB.Combat.LastSwing < HUB.Combat.Delay then
        return
    end

    local useAura = HUB.Combat.HitAura or HUB.Combat.Mode == "Aura"
    if useAura then
        local targets = HUB.CombatTargets(HUB.Combat.Range + (tonumber(HUB.Combat.Sweep) or 0))
        if #targets == 0 then
            HUB.SetStatus(HUB.UI.Handles["Combat Status"], "Aura ready, no target in range")
            return
        end
        local swung = 0
        for _, entry in ipairs(targets) do
            HUB.Combat.Trace = (HUB.Combat.Trace or 0) + 1
            local trace = string.format("%d:%d:%d", localPlayer.UserId, HUB.Combat.Trace, math.floor(workspace:GetServerTimeNow() * 1000))
            if HUB.Fire("RE/BatSwing/Trigger", entry.Player, trace) then
                swung += 1
            end
            task.wait(0.04)
        end
        if swung > 0 then
            HUB.Combat.LastSwing = os.clock()
            HUB.SetStatus(HUB.UI.Handles["Combat Status"], string.format("Aura hit %d player(s)", swung))
        end
        return
    end

    local target = HUB.CombatTarget()
    if not target then
        if HUB.Combat.Chase and HUB.ClaimMovement("combat") then
            local nearest = HUB.CombatNearestPlayer(550)
            local targetRoot = nearest and nearest.Character and nearest.Character:FindFirstChild("HumanoidRootPart")
            if nearest and targetRoot then
                local vel, smooth = trackVelocity(nearest, targetRoot)
                local _, banditLead = chooseBanditLead()
                local aim = targetRoot.Position + smooth * (ping + (tonumber(HUB.Combat.Lead) or 0) + banditLead)
                local root = HUB.Root()
                if root then
                    aim = keepOffWalls(root.Position, aim)
                end
                local speed = math.clamp(HUB.Combat.ChaseSpeed + vel.Magnitude, 10, math.max(10, HUB.Combat.ChaseMax))
                HUB.SetStatus(HUB.UI.Handles["Combat Status"], "Chasing " .. nearest.DisplayName)
                HUB.FlyTo(aim + Vector3.new(0, 1.5, 0), speed, 0.7, function()
                    local curRoot = HUB.Root()
                    local liveRoot = nearest.Character and nearest.Character:FindFirstChild("HumanoidRootPart")
                    return not curRoot or not liveRoot or (liveRoot.Position - curRoot.Position).Magnitude <= HUB.Combat.Range * 0.85
                end)
            else
                HUB.SetStatus(HUB.UI.Handles["Combat Status"], "No hittable target found")
            end
            HUB.ReleaseMovement("combat")
            target = HUB.CombatTarget()
        else
            HUB.SetStatus(HUB.UI.Handles["Combat Status"], "No target in range")
        end
        if not target then
            return
        end
    end

    local optionIdx = chooseBanditLead()
    HUB.Combat.Trace = (HUB.Combat.Trace or 0) + 1
    local trace = string.format("%d:%d:%d", localPlayer.UserId, HUB.Combat.Trace, math.floor(workspace:GetServerTimeNow() * 1000))
    table.insert(HUB.Combat.Pending, {
        Target = target,
        Option = optionIdx,
        At = os.clock(),
        Wait = math.max(0.5, ping * 2 + 0.3),
        RagBefore = tonumber(target:GetAttribute("RagdollEndTime")) or 0,
    })

    if HUB.Fire("RE/BatSwing/Trigger", target, trace) then
        HUB.Combat.LastSwing = os.clock()
        HUB.SetStatus(HUB.UI.Handles["Combat Status"], "Swinging at " .. target.DisplayName)
    else
        HUB.SetStatus(HUB.UI.Handles["Combat Status"], "Swing request failed")
    end
end

HUB.Connect(UserInputService.InputBegan, function(input, processed)
    if processed or not HUB.Combat.QuickBar2 then
        return
    end
    if input.UserInputType == Enum.UserInputType.Keyboard and (input.KeyCode == Enum.KeyCode.Two or input.KeyCode == Enum.KeyCode.KeypadTwo) then
        HUB.Spawn(HUB.CombatPass, true)
    end
end)

do
    local tab = HUB.UI.Tabs.Player
    local section = tab:CreateSection({ Name = "Combat", Expanded = false })
    HUB.UI.Sections.Combat = section

    HUB.UI.Text(section, {
        Name = "Combat Status",
        Text = "Combat ready",
    })

    local combatToggle
    combatToggle = HUB.UI.Toggle(section, {
        Name = "Auto Swing",
        Note = "Equip a bat and hit targets using ping-compensated predictive lead",
        Default = false,
        Callback = function(value)
            if value and HUB.Char.Invisibility then
                HUB.Write(combatToggle, false, false)
                HUB.Notify("Combat", "Turn off Invisibility first - both cannot run together", 5)
                return
            end
            if combatToggle then
                HUB.ToggleLoop(combatToggle, 0.08, HUB.CombatPass)
            end
        end,
    })

    HUB.UI.Dropdown(section, {
        Name = "Hit Player",
        Options = { "Nearest", "Egg Holders", "Specific Player", "Aura" },
        Default = "Nearest",
        Callback = function(value)
            HUB.Combat.Mode = HUB.DropdownValue(value, "Nearest")
        end,
    })

    local pOptions, pMap = HUB.CombatPlayerOptions()
    HUB.Combat.LabelToName = pMap
    HUB.Combat.Picker = HUB.UI.Dropdown(section, {
        Name = "Target Player",
        Note = "Auto-updates when players join or leave",
        Options = pOptions,
        Default = pOptions[1],
        Callback = function(value)
            local lbl = HUB.DropdownValue(value, "")
            HUB.Combat.Target = HUB.Combat.LabelToName[lbl] or lbl
        end,
    })

    local function syncPicker()
        local picker = HUB.Combat.Picker
        local opts, map = HUB.CombatPlayerOptions()
        HUB.Combat.LabelToName = map
        if picker and type(picker.SetOptions) == "function" then
            pcall(picker.SetOptions, picker, opts, opts[1], false)
        end
    end
    HUB.Connect(Players.PlayerAdded, syncPicker)
    HUB.Connect(Players.PlayerRemoving, syncPicker)

    HUB.UI.Input(section, {
        Name = "Specific Player",
        Note = "Optional manual username override",
        Placeholder = "Username",
        Default = "",
        Callback = function(value)
            local s = tostring(value or "")
            if s ~= "" then
                HUB.Combat.Target = s
            end
        end,
    })

    HUB.UI.Slider(section, {
        Name = "Combat Range",
        Min = 5,
        Max = 100,
        Default = 25,
        Increment = 1,
        Unit = "m",
        Callback = function(value)
            HUB.Combat.Range = tonumber(value) or 25
        end,
    })

    HUB.UI.Slider(section, {
        Name = "Swing Delay",
        Min = 0.05,
        Max = 1,
        Default = 0.2,
        Increment = 0.05,
        AllowDecimals = true,
        Unit = "s",
        Callback = function(value)
            HUB.Combat.Delay = tonumber(value) or 0.2
        end,
    })

    HUB.UI.Toggle(section, {
        Name = "Auto Equip Bat",
        Default = true,
        Callback = function(value)
            HUB.Combat.AutoEquip = value == true
        end,
    })

    HUB.UI.Toggle(section, {
        Name = "Hit Aura",
        Note = "Swing at every player in range instead of a single target",
        Default = false,
        Callback = function(value)
            HUB.Combat.HitAura = value == true
        end,
    })

    HUB.UI.Text(section, {
        Name = "Chase Settings",
        Text = "Chase Settings",
    })

    HUB.UI.Toggle(section, {
        Name = "Combat Chase",
        Note = "Fly toward the chosen target when nobody is in range",
        Default = false,
        Callback = function(value)
            HUB.Combat.Chase = value == true
        end,
    })

    HUB.UI.Slider(section, {
        Name = "Hit Tween Speed",
        Min = 100,
        Max = 1000,
        Default = 400,
        Increment = 10,
        Unit = "studs/s",
        Callback = function(value)
            HUB.Combat.ChaseSpeed = math.clamp(tonumber(value) or 400, 100, 1000)
        end,
    })

    HUB.UI.Slider(section, {
        Name = "Hit Max Speed",
        Min = 100,
        Max = 1000,
        Default = 750,
        Increment = 10,
        Unit = "studs/s",
        Callback = function(value)
            HUB.Combat.ChaseMax = math.clamp(tonumber(value) or 750, 100, 1000)
        end,
    })

    HUB.UI.Slider(section, {
        Name = "Hit Lead",
        Note = "Aim ahead of a moving target based on its velocity",
        Min = 0,
        Max = 1,
        Default = 0.15,
        Increment = 0.01,
        AllowDecimals = true,
        Unit = "s",
        Callback = function(value)
            HUB.Combat.Lead = math.clamp(tonumber(value) or 0.15, 0, 1)
        end,
    })

    HUB.UI.Slider(section, {
        Name = "Hit Sweep",
        Note = "Extra aura radius around each target",
        Min = 0,
        Max = 30,
        Default = 5,
        Increment = 1,
        Unit = "m",
        Callback = function(value)
            HUB.Combat.Sweep = tonumber(value) or 5
        end,
    })

    HUB.UI.Toggle(section, {
        Name = "Wall Avoidance",
        Note = "Avoid steering straight into walls while chasing",
        Default = true,
        Callback = function(value)
            HUB.Combat.WallAvoid = value == true
        end,
    })

    HUB.UI.Button(section, {
        Name = "Add/Remove Hits On Quick Bar 2",
        Note = "Press 2 to trigger one combat pass while enabled",
        ButtonText = "Toggle",
        ConfirmText = "Toggled",
        Callback = function()
            HUB.Combat.QuickBar2 = not HUB.Combat.QuickBar2
            HUB.Notify("Combat", HUB.Combat.QuickBar2 and "Quick Bar 2 bound to combat pass" or "Quick Bar 2 unbound", 5)
        end,
    })

    HUB.UI.Button(section, {
        Name = "Swing Now",
        ButtonText = "Swing",
        ConfirmText = "Swung",
        Callback = function()
            HUB.Spawn(HUB.CombatPass, true)
        end,
    })
end

-- ============================================================================
-- PREDICTOR: DISCORD WEBHOOK + EGG / RIFT / FUSE PREDICTORS
-- ============================================================================

HUB.Predictor = HUB.Predictor or {
    Egg = true,
    Rift = true,
    Fuse = true,
}

do
    local tab = HUB.UI.Tabs.Predictor
    local section = tab:CreateSection({ Name = "Discord Webhook", Expanded = true })
    HUB.UI.Sections.Webhook = section

    HUB.UI.Text(section, {
        Name = "Webhook Status",
        Text = HUB.Webhook.Url ~= "" and "Webhook loaded" or "No webhook saved",
    })

    HUB.UI.Input(section, {
        Name = "Webhook URL",
        Placeholder = "https://discord.com/api/webhooks/...",
        Default = HUB.Webhook.Url,
        MaxLength = 300,
        Callback = function(value)
            HUB.Webhook.Url = tostring(value or "")
        end,
    })

    local whRarityOpts, whRarityMap = HUB.RarityList()
    HUB.UI.Dropdown(section, {
        Name = "Min Webhook Rarity",
        Note = "Only notify Discord for stolen/hatched eggs at or above this rarity",
        Options = whRarityOpts,
        Default = whRarityOpts[1],
        Callback = function(value)
            HUB.Webhook.MinRarity = whRarityMap[HUB.DropdownValue(value, "Any")] or 0
        end,
    })

    HUB.UI.Toggle(section, {
        Name = "Notify Stolen Eggs",
        Note = "Post a rich embed for every matching egg you bring home",
        Default = false,
        Callback = function(value)
            HUB.Webhook.Egg = value == true
        end,
    })

    HUB.UI.Toggle(section, {
        Name = "Notify Rare Hatch",
        Note = "Post a rich embed when Auto Hatch finishes matching eggs",
        Default = false,
        Callback = function(value)
            HUB.Webhook.Hatch = value == true
        end,
    })

    HUB.UI.Toggle(section, {
        Name = "Notify Rift",
        Note = "Post when a rift reward is claimed",
        Default = false,
        Callback = function(value)
            HUB.Webhook.Rift = value == true
        end,
    })

    HUB.UI.Toggle(section, {
        Name = "Notify Fusion",
        Note = "Post when a fusion reward is revealed",
        Default = false,
        Callback = function(value)
            HUB.Webhook.Fuse = value == true
        end,
    })

    HUB.UI.Toggle(section, {
        Name = "Ping @everyone",
        Note = "Mention everyone on every webhook message",
        Default = false,
        Callback = function(value)
            HUB.Webhook.PingEveryone = value == true
        end,
    })

    HUB.UI.Button(section, {
        Name = "Save Webhook",
        ButtonText = "Save",
        ConfirmText = "Saved",
        Callback = function()
            HUB.SaveWebhook(HUB.Webhook.Url)
            local valid = HUB.ValidWebhookUrl(HUB.Webhook.Url)
            HUB.SetStatus(HUB.UI.Handles["Webhook Status"], valid and "Webhook saved & valid" or (HUB.Webhook.Url == "" and "Webhook cleared" or "Invalid webhook URL"))
            HUB.Notify("Webhook", valid and "Webhook URL saved" or "Check webhook URL format", 5)
        end,
    })

    HUB.UI.Button(section, {
        Name = "Test Webhook",
        ButtonText = "Test",
        ConfirmText = "Sent",
        Callback = function()
            if not HUB.ValidWebhookUrl(HUB.Webhook.Url) then
                HUB.Notify("Webhook", "Paste a valid Discord webhook URL first", 5)
                return
            end
            HUB.WebhookEnqueue({
                username = "Apex Hub - Steal An Egg",
                avatar_url = HUB.Webhook.Logo ~= "" and HUB.Webhook.Logo or nil,
                embeds = { {
                    author = { name = localPlayer.DisplayName .. " (@" .. localPlayer.Name .. ")", icon_url = HUB.WebhookAvatar() },
                    title = "Webhook Connected",
                    description = "Rich Discord embeds active for **Steal An Egg Apex v" .. HUB.Version .. "**.",
                    color = 3718136,
                    footer = { text = "Apex Hub v" .. HUB.Version, icon_url = HUB.Webhook.Logo ~= "" and HUB.Webhook.Logo or nil },
                    timestamp = DateTime.now():ToIsoDate(),
                } },
            })
            HUB.SetStatus(HUB.UI.Handles["Webhook Status"], "Rich embed test queued")
        end,
    })
end

do
    local tab = HUB.UI.Tabs.Predictor
    local eggSec = tab:CreateSection({ Name = "Egg Predictor", Expanded = true })
    HUB.UI.Sections.EggPredictor = eggSec
    HUB.UI.Text(eggSec, { Name = "Egg Predictor Text", Text = "Reading egg portfolio & field..." })
    HUB.UI.Toggle(eggSec, {
        Name = "Egg Predictor Enabled",
        Default = true,
        Callback = function(value)
            HUB.Predictor.Egg = value == true
        end,
    })

    local riftSec = tab:CreateSection({ Name = "Rift Predictor", Expanded = false })
    HUB.UI.Sections.RiftPredictor = riftSec
    HUB.UI.Text(riftSec, { Name = "Rift Predictor Text", Text = "Reading rift schedule..." })
    HUB.UI.Toggle(riftSec, {
        Name = "Rift Predictor Enabled",
        Default = true,
        Callback = function(value)
            HUB.Predictor.Rift = value == true
        end,
    })

    local fuseSec = tab:CreateSection({ Name = "Fuse Predictor", Expanded = false })
    HUB.UI.Sections.FusePredictor = fuseSec
    HUB.UI.Text(fuseSec, { Name = "Fuse Predictor Text", Text = "Reading fuse machine..." })
    HUB.UI.Toggle(fuseSec, {
        Name = "Fuse Predictor Enabled",
        Default = true,
        Callback = function(value)
            HUB.Predictor.Fuse = value == true
        end,
    })
end

function HUB.UpdateEggPredictor()
    local phase = HUB.IsNight() and "Night" or "Day"
    local wall = HUB.WallSealed() and "Sealed" or "Open"
    local nextNight = HUB.TimeRemaining(HUB.NextNightTime())
    local nextReset = HUB.TimeRemaining(HUB.NextResetTime())

    local readyCount, growingCount, bagCount, totalIncome = 0, 0, 0, 0
    local growingList = {}
    for uid, rec in pairs(HUB.OwnerEggs()) do
        if type(rec) == "table" then
            local inc = HUB.EggValue(rec)
            totalIncome += inc
            if rec.Placement == nil then
                bagCount += 1
            elseif HUB.ReadyToHatch(uid) then
                readyCount += 1
            else
                growingCount += 1
                local hatchAt = tonumber(rec.HatchAt or rec.ReadyAt or (rec.Placement and rec.Placement.ReadyAt))
                table.insert(growingList, { Name = HUB.EggName(HUB.RecordCategory(rec)), Income = inc, HatchAt = hatchAt })
            end
        end
    end
    table.sort(growingList, function(a, b)
        return a.Income > b.Income
    end)

    local lines = {
        string.format("Cycle: %s | Wall: %s | Night: %s | Reset: %s", phase, wall, nextNight, nextReset),
        string.format("My Eggs: %d Ready | %d Growing | %d In Bag | %s", readyCount, growingCount, bagCount, HUB.FormatRate(totalIncome)),
    }

    if #growingList > 0 then
        local topGrow = {}
        for i = 1, math.min(3, #growingList) do
            local g = growingList[i]
            local timer = g.HatchAt and (" (" .. HUB.TimeRemaining(g.HatchAt) .. ")") or ""
            table.insert(topGrow, string.format("%s %s%s", g.Name, HUB.FormatRate(g.Income), timer))
        end
        table.insert(lines, "Top Growing: " .. table.concat(topGrow, " | "))
    end

    local field = HUB.ReadLocalFieldEggs()
    local topField = {}
    local owned = HUB.OwnedUidSet()
    for uid, rec in pairs(field) do
        if not owned[uid] and (rec.State == "Slot" or rec.State == "Dropped") then
            table.insert(topField, {
                Name = HUB.EggName(HUB.RecordCategory(rec)),
                Rarity = HUB.RarityName(HUB.RecordCategory(rec)),
                Value = HUB.EggValue(rec),
                Area = tostring(rec.AreaId or ""),
            })
        end
    end
    table.sort(topField, function(a, b)
        return a.Value > b.Value
    end)
    if #topField > 0 then
        local fieldParts = {}
        for i = 1, math.min(3, #topField) do
            local f = topField[i]
            table.insert(fieldParts, string.format("%s [%s] %s (%s)", f.Name, f.Rarity, HUB.FormatRate(f.Value), f.Area))
        end
        table.insert(lines, "Best On Map: " .. table.concat(fieldParts, " | "))
    end

    HUB.SetStatus(HUB.UI.Handles["Egg Predictor Text"], table.concat(lines, "\n"))
end

function HUB.UpdateRiftPredictor()
    local riftMod = HUB.Modules.Rift
    local state = HUB.RiftState()
    local now = workspace:GetServerTimeNow()

    if type(riftMod) ~= "table" or type(riftMod.BannerIdForPeriod) ~= "function" then
        if type(state) ~= "table" then
            HUB.SetStatus(HUB.UI.Handles["Rift Predictor Text"], "Rift data unavailable")
            return
        end
        HUB.SetStatus(HUB.UI.Handles["Rift Predictor Text"], string.format(
            "Banner: %s | Rotates: %s | Pity: %s/%s | Rerolls: %s",
            tostring(state.BannerDisplayName or "Unknown"),
            HUB.TimeRemaining(state.SecondsUntilRotation),
            tostring(state.PityCount or 0),
            tostring(state.PityThreshold or 0),
            tostring(state.FreeRefreshesRemaining or 0)
        ))
        return
    end

    local rotSec = tonumber(riftMod.RotationSeconds) or 10800
    local period = math.floor(now / rotSec)
    local curId = riftMod.BannerIdForPeriod(period)
    local endsIn = rotSec - (now % rotSec)

    local function bannerName(id)
        if type(riftMod.GetBannerDisplayName) == "function" then
            local ok, n = pcall(riftMod.GetBannerDisplayName, id)
            if ok and n then
                return tostring(n)
            end
        end
        return tostring(id)
    end

    local function bannerOdds(id)
        local bOk, banner = pcall(riftMod.GetBanner, id)
        local pets = (bOk and type(banner) == "table" and banner.Pets) or {}
        local totalW, rows = 0, {}
        for _, pet in ipairs(pets) do
            local wOk, w = pcall(riftMod.GetPetWeight, id, pet.AssetId)
            local wt = wOk and tonumber(w) or 0
            if wt > 0 then
                totalW += wt
                table.insert(rows, { Id = pet.AssetId, Weight = wt })
            end
        end
        for _, r in ipairs(rows) do
            r.Chance = totalW > 0 and (r.Weight / totalW * 100) or 0
        end
        table.sort(rows, function(a, b)
            return a.Chance > b.Chance
        end)
        return rows
    end

    local lines = {
        string.format("Active: %s | Ends in %s", bannerName(curId), HUB.FormatTime(endsIn)),
    }
    if type(state) == "table" then
        local reqNames = {}
        for _, r in ipairs(HUB.RiftRequirements(state)) do
            table.insert(reqNames, HUB.EggName(r))
        end
        table.insert(lines, string.format(
            "Pity: %s/%s | Rerolls: %s | Recipe: %s",
            tostring(state.PityCount or 0),
            tostring(state.PityThreshold or 0),
            tostring(state.FreeRefreshesRemaining or 0),
            #reqNames > 0 and table.concat(reqNames, ", ") or "None"
        ))
    end

    local odds = curId and bannerOdds(curId) or {}
    if #odds > 0 then
        local oddParts = {}
        for _, o in ipairs(odds) do
            table.insert(oddParts, string.format("%s (%.1f%%)", HUB.EggName(o.Id), o.Chance))
        end
        table.insert(lines, "Odds: " .. table.concat(oddParts, ", "))
    end

    local upcoming = {}
    for i = 1, 5 do
        local nxtId = riftMod.BannerIdForPeriod(period + i)
        local startAt = (period + i) * rotSec
        local tStr = ""
        local okD, d = pcall(os.date, "%I:%M %p", math.floor(startAt))
        if okD and d then
            tStr = " @ " .. tostring(d):gsub("^0", "")
        end
        table.insert(upcoming, string.format("#%d %s (in %s%s)", i, bannerName(nxtId), HUB.FormatTime(startAt - now), tStr))
    end
    table.insert(lines, "Upcoming:\n  " .. table.concat(upcoming, "\n  "))

    HUB.SetStatus(HUB.UI.Handles["Rift Predictor Text"], table.concat(lines, "\n"))
end

do
    local defaultBands = {
        { min = 0.85, max = 1.05, weight = 2000 },
        { min = 1.45, max = 1.55, weight = 250 },
        { min = 1.9, max = 2.1, weight = 125 },
        { min = 2.85, max = 3.15, weight = 62.5 },
        { min = 3.8, max = 4.2, weight = 31.25 },
        { min = 0.3, max = 0.45, weight = 18 },
        { min = 0.1, max = 0.2, weight = 5 },
        { min = 5.8, max = 6.2, weight = 15.625 },
        { min = 9.5, max = 12.5, weight = 3 },
        { min = 12, max = 17, weight = 0.05 },
        { min = 20, max = 35, weight = 0.0001 },
    }
    local cachedBands = nil

    local function scaleBands()
        if cachedBands then
            return cachedBands
        end
        local recMod = HUB.Modules.EggRecords
        local getup = (type(debug) == "table" and debug.getupvalues) or getupvalues
        if type(recMod) == "table" and type(recMod.DrawAssetScale) == "function" and type(getup) == "function" then
            local ok, ups = pcall(getup, recMod.DrawAssetScale)
            if ok and type(ups) == "table" then
                for _, v in pairs(ups) do
                    if type(v) == "table" and type(v[1]) == "table" and v[1].min and v[1].weight then
                        cachedBands = v
                        return cachedBands
                    end
                end
            end
        end
        cachedBands = defaultBands
        return cachedBands
    end

    local function bandBias(scales, minS, maxS)
        local kernel = HUB.Modules.FuseKernel
        if type(kernel) == "table" and type(kernel.BandWeightBias) == "function" then
            local ok, res = pcall(kernel.BandWeightBias, scales, minS, maxS)
            if ok and type(res) == "number" then
                return res
            end
        end
        local avg = (scales[1] + scales[2] + scales[3]) / 3
        return math.exp(math.log(avg) / math.log(2) * math.log((minS + maxS) / 2) / math.log(2) * 0.6)
    end

    function HUB.UpdateFusePredictor()
        local save = HUB.Save()
        if type(save) ~= "table" then
            HUB.SetStatus(HUB.UI.Handles["Fuse Predictor Text"], "Waiting for save data")
            return
        end
        local _, slotList = HUB.FusionSlotData(save)
        local inv = HUB.InventoryRecords()
        local items = {}
        for _, uid in ipairs(slotList) do
            local rec = inv[uid]
            if type(rec) == "table" then
                table.insert(items, rec)
            end
        end

        if #items == 0 then
            local statusStr = save.FusionEggReward and "Reward ready to reveal!" or ("Machine empty (0/" .. HUB.FuseRequired() .. ") | Money: " .. HUB.FormatMoney(HUB.Money()))
            HUB.SetStatus(HUB.UI.Handles["Fuse Predictor Text"], statusStr)
            return
        end

        local cat = HUB.RecordCategory(items[1])
        local info = HUB.AssetInfo(cat)
        local scales = {}
        local scaleSum = 0
        local bestMut, bestMutMult = nil, 0
        local slotParts = {}
        for i, rec in ipairs(items) do
            local s = HUB.RecordScale(rec)
            scales[i] = s
            scaleSum += s
            local muts = HUB.RecordMutations(rec)
            for k, v in pairs(muts) do
                local mId = type(v) == "string" and v or (v == true and type(k) == "string" and k) or nil
                if mId then
                    local mult = HUB.EarningsMultiplier({ mId })
                    if mult > bestMutMult then
                        bestMutMult = mult
                        bestMut = mId
                    end
                end
            end
            table.insert(slotParts, string.format("#%d: %.2fx %s", i, s, HUB.FormatRate(HUB.EggValue(rec))))
        end

        local lines = {
            string.format("Species: %s [%s] (%d/3) | Avg %.2fx", info.Name, info.RarityName, #items, scaleSum / #items),
            table.concat(slotParts, " | "),
        }

        if #items == 3 then
            local predMuts = bestMut and { bestMut } or {}
            local mutLabel = bestMut and HUB.MutationText(predMuts) or "Normal"
            local bands = scaleBands()
            local probs, totalW = {}, 0
            for _, b in ipairs(bands) do
                local w = b.weight * bandBias(scales, b.min, b.max)
                totalW += w
                table.insert(probs, { Min = b.min, Max = b.max, Weight = w })
            end
            table.sort(probs, function(a, b)
                return a.Weight > b.Weight
            end)
            local topBands = {}
            for i = 1, math.min(4, #probs) do
                local p = probs[i]
                local pct = totalW > 0 and (p.Weight / totalW * 100) or 0
                table.insert(topBands, string.format("%.2fx-%.2fx (%.1f%%)", p.Min, p.Max, pct))
            end
            local top1 = probs[1]
            local mult = HUB.EarningsMultiplier(predMuts)
            local minVal = info.EarningRate * HUB.ScaleFactor(top1.Min) * mult
            local maxVal = info.EarningRate * HUB.ScaleFactor(top1.Max) * mult
            table.insert(lines, "Predicted Mutation: " .. mutLabel)
            table.insert(lines, "Top Odds: " .. table.concat(topBands, " | "))
            table.insert(lines, string.format("Likely Value: %s ~ %s", HUB.FormatRate(minVal), HUB.FormatRate(maxVal)))
        else
            table.insert(lines, string.format("Load %d more %s to compute exact size odds", 3 - #items, info.Name))
        end

        HUB.SetStatus(HUB.UI.Handles["Fuse Predictor Text"], table.concat(lines, "\n"))
    end
end

-- Live background predictor & status preview updater -------------------------

HUB.Spawn(function()
    local tick = 0
    while HUB.Alive do
        task.wait(1)
        tick += 1
        if HUB.Predictor.Egg then
            pcall(HUB.UpdateEggPredictor)
        end
        if HUB.Predictor.Rift and tick % 2 == 0 then
            pcall(HUB.UpdateRiftPredictor)
        end
        if HUB.Predictor.Fuse then
            pcall(HUB.UpdateFusePredictor)
        end
        if tick % 3 == 0 then
            pcall(HUB.UpdatePenStatus)
            pcall(function()
                local eList, eTotal = HUB.CollectSellEggs()
                HUB.SetStatus(HUB.UI.Handles["Egg Sell Preview"], string.format("Egg matches - %d egg(s) (%s)", #eList, HUB.FormatMoney(eTotal)))
                local pList, pTotal = HUB.CollectSellPets()
                HUB.SetStatus(HUB.UI.Handles["Pet Sell Preview"], string.format("Pet matches - %d pet(s) (%s)", #pList, HUB.FormatMoney(pTotal)))
            end)
        end
    end
end)

-- ============================================================================
-- PROGRESS: AUTO PROGRESSION
-- ============================================================================

HUB.Progress = HUB.Progress or {
    Trails = false,
    Bases = false,
    Treadmills = false,
    Earnings = false,
    Codex = false,
    Limited = false,
    TrailRule = "Cheapest",
    LastCodex = 0,
    LastLimited = 0,
}

do
    local tab = HUB.UI.Tabs.Progress
    local section = tab:CreateSection({ Name = "Auto Progression", Expanded = true })
    HUB.UI.Sections.Progression = section

    HUB.UI.Text(section, {
        Name = "Progression Status",
        Text = "Idle",
    })

    local progressToggle
    progressToggle = HUB.UI.Toggle(section, {
        Name = "Auto Progression",
        Note = "Runs the progression options enabled below",
        Default = false,
        Callback = function()
            if progressToggle then
                HUB.ToggleLoop(progressToggle, 5, HUB.ProgressPass)
            end
        end,
    })

    HUB.UI.Toggle(section, {
        Name = "Auto Buy Trail",
        Default = false,
        Callback = function(value)
            HUB.Progress.Trails = value == true
        end,
    })

    HUB.UI.Dropdown(section, {
        Name = "Progress Trail Rule",
        Options = { "Cheapest", "Most Expensive Affordable" },
        Default = "Cheapest",
        Callback = function(value)
            HUB.Progress.TrailRule = HUB.DropdownValue(value, "Cheapest")
        end,
    })

    HUB.UI.Toggle(section, {
        Name = "Auto Upgrade Base",
        Default = false,
        Callback = function(value)
            HUB.Progress.Bases = value == true
        end,
    })

    HUB.UI.Toggle(section, {
        Name = "Auto Upgrade Treadmill",
        Default = false,
        Callback = function(value)
            HUB.Progress.Treadmills = value == true
        end,
    })

    HUB.UI.Toggle(section, {
        Name = "Auto Claim",
        Default = false,
        Callback = function(value)
            HUB.Progress.Earnings = value == true
        end,
    })

    HUB.UI.Toggle(section, {
        Name = "Auto Claim Index",
        Default = false,
        Callback = function(value)
            HUB.Progress.Codex = value == true
        end,
    })

    HUB.UI.Toggle(section, {
        Name = "Progress Limited Eggs",
        Default = false,
        Callback = function(value)
            HUB.Progress.Limited = value == true
        end,
    })

    HUB.UI.Button(section, {
        Name = "Run Progression Now",
        ButtonText = "Run",
        ConfirmText = "Running",
        Callback = function()
            HUB.Spawn(HUB.ProgressPass, true)
        end,
    })
end

function HUB.ProgressTrails()
    local module = HUB.Modules.Trails
    local directory = type(module) == "table" and module.Directory or nil
    if type(directory) ~= "table" then
        return false
    end
    local save = HUB.Save()
    local owned = type(save) == "table" and save.TrailInventory or {}
    local money = HUB.Money()
    local best = nil
    local wantExpensive = HUB.Progress.TrailRule == "Most Expensive Affordable"
    local bestCost = wantExpensive and -1 or math.huge

    for key, data in pairs(directory) do
        if type(data) == "table" then
            local id = data.Id or data._id or data.Name or (type(key) == "string" and key) or nil
            local cost = tonumber(data.Cost or data.Price or data.CashCost) or 0
            local ownedFlag = owned[key] == true or (id and owned[id] == true)
            local better = wantExpensive and cost > bestCost or (not wantExpensive and cost < bestCost)
            if type(id) == "string" and not ownedFlag and cost > 0 and cost <= money and better then
                best = id
                bestCost = cost
            end
        end
    end

    if best then
        local ok, result = HUB.Invoke("RF/Trailwear/AskPurchase", best)
        return HUB.Success(ok, result)
    end
    return false
end

function HUB.NextBaseCost()
    local module = HUB.Modules.Bases
    local bases = type(module) == "table" and module.BASES or nil
    if type(bases) ~= "table" then
        return nil
    end
    local save = HUB.Save()
    local level = tonumber(save and (save.BaseUpgradeLevel or save.BaseLevel)) or 0
    local nextLevel = bases[level + 1] or bases[tostring(level + 1)]
    return type(nextLevel) == "table" and tonumber(nextLevel.Cost or nextLevel.Price) or nil, level
end

function HUB.ProgressBases()
    local module = HUB.Modules.Bases
    local cost, level = HUB.NextBaseCost()
    if not cost then
        return false
    end
    local maxLevel = math.huge
    if type(module) == "table" and type(module.GetMaxBaseLevel) == "function" then
        local ok, result = pcall(module.GetMaxBaseLevel)
        if ok and tonumber(result) then
            maxLevel = tonumber(result)
        end
    end
    if level >= maxLevel then
        return false
    end
    if HUB.Money() >= cost then
        local ok, result = HUB.Fire("RE/Homestead/AskBaseTierRaise")
        return HUB.Success(ok, result)
    end
    return false
end

function HUB.NextTreadmillCost()
    local module = HUB.Modules.Treadmills
    if type(module) ~= "table" or type(module.GetByUpgradeLevel) ~= "function" then
        return nil
    end
    local save = HUB.Save()
    local level = tonumber(save and (save.TreadmillUpgradeLevel or save.TreadmillLevel)) or 0
    local ok, nextTier = pcall(module.GetByUpgradeLevel, level + 1)
    if not ok or type(nextTier) ~= "table" then
        return nil
    end
    return tonumber(nextTier.Cost or nextTier.Price) or 0, nextTier.Id or nextTier._id or nextTier.Name, level
end

function HUB.ProgressTreadmills()
    local cost, id = HUB.NextTreadmillCost()
    if type(id) == "string" and cost and cost <= HUB.Money() then
        local raised, result = HUB.Invoke("RF/Treadmill/AskTierRaise", id)
        return HUB.Success(raised, result)
    end
    return false
end

function HUB.ProgressEarnings()
    local ok, pending = HUB.Invoke("RF/AwayEarnings/PendingCheck")
    if not ok or pending == nil or pending == false then
        return false
    end
    local amount = type(pending) == "table" and (tonumber(pending.Pending or pending.Amount or pending.Value or pending.Total) or 0)
        or (type(pending) == "number" and pending or 0)
    if amount > 0 or pending == true then
        local collected, result = HUB.Invoke("RF/AwayEarnings/AskCollect")
        return HUB.Success(collected, result)
    end
    return false
end

function HUB.ProgressLimitedEggs()
    local save = HUB.Save()
    if type(save) ~= "table" then
        return false
    end
    local gear = type(save.GearInventory) == "table" and save.GearInventory or {}
    local claimed = false

    local definitions = {
        { Id = "LimitedEgg", Gear = "GravityDisruptor", Module = "LimitedEgg", Lists = { { "Entries" }, { "MechaReroll", "Entries" } } },
        { Id = "BrainrotEgg", Gear = "BeeLauncher", Module = "BrainrotEgg", Lists = { { "Entries" } } },
        { Id = "MonsterEgg", Gear = "BeeLauncher", Module = "MonsterEgg", Lists = { { "Entries" }, { "MechaEntries" } } },
    }

    for _, definition in ipairs(definitions) do
        local owned = tonumber(gear[definition.Gear]) or 0
        if owned <= 0 then
            local module = HUB.Modules[definition.Module]
            local allClaimed, found = true, false
            if type(module) == "table" then
                for _, path in ipairs(definition.Lists) do
                    local node = module
                    for _, key in ipairs(path) do
                        node = type(node) == "table" and node[key] or nil
                    end
                    if type(node) == "table" then
                        for _, entry in ipairs(node) do
                            local assetId = type(entry) == "table" and (entry.AssetId or entry.AssetCategory or entry.Category) or nil
                            if type(assetId) == "string" then
                                found = true
                                if not HUB.IndexHas(assetId) then
                                    allClaimed = false
                                    break
                                end
                            end
                        end
                    end
                    if not allClaimed then
                        break
                    end
                end
            end
            if found and allClaimed then
                local ok, result = HUB.Invoke("RF/Codex/AskRedeemLimitedEgg", definition.Id)
                if HUB.Success(ok, result) then
                    claimed = true
                    HUB.InvalidateSave()
                end
            end
        end
    end

    return claimed
end

function HUB.ProgressCodex()
    local now = os.clock()
    local did = false
    if now - HUB.Progress.LastCodex > 30 then
        local ok, result = HUB.Invoke("RF/Codex/AskRedeemAll")
        if HUB.Success(ok, result) then
            did = true
        end
        HUB.Progress.LastCodex = now
    end
    if HUB.Progress.Limited and now - HUB.Progress.LastLimited > 15 then
        HUB.Progress.LastLimited = now
        if HUB.ProgressLimitedEggs() then
            did = true
        end
    end
    return did
end

function HUB.ProgressPass(manual)
    local toggle = HUB.UI.Handles["Auto Progression"]
    if not manual and not HUB.Enabled(toggle) then
        return
    end

    local actions = {}
    if HUB.Progress.Trails and HUB.ProgressTrails() then
        table.insert(actions, "trail")
    end
    if HUB.Progress.Bases and HUB.ProgressBases() then
        table.insert(actions, "base")
    end
    if HUB.Progress.Treadmills and HUB.ProgressTreadmills() then
        table.insert(actions, "treadmill")
    end
    if HUB.Progress.Earnings and HUB.ProgressEarnings() then
        table.insert(actions, "earnings")
    end
    if HUB.Progress.Codex and HUB.ProgressCodex() then
        table.insert(actions, "codex")
    end

    HUB.InvalidateSave()
    local bCost = HUB.NextBaseCost()
    local tCost = HUB.NextTreadmillCost()
    local suffix = string.format(
        "Next Base: %s | Treadmill: %s",
        bCost and HUB.FormatMoney(bCost) or "Max",
        tCost and HUB.FormatMoney(tCost) or "Max"
    )
    if #actions > 0 then
        HUB.SetStatus(HUB.UI.Handles["Progression Status"], "Upgraded [" .. table.concat(actions, ", ") .. "] | " .. suffix)
    else
        HUB.SetStatus(HUB.UI.Handles["Progression Status"], suffix)
    end
end

-- ============================================================================
-- SERVER TOOLS (Smart Hop + Visited Filter + Full ErrorPrompt Auto Rejoin)
-- ============================================================================

HUB.Server = HUB.Server or {
    Mode = "Least Players",
    JobId = "",
    ScriptUrl = "",
    AutoLoad = true,
    AutoRejoin = true,
    Visited = { [tostring(game.JobId or "")] = true },
    TeleportingAt = 0,
    RejoinFired = false,
}

function HUB.QueueScript(url)
    local clean = tostring(url or "")
    if clean == "" then
        return false
    end
    local code = string.format("loadstring(game:HttpGet(%q))()", clean)
    for _, qfn in ipairs({
        queue_on_teleport,
        typeof(syn) == "table" and syn.queue_on_teleport or nil,
        queueonteleport,
    }) do
        if type(qfn) == "function" then
            local ok = pcall(qfn, code)
            if ok then
                return true
            end
        end
    end
    return false
end

function HUB.ServerHop()
    local mode = HUB.Server.Mode
    local sortOrder = mode == "Most Players" and "Desc" or "Asc"
    local url = string.format(
        "https://games.roblox.com/v1/games/%d/servers/Public?sortOrder=%s&excludeFullGames=true&limit=100",
        game.PlaceId,
        sortOrder
    )
    HUB.SetStatus(HUB.UI.Handles["Server Status"], "Fetching public servers...")

    local ok, response = HUB.HttpRequest({ Url = url, Method = "GET" })
    if not ok or type(response) ~= "table" then
        HUB.SetStatus(HUB.UI.Handles["Server Status"], "Server list request failed")
        return
    end
    local body = response.Body or response.body
    local decodeOk, decoded = pcall(HttpService.JSONDecode, HttpService, tostring(body or ""))
    if not decodeOk or type(decoded) ~= "table" then
        HUB.SetStatus(HUB.UI.Handles["Server Status"], "Could not decode the server list")
        return
    end

    local list = decoded.data or decoded.Servers or decoded.servers or {}
    local choices = {}
    for _, server in ipairs(list) do
        local id = server.id or server.Id
        local playing = tonumber(server.playing) or 0
        local maxPlayers = tonumber(server.maxPlayers) or 0
        local ping = tonumber(server.ping) or 999
        if type(id) == "string" and id ~= game.JobId and (maxPlayers == 0 or playing < maxPlayers) then
            local unvisited = not HUB.Server.Visited[id]
            table.insert(choices, { Id = id, Playing = playing, Ping = ping, Unvisited = unvisited })
        end
    end

    if #choices == 0 then
        HUB.SetStatus(HUB.UI.Handles["Server Status"], "No joinable public servers found")
        return
    end

    -- Prefer unvisited servers if available
    local unvisitedPool = {}
    for _, c in ipairs(choices) do
        if c.Unvisited then
            table.insert(unvisitedPool, c)
        end
    end
    if #unvisitedPool > 0 and mode == "Fresh Unvisited" then
        choices = unvisitedPool
    end

    if mode == "Most Players" then
        table.sort(choices, function(a, b)
            return a.Playing > b.Playing
        end)
    elseif mode == "Least Players" then
        table.sort(choices, function(a, b)
            return a.Playing < b.Playing
        end)
    elseif mode == "Lowest Ping" then
        table.sort(choices, function(a, b)
            return a.Ping < b.Ping
        end)
    end

    local pick = choices[math.random(1, math.min(5, #choices))]
    if mode == "Random" or mode == "Fresh Unvisited" then
        pick = choices[math.random(1, #choices)]
    end

    HUB.Server.Visited[pick.Id] = true
    HUB.SetStatus(HUB.UI.Handles["Server Status"], string.format(
        "Hopping (%d players, %dms)...",
        pick.Playing,
        math.floor(pick.Ping)
    ))
    if HUB.Server.AutoLoad then
        HUB.QueueScript(HUB.Server.ScriptUrl)
    end
    task.wait(0.25)
    pcall(function()
        TeleportService:TeleportToPlaceInstance(game.PlaceId, pick.Id, localPlayer)
    end)
end

function HUB.JoinJob(jobId)
    local clean = tostring(jobId or "")
    if clean == "" then
        HUB.SetStatus(HUB.UI.Handles["Server Status"], "Paste a Job ID first")
        return
    end
    if HUB.Server.AutoLoad then
        HUB.QueueScript(HUB.Server.ScriptUrl)
    end
    HUB.SetStatus(HUB.UI.Handles["Server Status"], "Joining " .. clean)
    local ok, err = pcall(function()
        TeleportService:TeleportToPlaceInstance(game.PlaceId, clean, localPlayer)
    end)
    if not ok then
        HUB.SetStatus(HUB.UI.Handles["Server Status"], "Join failed: " .. tostring(err))
    end
end

-- Full Disconnect & ErrorPrompt Auto Rejoin Engine
do
    HUB.Connect(localPlayer.OnTeleport, function(state)
        if state == Enum.TeleportState.Failed then
            HUB.Server.TeleportingAt = 0
        else
            HUB.Server.TeleportingAt = os.clock()
        end
    end)

    local function hasErrorPrompt()
        local promptGui = CoreGui:FindFirstChild("RobloxPromptGui")
        local overlay = promptGui and promptGui:FindFirstChild("promptOverlay")
        return overlay ~= nil and overlay:FindFirstChild("ErrorPrompt") ~= nil
    end

    local function triggerDisconnectRejoin(message)
        if HUB.Server.RejoinFired or not HUB.Server.AutoRejoin then
            return
        end
        if HUB.Server.TeleportingAt > 0 and os.clock() - HUB.Server.TeleportingAt < 60 then
            return
        end
        local lower = string.lower(tostring(message or ""))
        if lower == "" or string.find(lower, "teleport", 1, true) then
            return
        end
        local errCode = nil
        pcall(function()
            errCode = GuiService:GetErrorCode()
        end)
        if errCode == Enum.ConnectionError.DisconnectDuplicatePlayer
            or string.find(lower, "banned", 1, true)
            or string.find(lower, "same account", 1, true)
        then
            return
        end

        HUB.Server.RejoinFired = true
        local closed = string.find(lower, "shut", 1, true) ~= nil
            or string.find(lower, "no longer", 1, true) ~= nil
            or string.find(lower, "closed", 1, true) ~= nil
        if HUB.Server.AutoLoad then
            HUB.QueueScript(HUB.Server.ScriptUrl)
        end
        HUB.Notify("Auto Rejoin", closed and "Server closed - joining a new server" or "Disconnected - rejoining now", 6)

        HUB.Spawn(function()
            local attempt = 0
            while HUB.Alive do
                attempt += 1
                local sameJob = not closed and tostring(game.JobId or "") ~= "" and attempt <= 2
                pcall(function()
                    if sameJob then
                        TeleportService:TeleportToPlaceInstance(game.PlaceId, game.JobId, localPlayer)
                    else
                        TeleportService:Teleport(game.PlaceId, localPlayer)
                    end
                end)
                task.wait(sameJob and 4 or 5)
            end
        end)
    end

    pcall(function()
        HUB.Connect(GuiService.ErrorMessageChanged, function(msg)
            task.wait(0.3)
            if hasErrorPrompt() then
                triggerDisconnectRejoin(msg)
            end
        end)
    end)

    HUB.Spawn(function()
        local promptGui = CoreGui:WaitForChild("RobloxPromptGui", 30)
        local overlay = promptGui and promptGui:WaitForChild("promptOverlay", 30)
        if not overlay then
            return
        end
        HUB.Connect(overlay.ChildAdded, function(child)
            if child.Name ~= "ErrorPrompt" then
                return
            end
            task.wait(0.2)
            local msg = ""
            for _, desc in ipairs(child:GetDescendants()) do
                if desc:IsA("TextLabel") and desc.Name == "ErrorMessage" then
                    msg = desc.Text
                    break
                end
            end
            if msg == "" then
                pcall(function()
                    msg = GuiService:GetErrorMessage()
                end)
            end
            triggerDisconnectRejoin(msg ~= "" and msg or "disconnected")
        end)
    end)

    HUB.Connect(TeleportService.TeleportInitFailed, function(player)
        if player == localPlayer and HUB.Server.AutoRejoin then
            HUB.Notify("Server", "Teleport init failed, retrying in 5s", 5)
            task.delay(5, function()
                if HUB.Alive then
                    pcall(function()
                        TeleportService:Teleport(game.PlaceId, localPlayer)
                    end)
                end
            end)
        end
    end)
end

do
    local tab = HUB.UI.Tabs.Server
    local section = tab:CreateSection({ Name = "Server", Expanded = true })
    HUB.UI.Sections.Server = section

    HUB.UI.Text(section, {
        Name = "Server Status",
        Text = string.format("Players: %d | Job: %s...", #Players:GetPlayers(), string.sub(tostring(game.JobId or ""), 1, 8)),
    })

    HUB.UI.Dropdown(section, {
        Name = "Server Hop Mode",
        Options = { "Least Players", "Most Players", "Lowest Ping", "Fresh Unvisited", "Random" },
        Default = "Least Players",
        Callback = function(value)
            HUB.Server.Mode = HUB.DropdownValue(value, "Least Players")
        end,
    })

    HUB.UI.Button(section, {
        Name = "Server Hop",
        ButtonText = "Hop",
        ConfirmText = "Hopping",
        Callback = function()
            HUB.Spawn(HUB.ServerHop)
        end,
    })

    HUB.UI.Button(section, {
        Name = "Rejoin Server",
        ButtonText = "Rejoin",
        ConfirmText = "Rejoining",
        Callback = function()
            if HUB.Server.AutoLoad then
                HUB.QueueScript(HUB.Server.ScriptUrl)
            end
            pcall(function()
                TeleportService:TeleportToPlaceInstance(game.PlaceId, game.JobId, localPlayer)
            end)
        end,
    })

    HUB.UI.Toggle(section, {
        Name = "Auto Rejoin When Disconnect",
        Note = "Rejoin automatically on ErrorPrompt disconnects & closed servers",
        Default = true,
        Callback = function(value)
            HUB.Server.AutoRejoin = value == true
        end,
    })

    HUB.UI.Input(section, {
        Name = "Job ID",
        Placeholder = "Roblox Job ID",
        Default = "",
        MaxLength = 80,
        Callback = function(value)
            HUB.Server.JobId = tostring(value or "")
        end,
    })

    HUB.UI.Button(section, {
        Name = "Join Job ID",
        ButtonText = "Join",
        ConfirmText = "Joining",
        Callback = function()
            HUB.JoinJob(HUB.Server.JobId)
        end,
    })

    HUB.UI.Button(section, {
        Name = "Copy Current Job ID",
        ButtonText = "Copy",
        ConfirmText = "Copied",
        Callback = function()
            local jobId = tostring(game.JobId or "")
            local copied = false
            if type(setclipboard) == "function" then
                copied = pcall(setclipboard, jobId)
            elseif type(toclipboard) == "function" then
                copied = pcall(toclipboard, jobId)
            end
            HUB.Notify("Server", copied and "Job ID copied" or ("Job ID: " .. jobId), 5)
        end,
    })

    HUB.UI.Input(section, {
        Name = "Auto Load Script URL",
        Note = "Queued before every hop, rejoin or Job ID join",
        Placeholder = "https://example.com/script.lua",
        Default = "",
        MaxLength = 300,
        Callback = function(value)
            HUB.Server.ScriptUrl = tostring(value or "")
        end,
    })

    HUB.UI.Toggle(section, {
        Name = "Auto Load Script",
        Default = true,
        Callback = function(value)
            HUB.Server.AutoLoad = value == true
            if value and HUB.Server.ScriptUrl ~= "" then
                HUB.QueueScript(HUB.Server.ScriptUrl)
            end
        end,
    })

    HUB.UI.Button(section, {
        Name = "Queue Script Now",
        ButtonText = "Queue",
        ConfirmText = "Queued",
        Callback = function()
            local ok = HUB.QueueScript(HUB.Server.ScriptUrl)
            HUB.Notify("Server", ok and "Script queued for the next teleport" or "Could not queue the script", 5)
        end,
    })
end

-- ============================================================================
-- MISC: PERFORMANCE & CONFIG UTILITY
-- ============================================================================

HUB.Optimizer = HUB.Optimizer or {
    Enabled = false,
    Generation = 0,
    Setters = {},
    SavedProps = setmetatable({}, { __mode = "k" }),
    Pending = {},
    Connections = {},
    Thread = nil,
}
HUB.Overlay = HUB.Overlay or {
    Gui = nil,
    Frame = nil,
    UiScale = nil,
    FpsLabel = nil,
    PingLabel = nil,
    EMA = 0,
    NextUpdate = 0,
    Size = 100,
    Position = { XScale = 0, XOffset = 16, YScale = 0, YOffset = 16 },
    Enabled = true,
}
HUB.Util = HUB.Util or {
    AntiAFK = true,
    Fullbright = false,
    FullbrightSnapshot = nil,
    FPSCap = 240,
    ConfigPath = "ApexEggHub/SAE_Config.json",
    LegacyConfigPath = "ChilliLibrary/SAE_Config.json",
}

do
    local opt = HUB.Optimizer
    local budget = 0.003

    local function saveGlobal(getter, setter, val)
        local ok, prev = pcall(getter)
        if not ok then
            return
        end
        table.insert(opt.Setters, { Setter = setter, Value = prev })
        pcall(setter, val)
    end

    local function saveProp(inst, prop, val)
        local bag = opt.SavedProps[inst]
        if not bag then
            bag = {}
            opt.SavedProps[inst] = bag
        end
        if bag[prop] == nil then
            local ok, prev = pcall(function()
                return inst[prop]
            end)
            if not ok then
                return
            end
            bag[prop] = { Value = prev }
        end
        pcall(function()
            inst[prop] = val
        end)
    end

    local function stripInst(inst)
        if not opt.Enabled or not inst or not inst.Parent then
            return
        end
        if inst:IsA("ParticleEmitter") then
            saveProp(inst, "Enabled", false)
            saveProp(inst, "Rate", 0)
        elseif inst:IsA("Trail") or inst:IsA("Beam") or inst:IsA("Fire") or inst:IsA("Smoke") or inst:IsA("Sparkles") or inst:IsA("PostEffect") then
            saveProp(inst, "Enabled", false)
        elseif inst:IsA("PointLight") or inst:IsA("SpotLight") or inst:IsA("SurfaceLight") then
            saveProp(inst, "Enabled", false)
            saveProp(inst, "Brightness", 0)
        elseif inst:IsA("Explosion") then
            saveProp(inst, "Visible", false)
        elseif inst:IsA("SpecialMesh") then
            saveProp(inst, "TextureId", "")
        elseif inst:IsA("Decal") or inst:IsA("Texture") then
            if not (inst.Name == "face" and inst.Parent and inst.Parent.Name == "Head") then
                saveProp(inst, "Transparency", 1)
            end
        elseif inst:IsA("MeshPart") then
            saveProp(inst, "RenderFidelity", Enum.RenderFidelity.Performance)
            saveProp(inst, "TextureID", "")
            saveProp(inst, "CastShadow", false)
            saveProp(inst, "Reflectance", 0)
            saveProp(inst, "Material", Enum.Material.SmoothPlastic)
        elseif inst:IsA("BasePart") then
            saveProp(inst, "CastShadow", false)
            saveProp(inst, "Reflectance", 0)
            saveProp(inst, "Material", Enum.Material.SmoothPlastic)
        elseif inst:IsA("Clouds") then
            saveProp(inst, "Cover", 0)
            saveProp(inst, "Density", 0)
        elseif inst:IsA("Atmosphere") then
            saveProp(inst, "Density", 0)
            saveProp(inst, "Haze", 0)
            saveProp(inst, "Glare", 0)
        end
    end

    local function disableOptimizer()
        if not opt.Enabled and opt.Generation == 0 then
            return
        end
        opt.Enabled = false
        opt.Generation += 1
        for _, c in ipairs(opt.Connections) do
            pcall(function()
                c:Disconnect()
            end)
        end
        table.clear(opt.Connections)
        table.clear(opt.Pending)
        if opt.Thread then
            pcall(task.cancel, opt.Thread)
            opt.Thread = nil
        end

        local started = os.clock()
        for inst, bag in pairs(opt.SavedProps) do
            if inst.Parent then
                for prop, entry in pairs(bag) do
                    pcall(function()
                        inst[prop] = entry.Value
                    end)
                end
            end
            opt.SavedProps[inst] = nil
            if os.clock() - started > budget then
                RunService.Heartbeat:Wait()
                started = os.clock()
            end
        end
        for i = #opt.Setters, 1, -1 do
            pcall(opt.Setters[i].Setter, opt.Setters[i].Value)
        end
        table.clear(opt.Setters)
    end

    function HUB.SetOptimizer(enabled)
        if not enabled then
            HUB.Spawn(disableOptimizer)
            return
        end
        if opt.Enabled then
            return
        end
        opt.Enabled = true
        opt.Generation += 1
        local gen = opt.Generation

        local function propSetter(obj, prop, val)
            saveGlobal(function()
                return obj[prop]
            end, function(v)
                obj[prop] = v
            end, val)
        end

        pcall(function()
            local rendering = settings().Rendering
            propSetter(rendering, "QualityLevel", Enum.QualityLevel.Level01)
            propSetter(rendering, "MeshPartDetailLevel", Enum.MeshPartDetailLevel.Level01)
        end)
        propSetter(Lighting, "GlobalShadows", false)
        propSetter(Lighting, "ShadowSoftness", 0)
        propSetter(Lighting, "FogEnd", 9e9)
        propSetter(Lighting, "EnvironmentDiffuseScale", 0)
        propSetter(Lighting, "EnvironmentSpecularScale", 0)
        local terrain = workspace:FindFirstChildOfClass("Terrain")
        if terrain then
            propSetter(terrain, "Decoration", false)
            propSetter(terrain, "WaterWaveSize", 0)
            propSetter(terrain, "WaterWaveSpeed", 0)
            propSetter(terrain, "WaterReflectance", 0)
            propSetter(terrain, "WaterTransparency", 1)
        end

        for _, root in ipairs({ workspace, Lighting }) do
            table.insert(opt.Connections, root.DescendantAdded:Connect(function(desc)
                if opt.Enabled and opt.Generation == gen then
                    table.insert(opt.Pending, desc)
                end
            end))
        end

        table.insert(opt.Connections, RunService.Heartbeat:Connect(function()
            if not opt.Enabled or opt.Generation ~= gen or #opt.Pending == 0 then
                return
            end
            local started = os.clock()
            while #opt.Pending > 0 and os.clock() - started < budget do
                stripInst(table.remove(opt.Pending))
            end
        end))

        opt.Thread = HUB.Spawn(function()
            for _, root in ipairs({ workspace, Lighting }) do
                local started = os.clock()
                for _, desc in ipairs(root:GetDescendants()) do
                    if not opt.Enabled or opt.Generation ~= gen then
                        return
                    end
                    stripInst(desc)
                    if os.clock() - started > budget then
                        RunService.Heartbeat:Wait()
                        started = os.clock()
                    end
                end
            end
        end)
    end

    HUB.AddCleanup(disableOptimizer)
end

function HUB.SetFullbright(enabled)
    local util = HUB.Util
    if enabled then
        if not util.FullbrightSnapshot then
            util.FullbrightSnapshot = {
                Brightness = Lighting.Brightness,
                ClockTime = Lighting.ClockTime,
                Ambient = Lighting.Ambient,
                OutdoorAmbient = Lighting.OutdoorAmbient,
                FogStart = Lighting.FogStart,
                FogEnd = Lighting.FogEnd,
            }
        end
        pcall(function()
            Lighting.Brightness = 3
            Lighting.ClockTime = 14
            Lighting.Ambient = Color3.fromRGB(255, 255, 255)
            Lighting.OutdoorAmbient = Color3.fromRGB(255, 255, 255)
            Lighting.FogStart = 100000
            Lighting.FogEnd = 100000
        end)
        util.Fullbright = true
    else
        if util.FullbrightSnapshot then
            pcall(function()
                Lighting.Brightness = util.FullbrightSnapshot.Brightness
                Lighting.ClockTime = util.FullbrightSnapshot.ClockTime
                Lighting.Ambient = util.FullbrightSnapshot.Ambient
                Lighting.OutdoorAmbient = util.FullbrightSnapshot.OutdoorAmbient
                Lighting.FogStart = util.FullbrightSnapshot.FogStart
                Lighting.FogEnd = util.FullbrightSnapshot.FogEnd
            end)
        end
        util.Fullbright = false
    end
end

-- Draggable Apex FPS and Ping Overlay Pill ----------------------------------

function HUB.UpdateOverlayScale()
    local ov = HUB.Overlay
    if not ov.UiScale then
        return
    end
    local cam = workspace.CurrentCamera
    local vp = cam and cam.ViewportSize or Vector2.new(1280, 720)
    if vp.X < 1 then
        vp = Vector2.new(1280, 720)
    end
    local base = math.clamp(vp.X * 0.085 / 132, 0.7, 1.4)
    ov.UiScale.Scale = base * math.clamp((ov.Size or 100) / 100, 0.6, 1.6)
end

function HUB.EnsureOverlay()
    local ov = HUB.Overlay
    if ov.Gui and ov.Gui.Parent then
        return
    end
    local gui = Instance.new("ScreenGui")
    gui.Name = HUB.RandomName()
    gui.ResetOnSpawn = false
    gui.IgnoreGuiInset = true
    gui.DisplayOrder = 58
    gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

    local frame = Instance.new("Frame", gui)
    frame.Name = HUB.RandomName()
    frame.Active = true
    frame.BackgroundColor3 = Color3.fromRGB(10, 14, 24)
    frame.BackgroundTransparency = 0.08
    frame.BorderSizePixel = 0
    local p = ov.Position or { XScale = 0, XOffset = 16, YScale = 0, YOffset = 16 }
    frame.Position = UDim2.new(p.XScale or 0, p.XOffset or 16, p.YScale or 0, p.YOffset or 16)
    frame.Size = UDim2.fromOffset(146, 34)
    Instance.new("UICorner", frame).CornerRadius = UDim.new(1, 0)
    local stroke = Instance.new("UIStroke", frame)
    stroke.Color = Color3.fromRGB(56, 189, 248)
    stroke.Thickness = 1.15
    stroke.Transparency = 0.45

    local pulseDot = Instance.new("Frame", frame)
    pulseDot.AnchorPoint = Vector2.new(0, 0.5)
    pulseDot.Position = UDim2.new(0, 11, 0.5, 0)
    pulseDot.Size = UDim2.fromOffset(6, 6)
    pulseDot.BackgroundColor3 = Color3.fromRGB(52, 211, 153)
    pulseDot.BorderSizePixel = 0
    Instance.new("UICorner", pulseDot).CornerRadius = UDim.new(1, 0)

    local uiScale = Instance.new("UIScale", frame)
    ov.UiScale = uiScale
    ov.Frame = frame
    HUB.UpdateOverlayScale()

    local function mkLabel(x, w, color)
        local l = Instance.new("TextLabel", frame)
        l.BackgroundTransparency = 1
        l.Position = UDim2.fromOffset(x, 9)
        l.Size = UDim2.fromOffset(w, 16)
        l.Text = "--"
        l.TextColor3 = color
        l.TextScaled = true
        l.TextXAlignment = Enum.TextXAlignment.Left
        l.Font = Enum.Font.GothamBold
        return l
    end

    ov.FpsLabel = mkLabel(22, 34, Color3.fromRGB(52, 211, 153))
    mkLabel(57, 22, Color3.fromRGB(148, 163, 184)).Text = "FPS"
    local div = Instance.new("Frame", frame)
    div.AnchorPoint = Vector2.new(0.5, 0.5)
    div.BackgroundColor3 = Color3.new(1, 1, 1)
    div.BackgroundTransparency = 0.82
    div.BorderSizePixel = 0
    div.Position = UDim2.new(0, 84, 0.5, 0)
    div.Size = UDim2.fromOffset(1, 14)
    ov.PingLabel = mkLabel(92, 30, Color3.fromRGB(52, 211, 153))
    mkLabel(123, 16, Color3.fromRGB(148, 163, 184)).Text = "ms"

    -- Dragging support
    local dragging, dragInput, dragStart, startPos = false, nil, Vector2.zero, nil
    HUB.Connect(frame.InputBegan, function(inp)
        if dragging or inp.UserInputState ~= Enum.UserInputState.Begin then
            return
        end
        if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            dragInput = inp.UserInputType == Enum.UserInputType.Touch and inp or nil
            dragStart = Vector2.new(inp.Position.X, inp.Position.Y)
            startPos = frame.Position
        end
    end)
    HUB.Connect(UserInputService.InputChanged, function(inp)
        if not dragging or not startPos then
            return
        end
        local match = (dragInput and inp == dragInput) or (not dragInput and inp.UserInputType == Enum.UserInputType.MouseMovement)
        if match then
            local d = Vector2.new(inp.Position.X, inp.Position.Y) - dragStart
            frame.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
        end
    end)
    HUB.Connect(UserInputService.InputEnded, function(inp)
        if not dragging then
            return
        end
        local match = (dragInput and inp == dragInput) or (not dragInput and inp.UserInputType == Enum.UserInputType.MouseButton1)
        if match then
            dragging = false
            dragInput = nil
            startPos = nil
            ov.Position = {
                XScale = frame.Position.X.Scale,
                XOffset = frame.Position.X.Offset,
                YScale = frame.Position.Y.Scale,
                YOffset = frame.Position.Y.Offset,
            }
        end
    end)

    local ok = pcall(function()
        gui.Parent = HUB.GuiParent()
    end)
    if not ok then
        gui:Destroy()
        return
    end
    ov.Gui = gui
    HUB.AddCleanup(function()
        pcall(function()
            gui:Destroy()
        end)
    end)
end

HUB.Connect(RunService.RenderStepped, function(dt)
    local ov = HUB.Overlay
    if not ov.Gui or not ov.Gui.Enabled or not ov.FpsLabel then
        return
    end
    local safeDt = math.clamp(dt, 0.001, 1)
    local instFps = 1 / safeDt
    if ov.EMA <= 0 then
        ov.EMA = instFps
    else
        ov.EMA += (instFps - ov.EMA) * (1 - math.exp(-safeDt * 8))
    end
    local now = os.clock()
    if now < (ov.NextUpdate or 0) then
        return
    end
    ov.NextUpdate = now + 0.2
    local fps = math.floor(ov.EMA + 0.5)
    ov.FpsLabel.Text = tostring(fps)
    ov.FpsLabel.TextColor3 = fps >= 100 and Color3.fromRGB(58, 255, 55) or (fps >= 50 and Color3.fromRGB(255, 214, 84) or Color3.fromRGB(255, 96, 96))

    local ping = 0
    pcall(function()
        ping = StatsService.Network.ServerStatsItem["Data Ping"]:GetValue()
    end)
    local pMs = math.floor(ping + 0.5)
    ov.PingLabel.Text = tostring(pMs)
    ov.PingLabel.TextColor3 = pMs <= 90 and Color3.fromRGB(58, 255, 55) or (pMs <= 180 and Color3.fromRGB(255, 214, 84) or Color3.fromRGB(255, 96, 96))
end)

do
    local hookedAntiAfk = {}

    function HUB.ApplyAntiAfkHook(enable)
        if type(getgc) ~= "function" or type(islclosure) ~= "function" or type(debug) ~= "table"
            or type(debug.info) ~= "function" or type(debug.getupvalues) ~= "function" or type(debug.setupvalue) ~= "function" then
            return 0
        end
        if not enable then
            for fn, idx in pairs(hookedAntiAfk) do
                pcall(debug.setupvalue, fn, idx, TeleportService)
            end
            table.clear(hookedAntiAfk)
            return 0
        end
        local patched = 0
        local fakeTp = {
            Teleport = function() end,
            TeleportToPlaceInstance = function() end,
        }
        local ok, gcList = pcall(getgc, false)
        if not ok or type(gcList) ~= "table" then
            return 0
        end
        for _, obj in ipairs(gcList) do
            if type(obj) == "function" and islclosure(obj) then
                local okInfo, src = pcall(debug.info, obj, "s")
                if okInfo and string.find(tostring(src or ""), "AntiAFK", 1, true) then
                    local okUps, ups = pcall(debug.getupvalues, obj)
                    if okUps and type(ups) == "table" then
                        for idx, val in pairs(ups) do
                            local isTp = val == TeleportService
                            if not isTp and typeof(val) == "Instance" then
                                local okTp, yesTp = pcall(function()
                                    return val:IsA("TeleportService")
                                end)
                                isTp = okTp and yesTp == true
                            end
                            if isTp then
                                if pcall(debug.setupvalue, obj, idx, fakeTp) then
                                    hookedAntiAfk[obj] = idx
                                    patched += 1
                                end
                            end
                        end
                    end
                end
            end
        end
        return patched
    end

    HUB.AddCleanup(function()
        HUB.ApplyAntiAfkHook(false)
    end)
end

local function triggerAntiAfk()
    if not HUB.Util.AntiAFK then
        return
    end
    HUB.ApplyAntiAfkHook(true)
    local ok, virtualUser = pcall(function()
        return game:GetService("VirtualUser")
    end)
    if ok and virtualUser then
        pcall(function()
            virtualUser:CaptureController()
            virtualUser:ClickButton2(Vector2.zero)
        end)
    end
end

HUB.Connect(localPlayer.Idled, triggerAntiAfk)
HUB.Spawn(function()
    while HUB.Alive do
        task.wait(840)
        triggerAntiAfk()
    end
end)

-- Config Save / Load ---------------------------------------------------------

function HUB.SaveConfig()
    if type(writefile) ~= "function" then
        HUB.Notify("Config", "writefile is not available in this executor", 5)
        return false
    end
    local lib = HUB.Library
    local data = {
        Controls = {},
        OverlayPosition = HUB.Overlay.Position,
        Theme = lib and lib.GetTheme and lib:GetTheme() or HUB.ThemeName,
        ToggleKey = lib and lib.ToggleKey and lib.ToggleKey.Name or "RightControl",
        Keybinds = lib and lib.GetKeybinds and lib:GetKeybinds() or {},
        Pinned = lib and lib.GetPinned and lib:GetPinned() or {},
    }
    for _, name in ipairs(HUB.UI.HandleOrder) do
        local meta = HUB.UI.HandleMeta[name]
        local handle = HUB.UI.Handles[name]
        if meta and not meta.SkipConfig and handle then
            local val = HUB.Read(handle)
            if val ~= nil then
                if meta.Kind == "multi" and type(val) == "table" then
                    data.Controls[name] = HUB.NormalizeMulti(val)
                else
                    data.Controls[name] = val
                end
            end
        end
    end
    if type(makefolder) == "function" then
        pcall(makefolder, "ApexEggHub")
    end
    local ok, json = pcall(HttpService.JSONEncode, HttpService, data)
    if not ok then
        return false
    end
    pcall(writefile, HUB.Util.ConfigPath, json)
    HUB.SetStatus(HUB.UI.Handles["Utility Status"], "Config saved")
    HUB.Notify("Config", "Saved hub configuration", 4)
    return true
end

function HUB.LoadConfig(silent)
    if type(readfile) ~= "function" then
        return false
    end
    local targetPath = nil
    for _, p in ipairs({ HUB.Util.ConfigPath, HUB.Util.LegacyConfigPath }) do
        if type(p) == "string" and (type(isfile) ~= "function" or isfile(p)) then
            targetPath = p
            break
        end
    end
    if not targetPath then
        return false
    end
    local ok, raw = pcall(readfile, targetPath)
    if not ok or type(raw) ~= "string" or raw == "" then
        return false
    end
    local decOk, data = pcall(HttpService.JSONDecode, HttpService, raw)
    if not decOk or type(data) ~= "table" then
        return false
    end
    local lib = HUB.Library
    if type(data.Theme) == "string" and lib and lib.SetTheme then
        lib:SetTheme(data.Theme)
    end
    if type(data.ToggleKey) == "string" and lib and lib.SetToggleKey then
        lib:SetToggleKey(data.ToggleKey)
    end
    if type(data.Keybinds) == "table" and lib and lib.SetKeybinds then
        lib:SetKeybinds(data.Keybinds)
    end
    if type(data.Pinned) == "table" and lib and lib.SetPinned then
        lib:SetPinned(data.Pinned)
    end
    if type(data.OverlayPosition) == "table" then
        HUB.Overlay.Position = data.OverlayPosition
        if HUB.Overlay.Frame then
            local p = data.OverlayPosition
            HUB.Overlay.Frame.Position = UDim2.new(p.XScale or 0, p.XOffset or 16, p.YScale or 0, p.YOffset or 16)
        end
    end
    if type(data.Controls) == "table" then
        for _, name in ipairs(HUB.UI.HandleOrder) do
            local val = data.Controls[name]
            local handle = HUB.UI.Handles[name]
            local meta = HUB.UI.HandleMeta[name]
            if val ~= nil and handle and meta and not meta.SkipConfig then
                HUB.Write(handle, val, true)
                if type(meta.Callback) == "function" then
                    pcall(meta.Callback, val)
                end
            end
        end
    end
    if not silent then
        HUB.SetStatus(HUB.UI.Handles["Utility Status"], "Config loaded")
        HUB.Notify("Config", "Loaded saved configuration", 4)
    end
    return true
end

do
    local tab = HUB.UI.Tabs.Misc
    local section = tab:CreateSection({ Name = "Performance", Expanded = true })
    HUB.UI.Sections.Performance = section

    HUB.UI.Slider(section, {
        Name = "FPS Cap",
        Note = "Uses the executor setfpscap function when available",
        Min = 30,
        Max = 1000,
        Default = 240,
        Increment = 1,
        Unit = " FPS",
        Callback = function(value)
            local cap = math.clamp(math.floor(tonumber(value) or 240), 30, 1000)
            HUB.Util.FPSCap = cap
            if type(setfpscap) == "function" then
                pcall(setfpscap, cap)
            end
        end,
    })

    HUB.UI.Button(section, {
        Name = "Apply FPS Cap",
        ButtonText = "Apply",
        ConfirmText = "Applied",
        Callback = function()
            local cap = tonumber(HUB.Util.FPSCap) or 240
            if type(setfpscap) == "function" then
                pcall(setfpscap, cap)
                HUB.Notify("Performance", "FPS cap set to " .. tostring(cap), 4)
            else
                HUB.Notify("Performance", "setfpscap is not available in this executor", 5)
            end
        end,
    })

    HUB.UI.Button(section, {
        Name = "Reset FPS Cap",
        ButtonText = "Reset",
        ConfirmText = "Reset",
        Callback = function()
            if type(setfpscap) == "function" then
                pcall(setfpscap, 240)
                HUB.Notify("Performance", "FPS cap reset to 240", 4)
            end
        end,
    })

    HUB.UI.Toggle(section, {
        Name = "Optimizer",
        Note = "Strip shadows, particles, decals, beams and terrain water cleanly (restorable)",
        Default = false,
        Callback = function(value)
            HUB.SetOptimizer(value == true)
        end,
    })

    local ovToggle = HUB.UI.Toggle(section, {
        Name = "FPS and Ping",
        Note = "Draggable FPS & Ping pill overlay",
        Default = true,
        Callback = function(value)
            HUB.EnsureOverlay()
            if HUB.Overlay.Gui then
                HUB.Overlay.Gui.Enabled = value == true
            end
        end,
    })

    HUB.UI.Slider(section, {
        Name = "FPS and Ping Size",
        Min = 60,
        Max = 160,
        Default = 100,
        Increment = 1,
        Unit = "%",
        SubOf = ovToggle,
        Callback = function(value)
            HUB.Overlay.Size = math.clamp(math.floor(tonumber(value) or 100), 60, 160)
            HUB.UpdateOverlayScale()
        end,
    })

    HUB.UI.Button(section, {
        Name = "Reset Overlay Position",
        ButtonText = "Reset",
        ConfirmText = "Reset",
        SubOf = ovToggle,
        Callback = function()
            HUB.Overlay.Position = { XScale = 0, XOffset = 16, YScale = 0, YOffset = 16 }
            if HUB.Overlay.Frame then
                HUB.Overlay.Frame.Position = UDim2.new(0, 16, 0, 16)
            end
        end,
    })

    HUB.UI.Toggle(section, {
        Name = "Fullbright",
        Default = false,
        Callback = function(value)
            HUB.SetFullbright(value == true)
        end,
    })
end

do
    local tab = HUB.UI.Tabs.Misc
    local section = tab:CreateSection({ Name = "Utility", Expanded = false })
    HUB.UI.Sections.Utility = section

    HUB.UI.Text(section, {
        Name = "Utility Status",
        Text = "Utility ready",
    })

    HUB.UI.Toggle(section, {
        Name = "Anti AFK",
        Note = "Neutralizes AntiAFK TeleportService kick & fires idle prevention",
        Default = true,
        Callback = function(value)
            HUB.Util.AntiAFK = value == true
            HUB.ApplyAntiAfkHook(HUB.Util.AntiAFK)
            HUB.SetStatus(HUB.UI.Handles["Utility Status"], value and "Anti AFK enabled" or "Anti AFK disabled")
        end,
    })

    HUB.UI.Button(section, {
        Name = "Save Config",
        Note = "Save all hub toggles, filters, sliders and overlay position",
        ButtonText = "Save",
        ConfirmText = "Saved",
        Callback = function()
            HUB.SaveConfig()
        end,
    })

    HUB.UI.Button(section, {
        Name = "Load Config",
        ButtonText = "Load",
        ConfirmText = "Loaded",
        Callback = function()
            if not HUB.LoadConfig(false) then
                HUB.Notify("Config", "No saved config file found", 4)
            end
        end,
    })

    HUB.UI.Button(section, {
        Name = "Unload Hub",
        ButtonText = "Unload",
        ConfirmText = "Unloaded",
        Callback = function()
            HUB.Cleanup()
            local destroyed = false
            for _, method in ipairs({ "Destroy", "Unload", "Remove" }) do
                local fn = window[method]
                if type(fn) == "function" then
                    pcall(fn, window)
                    destroyed = true
                    break
                end
            end
            if not destroyed then
                pcall(function()
                    library:Destroy()
                end)
            end
        end,
    })
end

-- ============================================================================
-- INFO / INTERFACE CUSTOMIZATION
-- ============================================================================

do
    local tab = HUB.UI.Tabs.Discord
    local section = tab:CreateSection({ Name = "Community", Expanded = true })
    HUB.UI.Sections.Community = section

    HUB.UI.Text(section, {
        Name = "Hub Info Text",
        Text = "Steal An Egg - Apex Engine v" .. HUB.Version .. "\n100% self-contained Glassmorphic UI | Zero external GitHub dependencies.\nUse Search, PIN Quick Dock & [Bind] on any control.",
    })

    HUB.UI.Dropdown(section, {
        Name = "UI Theme",
        Note = "Switch color palette live (saved in config)",
        Options = HUB.ThemeOrder,
        Default = HUB.ThemeName,
        SkipConfig = true,
        Callback = function(value)
            local picked = HUB.DropdownValue(value, "Abyss Cyan")
            if library and library.SetTheme then
                library:SetTheme(picked)
            end
        end,
    })

    HUB.UI.Dropdown(section, {
        Name = "Menu Toggle Key",
        Note = "Keyboard shortcut to hide/show the main menu",
        Options = { "RightControl", "RightShift", "Insert", "Home", "F4", "K" },
        Default = "RightControl",
        SkipConfig = true,
        Callback = function(value)
            local keyName = HUB.DropdownValue(value, "RightControl")
            if library and library.SetToggleKey then
                library:SetToggleKey(keyName)
            end
        end,
    })

    HUB.UI.Button(section, {
        Name = "Clear Keybinds & Pins",
        ButtonText = "Reset",
        ConfirmText = "Cleared",
        Callback = function()
            if library and library.SetKeybinds then
                library:SetKeybinds({})
            end
            if library and library.SetPinned then
                library:SetPinned({})
            end
            HUB.Notify("Interface", "Cleared all custom keybinds & quick pins", 4)
        end,
    })

    HUB.UI.Button(section, {
        Name = "Copy Hub Info",
        ButtonText = "Copy",
        ConfirmText = "Copied",
        Callback = function()
            local infoStr = "Steal An Egg Apex v" .. HUB.Version .. " | Native Standalone Engine"
            if type(setclipboard) == "function" then
                pcall(setclipboard, infoStr)
                HUB.Notify("Apex Hub", "Build info copied to clipboard", 4)
            else
                HUB.Notify("Apex Hub", infoStr, 4)
            end
        end,
    })

    HUB.UI.Text(section, {
        Name = "Version Text",
        Text = "Steal An Egg Apex v" .. HUB.Version .. "\nAll 22 sections active • Local native UI engine.",
    })
end

-- ============================================================================
-- FINALIZE, SPLASH HANDOFF & MASTER SCHEDULER
-- ============================================================================

if type(getgenv) == "function" then
    getgenv().ApexHubSaeCleanup = HUB.Cleanup
end

if HUB.Splash and HUB.Splash.SetProgress then
    HUB.Splash.SetProgress(0.86, "Restoring Saved Profile...", "Checking local config & keybinds", "STAGE 4 / 5")
end
pcall(HUB.LoadConfig, true)
if HUB.Splash and HUB.Splash.SetProgress then
    HUB.Splash.SetProgress(1.0, "Apex Engine Ready!", "Launching main interface...", "STAGE 5 / 5")
end
if HUB.Splash and HUB.Splash.FinishAndHide then
    HUB.Splash.FinishAndHide()
end

local finalizeOk, finalizeError = pcall(function()
    library:Finalize({
        Window = window,
        MainTab = defaultTab,
        ShowMainTab = true,
    })
end)
if not finalizeOk then
    HUB.Log("finalize failed:", finalizeError)
end

HUB.Spawn(function()
    while HUB.Alive do
        task.wait(2)
        local pending = {}
        for handle, spec in pairs(HUB.LoopSpecs) do
            local state = HUB.LoopState[handle]
            if HUB.Enabled(handle) and (not state or state.Running ~= true) then
                table.insert(pending, { Handle = handle, Spec = spec })
            end
        end
        for _, entry in ipairs(pending) do
            HUB.ToggleLoop(entry.Handle, entry.Spec.Interval, entry.Spec.Step)
        end
    end
end)

HUB.Spawn(function()
    task.wait(2.5)
    for _, handle in pairs(HUB.UI.Handles) do
        local callback = type(handle) == "table" and handle.SaeInitialCallback or nil
        if type(callback) == "function" and HUB.Enabled(handle, false) then
            local ok, err = pcall(callback, true)
            if not ok then
                HUB.Log("initial toggle callback failed:", err)
            end
        end
    end
end)

HUB.Notify("Steal An Egg Apex", "Loaded v" .. HUB.Version .. " - Self-contained engine & all modules ready.", 8)
HUB.Log("loaded v" .. HUB.Version)
