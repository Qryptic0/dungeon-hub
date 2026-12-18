--[[
    Dungeon Hub v1.0
    Auto farm for the wave dungeon game (place 85776757589518).

    Safety model (learned from live testing, 2026-12-18):
      * The server anti-cheat kicks for teleporting. This hub NEVER sets your
        position: it walks with Humanoid:MoveTo + PathfindingService only.
      * Weapon swings are not rate-limited by the server. 3, 5 and 8 swings/s were
        tested without a kick; the default is 3/s.
      * Spell cooldowns are enforced by the server, so abilities are cast the
        normal way (the same calls the game's own Q/E keys make), only when ready.
]]

-- Only run in this game (safe to keep in an AutoExec folder)
if game.GameId ~= 9931749389 then return end

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local PathfindingService = game:GetService("PathfindingService")
local HttpService = game:GetService("HttpService")

local LocalPlayer = Players.LocalPlayer
local Remotes = ReplicatedStorage:WaitForChild("remotes")

local cfgApi = { toggles = {}, btns = {} }
local extState = { fn = {} }

-- === THEME (Obsidian / Tekkit Dark Glass) ===
local THEME = {
    ShellBg           = Color3.fromRGB(14, 15, 17),
    PanelBg           = Color3.fromRGB(19, 20, 23),
    GroupBg           = Color3.fromRGB(27, 28, 32),
    RowHover          = Color3.fromRGB(34, 36, 41),
    PillBg            = Color3.fromRGB(38, 40, 46),
    PillHover         = Color3.fromRGB(48, 50, 58),
    InputBg           = Color3.fromRGB(17, 18, 21),
    Border            = Color3.new(1, 1, 1),
    BorderAlpha       = 0.89,
    BorderSoft        = Color3.new(1, 1, 1),
    BorderSoftAlpha   = 0.93,
    DividerAlpha      = 0.93,
    ScrollBar         = Color3.fromRGB(64, 67, 76),
    ToggleOn          = Color3.fromRGB(48, 205, 102),
    ToggleOff         = Color3.fromRGB(68, 70, 76),
    KnobColor         = Color3.new(1, 1, 1),
    SliderBlue        = Color3.fromRGB(58, 130, 246),
    AccentBright      = Color3.fromRGB(130, 178, 255),
    SuccessTintBg     = Color3.fromRGB(22, 42, 31),
    SuccessTintBorder = Color3.fromRGB(48, 110, 76),
    SuccessText       = Color3.fromRGB(116, 226, 162),
    Warning           = Color3.fromRGB(184, 102, 36),
    WarningBorder     = Color3.fromRGB(226, 138, 62),
    DangerTintBg      = Color3.fromRGB(44, 24, 28),
    DangerTintBorder  = Color3.fromRGB(108, 48, 56),
    DangerText        = Color3.fromRGB(240, 128, 134),
    Purple            = Color3.fromRGB(128, 72, 204),
    PurpleBorder      = Color3.fromRGB(174, 126, 248),
    AccentZone        = Color3.fromRGB(54, 114, 224),
    AccentZoneBorder  = Color3.fromRGB(110, 162, 255),
    TextPrimary       = Color3.fromRGB(242, 243, 245),
    TextSecondary     = Color3.fromRGB(154, 159, 169),
    TextMuted         = Color3.fromRGB(110, 114, 124),
}


-- === UI CLEANUP & SETUP ===
local globalEnv = (type(getgenv) == "function" and getgenv()) or _G
if type(globalEnv._DungeonHub_Teardown) == "function" then
    pcall(globalEnv._DungeonHub_Teardown)
    globalEnv._DungeonHub_Teardown = nil
end

local pGui = LocalPlayer:WaitForChild("PlayerGui")
local old = pGui:FindFirstChild("DungeonHubUI")
if old then old:Destroy() end

local connections = {}
local function track(conn)
    table.insert(connections, conn)
    return conn
end

local isTornDown = false
local teardownAll = nil

local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "DungeonHubUI"
ScreenGui.ResetOnSpawn = false
ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
ScreenGui.Parent = pGui
track(ScreenGui.Destroying:Connect(function()
    if teardownAll then teardownAll() end
end))

local function tween(obj, props, dur)
    TweenService:Create(obj, TweenInfo.new(dur or 0.16, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), props):Play()
end

local function addCorner(inst, radius)
    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(0, radius or 8)
    c.Parent = inst
    return c
end

local function addStroke(inst, color, thickness, transparency)
    local s = Instance.new("UIStroke")
    local col = color or THEME.Border
    s.Color = col
    s.Thickness = thickness or 1
    if transparency ~= nil then
        s.Transparency = transparency
    elseif col == THEME.Border then
        s.Transparency = THEME.BorderAlpha
    elseif col == THEME.BorderSoft then
        s.Transparency = THEME.BorderSoftAlpha
    else
        s.Transparency = 0
    end
    s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    s.Parent = inst
    return s
end

local function addPad(inst, t, r, b, l)
    local p = Instance.new("UIPadding")
    p.PaddingTop = UDim.new(0, t or 8)
    p.PaddingRight = UDim.new(0, r or t or 8)
    p.PaddingBottom = UDim.new(0, b or t or 8)
    p.PaddingLeft = UDim.new(0, l or r or t or 8)
    p.Parent = inst
    return p
end

-- Root wrapper (snapped to exact integer screen coordinates to prevent 0.5px Windows viewport blur)
local WIN_W, WIN_H = 684, 512
local Root = Instance.new("Frame")
Root.Name = "MainRoot"
Root.AnchorPoint = Vector2.new(0, 0)
Root.Size = UDim2.fromOffset(WIN_W, WIN_H)
do
    local cam = workspace.CurrentCamera
    local vp = cam and cam.ViewportSize or Vector2.new(1920, 1080)
    Root.Position = UDim2.fromOffset(math.floor((vp.X - WIN_W) / 2), math.floor((vp.Y - WIN_H) / 2))
end
Root.BackgroundTransparency = 1
Root.Parent = ScreenGui

local function makeShadowLayer(pad, radius, trans)
    local sh = Instance.new("Frame")
    sh.Size = UDim2.new(1, pad * 2, 1, pad * 2)
    sh.Position = UDim2.fromOffset(-pad, -pad)
    sh.BackgroundColor3 = Color3.new(0, 0, 0)
    sh.BackgroundTransparency = trans
    sh.BorderSizePixel = 0
    sh.ZIndex = 1
    sh.Parent = Root
    addCorner(sh, radius)
end
makeShadowLayer(5, 16, 0.74)
makeShadowLayer(12, 22, 0.90)

-- Translucent Dark Glass Outer Shell (all 4 corners cleanly rounded on one frame)
local Window = Instance.new("Frame")
Window.Name = "MainWindow"
Window.Size = UDim2.new(1, 0, 1, 0)
Window.BackgroundColor3 = THEME.ShellBg
Window.BackgroundTransparency = 0.14
Window.BorderSizePixel = 0
Window.ClipsDescendants = false
Window.ZIndex = 2
Window.Parent = Root
addCorner(Window, 12)
addStroke(Window, THEME.Border, 1, THEME.BorderAlpha)

-- Floating Dropdown Overlay (renders above ScrollingFrames without clipping)
local DropdownBackdrop = Instance.new("TextButton")
DropdownBackdrop.Name = "DropdownBackdrop"
DropdownBackdrop.Size = UDim2.new(1, 0, 1, 0)
DropdownBackdrop.BackgroundTransparency = 1
DropdownBackdrop.Text = ""
DropdownBackdrop.ZIndex = 20
DropdownBackdrop.Visible = false
DropdownBackdrop.Parent = ScreenGui

local DropdownPanel = Instance.new("Frame")
DropdownPanel.Name = "DropdownPanel"
DropdownPanel.BackgroundColor3 = THEME.GroupBg
DropdownPanel.BorderSizePixel = 0
DropdownPanel.ZIndex = 21
DropdownPanel.Visible = false
DropdownPanel.ClipsDescendants = true
DropdownPanel.Parent = ScreenGui
addCorner(DropdownPanel, 8)
addStroke(DropdownPanel, THEME.Border, 1, THEME.BorderAlpha)

local DropdownScroll = Instance.new("ScrollingFrame")
DropdownScroll.Size = UDim2.new(1, 0, 1, 0)
DropdownScroll.BackgroundTransparency = 1
DropdownScroll.BorderSizePixel = 0
DropdownScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
DropdownScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
DropdownScroll.ScrollBarThickness = 3
DropdownScroll.ScrollBarImageColor3 = THEME.ScrollBar
DropdownScroll.ZIndex = 22
DropdownScroll.Parent = DropdownPanel
addPad(DropdownScroll, 5, 5, 5, 5)

local DropdownLayout = Instance.new("UIListLayout")
DropdownLayout.Padding = UDim.new(0, 2)
DropdownLayout.SortOrder = Enum.SortOrder.LayoutOrder
DropdownLayout.Parent = DropdownScroll

do
    local tip = Instance.new("TextLabel")
    tip.Name = "RowTooltip"
    tip.AutomaticSize = Enum.AutomaticSize.Y
    tip.Size = UDim2.fromOffset(300, 0)
    tip.BackgroundColor3 = THEME.GroupBg
    tip.BorderSizePixel = 0
    tip.TextColor3 = THEME.TextPrimary
    tip.Font = Enum.Font.BuilderSans
    tip.TextSize = 12
    tip.TextWrapped = true
    tip.TextXAlignment = Enum.TextXAlignment.Left
    tip.ZIndex = 30
    tip.Visible = false
    tip.Parent = ScreenGui
    addCorner(tip, 6)
    addStroke(tip, THEME.Border, 1, THEME.BorderAlpha)
    addPad(tip, 6, 9, 6, 9)
    local owner = nil
    cfgApi.showTip = function(lbl)
        owner = lbl
        tip.Text = lbl.Text
        local gp = ScreenGui.AbsolutePosition
        local w = math.max(220, math.min(320, lbl.AbsoluteSize.X))
        tip.Size = UDim2.fromOffset(w, 0)
        local x = math.clamp(lbl.AbsolutePosition.X - gp.X, 4, ScreenGui.AbsoluteSize.X - w - 4)
        tip.Position = UDim2.fromOffset(x, lbl.AbsolutePosition.Y - gp.Y + lbl.AbsoluteSize.Y + 4)
        tip.Visible = true
    end
    cfgApi.hideTip = function(lbl)
        if lbl == nil or owner == lbl then
            owner = nil
            tip.Visible = false
        end
    end
end

local activeDropdownBtn = nil
local function closeDropdown()
    if cfgApi.hideTip then cfgApi.hideTip() end
    DropdownBackdrop.Visible = false
    DropdownPanel.Visible = false
    activeDropdownBtn = nil
end

DropdownBackdrop.Activated:Connect(closeDropdown)

local function openDropdown(anchorBtn, options, isSelectedFn, onSelect, minWidth, multiMode)
    if activeDropdownBtn == anchorBtn and DropdownPanel.Visible then
        closeDropdown()
        return
    end
    activeDropdownBtn = anchorBtn

    for _, c in ipairs(DropdownScroll:GetChildren()) do
        if c:IsA("TextButton") then c:Destroy() end
    end

    for i, opt in ipairs(options) do
        local labelText = type(opt) == "table" and opt.label or tostring(opt)
        local isSel = isSelectedFn and isSelectedFn(i, opt) or false

        local itemBtn = Instance.new("TextButton")
        itemBtn.Size = UDim2.new(1, 0, 0, 28)
        itemBtn.BackgroundColor3 = isSel and THEME.PillBg or THEME.GroupBg
        itemBtn.BackgroundTransparency = isSel and 0.15 or 1
        itemBtn.Text = labelText
        itemBtn.TextXAlignment = Enum.TextXAlignment.Left
        itemBtn.TextColor3 = isSel and THEME.TextPrimary or THEME.TextSecondary
        itemBtn.Font = Enum.Font.BuilderSansMedium
        itemBtn.TextSize = 12
        itemBtn.AutoButtonColor = false
        itemBtn.LayoutOrder = i
        itemBtn.ZIndex = 23
        itemBtn.Parent = DropdownScroll
        addCorner(itemBtn, 6)
        addPad(itemBtn, 0, 20, 0, 10)

        local dot = Instance.new("Frame")
        dot.Size = UDim2.new(0, 6, 0, 6)
        dot.Position = UDim2.new(1, 6, 0.5, -3)
        dot.BackgroundColor3 = THEME.ToggleOn
        dot.BorderSizePixel = 0
        dot.ZIndex = 24
        dot.Visible = isSel
        dot.Parent = itemBtn
        addCorner(dot, 3)

        itemBtn.MouseEnter:Connect(function()
            tween(itemBtn, { BackgroundColor3 = THEME.RowHover, BackgroundTransparency = 0.1, TextColor3 = THEME.TextPrimary }, 0.08)
        end)
        itemBtn.MouseLeave:Connect(function()
            local curSel = isSelectedFn and isSelectedFn(i, opt) or false
            tween(itemBtn, {
                BackgroundColor3 = curSel and THEME.PillBg or THEME.GroupBg,
                BackgroundTransparency = curSel and 0.15 or 1,
                TextColor3 = curSel and THEME.TextPrimary or THEME.TextSecondary,
            }, 0.08)
        end)
        itemBtn.Activated:Connect(function()
            if multiMode then
                onSelect(i, opt)
                local curSel = isSelectedFn and isSelectedFn(i, opt) or false
                dot.Visible = curSel
                itemBtn.BackgroundColor3 = curSel and THEME.PillBg or THEME.GroupBg
                itemBtn.BackgroundTransparency = curSel and 0.15 or 1
                itemBtn.TextColor3 = curSel and THEME.TextPrimary or THEME.TextSecondary
            else
                closeDropdown()
                onSelect(i, opt)
            end
        end)
    end

    local rowH, gap = 28, 2
    local contentH = (#options * rowH) + (math.max(0, #options - 1) * gap) + 10
    local menuH = math.min(contentH, 210)
    local menuW = math.max(anchorBtn.AbsoluteSize.X, minWidth or 154)

    local guiPos = ScreenGui.AbsolutePosition
    local guiSize = ScreenGui.AbsoluteSize
    local ax = anchorBtn.AbsolutePosition.X + anchorBtn.AbsoluteSize.X - menuW
    local ay = anchorBtn.AbsolutePosition.Y + anchorBtn.AbsoluteSize.Y + 4

    local winBottom = Root.AbsolutePosition.Y + Root.AbsoluteSize.Y - 8
    local maxBottom = math.min(winBottom, guiPos.Y + guiSize.Y - 8)
    if ay + menuH > maxBottom and (anchorBtn.AbsolutePosition.Y - menuH - 4) >= guiPos.Y + 4 then
        ay = anchorBtn.AbsolutePosition.Y - menuH - 4
    end
    ax = math.clamp(ax, guiPos.X + 4, guiPos.X + guiSize.X - menuW - 4)

    DropdownScroll.CanvasPosition = Vector2.zero
    -- Grow-open animation (opens upward when flipped above the anchor)
    local openUp = ay < anchorBtn.AbsolutePosition.Y
    local finalX, finalY = math.floor(ax - guiPos.X), math.floor(ay - guiPos.Y)
    DropdownPanel.Size = UDim2.fromOffset(math.floor(menuW), 0)
    DropdownPanel.Position = UDim2.fromOffset(finalX, openUp and (finalY + math.floor(menuH)) or finalY)
    DropdownBackdrop.Visible = true
    DropdownPanel.Visible = true
    tween(DropdownPanel, {
        Size = UDim2.fromOffset(math.floor(menuW), math.floor(menuH)),
        Position = UDim2.fromOffset(finalX, finalY),
    }, 0.12)
end

-- RightShift hides/shows cleanly while keeping everything running (quick scale pop, no CanvasGroup cost)
do
    local rootScale = Instance.new("UIScale")
    rootScale.Parent = Root
    cfgApi.rootScale = rootScale
    cfgApi.setHubVisible = function(show)
        closeDropdown()
        if show then
            rootScale.Scale = 0.94
            Root.Visible = true
            tween(rootScale, { Scale = 1 }, 0.16)
        else
            Root.Visible = false
            rootScale.Scale = 1
        end
    end
end
track(UserInputService.InputBegan:Connect(function(input, gp)
    if gp then return end
    if input.KeyCode == Enum.KeyCode.RightShift then
        cfgApi.setHubVisible(not Root.Visible)
    end
end))

-- Header Bar (transparent over shell)
local Header = Instance.new("Frame")
Header.Size = UDim2.new(1, 0, 0, 52)
Header.Position = UDim2.new(0, 0, 0, 0)
Header.BackgroundTransparency = 1
Header.Active = true
Header.Parent = Window

do
    -- Mouse drag follows the cursor every rendered frame (RenderStepped) instead of
    -- waiting for input events, so it moves at the game's full FPS. Touch uses events.
    local draggingWin, dragStart, startPos, dragConn, dragTouch = false, nil, nil, nil, false
    local function placeAt(delta)
        local vp = ScreenGui.AbsoluteSize
        local w = Root.AbsoluteSize.X
        local nx = math.clamp(startPos.X.Offset + math.floor(delta.X + 0.5), 80 - w, math.max(0, vp.X - 80))
        local ny = math.clamp(startPos.Y.Offset + math.floor(delta.Y + 0.5), 0, math.max(0, vp.Y - 52))
        Root.Position = UDim2.fromOffset(nx, ny)
    end
    local function stopDrag()
        draggingWin = false
        if dragConn then dragConn:Disconnect() dragConn = nil end
    end
    cfgApi.stopWinDrag = stopDrag
    Header.InputBegan:Connect(function(inp)
        if cfgApi.winMaximized then return end
        if inp.UserInputType == Enum.UserInputType.MouseButton1 then
            closeDropdown()
            stopDrag()
            draggingWin, dragTouch = true, false
            dragStart = UserInputService:GetMouseLocation()
            startPos = Root.Position
            dragConn = game:GetService("RunService").RenderStepped:Connect(function()
                if not draggingWin then return end
                placeAt(UserInputService:GetMouseLocation() - dragStart)
            end)
        elseif inp.UserInputType == Enum.UserInputType.Touch then
            closeDropdown()
            stopDrag()
            draggingWin, dragTouch = true, true
            dragStart = inp.Position
            startPos = Root.Position
        end
    end)
    track(UserInputService.InputChanged:Connect(function(inp)
        if draggingWin and dragTouch and inp.UserInputType == Enum.UserInputType.Touch then
            placeAt(inp.Position - dragStart)
        end
    end))
    track(UserInputService.InputEnded:Connect(function(inp)
        if draggingWin and (inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch) then
            stopDrag()
        end
    end))
end

local BrandGlyph = Instance.new("TextLabel")
BrandGlyph.Size = UDim2.new(0, 28, 0, 32)
BrandGlyph.Position = UDim2.new(0, 14, 0.5, -16)
BrandGlyph.BackgroundTransparency = 1
BrandGlyph.Text = "D"
BrandGlyph.TextColor3 = THEME.TextSecondary
BrandGlyph.Font = Enum.Font.Merriweather
BrandGlyph.TextSize = 20
BrandGlyph.Parent = Header

local TitleLbl = Instance.new("TextLabel")
TitleLbl.Size = UDim2.new(0, 150, 0, 18)
TitleLbl.Position = UDim2.new(0, 48, 0, 10)
TitleLbl.BackgroundTransparency = 1
TitleLbl.Text = "Dungeon Hub"
TitleLbl.TextXAlignment = Enum.TextXAlignment.Left
TitleLbl.TextColor3 = THEME.TextPrimary
TitleLbl.Font = Enum.Font.BuilderSansBold
TitleLbl.TextSize = 14
TitleLbl.Parent = Header

local SubLbl = Instance.new("TextLabel")
SubLbl.Size = UDim2.new(0, 170, 0, 14)
SubLbl.Position = UDim2.new(0, 48, 0, 28)
SubLbl.BackgroundTransparency = 1
SubLbl.Text = "Dungeon  |  RShift to hide"
SubLbl.TextXAlignment = Enum.TextXAlignment.Left
SubLbl.TextColor3 = THEME.TextMuted
SubLbl.Font = Enum.Font.BuilderSans
SubLbl.TextSize = 11
SubLbl.Parent = Header

local VersionBadge = Instance.new("TextLabel")
VersionBadge.Size = UDim2.new(0, 44, 0, 22)
VersionBadge.Position = UDim2.new(0, 174, 0.5, -11)
VersionBadge.BackgroundColor3 = THEME.GroupBg
VersionBadge.BackgroundTransparency = 0.15
VersionBadge.Text = "v1.0"
VersionBadge.TextColor3 = THEME.TextPrimary
VersionBadge.Font = Enum.Font.BuilderSansMedium
VersionBadge.TextSize = 11
VersionBadge.Parent = Header
addCorner(VersionBadge, 6)
addStroke(VersionBadge, THEME.BorderSoft, 1)

local CloseBtn = Instance.new("TextButton")
CloseBtn.Size = UDim2.new(0, 30, 0, 30)
CloseBtn.Position = UDim2.new(1, -40, 0.5, -15)
CloseBtn.BackgroundColor3 = THEME.PillBg
CloseBtn.BackgroundTransparency = 1
CloseBtn.Text = "X"
CloseBtn.TextColor3 = THEME.TextSecondary
CloseBtn.Font = Enum.Font.BuilderSansMedium
CloseBtn.TextSize = 15
CloseBtn.AutoButtonColor = false
CloseBtn.Parent = Header
addCorner(CloseBtn, 7)

do -- minimize + maximize buttons (scoped: no new top-level locals)
    local function winBtn(xOff)
        local b = Instance.new("TextButton")
        b.Size = UDim2.new(0, 30, 0, 30)
        b.Position = UDim2.new(1, xOff, 0.5, -15)
        b.BackgroundColor3 = THEME.PillBg
        b.BackgroundTransparency = 1
        b.Text = ""
        b.AutoButtonColor = false
        b.Parent = Header
        addCorner(b, 7)
        return b
    end

    -- Minimize: a short horizontal line
    local MinBtn = winBtn(-108)
    MinBtn.Name = "MinBtn"
    local minLine = Instance.new("Frame")
    minLine.AnchorPoint = Vector2.new(0.5, 0.5)
    minLine.Position = UDim2.fromScale(0.5, 0.5)
    minLine.Size = UDim2.fromOffset(11, 1)
    minLine.BackgroundColor3 = THEME.TextSecondary
    minLine.BorderSizePixel = 0
    minLine.Parent = MinBtn

    -- Maximize: a small outlined square
    local MaxBtn = winBtn(-74)
    MaxBtn.Name = "MaxBtn"
    local maxBox = Instance.new("Frame")
    maxBox.AnchorPoint = Vector2.new(0.5, 0.5)
    maxBox.Position = UDim2.fromScale(0.5, 0.5)
    maxBox.Size = UDim2.fromOffset(10, 10)
    maxBox.BackgroundTransparency = 1
    maxBox.Parent = MaxBtn
    local maxStroke = addStroke(maxBox, THEME.TextSecondary, 1)
    if maxStroke then maxStroke.Transparency = 0 end

    local function hover(btn, on)
        tween(btn, { BackgroundTransparency = on and 0.25 or 1 })
        local col = on and THEME.TextPrimary or THEME.TextSecondary
        if btn == MinBtn then tween(minLine, { BackgroundColor3 = col }) end
        if btn == MaxBtn and maxStroke then tween(maxStroke, { Color = col }) end
    end
    for _, btn in ipairs({ MinBtn, MaxBtn }) do
        btn.MouseEnter:Connect(function() hover(btn, true) end)
        btn.MouseLeave:Connect(function() hover(btn, false) end)
    end

    MinBtn.Activated:Connect(function()
        if cfgApi.setHubVisible then cfgApi.setHubVisible(false) end
    end)

    -- Maximize toggles between the normal window and ~88% of the screen (capped), animated.
    local restorePos = nil
    local function toggleMax()
        closeDropdown()
        if cfgApi.stopWinDrag then cfgApi.stopWinDrag() end
        local vp = ScreenGui.AbsoluteSize
        if not cfgApi.winMaximized then
            restorePos = Root.Position
            local w = math.floor(math.clamp(vp.X * 0.88, WIN_W, 1400))
            local h = math.floor(math.clamp(vp.Y * 0.88, WIN_H, 900))
            cfgApi.winMaximized = true
            tween(Root, {
                Size = UDim2.fromOffset(w, h),
                Position = UDim2.fromOffset(math.floor((vp.X - w) / 2), math.floor((vp.Y - h) / 2)),
            }, 0.22)
            maxBox.Size = UDim2.fromOffset(9, 9)
        else
            cfgApi.winMaximized = false
            local rp = restorePos or UDim2.fromOffset(math.floor((vp.X - WIN_W) / 2), math.floor((vp.Y - WIN_H) / 2))
            tween(Root, { Size = UDim2.fromOffset(WIN_W, WIN_H), Position = rp }, 0.22)
            maxBox.Size = UDim2.fromOffset(10, 10)
        end
    end
    MaxBtn.Activated:Connect(toggleMax)
    -- Double-click the header also toggles maximize, like a desktop window
    local lastClick = 0
    Header.InputBegan:Connect(function(inp)
        if inp.UserInputType ~= Enum.UserInputType.MouseButton1 then return end
        local now = tick()
        if now - lastClick < 0.3 then
            lastClick = 0
            toggleMax()
        else
            lastClick = now
        end
    end)
end

CloseBtn.MouseEnter:Connect(function() tween(CloseBtn, { BackgroundTransparency = 0.25, TextColor3 = THEME.DangerText }) end)
CloseBtn.MouseLeave:Connect(function()
    if tick() < (CloseBtn:GetAttribute("ArmedUntil") or 0) then return end
    tween(CloseBtn, { BackgroundTransparency = 1, TextColor3 = THEME.TextSecondary })
end)

-- Left Sidebar (transparent over translucent shell)
local Sidebar = Instance.new("Frame")
Sidebar.Size = UDim2.new(0, 154, 1, -52)
Sidebar.Position = UDim2.new(0, 0, 0, 52)
Sidebar.BackgroundTransparency = 1
Sidebar.Parent = Window

local SideList = Instance.new("ScrollingFrame")
SideList.Size = UDim2.new(1, 0, 1, -48)
SideList.BackgroundTransparency = 1
SideList.BorderSizePixel = 0
SideList.AutomaticCanvasSize = Enum.AutomaticSize.Y
SideList.CanvasSize = UDim2.new(0, 0, 0, 0)
SideList.ScrollBarThickness = 2
SideList.ScrollBarImageColor3 = THEME.ScrollBar
SideList.Parent = Sidebar
addPad(SideList, 6, 10, 8, 12)

local SideLayout = Instance.new("UIListLayout")
SideLayout.Padding = UDim.new(0, 3)
SideLayout.SortOrder = Enum.SortOrder.LayoutOrder
SideLayout.Parent = SideList

local SideFooter = Instance.new("TextLabel")
SideFooter.Size = UDim2.new(1, -22, 0, 28)
SideFooter.Position = UDim2.new(0, 12, 1, -38)
SideFooter.BackgroundColor3 = THEME.GroupBg
SideFooter.BackgroundTransparency = 0.35
SideFooter.Text = "Idle"
SideFooter.TextColor3 = THEME.TextSecondary
SideFooter.Font = Enum.Font.BuilderSansMedium
SideFooter.TextSize = 11
SideFooter.TextTruncate = Enum.TextTruncate.AtEnd
SideFooter.Parent = Sidebar
addCorner(SideFooter, 7)
addStroke(SideFooter, THEME.BorderSoft, 1)

-- Right Rounded Content Sheet
local ContentArea = Instance.new("Frame")
ContentArea.Size = UDim2.new(1, -164, 1, -60)
ContentArea.Position = UDim2.new(0, 156, 0, 52)
ContentArea.BackgroundColor3 = THEME.PanelBg
ContentArea.BackgroundTransparency = 0.03
ContentArea.BorderSizePixel = 0
ContentArea.Parent = Window
addCorner(ContentArea, 10)
addStroke(ContentArea, THEME.BorderSoft, 1)

-- === COMPONENT FACTORY ===
local tabs = {}
local activeTab = nil

local function addNavCategory(title, order)
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(1, 0, 0, 22)
    btn.BackgroundTransparency = 1
    btn.Text = ""
    btn.AutoButtonColor = false
    btn.LayoutOrder = order
    btn.Parent = SideList

    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(1, -18, 1, 0)
    lbl.Position = UDim2.new(0, 6, 0, 0)
    lbl.BackgroundTransparency = 1
    lbl.Text = title
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.TextColor3 = THEME.TextMuted
    lbl.Font = Enum.Font.BuilderSansBold
    lbl.TextSize = 11
    lbl.Parent = btn

    local chev = Instance.new("TextLabel")
    chev.Size = UDim2.new(0, 14, 1, 0)
    chev.Position = UDim2.new(1, -16, 0, 0)
    chev.BackgroundTransparency = 1
    chev.Text = "^"
    chev.TextColor3 = THEME.TextMuted
    chev.Font = Enum.Font.BuilderSansMedium
    chev.TextSize = 10
    chev.Parent = btn

    local catObj = { items = {}, expanded = true }
    btn.Activated:Connect(function()
        catObj.expanded = not catObj.expanded
        tween(chev, { Rotation = catObj.expanded and 0 or 180 }, 0.15)
        for _, tabBtn in ipairs(catObj.items) do
            tabBtn.Visible = catObj.expanded
        end
    end)
    return catObj
end

local function selectTab(tabObj)
    closeDropdown()
    activeTab = tabObj
    for _, t in ipairs(tabs) do
        local isSel = (t == tabObj)
        if isSel and not t.page.Visible then
            t.page.Position = UDim2.fromOffset(0, 8)
            t.page.Visible = true
            tween(t.page, { Position = UDim2.fromOffset(0, 0) }, 0.16)
        else
            t.page.Visible = isSel
        end
        tween(t.btn, {
            BackgroundColor3 = isSel and THEME.PillBg or THEME.ShellBg,
            BackgroundTransparency = isSel and 0.12 or 1,
        }, 0.14)
        tween(t.label, { TextColor3 = isSel and THEME.TextPrimary or THEME.TextSecondary }, 0.14)
        t.stroke.Transparency = 1
    end
    if extState.fn.refreshDiscordUI and tabObj and tabObj.label and tabObj.label.Text == "Settings" then
        extState.fn.refreshDiscordUI()
    end
end

local function createTab(name, order, catObj)
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(1, 0, 0, 32)
    btn.BackgroundColor3 = THEME.PillBg
    btn.BackgroundTransparency = 1
    btn.Text = ""
    btn.AutoButtonColor = false
    btn.LayoutOrder = order
    btn.Parent = SideList
    addCorner(btn, 7)
    local st = addStroke(btn, THEME.BorderSoft, 1, 1)
    if catObj and type(catObj.items) == "table" then
        table.insert(catObj.items, btn)
    end

    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(1, -16, 1, 0)
    lbl.Position = UDim2.new(0, 10, 0, 0)
    lbl.BackgroundTransparency = 1
    lbl.Text = name
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.TextColor3 = THEME.TextSecondary
    lbl.Font = Enum.Font.BuilderSansMedium
    lbl.TextSize = 14
    lbl.Parent = btn

    local page = Instance.new("ScrollingFrame")
    page.Size = UDim2.new(1, 0, 1, 0)
    page.BackgroundTransparency = 1
    page.BorderSizePixel = 0
    page.AutomaticCanvasSize = Enum.AutomaticSize.Y
    page.CanvasSize = UDim2.new(0, 0, 0, 0)
    page.ScrollBarThickness = 4
    page.ScrollBarImageColor3 = THEME.ScrollBar
    page.Visible = false
    page.Parent = ContentArea
    addPad(page, 10, 12, 10, 12)
    page:GetPropertyChangedSignal("CanvasPosition"):Connect(closeDropdown)

    local layout = Instance.new("UIListLayout")
    layout.Padding = UDim.new(0, 10)
    layout.SortOrder = Enum.SortOrder.LayoutOrder
    layout.Parent = page

    local tabObj = { btn = btn, label = lbl, stroke = st, page = page }
    table.insert(tabs, tabObj)

    btn.Activated:Connect(function() selectTab(tabObj) end)
    btn.MouseEnter:Connect(function()
        if activeTab ~= tabObj then
            tween(btn, { BackgroundColor3 = THEME.RowHover, BackgroundTransparency = 0.45 })
        end
    end)
    btn.MouseLeave:Connect(function()
        if activeTab ~= tabObj then
            tween(btn, { BackgroundTransparency = 1 })
        end
    end)

    return page
end

local function createGroup(parent, order, headerTitle, defaultExpanded)
    local group = Instance.new("Frame")
    group.Size = UDim2.new(1, 0, 0, 0)
    group.AutomaticSize = Enum.AutomaticSize.Y
    group.BackgroundColor3 = THEME.GroupBg
    group.BorderSizePixel = 0
    group.LayoutOrder = order
    group.Parent = parent
    addCorner(group, 11)
    addStroke(group, THEME.BorderSoft, 1)

    local layout = Instance.new("UIListLayout")
    layout.Padding = UDim.new(0, 0)
    layout.SortOrder = Enum.SortOrder.LayoutOrder
    layout.Parent = group

    local itemCount = 0
    local headerBtn = nil
    local headerDiv = nil
    local expanded = (defaultExpanded ~= false)

    local function syncExpandedState()
        for _, ch in ipairs(group:GetChildren()) do
            if ch:IsA("GuiObject") and ch ~= headerBtn then
                ch.Visible = expanded
            end
        end
    end

    if headerTitle and headerTitle ~= "" then
        headerBtn = Instance.new("TextButton")
        headerBtn.Size = UDim2.new(1, 0, 0, 34)
        headerBtn.BackgroundColor3 = THEME.PillBg
        headerBtn.BackgroundTransparency = 1
        headerBtn.Text = ""
        headerBtn.AutoButtonColor = false
        headerBtn.LayoutOrder = 0
        headerBtn.Parent = group
        addCorner(headerBtn, 11)

        local hLbl = Instance.new("TextLabel")
        hLbl.Size = UDim2.new(1, -40, 1, 0)
        hLbl.Position = UDim2.new(0, 14, 0, 0)
        hLbl.BackgroundTransparency = 1
        hLbl.Text = headerTitle
        hLbl.TextXAlignment = Enum.TextXAlignment.Left
        hLbl.TextColor3 = THEME.TextMuted
        hLbl.Font = Enum.Font.BuilderSansBold
        hLbl.TextSize = 12
        hLbl.Parent = headerBtn

        local chev = Instance.new("TextLabel")
        chev.Size = UDim2.new(0, 16, 1, 0)
        chev.Position = UDim2.new(1, -24, 0, 0)
        chev.BackgroundTransparency = 1
        chev.Text = "^"
        chev.Rotation = expanded and 0 or 180
        chev.TextColor3 = THEME.TextMuted
        chev.Font = Enum.Font.BuilderSansMedium
        chev.TextSize = 11
        chev.Parent = headerBtn

        headerBtn.Activated:Connect(function()
            closeDropdown()
            expanded = not expanded
            tween(chev, { Rotation = expanded and 0 or 180 }, 0.15)
            syncExpandedState()
        end)
        headerBtn.MouseEnter:Connect(function()
            tween(hLbl, { TextColor3 = THEME.TextPrimary }, 0.12)
            tween(chev, { TextColor3 = THEME.TextPrimary }, 0.12)
        end)
        headerBtn.MouseLeave:Connect(function()
            tween(hLbl, { TextColor3 = THEME.TextMuted }, 0.12)
            tween(chev, { TextColor3 = THEME.TextMuted }, 0.12)
        end)
    end

    local function nextOrder(skipDivider)
        if itemCount > 0 and not skipDivider then
            itemCount += 1
            local divWrap = Instance.new("Frame")
            divWrap.Size = UDim2.new(1, 0, 0, 1)
            divWrap.BackgroundTransparency = 1
            divWrap.LayoutOrder = itemCount
            divWrap.Visible = expanded
            divWrap.Parent = group

            local div = Instance.new("Frame")
            div.Size = UDim2.new(1, -24, 0, 1)
            div.Position = UDim2.new(0, 12, 0, 0)
            div.BackgroundColor3 = Color3.new(1, 1, 1)
            div.BackgroundTransparency = THEME.DividerAlpha
            div.BorderSizePixel = 0
            div.Parent = divWrap
        end
        itemCount += 1
        return itemCount
    end

    local function makeRowBase(title, desc, rightPad, height)
        local row = Instance.new("Frame")
        local h = height
        if not h then
            h = desc and 54 or 42
        elseif h == 58 or h == 50 or h == 48 then
            h = 54
        elseif h == 44 then
            h = 42
        end
        -- Minimum height h; grows when the description wraps onto more lines
        row.Size = UDim2.new(1, 0, 0, h)
        row.AutomaticSize = Enum.AutomaticSize.Y
        row.BackgroundTransparency = 1
        row.LayoutOrder = nextOrder()
        row.Visible = expanded
        row.Parent = group

        local textCol = Instance.new("Frame")
        textCol.Name = "TextCol"
        textCol.BackgroundTransparency = 1
        textCol.Position = UDim2.fromOffset(14, 0)
        textCol.Size = UDim2.new(1, -(rightPad + 22), 0, h)
        textCol.AutomaticSize = Enum.AutomaticSize.Y
        textCol.Parent = row
        addPad(textCol, 9, 0, 10, 0)
        local tcl = Instance.new("UIListLayout")
        tcl.SortOrder = Enum.SortOrder.LayoutOrder
        tcl.VerticalAlignment = Enum.VerticalAlignment.Center
        tcl.Padding = UDim.new(0, 2)
        tcl.Parent = textCol

        local tLbl = Instance.new("TextLabel")
        tLbl.Size = UDim2.new(1, 0, 0, 18)
        tLbl.BackgroundTransparency = 1
        tLbl.Text = title
        tLbl.TextXAlignment = Enum.TextXAlignment.Left
        tLbl.TextColor3 = THEME.TextPrimary
        tLbl.Font = Enum.Font.BuilderSansBold
        tLbl.TextSize = 14
        tLbl.TextTruncate = Enum.TextTruncate.AtEnd
        tLbl.LayoutOrder = 1
        tLbl.Parent = textCol

        if desc then
            local dLbl = Instance.new("TextLabel")
            dLbl.Size = UDim2.new(1, 0, 0, 0)
            dLbl.AutomaticSize = Enum.AutomaticSize.Y
            dLbl.BackgroundTransparency = 1
            dLbl.Text = desc
            dLbl.TextXAlignment = Enum.TextXAlignment.Left
            dLbl.TextYAlignment = Enum.TextYAlignment.Top
            dLbl.TextWrapped = true
            dLbl.TextColor3 = THEME.TextSecondary
            dLbl.Font = Enum.Font.BuilderSans
            dLbl.TextSize = 12
            dLbl.LayoutOrder = 2
            dLbl.Parent = textCol
        end
        return row
    end

    return {
        frame = group,
        nextOrder = nextOrder,
        makeRowBase = makeRowBase,
        setExpanded = function(v)
            expanded = v == true
            syncExpandedState()
        end,
    }
end

local function createPillBtn(parent, size, pos, text, bgColor, callback)
    local b = Instance.new("TextButton")
    b.Size = size
    b.Position = pos
    b.BackgroundColor3 = bgColor or THEME.PillBg
    b.Text = text
    b.TextColor3 = THEME.TextPrimary
    b.Font = Enum.Font.BuilderSansMedium
    b.TextSize = 12
    b.AutoButtonColor = false
    b.Parent = parent
    addCorner(b, 7)
    addStroke(b, THEME.BorderSoft, 1)

    b:SetAttribute("BaseColor", b.BackgroundColor3)
    b.MouseEnter:Connect(function()
        local base = b:GetAttribute("BaseColor") or THEME.PillBg
        tween(b, { BackgroundColor3 = base:Lerp(Color3.new(1, 1, 1), 0.08) }, 0.1)
    end)
    b.MouseLeave:Connect(function()
        local base = b:GetAttribute("BaseColor") or THEME.PillBg
        tween(b, { BackgroundColor3 = base }, 0.1)
    end)
    if callback then
        b.Activated:Connect(callback)
    end
    return b
end

local function createDropdownPill(parent, size, pos, text, callback)
    local b = createPillBtn(parent, size, pos, text, THEME.PillBg, callback)
    b.TextXAlignment = Enum.TextXAlignment.Left
    addPad(b, 0, 22, 0, 10)

    local chevUp = Instance.new("TextLabel")
    chevUp.Size = UDim2.new(0, 12, 0, 10)
    chevUp.Position = UDim2.new(1, 4, 0, 5)
    chevUp.BackgroundTransparency = 1
    chevUp.Text = "^"
    chevUp.TextColor3 = THEME.TextSecondary
    chevUp.Font = Enum.Font.BuilderSansMedium
    chevUp.TextSize = 10
    chevUp.Parent = b

    local chevDn = Instance.new("TextLabel")
    chevDn.Size = UDim2.new(0, 12, 0, 10)
    chevDn.Position = UDim2.new(1, 4, 0, 13)
    chevDn.Rotation = 180
    chevDn.BackgroundTransparency = 1
    chevDn.Text = "^"
    chevDn.TextColor3 = THEME.TextSecondary
    chevDn.Font = Enum.Font.BuilderSansMedium
    chevDn.TextSize = 10
    chevDn.Parent = b
    return b
end

local function createToggle(groupObj, title, desc, defaultVal, onChanged, cfgKey)
    local row = groupObj.makeRowBase(title, desc, 72)

    local hit = Instance.new("TextButton")
    hit.Size = UDim2.new(1, -8, 1, -4)
    hit.Position = UDim2.fromOffset(4, 2)
    hit.BackgroundColor3 = THEME.RowHover
    hit.BackgroundTransparency = 1
    hit.AutoButtonColor = false
    hit.Text = ""
    hit.Parent = row
    addCorner(hit, 7)
    hit.MouseEnter:Connect(function() tween(hit, { BackgroundTransparency = 0.45 }, 0.1) end)
    hit.MouseLeave:Connect(function() tween(hit, { BackgroundTransparency = 1 }, 0.12) end)

    local trackBg = Instance.new("Frame")
    trackBg.Size = UDim2.new(0, 42, 0, 22)
    trackBg.Position = UDim2.new(1, -56, 0.5, -11)
    trackBg.BackgroundColor3 = defaultVal and THEME.ToggleOn or THEME.ToggleOff
    trackBg.BorderSizePixel = 0
    trackBg.Parent = row
    addCorner(trackBg, 11)

    local knob = Instance.new("Frame")
    knob.Size = UDim2.new(0, 18, 0, 18)
    knob.Position = defaultVal and UDim2.new(1, -20, 0.5, -9) or UDim2.new(0, 2, 0.5, -9)
    knob.BackgroundColor3 = THEME.KnobColor
    knob.BorderSizePixel = 0
    knob.Parent = trackBg
    addCorner(knob, 9)

    local state = defaultVal
    local function setVisual(val)
        state = val
        tween(trackBg, { BackgroundColor3 = val and THEME.ToggleOn or THEME.ToggleOff }, 0.15)
        tween(knob, { Position = val and UDim2.new(1, -20, 0.5, -9) or UDim2.new(0, 2, 0.5, -9) }, 0.15)
    end

    hit.Activated:Connect(function()
        setVisual(not state)
        onChanged(state)
    end)

    local obj = {
        set = setVisual,
        setAndApply = function(val)
            if state ~= val then
                setVisual(val)
                onChanged(val)
            else
                setVisual(val)
            end
        end,
        row = row,
    }
    if cfgKey then
        cfgApi.toggles[cfgKey] = obj
    end
    return obj
end


-- =====================================================================
-- === DUNGEON LOGIC ===
-- =====================================================================
local DQ = {
    farm = false,
    swingRate = 3,          -- swings per second (tested: 3/5/8 no kick)
    useAbilities = true,
    retreatPct = 35,        -- walk away below this HP %
    resumePct = 80,         -- go back to fighting at this HP %
    autoStart = false,
    autoReady = false,
    autoReplay = false,
    status = "Idle",
    retreating = false,
    locked = nil,
    lastSwing = 0,
    stats = { kills = 0, deaths = 0, t0 = os.clock(), gold0 = nil, xpGained = 0, lastXP = nil, lastLevel = nil },
}
cfgApi.DQ = DQ

local CFG_FILE = "DungeonHub/config.json"
local CFG_KEYS = { "farm", "swingRate", "useAbilities", "retreatPct", "resumePct", "autoStart", "autoReady", "autoReplay" }

function DQ.save()
    if not writefile then return end
    local t = {}
    for _, k in ipairs(CFG_KEYS) do t[k] = DQ[k] end
    pcall(function()
        if makefolder and not (isfolder and isfolder("DungeonHub")) then makefolder("DungeonHub") end
        writefile(CFG_FILE, HttpService:JSONEncode(t))
    end)
end

function DQ.load()
    if not (readfile and isfile) then return end
    local ok, t = pcall(function()
        if not isfile(CFG_FILE) then return nil end
        return HttpService:JSONDecode(readfile(CFG_FILE))
    end)
    if ok and type(t) == "table" then
        for _, k in ipairs(CFG_KEYS) do
            if t[k] ~= nil and type(t[k]) == type(DQ[k]) then DQ[k] = t[k] end
        end
    end
end

local function setStatus(s)
    if DQ.status ~= s then
        DQ.status = s
        SideFooter.Text = s
    end
end

-- Every living enemy in the current dungeon (room enemy folders + loose enemies/bosses)
local function getEnemies()
    local list = {}
    local function scan(folder)
        for _, m in ipairs(folder:GetChildren()) do
            if not m:IsA("Model") then continue end -- rooms also keep spawn Parts here
            local h = m:FindFirstChildOfClass("Humanoid")
            local r = m:FindFirstChild("HumanoidRootPart") or m.PrimaryPart
            if h and r and h.Health > 0 and not Players:GetPlayerFromCharacter(m) then
                table.insert(list, { m = m, h = h, r = r })
            end
        end
    end
    local d = workspace:FindFirstChild("dungeon")
    if d then
        for _, room in ipairs(d:GetChildren()) do
            local f = room:FindFirstChild("enemyFolder")
            if f then scan(f) end
        end
    end
    local loose = workspace:FindFirstChild("enemies")
    if loose then scan(loose) end
    return list
end

-- Rooms in play order. The first room that still has its barrier (exit gate) is the
-- current one; enemies in later rooms are behind barriers and can't be reached yet.
local function getRoomPlan()
    local d = workspace:FindFirstChild("dungeon")
    if not d then return nil end
    local rooms = {}
    for _, room in ipairs(d:GetChildren()) do
        local o = room:FindFirstChild("order")
        if o and o:IsA("IntValue") then table.insert(rooms, room) end
    end
    table.sort(rooms, function(a, b) return a.order.Value < b.order.Value end)
    for _, room in ipairs(rooms) do
        if room:FindFirstChild("barrier") then
            return { room = room, entry = room:FindFirstChild("startPart") }
        end
    end
    local boss = d:FindFirstChild("bossRoom")
    if boss then
        local entry = boss:FindFirstChild("startPart") or boss.PrimaryPart or boss:FindFirstChildWhichIsA("BasePart", true)
        return { room = boss, entry = entry, isBoss = true }
    end
    return nil
end

local function getChar()
    local ch = LocalPlayer.Character
    local hum = ch and ch:FindFirstChildOfClass("Humanoid")
    local hrp = ch and ch:FindFirstChild("HumanoidRootPart")
    if hum and hrp and hum.Health > 0 then return ch, hum, hrp end
    return nil
end

-- === WALKER: pathfinding that routes around structures, never teleports ===
local Walker = {
    path = PathfindingService:CreatePath({ AgentRadius = 3, AgentHeight = 5.5, AgentCanJump = true, WaypointSpacing = 3 }),
    wps = nil, idx = 0, goal = nil, lastCompute = 0, stuckSince = nil, lastPos = nil, forcePathUntil = 0, stuckCount = 0,
    rp = RaycastParams.new(),
}
Walker.rp.FilterType = Enum.RaycastFilterType.Exclude

-- True only if a character-wide sphere can travel from -> to at feet, waist and head
-- height without touching anything solid (catches low rubble, steps and props).
function Walker.clearLine(from, to, ignore)
    if math.abs(to.Y - from.Y) > 3 then return false end
    Walker.rp.FilterDescendantsInstances = ignore
    local flatTo = Vector3.new(to.X, from.Y, to.Z)
    local dir = flatTo - from
    if dir.Magnitude < 0.5 then return true end
    for _, yo in ipairs({ -1.6, 0, 1.6 }) do
        local a = from + Vector3.new(0, yo, 0)
        local hit = workspace:Spherecast(a, 1.4, dir, Walker.rp)
        if hit and hit.Instance.CanCollide and hit.Instance.Transparency < 1 then return false end
        if hit and hit.Instance.CanCollide and hit.Instance.Name == "barrier" then return false end
    end
    -- make sure there is floor under the destination side (no walking off ledges)
    local down = workspace:Raycast(from + dir * 0.9 + Vector3.new(0, 1, 0), Vector3.new(0, -12, 0), Walker.rp)
    return down ~= nil
end

function Walker.ignoreList(ch, extra)
    local ignore = { ch }
    if extra then table.insert(ignore, extra) end
    local d = workspace:FindFirstChild("dungeon")
    if d then
        for _, room in ipairs(d:GetChildren()) do
            local f = room:FindFirstChild("enemyFolder")
            if f then table.insert(ignore, f) end
        end
    end
    local loose = workspace:FindFirstChild("enemies")
    if loose then table.insert(ignore, loose) end
    return ignore
end

function Walker.reset()
    Walker.wps = nil
    Walker.goal = nil
    Walker.stuckCount = 0
end

function Walker.step(target, targetModel)
    local ch, hum, hrp = getChar()
    if not ch then return end
    local now = os.clock()
    if now > Walker.forcePathUntil and Walker.clearLine(hrp.Position, target, Walker.ignoreList(ch, targetModel)) then
        Walker.wps = nil
        hum:MoveTo(target)
    else
        if not Walker.wps or (Walker.goal and (Walker.goal - target).Magnitude > 8 and now - Walker.lastCompute > 0.6) or now - Walker.lastCompute > 2 then
            Walker.lastCompute = now
            Walker.goal = target
            local ok = pcall(function() Walker.path:ComputeAsync(hrp.Position, target) end)
            if ok and Walker.path.Status == Enum.PathStatus.Success then
                Walker.wps = Walker.path:GetWaypoints()
                Walker.idx = #Walker.wps
                for i = 2, #Walker.wps do
                    if (Walker.wps[i].Position - hrp.Position).Magnitude > 3 then Walker.idx = i break end
                end
            else
                Walker.wps = nil
                hum:MoveTo(target)
            end
        end
        if Walker.wps then
            while Walker.wps[Walker.idx + 1] do
                local f = Walker.wps[Walker.idx].Position - hrp.Position
                if Vector3.new(f.X, 0, f.Z).Magnitude < 2.5 then Walker.idx += 1 else break end
            end
            local wp = Walker.wps[Walker.idx]
            if wp.Action == Enum.PathWaypointAction.Jump then hum.Jump = true end
            hum:MoveTo(wp.Position)
        end
    end
    -- Stuck on a structure: jump and plan a fresh route
    if Walker.lastPos and (hrp.Position - Walker.lastPos).Magnitude < 0.3 and hum.MoveDirection.Magnitude > 0 then
        Walker.stuckSince = Walker.stuckSince or now
        if now - Walker.stuckSince > 0.7 then
            hum.Jump = true
            Walker.wps = nil
            Walker.stuckSince = nil
            Walker.stuckCount += 1
            Walker.forcePathUntil = now + 3 -- follow the planned route, not a straight line
        end
    else
        Walker.stuckSince = nil
        if hum.MoveDirection.Magnitude > 0 then Walker.stuckCount = math.max(0, Walker.stuckCount - 0.02) end
    end
    Walker.lastPos = hrp.Position
end

-- Turn in place toward a point (rotation only; position is never changed)
local function faceTarget(hrp, pos)
    local flat = Vector3.new(pos.X, hrp.Position.Y, pos.Z)
    if (flat - hrp.Position).Magnitude > 0.5 then
        hrp.CFrame = CFrame.lookAt(hrp.Position, flat)
    end
end

-- === COMBAT ===
local function getWeaponRemote(ch)
    for _, a in ipairs(ch:GetChildren()) do
        if a:IsA("Accessory") and a:FindFirstChild("Weapon") then
            return a:FindFirstChildOfClass("RemoteEvent")
        end
    end
    return nil
end

local function swing(ch)
    if LocalPlayer:FindFirstChild("peaceful") and LocalPlayer.peaceful.Value then return end
    local busy = ch:FindFirstChild("busyCasting")
    if busy and busy.Value then return end
    local r = getWeaponRemote(ch)
    if r then
        r:FireServer()
        Remotes.weaponUsed:FireServer()
    end
end

-- Range each ability is worth casting at (unknown names default to 14 studs)
local ABILITY_RANGE = { Whirlwind = 9, Fireball = 40 }

local function findAbility(slot)
    local function scan(container)
        if not container then return nil end
        for _, t in ipairs(container:GetChildren()) do
            if t:IsA("Tool") and t:FindFirstChild("abilitySlot") and t.abilitySlot.Value == slot then return t end
        end
    end
    return scan(LocalPlayer:FindFirstChildOfClass("Backpack")) or scan(LocalPlayer.Character)
end

-- Same calls the game's own Q/E keys make; the server enforces the cooldown.
local function tryAbilities(ch, hrp, target, dist)
    if not DQ.useAbilities then return end
    local busy = ch:FindFirstChild("busyCasting")
    if busy and busy.Value then return end
    for _, slot in ipairs({ "q", "e" }) do
        local tool = findAbility(slot)
        if tool then
            local cd = tool:FindFirstChild("cooldown")
            local ev = tool:FindFirstChild("localEvent")
            local range = ABILITY_RANGE[tool.Name] or 14
            if ev and ev:IsA("BindableEvent") and (not cd or cd.Value <= 0) and dist <= range then
                faceTarget(hrp, target.r.Position)
                ev:Fire()
                Remotes.abilityUsed:FireServer(slot, tool)
                return
            end
        end
    end
end

-- Walk away from nearby enemies until health recovers (never teleports)
local function retreatStep(hrp, enemies)
    local away = Vector3.zero
    local close = 0
    for _, e in ipairs(enemies) do
        local off = hrp.Position - e.r.Position
        local d = off.Magnitude
        if d < 35 and d > 0.1 then
            away += Vector3.new(off.X, 0, off.Z).Unit / math.max(d, 1)
            close += 1
        end
    end
    if close == 0 then
        local ch, hum = getChar()
        if hum then hum:MoveTo(hrp.Position) end
        return false
    end
    if away.Magnitude < 1e-3 then away = hrp.CFrame.LookVector * -1 end
    away = away.Unit
    -- Try straight away first, then angles around it, picking the first open direction
    local ch = LocalPlayer.Character
    for _, ang in ipairs({ 0, 35, -35, 70, -70, 110, -110 }) do
        local dir = CFrame.Angles(0, math.rad(ang), 0):VectorToWorldSpace(away)
        local goal = hrp.Position + dir * 18
        if Walker.clearLine(hrp.Position, goal, Walker.ignoreList(ch)) then
            ch.Humanoid:MoveTo(goal)
            return true
        end
    end
    Walker.step(hrp.Position + away * 18)
    return true
end

-- Count kills on enemies we were fighting
local watchedEnemies = setmetatable({}, { __mode = "k" })
local function watchEnemy(e)
    if watchedEnemies[e.h] then return end
    watchedEnemies[e.h] = true
    -- Enemies here can be removed without Died firing, so count the moment health hits 0
    local counted = false
    local function count()
        if not counted and DQ.farm then
            counted = true
            DQ.stats.kills += 1
        end
    end
    e.h.HealthChanged:Connect(function(v) if v <= 0 then count() end end)
    e.h.Died:Connect(count)
    -- One-hit kills: the server removes the enemy before its health change reaches us.
    -- Count removals that happen right next to us while farming.
    local root = e.r
    e.m.AncestryChanged:Connect(function(_, parent)
        if parent then return end
        local _, _, hrp = getChar()
        if hrp and root and (root.Position - hrp.Position).Magnitude < 25 then count() end
    end)
end

-- Main farm loop
DQ.farmTick = function()
        local ch, hum, hrp = getChar()
        if not DQ.farm then
            if DQ.locked then
                DQ.locked = nil
                Walker.reset()
                if hum then hum:MoveTo(hrp.Position) end
            end
            setStatus("Idle")
            task.wait(0.25)
        elseif not ch then
            DQ.locked = nil
            Walker.reset()
            setStatus("Waiting for respawn")
            task.wait(0.5)
        else
            local enemies = getEnemies()
            local hpPct = hum.Health / math.max(hum.MaxHealth, 1) * 100
            if hpPct <= DQ.retreatPct and DQ.retreatPct > 0 then DQ.retreating = true end
            if DQ.retreating and hpPct >= DQ.resumePct then DQ.retreating = false end

            if DQ.retreating then
                DQ.locked = nil
                local moving = retreatStep(hrp, enemies)
                setStatus(string.format("Retreating (%d%% HP)", hpPct))
                task.wait(moving and 0.1 or 0.3)
            else
                -- Only enemies we can reach: the current room's, the boss/loose ones, or anything close by
                local plan = getRoomPlan()
                local reachable = {}
                local nearestAny
                for _, e in ipairs(enemies) do
                    watchEnemy(e)
                    local d = (e.r.Position - hrp.Position).Magnitude
                    if not nearestAny or d < nearestAny then nearestAny = d end
                    local inCurrent = (not plan) or plan.isBoss or e.m:IsDescendantOf(plan.room)
                    local loose = workspace:FindFirstChild("enemies") and e.m:IsDescendantOf(workspace.enemies)
                    if inCurrent or loose or d < 15 then table.insert(reachable, e) end
                end
                if #reachable == 0 then
                    DQ.locked = nil
                    if plan and plan.entry then
                        local d = (plan.entry.Position - hrp.Position).Magnitude
                        if d > 4 then
                            Walker.step(plan.entry.Position, plan.entry)
                            setStatus(string.format("Going to %s (%dm)", plan.isBoss and "boss room" or plan.room.Name, d))
                        else
                            -- standing in the entrance: step further in to trigger the spawn
                            Walker.step(plan.entry.Position + plan.entry.CFrame.LookVector * 8, plan.entry)
                            setStatus("Entering " .. plan.room.Name)
                        end
                        task.wait()
                    else
                        Walker.reset()
                        hum:MoveTo(hrp.Position)
                        setStatus("No enemies")
                        task.wait(0.4)
                    end
                    return
                end
                enemies = reachable
                -- Pick nearest, but stay on the current target unless another is much closer
                local best, bd
                for _, e in ipairs(enemies) do
                    local d = (e.r.Position - hrp.Position).Magnitude
                    if not bd or d < bd then best, bd = e, d end
                end
                local L = DQ.locked
                if L and (L.h.Health <= 0 or not L.m.Parent) then L = nil end
                if L and best ~= L and bd < (L.r.Position - hrp.Position).Magnitude - 15 then L = best end
                L = L or best
                DQ.locked = L
                local dist = (L.r.Position - hrp.Position).Magnitude

                if dist > 5 then
                    Walker.step(L.r.Position, L.m)
                    setStatus(string.format("Walking to %s (%dm)", L.m.Name, dist))
                else
                    hum:MoveTo(hrp.Position)
                    faceTarget(hrp, L.r.Position)
                    setStatus("Fighting " .. L.m.Name)
                end
                tryAbilities(ch, hrp, L, dist)
                if bd <= 8 then
                    local now = os.clock()
                    if now - DQ.lastSwing >= 1 / math.max(DQ.swingRate, 0.5) then
                        DQ.lastSwing = now
                        swing(ch)
                    end
                end
                task.wait()
            end
        end
end
task.spawn(function()
    while not isTornDown do
        local ok, err = pcall(DQ.farmTick)
        if not ok then
            warn("[DungeonHub] farm error: " .. tostring(err))
            task.wait(0.5)
        end
    end
end)

-- Count deaths
local function hookDeaths(ch)
    local hum = ch:WaitForChild("Humanoid", 10)
    if hum then
        hum.Died:Connect(function()
            DQ.stats.deaths += 1
            DQ.retreating = false
        end)
    end
end
if LocalPlayer.Character then task.spawn(hookDeaths, LocalPlayer.Character) end
track(LocalPlayer.CharacterAdded:Connect(hookDeaths))

-- === DUNGEON AUTOMATION ===
-- Auto start: press the dungeon's Start when it hasn't started yet
task.spawn(function()
    while not isTornDown do
        task.wait(3)
        if DQ.autoStart then
            local started = workspace:FindFirstChild("dungeonStarted")
            local name = workspace:FindFirstChild("dungeonName")
            if workspace:FindFirstChild("dungeon") and started and not started.Value and name and name.Value ~= "" then
                pcall(function() Remotes.changeStartValue:FireServer() end)
            end
        end
    end
end)

-- Auto ready: answer the ready check the same way the Ready button does
track(Remotes.showReadyGui.OnClientEvent:Connect(function()
    if DQ.autoReady then
        task.delay(1, function() pcall(function() Remotes.readyUp:FireServer() end) end)
    end
end))

-- Auto replay: uses the game's own host setting (same as its toggle button)
function DQ.applyAutoReplay()
    local cur = LocalPlayer:FindFirstChild("autoReplay")
    if cur and cur.Value ~= DQ.autoReplay then
        pcall(function() Remotes.hostSetAutoReplay:FireServer(DQ.autoReplay) end)
    end
end

-- XP tracking (XP resets on level up, so add up the gains)
task.spawn(function()
    while not isTornDown do
        local xp = LocalPlayer:FindFirstChild("XP")
        local ls = LocalPlayer:FindFirstChild("leaderstats")
        local lvl = ls and ls:FindFirstChild("Level")
        local gold = ls and ls:FindFirstChild("Gold")
        if gold and not DQ.stats.gold0 then DQ.stats.gold0 = gold.Value end
        if xp then
            local s = DQ.stats
            if s.lastXP then
                if lvl and s.lastLevel and lvl.Value > s.lastLevel then
                    local need = LocalPlayer:FindFirstChild("XPNeeded")
                    s.xpGained += math.max(0, (s.lastNeed or 0) - s.lastXP) + xp.Value
                elseif xp.Value > s.lastXP then
                    s.xpGained += xp.Value - s.lastXP
                end
            end
            s.lastXP = xp.Value
            s.lastLevel = lvl and lvl.Value
            local need = LocalPlayer:FindFirstChild("XPNeeded")
            s.lastNeed = need and need.Value
        end
        task.wait(1)
    end
end)

-- =====================================================================
-- === UI ===
-- =====================================================================
DQ.load()

local pageFarm, pageDungeon, pageStats, pageSettings
do
    local cat = addNavCategory("Main", 1)
    pageFarm = createTab("Auto Farm", 2, cat)
    pageDungeon = createTab("Dungeon", 3, cat)
    cat = addNavCategory("Misc", 4)
    pageStats = createTab("Stats", 5, cat)
    pageSettings = createTab("Settings", 6, cat)
end

local function optionRow(groupObj, title, desc, options, getVal, setVal, fmt)
    local row = groupObj.makeRowBase(title, desc, 150, 54)
    local btn = createDropdownPill(row, UDim2.new(0, 128, 0, 30), UDim2.new(1, -142, 0.5, -15), fmt(getVal()))
    btn.Activated:Connect(function()
        local menu = {}
        for _, v in ipairs(options) do table.insert(menu, { label = fmt(v), val = v }) end
        openDropdown(btn, menu, function(_, opt) return opt.val == getVal() end, function(_, opt)
            setVal(opt.val)
            btn.Text = fmt(opt.val)
            DQ.save()
        end, 128)
    end)
    return btn
end

-- Auto Farm tab
do
    local g = createGroup(pageFarm, 1, "Auto Farm", true)
    createToggle(g, "Auto Farm", "Walks to enemies around walls, attacks and uses abilities. Never teleports.", DQ.farm, function(v)
        DQ.farm = v
        if v then DQ.stats.t0 = os.clock() end
        DQ.save()
    end, "farm")
    createToggle(g, "Use Abilities", "Casts your Q and E abilities as soon as they are off cooldown.", DQ.useAbilities, function(v)
        DQ.useAbilities = v
        DQ.save()
    end, "useAbilities")
    optionRow(g, "Swing Speed", "Swings per second. 3/s looks like fast clicking; up to 8/s tested without a kick.",
        { 2, 3, 5, 8 }, function() return DQ.swingRate end, function(v) DQ.swingRate = v end,
        function(v) return v .. " per second" end)

    local s = createGroup(pageFarm, 2, "Survival", true)
    optionRow(s, "Retreat Below", "Walks away from enemies when your health drops below this.",
        { 0, 20, 30, 35, 45, 60 }, function() return DQ.retreatPct end, function(v) DQ.retreatPct = v end,
        function(v) return v == 0 and "Never" or (v .. "% HP") end)
    optionRow(s, "Fight Again At", "Health to recover before going back into the fight.",
        { 60, 70, 80, 90, 100 }, function() return DQ.resumePct end, function(v) DQ.resumePct = v end,
        function(v) return v .. "% HP" end)
end

-- Dungeon tab
do
    local g = createGroup(pageDungeon, 1, "Dungeon Automation", true)
    createToggle(g, "Auto Start", "Presses Start when you are in a dungeon that hasn't started.", DQ.autoStart, function(v)
        DQ.autoStart = v
        DQ.save()
    end, "autoStart")
    createToggle(g, "Auto Ready", "Answers ready checks for you.", DQ.autoReady, function(v)
        DQ.autoReady = v
        DQ.save()
    end, "autoReady")
    createToggle(g, "Auto Replay", "Turns on the game's own auto replay, so a finished run starts again.", DQ.autoReplay, function(v)
        DQ.autoReplay = v
        DQ.applyAutoReplay()
        DQ.save()
    end, "autoReplay")

    local info = createGroup(pageDungeon, 2, "Current Run", true)
    local row = info.makeRowBase("Status", nil, 0, 110)
    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(1, -28, 0, 80)
    lbl.Position = UDim2.new(0, 14, 0, 26)
    lbl.BackgroundTransparency = 1
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.TextYAlignment = Enum.TextYAlignment.Top
    lbl.TextColor3 = THEME.TextSecondary
    lbl.Font = Enum.Font.BuilderSans
    lbl.TextSize = 13
    lbl.Text = "-"
    lbl.Parent = row
    task.spawn(function()
        while not isTornDown do
            local name = workspace:FindFirstChild("dungeonName")
            local started = workspace:FindFirstChild("dungeonStarted")
            local wave = workspace:FindFirstChild("currentWave")
            local tl = workspace:FindFirstChild("timeLeft")
            lbl.Text = string.format("Dungeon: %s\nStarted: %s    Wave: %s    Time left: %s\nEnemies alive: %d\nFarm: %s",
                (name and name.Value ~= "" and name.Value) or "Lobby",
                started and (started.Value and "yes" or "no") or "-",
                wave and tostring(wave.Value) or "-",
                tl and string.format("%d:%02d", tl.Value // 60, tl.Value % 60) or "-",
                #getEnemies(), DQ.status)
            task.wait(1)
        end
    end)
end

-- Stats tab
do
    local g = createGroup(pageStats, 1, "Session Stats", true)
    local row = g.makeRowBase("This Session", nil, 0, 130)
    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(1, -28, 0, 100)
    lbl.Position = UDim2.new(0, 14, 0, 26)
    lbl.BackgroundTransparency = 1
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.TextYAlignment = Enum.TextYAlignment.Top
    lbl.TextColor3 = THEME.TextSecondary
    lbl.Font = Enum.Font.BuilderSans
    lbl.TextSize = 13
    lbl.Parent = row
    local function fmt(n)
        if n >= 1e6 then return string.format("%.2fM", n / 1e6) elseif n >= 1e3 then return string.format("%.1fK", n / 1e3) end
        return tostring(math.floor(n))
    end
    task.spawn(function()
        while not isTornDown do
            local s = DQ.stats
            local hrs = math.max((os.clock() - s.t0) / 3600, 1 / 3600)
            local ls = LocalPlayer:FindFirstChild("leaderstats")
            local gold = ls and ls:FindFirstChild("Gold")
            local lvl = ls and ls:FindFirstChild("Level")
            local goldGain = (gold and s.gold0) and (gold.Value - s.gold0) or 0
            local mins = math.floor((os.clock() - s.t0) / 60)
            lbl.Text = string.format("Running: %dh %02dm\nKills: %d   (%s / hour)\nDeaths: %d\nGold: +%s   (%s / hour)\nXP: +%s   (%s / hour)    Level %s",
                mins // 60, mins % 60, s.kills, fmt(s.kills / hrs), s.deaths,
                fmt(goldGain), fmt(goldGain / hrs), fmt(s.xpGained), fmt(s.xpGained / hrs), lvl and tostring(lvl.Value) or "?")
            task.wait(1)
        end
    end)
    local rrow = g.makeRowBase("Reset Stats", "Start counting from now.", 110, 54)
    createPillBtn(rrow, UDim2.new(0, 96, 0, 30), UDim2.new(1, -110, 0.5, -15), "Reset", nil, function()
        local ls = LocalPlayer:FindFirstChild("leaderstats")
        local gold = ls and ls:FindFirstChild("Gold")
        DQ.stats.kills, DQ.stats.deaths, DQ.stats.xpGained = 0, 0, 0
        DQ.stats.t0 = os.clock()
        DQ.stats.gold0 = gold and gold.Value or nil
    end)
end

-- Settings tab
do
    local g = createGroup(pageSettings, 1, "Hub", true)
    g.makeRowBase("Hide / Show", "Press RightShift, or use the minimize button.", 0, 54)
    local row = g.makeRowBase("Unload Hub", "Stops everything and removes the menu.", 110, 54)
    createPillBtn(row, UDim2.new(0, 96, 0, 30), UDim2.new(1, -110, 0.5, -15), "Unload", nil, function()
        if teardownAll then teardownAll() end
        ScreenGui:Destroy()
    end)
end

-- === CLOSE BUTTON (needs a second click within 3s) ===
do
    local armedUntil = 0
    CloseBtn.Activated:Connect(function()
        if tick() < armedUntil then
            if teardownAll then teardownAll() end
            ScreenGui:Destroy()
            return
        end
        armedUntil = tick() + 3
        CloseBtn:SetAttribute("ArmedUntil", armedUntil)
        CloseBtn.Text = "?"
        tween(CloseBtn, { BackgroundTransparency = 0.1, BackgroundColor3 = Color3.fromRGB(150, 40, 40), TextColor3 = THEME.TextPrimary }, 0.12)
        SubLbl.Text = "Click again to unload"
        task.delay(3, function()
            if tick() >= armedUntil and CloseBtn.Parent then
                CloseBtn.Text = "X"
                tween(CloseBtn, { BackgroundTransparency = 1, BackgroundColor3 = THEME.PillBg, TextColor3 = THEME.TextSecondary }, 0.15)
                SubLbl.Text = "Dungeon  |  RShift to hide"
            end
        end)
    end)
end

-- === TEARDOWN ===
teardownAll = function()
    if isTornDown then return end
    isTornDown = true
    DQ.farm = false
    local _, hum, hrp = getChar()
    if hum then hum:MoveTo(hrp.Position) end
    for _, c in ipairs(connections) do pcall(function() c:Disconnect() end) end
    globalEnv._DungeonHub_Teardown = nil
end
globalEnv._DungeonHub_Teardown = teardownAll

if DQ.autoReplay then DQ.applyAutoReplay() end
if #tabs > 0 then selectTab(tabs[1]) end
