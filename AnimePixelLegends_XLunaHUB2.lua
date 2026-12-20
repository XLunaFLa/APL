--[[
    Anime Pixel Legends
    By XLunaHUB
]]

if getgenv().XLunaHUB_Cleanup then
    pcall(getgenv().XLunaHUB_Cleanup)
    getgenv().XLunaHUB_Cleanup = nil
end

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local VirtualUser = game:GetService("VirtualUser")
local VirtualInputManager = game:GetService("VirtualInputManager")
local CoreGui = game:GetService("CoreGui")

local LocalPlayer = Players.LocalPlayer

local function restoreIdentity()
    if setthreadidentity then
        pcall(setthreadidentity, 8)
    end
end

local function safeGameCall(fn, ...)
    local ok, a, b, c = pcall(fn, ...)
    restoreIdentity()
    if ok then
        return true, a, b, c
    end
    return false, a
end

-- Game Modules
local Net = require(ReplicatedStorage.Shared.Net)
local Defs = require(ReplicatedStorage.Shared.Defs)
local Meta = require(ReplicatedStorage.Shared.Meta)
local Balance = require(ReplicatedStorage.Shared.Balance)
local Story = require(ReplicatedStorage.Shared.Story)
local Raid = require(ReplicatedStorage.Shared.Raid)
local BossRush = require(ReplicatedStorage.Shared.BossRush)
local ElemRush = require(ReplicatedStorage.Shared.ElemRush)
local Dungeon = require(ReplicatedStorage.Shared.Dungeon)
local WorldBoss = require(ReplicatedStorage.Shared.WorldBoss)
local Crests = require(ReplicatedStorage.Shared.Crests)
local Pets = require(ReplicatedStorage.Shared.Pets)
local Equip = require(ReplicatedStorage.Shared.Equip)
local Ramen = require(ReplicatedStorage.Shared.Ramen)
local Tavern = require(ReplicatedStorage.Shared.Tavern)
local Guild = require(ReplicatedStorage.Shared.Guild)
local Bond = require(ReplicatedStorage.Shared.Bond)
local SkillTree = require(ReplicatedStorage.Shared.SkillTree)
local TokenShop = require(ReplicatedStorage.Shared.TokenShop)
local Elements = require(ReplicatedStorage.Shared.Elements)
local ServerClock = require(ReplicatedStorage.Shared.ServerClock)
local okPixelmas, Pixelmas = pcall(function() return require(ReplicatedStorage.Shared.Pixelmas) end)
if not okPixelmas or type(Pixelmas) ~= "table" then Pixelmas = nil end
local okArenaSeason, ArenaSeason = pcall(function() return require(ReplicatedStorage.Shared.ArenaSeason) end)
if not okArenaSeason or type(ArenaSeason) ~= "table" then ArenaSeason = nil end
local okArenaLegacy, ArenaLegacy = pcall(function() return require(ReplicatedStorage.Shared.Arena) end)
if not okArenaLegacy or type(ArenaLegacy) ~= "table" then ArenaLegacy = nil end

if not game:IsLoaded() then
    game.Loaded:Wait()
end

local SharedFolder = ReplicatedStorage:WaitForChild("Shared", 15)
local ClientFolder = ReplicatedStorage:WaitForChild("Client", 15)

local function requireClientModule(name, fallbackName)
    if not ClientFolder then return {} end
    local screensFolder = ClientFolder:FindFirstChild("Screens")
    local mod = ClientFolder:FindFirstChild(name)
        or (screensFolder and screensFolder:FindFirstChild(name))
        or (fallbackName and (ClientFolder:FindFirstChild(fallbackName) or (screensFolder and screensFolder:FindFirstChild(fallbackName))))
    if not mod then return {} end
    local ok, res = pcall(require, mod)
    return (ok and type(res) == "table") and res or {}
end

local PlayerData = requireClientModule("PlayerData")
local Field = requireClientModule("Field")
local BannerUI = requireClientModule("BannerUI", "BannerScenes")
local ScreenUi = {
    StoryUI = requireClientModule("StoryUI"),
    BossRushUI = requireClientModule("BossRushUI"),
    RaidUI = requireClientModule("RaidUI"),
    ElemRushUI = requireClientModule("ElemRushUI"),
    DungeonUI = requireClientModule("DungeonUI"),
    GuildUI = requireClientModule("GuildUI"),
    ArenaSeasonUI = requireClientModule("ArenaSeasonUI"),
    ArenaUI = requireClientModule("ArenaUI"),
    SecretUI = requireClientModule("SecretUI"),
}

restoreIdentity()

-- Load WindUI
local WindUI = loadstring(game:HttpGet("https://github.com/Footagesus/WindUI/releases/latest/download/main.lua"))()
restoreIdentity()

-- Runtime State & Cleanup Registry
local Running = true
local Connections = {}
local Threads = {}

local function trackConnection(conn)
    if conn then
        table.insert(Connections, conn)
    end
    return conn
end

local function spawnLoop(interval, flagGetter, fn)
    local co = task.spawn(function()
        while Running do
            if flagGetter() then
                local ok, err = pcall(fn)
                restoreIdentity()
                if not ok then
                    warn("[XLunaHUB] Loop error:", err)
                end
            end
            task.wait(interval)
        end
    end)
    table.insert(Threads, co)
    return co
end

local function getData()
    local ok, data = safeGameCall(PlayerData.Get)
    if ok and type(data) == "table" then
        return data
    end
    return {}
end

local function getNow()
    local ok, now = safeGameCall(ServerClock.Now)
    if ok and type(now) == "number" then
        return now
    end
    return os.time()
end

local function invokeRemote(remoteName, ...)
    local args = table.pack(...)
    local ok, res = pcall(function()
        return Net.Func(remoteName):InvokeServer(table.unpack(args, 1, args.n))
    end)
    restoreIdentity()
    if ok then
        return res
    end
    return nil
end

local function invokeMultiRemote(remoteName, ...)
    local args = table.pack(...)
    local okCall, r1, r2, r3 = pcall(function()
        return Net.Func(remoteName):InvokeServer(table.unpack(args, 1, args.n))
    end)
    restoreIdentity()
    if not okCall then
        return false, nil, tostring(r1), nil
    end
    return true, r1, r2, r3
end

local function fireRemote(remoteName, ...)
    local args = table.pack(...)
    pcall(function()
        Net.Event(remoteName):FireServer(table.unpack(args, 1, args.n))
    end)
    restoreIdentity()
end

local function notify(title, content, duration)
    restoreIdentity()
    pcall(function()
        WindUI:Notify({
            Title = title,
            Content = content,
            Duration = duration or 3,
        })
    end)
end

-- Battle State Tracker from Net.Event("Battle")
local BattleState = {
    mode = "waves", -- waves | story | raid | rush | elem | dungeon | gboss | arena | worldboss | duel
    raw = nil,
    inFight = false,
    storyEnded = false,
    storyLastStage = nil,
    storyLastDiff = nil,
    storyWin = false,
    raidEnded = false,
    raidLobby = false,
    raidReplayId = nil,
    raidAutoIn = nil,
    rushChoice = false,
    rushBossIndex = 0,
    rushEnded = false,
    elemEnded = false,
    dungeonEnded = false,
    gbossEnded = false,
    arenaEnded = false,
    dungeonTurn = nil,
    dungeonChoice = nil,
    secretOffer = false,
    reviveOffer = nil,
    lastEndAt = 0,
}

local lastNotifiedByKey = {}
local function notifyOnce(key, title, content, minIntervalSec)
    local now = os.clock()
    if (now - (lastNotifiedByKey[key] or 0)) < (minIntervalSec or 20) then
        return
    end
    lastNotifiedByKey[key] = now
    notify(title, content, 3.5)
end

local function safeUiBool(mod, fnName)
    if type(mod) ~= "table" or type(mod[fnName]) ~= "function" then
        return false
    end
    local ok, v = safeGameCall(mod[fnName])
    return ok and v == true
end

local function syncBattleModeFromGame()
    if safeUiBool(ScreenUi.DungeonUI, "InFight") then
        BattleState.mode = "dungeon"
    elseif safeUiBool(ScreenUi.ElemRushUI, "InFight") then
        BattleState.mode = "elem"
    elseif safeUiBool(ScreenUi.RaidUI, "InRaid") then
        BattleState.mode = "raid"
    elseif safeUiBool(ScreenUi.BossRushUI, "InRush") then
        BattleState.mode = "rush"
    elseif safeUiBool(ScreenUi.GuildUI, "InFight") then
        if BattleState.mode ~= "worldboss" and BattleState.mode ~= "gboss" then
            BattleState.mode = "gboss"
        end
    elseif safeUiBool(ScreenUi.ArenaSeasonUI, "InArena") or safeUiBool(ScreenUi.ArenaUI, "InArena") then
        BattleState.mode = "arena"
    elseif safeUiBool(ScreenUi.StoryUI, "InStory") then
        BattleState.mode = "story"
    elseif BattleState.raw == nil then
        BattleState.mode = "waves"
    end
    return BattleState.mode
end

syncBattleModeFromGame()

local ActiveRun = {
    mode = "waves",
    startedAt = os.clock(),
    wiped = false,
}
local ModeCooldownUntil = {}
local LastSkipReason = "Ready"
local LastWbEpochTried = nil
local Sched = {
    cursor = 1,
    storyRuns = 0,
    rushRetryAt = 0,
    wavesUntil = 0,
    lastGuildAt = 0,
    storyDirty = false,
}

local SessionStats = {
    startedAt = os.clock(),
    lastGems = nil,
    earnedGems = 0,
    lastWave = nil,
    wavesCleared = 0,
    battlesCleared = 0,
    resyncs = 0,
    lastProgressAt = os.clock(),
    lastAliveFoes = -1,
}

trackConnection(Net.Event("Battle").OnClientEvent:Connect(function(kind, payload)
    SessionStats.lastProgressAt = os.clock()
    if kind == "state" and type(payload) == "table" then
        local prevMode = BattleState.mode
        BattleState.raw = payload
        BattleState.inFight = payload.state == "fight"
        BattleState.storyEnded = false
        BattleState.raidEnded = false
        BattleState.raidReplayId = nil
        BattleState.raidAutoIn = nil
        BattleState.rushEnded = false
        BattleState.elemEnded = false
        BattleState.dungeonEnded = false
        BattleState.gbossEnded = false
        BattleState.arenaEnded = false
        BattleState.reviveOffer = nil
        BattleState.rushChoice = (payload.state == "rushchoice")
        if type(payload.rush) == "table" and tonumber(payload.rush.idx) then
            BattleState.rushBossIndex = tonumber(payload.rush.idx)
        end
        local newMode = "waves"
        if payload.dg then
            newMode = "dungeon"
        elseif payload.erush then
            newMode = "elem"
        elseif payload.raid then
            newMode = "raid"
        elseif payload.rush then
            newMode = "rush"
        elseif payload.gboss then
            newMode = (type(payload.gboss) == "table" and payload.gboss.world == true) and "worldboss" or "gboss"
        elseif payload.arena then
            newMode = "arena"
        elseif payload.duel then
            newMode = "duel"
        elseif payload.story then
            newMode = "story"
        end
        BattleState.raidLobby = (newMode == "raid" and payload.state == "lobby")
        BattleState.mode = newMode
        if type(payload.story) == "table" then
            BattleState.storyLastStage = tonumber(payload.story.stage) or BattleState.storyLastStage
            BattleState.storyLastDiff = tonumber(payload.story.diff) or BattleState.storyLastDiff
        end
        if newMode ~= prevMode then
            if newMode == "waves" and prevMode ~= "waves" and prevMode ~= "story" then
                local runDur = os.clock() - (ActiveRun.startedAt or os.clock())
                local cdSec = tonumber(State and State.defeatCooldownSec) or 180
                local skipRaidCd = (prevMode == "raid") and (State ~= nil and (State.autoSoloKrampus or State.autoJoinKrampus or State.autoSoloRaid or State.autoJoinRaid))
                if cdSec > 0 and ActiveRun.wiped and not skipRaidCd then
                    ModeCooldownUntil[prevMode] = os.clock() + cdSec
                    LastSkipReason = string.format("%s defeated (%ds) -> cooldown %ds", string.upper(prevMode), math.floor(runDur), cdSec)
                end
            end
            ActiveRun.mode = newMode
            ActiveRun.startedAt = os.clock()
            ActiveRun.wiped = false
        end
        if payload.secret then
            BattleState.secretOffer = true
        end
    elseif kind == "storyend" then
        BattleState.storyEnded = true
        BattleState.storyLastStage = (type(payload) == "table" and tonumber(payload.stage)) or BattleState.storyLastStage
        BattleState.storyLastDiff = (type(payload) == "table" and tonumber(payload.diff)) or BattleState.storyLastDiff
        BattleState.storyWin = not (type(payload) == "table" and payload.win == false)
        BattleState.inFight = false
        BattleState.lastEndAt = os.clock()
        SessionStats.battlesCleared += 1
    elseif kind == "raidend" then
        BattleState.raidEnded = true
        BattleState.raidLobby = false
        BattleState.raidReplayId = (type(payload) == "table" and payload.replayId) or nil
        BattleState.raidAutoIn = (type(payload) == "table" and tonumber(payload.autoIn)) or nil
        ActiveRun.wiped = false
        BattleState.inFight = false
        BattleState.lastEndAt = os.clock()
        SessionStats.battlesCleared += 1
    elseif kind == "rushwin" then
        BattleState.rushChoice = true
        SessionStats.battlesCleared += 1
        if type(payload) == "table" then
            BattleState.rushBossIndex = tonumber(payload.boss or payload.at or payload.index) or (BattleState.rushBossIndex + 1)
        else
            BattleState.rushBossIndex = BattleState.rushBossIndex + 1
        end
    elseif kind == "rushend" then
        BattleState.rushEnded = true
        BattleState.rushChoice = false
        BattleState.rushBossIndex = 0
        BattleState.inFight = false
        BattleState.lastEndAt = os.clock()
        local isFullWin = (type(payload) == "table" and payload.result == "win")
        if not isFullWin then
            Sched.rushRetryAt = os.clock() + 900
        end
    elseif kind == "erushend" then
        BattleState.elemEnded = true
        BattleState.inFight = false
        BattleState.lastEndAt = os.clock()
        SessionStats.battlesCleared += 1
    elseif kind == "gbossend" then
        BattleState.gbossEnded = true
        BattleState.inFight = false
        BattleState.lastEndAt = os.clock()
        SessionStats.battlesCleared += 1
    elseif kind == "arenaend" then
        BattleState.arenaEnded = true
        BattleState.inFight = false
        BattleState.lastEndAt = os.clock()
        SessionStats.battlesCleared += 1
    elseif kind == "dgturn" and type(payload) == "table" then
        BattleState.dungeonTurn = payload
    elseif kind == "dgchoice" and type(payload) == "table" then
        BattleState.dungeonChoice = payload
    elseif kind == "dgend" then
        BattleState.dungeonEnded = true
        BattleState.dungeonTurn = nil
        BattleState.dungeonChoice = nil
        BattleState.inFight = false
        BattleState.lastEndAt = os.clock()
        SessionStats.battlesCleared += 1
    elseif kind == "secret" then
        BattleState.secretOffer = true
    elseif kind == "secretend" then
        BattleState.secretOffer = false
    elseif kind == "rvoffer" then
        BattleState.reviveOffer = payload or true
        ActiveRun.wiped = true
        local cdSec = tonumber(State and State.defeatCooldownSec) or 180
        if cdSec > 0 and BattleState.mode ~= "waves" and BattleState.mode ~= "story" then
            ModeCooldownUntil[BattleState.mode] = os.clock() + cdSec
            LastSkipReason = string.format("%s defeated -> cooldown %ds", string.upper(BattleState.mode), cdSec)
        end
    end
end))

-- Attach rock-solid pixel drag to WindUI's floating OpenButton (drag handle icon + pill)
local function bindOpenButtonDrag(outerBtn)
    if not outerBtn or not outerBtn:IsA("GuiObject") or outerBtn:GetAttribute("XLunaDragBound") then
        return
    end
    outerBtn:SetAttribute("XLunaDragBound", true)

    local dragHandle = outerBtn:FindFirstChild("Drag", true)
    local pillTextBtn = outerBtn:FindFirstChildWhichIsA("TextButton", true)
    local innerPill = nil
    for _, ch in ipairs(outerBtn:GetChildren()) do
        if ch:IsA("Frame") then
            innerPill = ch
            break
        end
    end

    -- Clear WindUI's own drag connections on inner pill/handle so WindUI never double-offsets position
    pcall(function()
        if getconnections then
            for _, obj in ipairs({ outerBtn, innerPill, dragHandle }) do
                if obj then
                    for _, sigName in ipairs({ "InputBegan", "InputChanged", "InputEnded" }) do
                        local okSig, sig = pcall(function() return obj[sigName] end)
                        if okSig and sig then
                            for _, conn in ipairs(getconnections(sig)) do
                                pcall(function() conn:Disconnect() end)
                            end
                        end
                    end
                end
            end
        end
    end)

    local function normalizeInner()
        if innerPill then
            if innerPill.AnchorPoint ~= Vector2.new(0.5, 0.5) then
                innerPill.AnchorPoint = Vector2.new(0.5, 0.5)
            end
            if innerPill.Position ~= UDim2.fromScale(0.5, 0.5) then
                innerPill.Position = UDim2.fromScale(0.5, 0.5)
            end
        end
    end
    normalizeInner()

    if innerPill then
        trackConnection(innerPill:GetPropertyChangedSignal("Position"):Connect(normalizeInner))
        trackConnection(innerPill:GetPropertyChangedSignal("AnchorPoint"):Connect(normalizeInner))
    end
    trackConnection(outerBtn:GetPropertyChangedSignal("Visible"):Connect(function()
        if outerBtn.Visible then
            normalizeInner()
        end
    end))

    if dragHandle and dragHandle:IsA("GuiObject") then
        dragHandle.Active = true
        dragHandle.ZIndex = math.max(dragHandle.ZIndex or 1, 20)
        for _, sub in ipairs(dragHandle:GetDescendants()) do
            if sub:IsA("GuiObject") then
                sub.Active = false
            end
        end
    end

    -- Place cleanly centered below top wave bar using top-left Offset anchor
    pcall(function()
        local cam = workspace.CurrentCamera
        local vx = cam and cam.ViewportSize.X or 1280
        local w = (outerBtn.AbsoluteSize.X > 10) and outerBtn.AbsoluteSize.X or 187
        outerBtn.AnchorPoint = Vector2.new(0, 0)
        outerBtn.Position = UDim2.fromOffset(math.floor((vx - w) * 0.5), 128)
    end)

    local dragging = false
    local dragStartMouse = nil
    local dragStartOffset = nil

    local function startDrag(input)
        if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then
            return
        end
        dragging = true
        dragStartMouse = input.Position
        dragStartOffset = Vector2.new(outerBtn.Position.X.Offset, outerBtn.Position.Y.Offset)
    end

    if dragHandle and dragHandle:IsA("GuiObject") then
        trackConnection(dragHandle.InputBegan:Connect(startDrag))
    end
    if innerPill then
        trackConnection(innerPill.InputBegan:Connect(startDrag))
    end

    trackConnection(UserInputService.InputChanged:Connect(function(input)
        if not dragging or not dragStartMouse or not dragStartOffset then
            return
        end
        if input.UserInputType ~= Enum.UserInputType.MouseMovement and input.UserInputType ~= Enum.UserInputType.Touch then
            return
        end
        local delta = input.Position - dragStartMouse
        local cam = workspace.CurrentCamera
        local vp = cam and cam.ViewportSize or Vector2.new(1280, 720)
        local w = math.max(outerBtn.AbsoluteSize.X, 120)
        local h = math.max(outerBtn.AbsoluteSize.Y, 36)
        local nx = math.clamp(math.floor(dragStartOffset.X + delta.X + 0.5), 4, math.max(4, vp.X - w - 4))
        local ny = math.clamp(math.floor(dragStartOffset.Y + delta.Y + 0.5), 4, math.max(4, vp.Y - h - 4))
        outerBtn.AnchorPoint = Vector2.new(0, 0)
        outerBtn.Position = UDim2.fromOffset(nx, ny)
        normalizeInner()
    end))

    trackConnection(UserInputService.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = false
        end
    end))
end

-- Enforce layered DisplayOrder across all WindUI ScreenGuis & OpenButton
local function applyWindUIDisplayOrder(win)
    if WindUI.ScreenGui then WindUI.ScreenGui.DisplayOrder = 10 end
    if WindUI.NotificationGui then WindUI.NotificationGui.DisplayOrder = 20 end
    if WindUI.DropdownGui then WindUI.DropdownGui.DisplayOrder = 30 end
    if WindUI.TooltipGui then WindUI.TooltipGui.DisplayOrder = 40 end

    if win and win.OpenButtonMain and win.OpenButtonMain.Button then
        local btn = win.OpenButtonMain.Button
        bindOpenButtonDrag(btn)
        local sg = btn:FindFirstAncestorOfClass("ScreenGui")
        if sg then
            sg.DisplayOrder = 100
        end
    end

    local orderMap = {
        ["WindUI"] = 10,
        ["WindUI/Notifications"] = 20,
        ["WindUI/Dropdowns"] = 30,
        ["WindUI/Tooltips"] = 40,
    }
    local function patchGui(gui)
        if not gui or not gui:IsA("ScreenGui") then
            return
        end
        if orderMap[gui.Name] then
            gui.DisplayOrder = orderMap[gui.Name]
        elseif gui.Name:find("OpenButton", 1, true) or gui:FindFirstChild("OpenButton", true) then
            gui.DisplayOrder = 100
        end
        for _, desc in ipairs(gui:GetDescendants()) do
            if desc.Name == "Drag" and desc.Parent and desc.Parent.Parent and desc.Parent.Parent:IsA("Frame") then
                local holder = desc.Parent.Parent
                if holder:FindFirstChildWhichIsA("TextButton", true) then
                    bindOpenButtonDrag(holder)
                end
            end
        end
    end
    local hui = gethui and gethui()
    for _, container in ipairs({ hui, CoreGui, LocalPlayer:FindFirstChild("PlayerGui") }) do
        if container then
            for _, child in ipairs(container:GetChildren()) do
                patchGui(child)
            end
        end
    end
end

-- All Feature States (STRICT DEFAULT: ALL FALSE / OFF)
local State = {
    -- Combat & Story
    storyChapter = 1,
    storyStage = 1,
    storyDiff = 1,
    storyMode = "Next Stage",
    autoStory = false,
    autoWaveReset = false,
    waveResetAt = 0,
    autoReturnWaves = false,
    autoSpecials = false,
    autoGearAbility = false,
    autoTarget = false,
    targetPriority = "Boss First",
    autoReviveToken = false,
    autoRetryDefeat = false,

    -- Raids & Bosses
    raidBoss = "raid_gun",
    raidDiff = 1,
    autoSoloRaid = false,
    autoJoinRaid = false,
    autoBossRush = false,
    bossRushStopAt = 10,
    elemBoss = "er_puck",
    autoElemRush = false,
    autoDungeonPerfect = false,
    autoDungeonTurn = false,
    autoDungeonBoon = false,
    autoDungeonSolo = false,
    autoWorldBoss = false,
    secretBossMode = "None",
    autoSecretBoss = false,
    autoGuildAll = false,
    autoArena = false,

    -- Team & Progression
    bestTeamPriority = "Rarity & Tier First",
    autoBestTeam = false,
    autoScrolls = false,
    scrollScope = "Current Team",
    autoDupes = false,
    autoAwaken = false,
    bestGearStrategy = "Role-Matched Stats (Smart Fit)",
    autoBestGear = false,
    summonBanner = "Featured Rate-Up",
    summonLuck = "normal",
    summonAmount = 10,
    autoSummon = false,
    autoFreePull = false,
    selectedFoods = { "AUTO_BEST" },
    autoCookRamen = false,
    autoEatRamen = false,
    autoTavern = false,

    -- Inventory & Forge
    autoOpenGuildBag = false,
    autoOpenWbBag = false,
    autoHatchPet = false,
    autoHatchBeast = false,
    autoBestPet = false,
    autoFusePets = false,
    autoSellPets = false,
    sellPetMaxRarity = 2,
    autoSalvageGear = false,
    salvageGearMaxRarity = 3,
    autoUpgradeGear = false,
    crestRollMode = "Active Team (Role-Matched)",
    crestFighter = "",
    crestTargetRarity = 4,
    crestMinReserve = 50,
    autoRollCrest = false,

    -- AFK Scheduler & Power Guard
    autoAfkScheduler = false,
    schedPrimaryMode = "Endless Waves",
    schedEventProfile = "Balanced Progress (All Modes)",
    powerSafetyMode = "Balanced (75% Recommended)",
    defeatCooldownSec = 180,
    minWorldBossPower = 100000,
    worldBossRunPolicy = "Once Per Spawn (No Loop)",

    -- Elemental Team & Daily Runner
    elemTeamSlot = 5,
    autoPrepareElemTeam = false,
    autoElemAllDaily = false,

    -- Event: Pixelmas
    krampusDiff = 1,
    autoSoloKrampus = false,
    autoJoinKrampus = false,
    autoClaimPixelmasQuests = false,
    pixelmasCrystalPullMode = "Auto Max (10x > 3x > 1x)",
    pixelmasMinShardReserve = 0,
    autoOpenFrostCrystals = false,
    autoHatchWinterEggs = false,
    autoOpenChristmasCapsules = false,
    pixelmasShopMode = "All Shop (Skins > Mythic > Daily)",
    pixelmasShopTarget = "yule",
    autoBuyPixelmasShop = false,

    -- Bond & Skill Tree
    autoBondFocus = false,
    autoSkillTree = false,
    skillPreset = "Branch 1 (Offense)",

    -- Blacksmith AFK Suite
    blacksmithKeepPolicy = "Keep All (No Filter)",
    autoSyncKeepFilter = false,
    reforgeTargetGrade = "S",
    autoReforgeGear = false,
    craftTargetMode = "Highest Map Best (Leg > Epic)",
    autoCraftGear = false,

    -- Token Shop Auto Buyer
    guildShopPriority = "Best Rotation",
    autoBuyGuildShop = false,
    arenaShopPriority = "Best Rotation",
    autoBuyArenaShop = false,

    -- Misc & Rewards
    autoClaimAll = false,
    autoClaimDaily = false,
    autoClaimOffline = false,
    autoClaimGroup = false,
    antiAfk = false,
    antiStall = false,
    antiStallSeconds = 45,
    lowFxMode = false,
    hideSummonAnim = false,
    autoSkipSummon = false,
    selectedConfig = "default",
    configNameInput = "default",
    uiLanguage = "English (EN)",
    pendingLanguage = "English (EN)",
}

-- Build Lookup Tables from Game Modules
local ChapterNames = {}
local ChapterByName = {}
for i, ch in ipairs(Story.Chapters or {}) do
    local label = string.format("%02d. %s", i, ch.name)
    table.insert(ChapterNames, label)
    ChapterByName[label] = i
end

local StoryDiffNames = {}
local StoryDiffByName = {}
for i, d in ipairs(Story.Diffs or {}) do
    table.insert(StoryDiffNames, d.name)
    StoryDiffByName[d.name] = i
end

local RaidBossNames = {}
local RaidBossByName = {}
for k, b in pairs(Raid.Bosses or {}) do
    if b.raid then
        table.insert(RaidBossNames, b.name)
        RaidBossByName[b.name] = k
    end
end
table.sort(RaidBossNames)
if #RaidBossNames > 0 and not Raid.Bosses[State.raidBoss] then
    State.raidBoss = RaidBossByName[RaidBossNames[1]]
end

local RaidDiffNames = {}
local RaidDiffByName = {}
for i, d in ipairs(Raid.Diffs or {}) do
    table.insert(RaidDiffNames, d.name)
    RaidDiffByName[d.name] = i
end

local ElemBossNames = {}
local ElemBossByName = {}
for _, k in ipairs(ElemRush.List or {}) do
    local b = Defs.Bosses and Defs.Bosses[k]
    local lbl = b and string.format("%s (%s)", b.name, string.upper(b.element or "")) or k
    table.insert(ElemBossNames, lbl)
    ElemBossByName[lbl] = k
end
if #ElemBossNames > 0 then
    State.elemBoss = ElemBossByName[ElemBossNames[1]]
end

local BannerChoices = { "Standard", "Featured Rate-Up" }
local BannerIdMap = { ["Standard"] = "std", ["Featured Rate-Up"] = "feat" }
do
    local ok, live = safeGameCall(BannerUI.Live)
    if ok and type(live) == "table" then
        for _, b in ipairs(live) do
            local lbl = "Limited: " .. tostring(b.name)
            table.insert(BannerChoices, lbl)
            BannerIdMap[lbl] = b.id
        end
    end
end

local FighterChoices = {}
local FighterByChoice = {}
local FighterChoiceById = {}
local lastTeamSigForCrest = ""
local lastOwnedSigForCrest = 0

local function rebuildFighterChoices(d)
    d = d or getData()
    table.clear(FighterChoices)
    table.clear(FighterByChoice)
    table.clear(FighterChoiceById)

    local teamSet = {}
    for slotIdx, k in ipairs(d.team or {}) do
        if type(k) == "string" and k ~= "" and not teamSet[k] then
            teamSet[k] = true
            local form = Defs.Chars and Defs.Chars[k]
            local role = (form and form.class) or "fighter"
            local lbl = string.format("[Active #%d] %s [%s] (%s)", slotIdx, (form and form.name) or k, tostring(role), k)
            table.insert(FighterChoices, lbl)
            FighterByChoice[lbl] = k
            FighterChoiceById[k] = lbl
        end
    end

    local bench = {}
    local ownedCount = 0
    for k in pairs(d.owned or {}) do
        ownedCount += 1
        if not teamSet[k] then
            local form = Defs.Chars and Defs.Chars[k]
            local role = (form and form.class) or "fighter"
            local lbl = string.format("%s [%s] (%s)", (form and form.name) or k, tostring(role), k)
            table.insert(bench, { lbl = lbl, k = k })
        end
    end
    table.sort(bench, function(a, b) return a.lbl < b.lbl end)
    for _, item in ipairs(bench) do
        table.insert(FighterChoices, item.lbl)
        FighterByChoice[item.lbl] = item.k
        FighterChoiceById[item.k] = item.lbl
    end

    lastTeamSigForCrest = table.concat(d.team or {}, ",")
    lastOwnedSigForCrest = ownedCount
    if #FighterChoices > 0 and (State.crestFighter == "" or not d.owned or not d.owned[State.crestFighter]) then
        State.crestFighter = FighterByChoice[FighterChoices[1]]
    end
end

rebuildFighterChoices(getData())

-- Build Food Lookup Table from Ramen.Meals
local FoodChoices = { "Auto Best Available (Highest Tier)" }
local FoodByChoice = { ["Auto Best Available (Highest Tier)"] = "AUTO_BEST" }
local FoodChoiceById = { ["AUTO_BEST"] = "Auto Best Available (Highest Tier)" }

local function titleCaseFood(str)
    return tostring(str or ""):lower():gsub("(%a)([%w_']*)", function(a, b)
        return string.upper(a) .. b
    end)
end

for _, m in ipairs(Ramen.Meals or {}) do
    local niceName = titleCaseFood(m.name or m.id)
    local niceEff = tostring(m.text or "")
    local lbl = string.format("%s (%s)", niceName, niceEff)
    table.insert(FoodChoices, lbl)
    FoodByChoice[lbl] = m.id
    FoodChoiceById[m.id] = lbl
end

local PixelmasShopChoices = {}
local PixelmasShopByChoice = {}
if Pixelmas and type(Pixelmas.Shop) == "table" then
    for _, item in ipairs(Pixelmas.Shop) do
        local price = (type(item.Price) == "table" and item.Price.Get) and item.Price:Get() or tonumber(item.Price) or 0
        local tag = item.Daily and "Daily" or "Event"
        local lbl = string.format("%s (%d Shards - %s)", tostring(item.Name or item.Id), price, tag)
        table.insert(PixelmasShopChoices, lbl)
        PixelmasShopByChoice[lbl] = item.Id
    end
end
if #PixelmasShopChoices == 0 then
    table.insert(PixelmasShopChoices, "Yule King (8000 Shards - Event)")
    PixelmasShopByChoice["Yule King (8000 Shards - Event)"] = "yule"
end
State.pixelmasShopTarget = PixelmasShopByChoice[PixelmasShopChoices[1]] or "yule"

-- Forward declarations for UI button helpers
local buildElemRushTeamOnce
local applyServerAutoKeepOnce
local cookSelectedFoodsOnce
local eatSelectedFoodsOnce
local formatFoodInfoDesc
local getHeroGearRole
local equipBestGearOnce
local formatCrestStatusDesc
local formatBossesStatusDesc
local formatPixelmasStatusDesc
local equipBestTeamOnce
local refreshCrestHeroDropdown
local claimPixelmasQuestsOnce
local openFrostCrystalsOnce
local hatchWinterEggsOnce
local openChristmasCapsulesOnce
local buyPixelmasShopOnce
local refreshTelemetryNow
local StatusPara
local BossesStatusPara
local PixelmasStatusPara
local FoodInfoPara
local CrestStatusPara

-- Bilingual EN <-> Natural Indonesian UI System
local LangMap_EN_ID = {
    -- Tabs
    ["Combat"] = "Combat",
    ["Raids & Bosses"] = "Raid & Boss",
    ["Team & Gacha"] = "Tim & Gacha",
    ["Inventory & Forge"] = "Tas & Forge",
    ["Rewards & Misc"] = "Hadiah & Lainnya",
    ["Event"] = "Event",
    ["Config"] = "Konfigurasi",

    -- Tab 1: Combat
    ["Live Battle Telemetry"] = "Telemetry Battle Live",
    ["AFK Master Scheduler"] = "AFK Master Scheduler",
    ["Primary Farm Fallback"] = "Farm Utama (Saat Event Kosong)",
    ["Event Schedule Profile"] = "Filter Event Prioritas",
    ["Power Safety Check"] = "Cek Keamanan Power Tim",
    ["Defeat / Wipe Cooldown"] = "Cooldown Saat Kalah / Wipe",
    ["Enable AFK Master Scheduler"] = "Aktifkan AFK Master Scheduler",
    ["Fairly rotates all active progress (Story, Krampus/Raid, Guild, Arena, Elem, Rush) + World/Secret Boss & Fallback"] = "Rotasi adil semua progres aktif (Story, Krampus/Raid, Guild, Arena, Elem, Rush) + World/Secret Boss & Fallback",
    ["Story & Endless Waves"] = "Story & Endless Waves",
    ["Story Chapter"] = "Chapter Story",
    ["Story Stage"] = "Stage Story",
    ["Story Difficulty"] = "Tingkat Kesulitan Story",
    ["After Clear Behavior"] = "Aksi Setelah Clear Stage",
    ["Auto Farm Story"] = "Auto Farm Story",
    ["Automatically starts, clears, and retries/advances Story stages"] = "Otomatis mulai, selesaikan, dan lanjut/ulang stage Story",
    ["Endless Wave Reset Target"] = "Target Reset Endless Wave",
    ["0 = disabled; resets Endless back to Wave 1 after clearing target wave"] = "0 = nonaktif; reset Endless kembali ke Wave 1 setelah melewati wave target",
    ["Auto Endless Wave Reset"] = "Auto Reset Endless Wave",
    ["Keeps Endless resetting at your target wave"] = "Otomatis me-reset Endless di target wave pilihanmu",
    ["Auto Return to Waves"] = "Auto Kembali ke Endless Waves",
    ["Automatically leaves finished Story/Boss screens back to Endless Waves"] = "Otomatis keluar ke Endless Waves jika Story/Boss selesai (mode manual)",
    ["Smart Battle Automation"] = "Otomatisasi Battle Pintar",
    ["Smart Auto Ultimates"] = "Auto Ultimate Pintar",
    ["Fires Special the instant any alive ally reaches 100 energy"] = "Langsung pakai Ultimate begitu hero tim menyentuh 100 energy",
    ["Auto Gear Abilities"] = "Auto Skill Gear",
    ["Automatically triggers active Gear abilities whenever ready"] = "Aktifkan skill aktif dari Gear secara otomatis saat siap",
    ["Target Priority"] = "Prioritas Target Musuh",
    ["Auto Target Focus"] = "Auto Kunci Target",
    ["Locks team focus onto the highest-priority enemy in real time"] = "Mengunci serangan tim ke musuh paling prioritas secara real-time",
    ["Auto Use Revive Token"] = "Auto Pakai Revive Token",
    ["Uses a Revive Token automatically when your team falls"] = "Otomatis pakai Revive Token saat seluruh tim tumbang",
    ["Auto Retry on Defeat"] = "Auto Ulang Saat Kalah",
    ["Automatically retries the stage/battle when defeated"] = "Langsung coba ulang stage/battle jika kalah",
    ["Set Game Battle Speed"] = "Kecepatan Battle Game",

    -- Tab 2: Raids & Bosses
    ["Bosses & Events Status"] = "Status Boss & Event",
    ["Raid Automation"] = "Otomatisasi Raid",
    ["Raid Boss"] = "Boss Raid",
    ["Raid Difficulty"] = "Tingkat Kesulitan Raid",
    ["Auto Solo Raid"] = "Auto Solo Raid",
    ["Creates solo Raid lobby, starts immediately, and loops on clear"] = "Bikin room Solo Raid, langsung gas, dan loop saat clear",
    ["Auto Join Public Raid"] = "Auto Join Raid Publik",
    ["Polls public Raid parties matching selected boss/difficulty and joins"] = "Cari dan gabung party Raid publik sesuai Boss/Difficulty pilihan",
    ["Boss Rush & Elemental Rush"] = "Boss Rush & Elemental Rush",
    ["Boss Rush Stop & Bank At"] = "Batas Berhenti & Klaim Boss Rush",
    ["Automatically quits & banks rewards after defeating this many bosses"] = "Otomatis Quit & simpan hadiah setelah mengalahkan sejumlah boss ini",
    ["Auto Boss Rush"] = "Auto Boss Rush",
    ["Starts Tailed Beast Rush when off cooldown and handles Continue/Quit"] = "Mulai Tailed Beast Rush saat cooldown habis dan atur Lanjut/Simpan otomatis",
    ["Elemental Rush Boss"] = "Boss Elemental Rush",
    ["Auto Elemental Rush"] = "Auto Elemental Rush",
    ["Starts and loops selected Elemental Rush boss"] = "Mulai dan ulang boss Elemental Rush pilihan",
    ["Elemental Team Slot"] = "Slot Tim Elemental",
    ["Build Elemental Team Now"] = "Susun Tim Elemental Sekarang",
    ["Builds optimal element-matching team in saved slot & binds to selected boss"] = "Susun hero terbaik sesuai elemen boss ke slot khusus & pasang ke boss pilihan",
    ["Auto Prepare Elemental Team"] = "Auto Siapkan Tim Elemental",
    ["Automatically keeps dedicated slot synced with best element fighters for active boss"] = "Jaga slot tim elemental tetap berisi hero elemen terbaik secara otomatis",
    ["Auto Daily Elemental Rush (All Bosses)"] = "Auto Harian Elemental Rush (Semua Boss)",
    ["Auto-builds elemental teams and clears remaining daily Elemental Rush wins"] = "Susun tim elemen dan habiskan sisa jatah kemenangan harian Elemental Rush",
    ["Dungeon Precision Engine"] = "Mesin Presisi Dungeon",
    ["Auto Perfect Timing (Dodge & Crit)"] = "Auto Timing Sempurna (Dodge & Crit)",
    ["Automatically hits exact green-zone center on Dodge and Attack timings"] = "Tepat mengenai tengah zona hijau saat Dodge maupun Attack di Dungeon",
    ["Auto Dungeon Turn Action"] = "Auto Aksi Giliran Dungeon",
    ["Automatically executes Ult -> Skill -> Attack on your Dungeon turn"] = "Eksekusi otomatis urutan Ult -> Skill -> Attack saat giliran tim di Dungeon",
    ["Auto Pick Best Dungeon Boon"] = "Auto Pilih Boon Dungeon Terbaik",
    ["Selects optimal floor clear boon automatically"] = "Memilih buff/boon lantai terbaik secara otomatis di Dungeon",
    ["Auto Solo Dungeon"] = "Auto Solo Dungeon",
    ["Starts a solo Dungeon run automatically when idle"] = "Mulai Solo Dungeon otomatis saat tim sedang idle di Waves",
    ["World Boss, Secret Boss, Guild & Arena"] = "World Boss, Secret Boss, Guild & Arena",
    ["World Boss Min Team Power"] = "Minimal Power Tim World Boss",
    ["Skips World Boss automatically if your Team Power is below this value"] = "Otomatis lewati World Boss jika Power Tim di bawah angka ini (hindari mati terus)",
    ["World Boss Run Policy"] = "Aturan Masuk World Boss",
    ["Auto Fight World Boss"] = "Auto Lawan World Boss",
    ["Enters World Boss when alive, power meets Min Power, and policy allows"] = "Masuk World Boss saat boss hidup, power cukup, dan aturan mengizinkan",
    ["Secret Boss Policy"] = "Kebijakan Secret Boss",
    ["Auto Respond Secret Boss Offer"] = "Auto Jawab Tawaran Secret Boss",
    ["Actively answers live Secret Boss popups according to policy above"] = "Otomatis merespons popup Secret Boss sesuai kebijakan di atas",
    ["Auto Guild Boss, Check-In & Quests"] = "Auto Guild Boss, Absen & Quest Guild",
    ["Claims Guild daily/quests/milestones and runs Guild Boss attempts"] = "Klaim harian/quest/milestone Guild dan jalankan jatah Guild Boss",
    ["Auto Arena (Weakest Target)"] = "Auto Arena (Target Terlemah)",
    ["Finds Arena opponents and challenges the lowest-power opponent"] = "Cari lawan Arena dengan Power paling rendah dan tantang otomatis",

    -- Tab 3: Team & Gacha
    ["Team & Fighter Progression"] = "Tim & Upgrade Hero",
    ["Best Team Priority"] = "Prioritas Tim Terbaik",
    ["Equip Best Team Now"] = "Pasang Tim Terbaik Sekarang",
    ["Equips top 4 heroes based on selected Rarity/Tier/Power priority"] = "Pasang 4 hero terbaik sesuai prioritas Rarity/Bintang/Power pilihan",
    ["Auto Equip Best Team"] = "Auto Pasang Tim Terbaik",
    ["Continuously keeps your top 4 heroes equipped by selected priority"] = "Selalu jaga 4 hero terbaik terpasang di slot tim aktif",
    ["XP Scroll Target Scope"] = "Target Pakai XP Scroll",
    ["Auto Feed XP Scrolls"] = "Auto Pakai XP Scroll",
    ["Feeds L/M/S XP scrolls efficiently up to each fighter's level cap"] = "Pakai XP Scroll L/M/S secara hemat hingga batas level tiap hero",
    ["Auto Grade-Up (Feed Dupes)"] = "Auto Bintang (Pakai Dupe Hero)",
    ["Automatically feeds duplicate fighter copies for +Star upgrades"] = "Pakai dupe hero otomatis untuk menaikkan +Bintang",
    ["Auto Awaken / Evolve"] = "Auto Awaken / Evolve",
    ["Automatically awakens owned fighters when medals & requirements are met"] = "Otomatis Awaken hero ketika Medal/Gems & level syarat sudah cukup",
    ["Gear Equip Strategy"] = "Strategi Pasang Gear",
    ["Equip Best Gear Now"] = "Pasang Gear Terbaik Sekarang",
    ["Matches and equips optimal gear per hero role across your active team"] = "Cocokkan dan pasang Gear terbaik sesuai Role tiap hero di tim aktif",
    ["Auto Equip Best Gear on Team"] = "Auto Pasang Gear Terbaik di Tim",
    ["Continuously keeps your active team equipped using selected Gear Strategy"] = "Jaga Gear tim aktif tetap optimal mengikuti Strategi Gear di atas",
    ["Auto Rotate Bond Focus"] = "Auto Putar Fokus Bond",
    ["Automatically shifts Bond focus across active team fighters below Max Bond Lv 10"] = "Pindahkan fokus Bond otomatis ke hero tim aktif yang belum Max Lv 10",
    ["Skill Tree Build Preset"] = "Preset Build Skill Tree",
    ["Auto Allocate Skill Tree"] = "Auto Isi Skill Tree",
    ["Spends free Skill Tree points automatically when Skill Tree is unlocked & enabled"] = "Isi poin Skill Tree otomatis saat fitur terbuka & aktif di server",
    ["Summon / Gacha"] = "Summon / Gacha",
    ["Summon Banner"] = "Banner Summon",
    ["Summon Luck Tier"] = "Tingkat Luck Summon",
    ["Pull Amount"] = "Jumlah Sekali Pull",
    ["Auto Summon"] = "Auto Summon",
    ["Continuously summons on selected banner while you have enough gems"] = "Summon terus-menerus di banner pilihan selama Gems cukup",
    ["Auto Claim Free Daily Pull"] = "Auto Klaim Pull Gratis Harian",
    ["Claims your free 10x daily summon automatically when off cooldown"] = "Klaim jatah 10x summon gratis harian otomatis saat cooldown selesai",
    ["Ramen & Tavern"] = "Food (Ramen) & Tavern",
    ["Food Buff Details & Stock"] = "Info Efek Buff Food & Stok",
    ["Select Foods / Ramen (Multi)"] = "Pilih Food / Ramen (Multi-Pilih)",
    ["Cook Selected Foods Now"] = "Masak Food Terpilih Sekarang",
    ["Cooks available servings of your selected foods using ingredients"] = "Langsung masak porsi food terpilih sesuai bahan yang tersedia",
    ["Auto Cook Selected Foods"] = "Auto Masak Food Terpilih",
    ["Automatically cooks selected foods whenever ingredients are available"] = "Otomatis memasak food yang dipilih saat bahan mencukupi (tanpa makan)",
    ["Eat Selected Food Now"] = "Makan Food Terpilih Sekarang",
    ["Eats the best in-stock food from your selected list immediately"] = "Langsung makan food terbaik dari daftar pilihan yang ada di tas",
    ["Auto Eat Selected Foods"] = "Auto Makan Food Terpilih",
    ["Automatically eats in-stock selected foods to maintain your active buff"] = "Otomatis makan stok food terpilih untuk menjaga buff tetap menyala",
    ["Auto Tavern Quests (Collect & Send)"] = "Auto Misi Tavern (Klaim & Kirim)",
    ["Collects finished Tavern expeditions and dispatches idle fighters"] = "Ambil hasil ekspedisi Tavern yang selesai dan kirim hero menganggur",

    -- Tab 4: Inventory & Forge
    ["Containers & Eggs"] = "Loot Bag & Telur Pet",
    ["Auto Open Guild Loot Bags"] = "Auto Buka Guild Loot Bag",
    ["Auto Open World Boss Bags"] = "Auto Buka World Boss Bag",
    ["Auto Hatch Pet Eggs"] = "Auto Tetaskan Pet Egg",
    ["Auto Hatch Beast Eggs"] = "Auto Tetaskan Beast Egg",
    ["Pets Management"] = "Kelola Pet",
    ["Auto Equip Best Pet"] = "Auto Pasang Pet Terbaik",
    ["Equips the highest-multiplier pet in your bag"] = "Otomatis pasang Pet dengan multiplier tertinggi di tas",
    ["Auto Fuse Spare Pets"] = "Auto Fuse Pet Cadangan",
    ["Fuses non-shiny, non-S, 0-star duplicate pets into your best copy"] = "Gabungkan dupe Pet biasa (non-shiny, bukan S, 0-star) ke Pet terbaik",
    ["Max Pet Rarity to Sell"] = "Batas Max Rarity Jual Pet",
    ["Auto Sell Low-Rarity Pets"] = "Auto Jual Pet Rarity Rendah",
    ["Sells unlocked, non-shiny, unequipped pets at or below selected rarity"] = "Jual Pet terbuka (non-shiny, tidak dipakai) sesuai batas rarity di atas",
    ["Gear & Crests"] = "Gear & Crest",
    ["Max Gear Rarity to Salvage"] = "Batas Max Rarity Salvage Gear",
    ["Auto Salvage Gear"] = "Auto Salvage Gear",
    ["Salvages unlocked, unequipped gear at or below selected rarity"] = "Pecah Gear terbuka (tidak dipakai) jadi Ore sesuai batas rarity di atas",
    ["Auto Upgrade Equipped Gear"] = "Auto Upgrade Gear Terpasang",
    ["Upgrades gear currently worn by your active team"] = "Otomatis upgrade level Gear yang sedang dipakai hero tim aktif",
    ["Active Team Crest & Role Status"] = "Status Crest Tim Aktif & Role",
    ["Crest Roll Mode"] = "Mode Roll Crest",
    ["Crest Target Fighter (Single Mode)"] = "Hero Target Crest (Mode 1 Hero)",
    ["Refresh Crest Hero List"] = "Refresh Daftar Hero Crest",
    ["Rescans active team & newly owned heroes into the Crest dropdown above"] = "Scan ulang hero tim aktif & hero baru yang baru dipakai ke daftar pilihan di atas",
    ["Crest Target Min Rarity"] = "Minimal Target Rarity Crest",
    ["Min Crest Token Reserve"] = "Batas Minimal Sisa Token Crest",
    ["Stops rolling when remaining Crest Tokens reach this number; resumes automatically above it"] = "Berhenti roll tepat saat sisa Crest Token menyentuh angka ini; lanjut otomatis bila bertambah",
    ["Auto Roll Crest"] = "Auto Roll Crest",
    ["Rolls only active team (or selected fighter), matching role + min rarity, pausing at Token Reserve"] = "Roll Crest khusus tim aktif (atau 1 hero), cocokkan Role + Min Rarity & berhenti di batas sisa token",
    ["Blacksmith AFK Suite"] = "Blacksmith AFK Otomatis",
    ["Server Auto-Keep Policy"] = "Filter Auto-Keep Gear Server",
    ["Apply Server Auto-Keep Filter"] = "Terapkan Filter Auto-Keep Sekarang",
    ["Pushes your chosen Auto-Keep tier filter to the game server"] = "Kirim aturan Auto-Keep grade gear langsung ke server game",
    ["Auto Sync Server Keep Filter"] = "Auto Sinkron Filter Auto-Keep",
    ["Periodically keeps server-side gear auto-keep settings matched to your policy"] = "Jaga pengaturan Auto-Keep di server tetap sesuai pilihan secara berkala",
    ["Reforge Target Grade"] = "Target Grade Reforge",
    ["Auto Reforge Team Gear"] = "Auto Reforge Gear Tim",
    ["Auto-reforges equipped team gear until target grade (and resolves pending rolls)"] = "Reforge Gear tim aktif otomatis sampai grade target & pilih roll terbaik",
    ["Craft Gear Target Mode"] = "Target Craft Gear Map",
    ["Auto Craft Gear From Fragments"] = "Auto Craft Gear dari Fragment",
    ["Crafts map gear automatically from accumulated map fragments while bag has room"] = "Buat Gear otomatis dari fragment map selama slot tas masih cukup",

    -- Tab 5: Rewards & Misc
    ["Claims & Codes"] = "Klaim Hadiah & Kode",
    ["Auto Claim All Quests & Milestones"] = "Auto Klaim Semua Misi & Milestone",
    ["Auto Claim Daily Gift"] = "Auto Klaim Hadiah Harian",
    ["Auto Claim Offline Rewards"] = "Auto Klaim Hadiah Offline",
    ["Auto Claim Group Gift"] = "Auto Klaim Hadiah Grup",
    ["Auto Claim All Active Codes"] = "Auto Klaim Semua Kode Aktif",
    ["Claims all built-in known game codes automatically (CONTRACTQUEEN, CCU milestones) without typing manually"] = "Otomatis menukarkan semua daftar kode aktif bawaan game tanpa perlu ketik manual",
    ["Token Shop Auto Buyer"] = "Auto Belanja Token Shop",
    ["Guild Token Shop Priority"] = "Prioritas Beli Guild Token Shop",
    ["Auto Buy Guild Token Shop"] = "Auto Beli Guild Token Shop",
    ["Automatically purchases available Guild Token Shop items matching priority"] = "Beli item Guild Shop otomatis sesuai prioritas selama stok & koin cukup",
    ["Arena Token Shop Priority"] = "Prioritas Beli Arena Token Shop",
    ["Auto Buy Arena Token Shop"] = "Auto Beli Arena Token Shop",
    ["Automatically purchases available Arena Token Shop items matching priority"] = "Beli item Arena Shop otomatis sesuai prioritas selama stok & koin cukup",
    ["Anti-AFK & Client Optimization"] = "Anti-AFK & Optimasi Client",
    ["Anti-AFK (No Kick / No Game Rejoin)"] = "Anti-AFK (Bebas Kick / Tanpa Rejoin)",
    ["Prevents Roblox idle kick and resets the game's built-in AFK timer"] = "Cegah idle kick Roblox sekaligus reset timer AFK bawaan game",
    ["Low-FX Performance Mode"] = "Mode Performa Ringan (Low-FX)",
    ["Disables heavy VFX, flashes, damage numbers, cut-ins, and screen shake"] = "Matikan efek VFX berat, kilatan layar, angka damage, cut-in & getaran",
    ["Hide Summon Animation"] = "Sembunyikan Animasi Summon",
    ["Auto Skip Summon Reveal"] = "Auto Skip Hasil Summon",
    ["Anti-Stall Timeout"] = "Batas Deteksi Macet (Anti-Stall)",
    ["Anti-Stall Watchdog (Auto Resync)"] = "Anti-Stall (Auto Resync)",
    ["Detects combat/wave freezes and triggers server Resync automatically"] = "Deteksi bila battle/wave macet dan kirim Resync ke server otomatis",
    ["Reset AFK Session Stats"] = "Reset Statistik Sesi AFK",
    ["Resets Gems/hr, Waves/hr, battle count, and session timer"] = "Ulang hitungan Gems/jam, Wave/jam, jumlah clear, dan timer sesi",

    -- Tab: Event (Pixelmas)
    ["Pixelmas Event Telemetry"] = "Telemetry Event Pixelmas",
    ["Krampus Winter Raid"] = "Raid Musim Dingin Krampus",
    ["Krampus Raid Difficulty"] = "Tingkat Kesulitan Krampus",
    ["Auto Solo Krampus Raid"] = "Auto Solo Raid Krampus",
    ["Runs private solo Krampus raids for Frost Shards, Gems, Ore, and Glacier Leash"] = "Jalankan solo Raid Krampus otomatis untuk panen Frost Shards, Gems, Ore & Glacier Leash",
    ["Auto Join Public Krampus Raid"] = "Auto Join Raid Publik Krampus",
    ["Joins open public Krampus Raid lobbies matching selected difficulty"] = "Cari dan gabung room publik Raid Krampus sesuai tingkat kesulitan",
    ["Pixelmas Daily Quests"] = "Misi Harian Pixelmas",
    ["Claim Ready Pixelmas Quests Now"] = "Klaim Misi Pixelmas Siap Sekarang",
    ["Claims all completed Pixelmas daily quests and the 5/5 Bonus Shards reward"] = "Klaim semua misi harian Pixelmas yang selesai beserta bonus 5/5 Frost Shards",
    ["Auto Claim Pixelmas Quests & Bonus"] = "Auto Klaim Misi Pixelmas & Bonus",
    ["Automatically claims completed Pixelmas daily quests and the 5/5 Bonus reward"] = "Otomatis klaim misi harian Pixelmas dan hadiah bonus 5/5 begitu selesai",
    ["Frost Crystals, Winter Eggs & Charm Capsules"] = "Frost Crystal, Winter Egg & Kapsul Natal",
    ["Frost Crystal Pull Count"] = "Jumlah Buka Frost Crystal",
    ["Min Frost Shards Reserve"] = "Batas Simpan Frost Shards",
    ["Keeps this many Frost Shards untouched when opening Frost Crystals (for saving Shop Skins)"] = "Sisakan minimal sejumlah Frost Shards ini saat buka Crystal (untuk tabung Skin di Shop)",
    ["Open Frost Crystals Now"] = "Buka Frost Crystal Sekarang",
    ["Spends Frost Shards above reserve to open Frost Crystals immediately"] = "Gunakan Frost Shards di atas batas simpan untuk langsung buka Frost Crystal",
    ["Auto Open Frost Crystals"] = "Auto Buka Frost Crystal",
    ["Continuously opens Frost Crystals while Frost Shards stay above reserve"] = "Terus buka Frost Crystal otomatis selama Frost Shards masih di atas batas simpan",
    ["Auto Hatch Winter Eggs"] = "Auto Tetaskan Winter Egg",
    ["Automatically hatches Winter Eggs from Frost Crystals while Pet Bag has room"] = "Otomatis tetaskan Winter Egg dari tas selama slot Pet masih mencukupi",
    ["Auto Open Christmas Charm Capsules"] = "Auto Buka Christmas Charm Capsule",
    ["Automatically opens Christmas Charm Capsules in your bag"] = "Otomatis buka stok Christmas Charm Capsule di tas kamu",
    ["Pixelmas Frost Shard Shop"] = "Toko Event Frost Shard Pixelmas",
    ["Pixelmas Shop Priority"] = "Prioritas Beli Toko Pixelmas",
    ["Pixelmas Shop Target Item"] = "Target Item Toko Pixelmas",
    ["Buy Available Pixelmas Shop Now"] = "Beli Item Toko Pixelmas Sekarang",
    ["Purchases affordable Pixelmas Shop items up to stock limit according to priority"] = "Langsung beli item Toko Pixelmas yang stoknya ada & Shards mencukupi sesuai prioritas",
    ["Auto Buy Pixelmas Shop"] = "Auto Beli Toko Pixelmas",
    ["Automatically buys Pixelmas Shop items as Frost Shards become available"] = "Otomatis belanja di Toko Pixelmas sesuai prioritas saat Frost Shards mencukupi",

    -- Tab 6: Config
    ["Language Settings"] = "Pengaturan Bahasa",
    ["Language / Bahasa"] = "Bahasa Tampilan / Language",
    ["Confirm Language"] = "Konfirmasi Bahasa",
    ["Applies selected language across the entire interface"] = "Terapkan bahasa pilihan ke seluruh menu & deskripsi UI",
    ["Configuration Manager"] = "Manajer Konfigurasi",
    ["Config Name"] = "Nama Config",
    ["Saved Configs"] = "Daftar Config Tersimpan",
    ["Save Config"] = "Simpan Config",
    ["Saves all current settings and options to file"] = "Simpan semua toggle & pengaturan saat ini ke file",
    ["Load Config"] = "Muat Config",
    ["Loads the selected configuration"] = "Muat pengaturan dari file config yang dipilih",
    ["Refresh Config List"] = "Refresh Daftar Config",
    ["Delete Selected Config"] = "Hapus Config Terpilih",
    ["Controls & Session"] = "Kontrol & Sesi",
    ["UI Controls — By XLunaHUB"] = "Kontrol UI — By XLunaHUB",
    ["Press LeftCTRL to Show/Hide the window, or use the floating XLunaHUB button."] = "Tekan LeftCTRL untuk buka/tutup jendela, atau pakai tombol melayang XLunaHUB.",
    ["ALL FEATURE OFF"] = "MATIKAN SEMUA FITUR (ALL OFF)",
    ["Turns OFF every active toggle and automation across all tabs immediately"] = "Langsung ubah seluruh toggle & fitur otomatis yang aktif di semua tab menjadi OFF seketika",
    ["Unload XLunaHUB"] = "Tutup & Matikan XLunaHUB",
    ["Stops all automation loops and closes the interface"] = "Hentikan semua script otomatis dan tutup antarmuka",
}

local LangMap_ID_EN = {}
for en, id in pairs(LangMap_EN_ID) do
    LangMap_ID_EN[id] = en
end

local TrackedUi = {}
local TrackedToggles = {}
local disableAllFeatures

local function regUi(obj, enTitle, enDesc)
    if obj and (type(enTitle) == "string" or type(enDesc) == "string") then
        table.insert(TrackedUi, {
            obj = obj,
            enTitle = type(enTitle) == "string" and enTitle or nil,
            enDesc = type(enDesc) == "string" and enDesc or nil,
        })
    end
    return obj
end

local function translateUiStr(enStr, langChoice)
    if type(enStr) ~= "string" then return enStr end
    if langChoice == "Indonesia (ID)" then
        return LangMap_EN_ID[enStr] or enStr
    end
    return enStr
end

local function wrapUiContainer(realObj)
    local wrapped = {}
    local wrapMethods = {
        Section = true,
        Paragraph = true,
        Toggle = true,
        Dropdown = true,
        Button = true,
        Input = true,
    }
    setmetatable(wrapped, {
        __index = function(_, key)
            if wrapMethods[key] then
                return function(_, cfg)
                    local fn = realObj[key]
                    if type(fn) ~= "function" then return nil end
                    local enT = type(cfg) == "table" and cfg.Title or nil
                    local enD = type(cfg) == "table" and cfg.Desc or nil
                    local el = fn(realObj, cfg)
                    regUi(el, enT, enD)
                    if key == "Toggle" and el then
                        table.insert(TrackedToggles, el)
                    end
                    if key == "Section" and type(el) == "table" then
                        return wrapUiContainer(el)
                    end
                    return el
                end
            end
            local v = realObj[key]
            if type(v) == "function" then
                return function(_, ...)
                    return v(realObj, ...)
                end
            end
            return v
        end,
        __newindex = function(_, key, val)
            realObj[key] = val
        end,
    })
    return wrapped
end

local function applyLanguage(langChoice)
    local targetLang = (langChoice == "Indonesia (ID)") and "Indonesia (ID)" or "English (EN)"
    State.uiLanguage = targetLang
    State.pendingLanguage = targetLang
    local isId = (targetLang == "Indonesia (ID)")

    restoreIdentity()
    for _, rec in ipairs(TrackedUi) do
        local obj = rec.obj
        if obj then
            if rec.enTitle and obj.SetTitle then
                pcall(function()
                    obj:SetTitle(translateUiStr(rec.enTitle, targetLang))
                end)
            end
            local isDynamic = (obj == StatusPara or obj == BossesStatusPara or obj == PixelmasStatusPara or obj == FoodInfoPara or obj == CrestStatusPara)
            if rec.enDesc and not isDynamic and obj.SetDesc then
                pcall(function()
                    obj:SetDesc(translateUiStr(rec.enDesc, targetLang))
                end)
            end
        end
    end

    -- Fallback pass for any Tab/Section labels WindUI didn't re-title via SetTitle
    local hui = gethui and gethui()
    for _, container in ipairs({ hui, CoreGui }) do
        if container then
            for _, wind in ipairs(container:GetChildren()) do
                if wind.Name == "WindUI" then
                    for _, dsc in ipairs(wind:GetDescendants()) do
                        if dsc:IsA("TextLabel") then
                            local txt = dsc.Text
                            if isId and LangMap_EN_ID[txt] then
                                dsc.Text = LangMap_EN_ID[txt]
                            elseif not isId and LangMap_ID_EN[txt] then
                                dsc.Text = LangMap_ID_EN[txt]
                            end
                        end
                    end
                end
            end
        end
    end

    if refreshTelemetryNow then pcall(refreshTelemetryNow) end
    if formatBossesStatusDesc and BossesStatusPara then
        pcall(function() BossesStatusPara:SetDesc(formatBossesStatusDesc()) end)
    end
    if formatPixelmasStatusDesc and PixelmasStatusPara then
        pcall(function() PixelmasStatusPara:SetDesc(formatPixelmasStatusDesc()) end)
    end
    if formatFoodInfoDesc and FoodInfoPara then
        pcall(function() FoodInfoPara:SetDesc(formatFoodInfoDesc()) end)
    end
    if formatCrestStatusDesc and CrestStatusPara then
        pcall(function() CrestStatusPara:SetDesc(formatCrestStatusDesc()) end)
    end
end

-- Create WindUI Window
restoreIdentity()
local Window = WindUI:CreateWindow({
    Title = "Anime Pixel Legends",
    Icon = "swords",
    Author = "By XLunaHUB",
    Folder = "XLunaHUB_APL2",
    Size = UDim2.fromOffset(600, 480),
    Transparent = true,
    Theme = "Dark",
    SideBarWidth = 170,
    HasOutline = true,
    ToggleKey = Enum.KeyCode.LeftControl,
    OpenButton = {
        Title = "XLunaHUB",
        Icon = "sparkles",
        CornerRadius = UDim.new(0, 14),
        StrokeThickness = 2,
        Enabled = true,
        Draggable = true,
        OnlyMobile = false,
    },
})

task.defer(function()
    restoreIdentity()
    applyWindUIDisplayOrder(Window)
end)

-- Tabs
local function makeTab(cfg)
    local t = Window:Tab(cfg)
    regUi(t, cfg.Title, nil)
    return wrapUiContainer(t)
end

local TabCombat  = makeTab({ Title = "Combat", Icon = "swords" })
local TabBosses  = makeTab({ Title = "Raids & Bosses", Icon = "skull" })
local TabTeam    = makeTab({ Title = "Team & Gacha", Icon = "users" })
local TabForge   = makeTab({ Title = "Inventory & Forge", Icon = "hammer" })
local TabMisc    = makeTab({ Title = "Rewards & Misc", Icon = "gift" })
local TabEvent   = makeTab({ Title = "Event", Icon = "snowflake" })
local TabConfig  = makeTab({ Title = "Config", Icon = "settings" })

-- =========================================================
-- TAB 1: COMBAT (Story, Waves, Battle Helpers)
-- =========================================================
do
StatusPara = TabCombat:Paragraph({
    Title = "Live Battle Telemetry",
    Desc = "Initializing telemetry...",
})

local SecScheduler = TabCombat:Section({ Title = "AFK Master Scheduler", Opened = true })

SecScheduler:Dropdown({
    Title = "Primary Farm Fallback",
    Values = {
        "Endless Waves",
        "Auto Story (Continue Highest)",
        "Selected Story",
        "Krampus Winter Raid",
        "Solo Raid",
        "Solo Dungeon",
    },
    Value = "Endless Waves",
    MenuWidth = 240,
    Flag = "SchedPrimaryMode",
    Callback = function(v)
        State.schedPrimaryMode = v
        if v == "Selected Story" then
            Sched.storyDirty = true
        end
    end,
})

SecScheduler:Dropdown({
    Title = "Event Schedule Profile",
    Values = {
        "Balanced Progress (All Modes)",
        "All Daily & World Events",
        "World & Secret Boss Only",
        "Guild & Elemental Rush Only",
        "Primary Farm Only",
    },
    Value = "Balanced Progress (All Modes)",
    MenuWidth = 250,
    Flag = "SchedEventProfile",
    Callback = function(v)
        State.schedEventProfile = v
    end,
})

SecScheduler:Dropdown({
    Title = "Power Safety Check",
    Values = {
        "Balanced (75% Recommended)",
        "Strict (100% Recommended)",
        "Disabled (Ignore Power)",
    },
    Value = "Balanced (75% Recommended)",
    MenuWidth = 240,
    Flag = "PowerSafetyMode",
    Callback = function(v)
        State.powerSafetyMode = v
    end,
})

SecScheduler:Dropdown({
    Title = "Defeat / Wipe Cooldown",
    Values = { "180s (Recommended)", "300s", "60s", "Off" },
    Value = "180s (Recommended)",
    MenuWidth = 190,
    Flag = "DefeatCooldownSec",
    Callback = function(v)
        State.defeatCooldownSec = tonumber(tostring(v):match("%d+")) or 0
    end,
})

SecScheduler:Toggle({
    Title = "Enable AFK Master Scheduler",
    Desc = "Fairly rotates all active progress (Story, Krampus/Raid, Guild, Arena, Elem, Rush) + World/Secret Boss & Fallback",
    Value = false,
    Flag = "AutoAfkScheduler",
    Callback = function(v)
        State.autoAfkScheduler = v
        if v then
            Sched.cursor = 1
            Sched.storyRuns = 0
            Sched.wavesUntil = 0
            ModeCooldownUntil["raid"] = nil
            if State.schedPrimaryMode == "Selected Story" or State.autoStory then
                Sched.storyDirty = true
            end
        end
    end,
})

local SecStory = TabCombat:Section({ Title = "Story & Endless Waves", Opened = true })

SecStory:Dropdown({
    Title = "Story Chapter",
    Values = ChapterNames,
    Value = ChapterNames[1],
    MenuWidth = 250,
    Flag = "StoryChapter",
    Callback = function(v)
        State.storyChapter = ChapterByName[v] or 1
        Sched.storyDirty = true
    end,
})

SecStory:Dropdown({
    Title = "Story Stage",
    Values = { "Stage 1", "Stage 2", "Stage 3", "Stage 4", "Stage 5" },
    Value = "Stage 1",
    Flag = "StoryStage",
    Callback = function(v)
        State.storyStage = tonumber(v:match("%d+")) or 1
        Sched.storyDirty = true
    end,
})

SecStory:Dropdown({
    Title = "Story Difficulty",
    Values = StoryDiffNames,
    Value = StoryDiffNames[1],
    Flag = "StoryDiff",
    Callback = function(v)
        State.storyDiff = StoryDiffByName[v] or 1
        Sched.storyDirty = true
    end,
})

SecStory:Dropdown({
    Title = "After Clear Behavior",
    Values = { "Next Stage", "Repeat Stage" },
    Value = "Next Stage",
    Flag = "StoryBehavior",
    Callback = function(v)
        State.storyMode = v
        local settingVal = (v == "Repeat Stage") and "repeat" or true
        fireRemote("Setting", "storyAuto", settingVal)
    end,
})

SecStory:Toggle({
    Title = "Auto Farm Story",
    Desc = "Automatically starts, clears, and retries/advances Story stages",
    Value = false,
    Flag = "AutoStory",
    Callback = function(v)
        State.autoStory = v
        if v then
            Sched.storyDirty = true
        end
    end,
})

SecStory:Input({
    Title = "Endless Wave Reset Target",
    Desc = "0 = disabled; resets Endless back to Wave 1 after clearing target wave",
    Placeholder = "e.g. 50",
    Value = "0",
    Flag = "WaveResetAt",
    Callback = function(v)
        local n = math.max(0, math.floor(tonumber(v) or 0))
        State.waveResetAt = n
        if State.autoWaveReset then
            fireRemote("Setting", "opt", { "waveReset", n })
        end
    end,
})

SecStory:Toggle({
    Title = "Auto Endless Wave Reset",
    Desc = "Keeps Endless resetting at your target wave",
    Value = false,
    Flag = "AutoWaveReset",
    Callback = function(v)
        State.autoWaveReset = v
        fireRemote("Setting", "opt", { "waveReset", v and State.waveResetAt or 0 })
    end,
})

SecStory:Toggle({
    Title = "Auto Return to Waves",
    Desc = "Automatically leaves finished Story/Boss screens back to Endless Waves",
    Value = false,
    Flag = "AutoReturnWaves",
    Callback = function(v)
        State.autoReturnWaves = v
    end,
})

local SecBattle = TabCombat:Section({ Title = "Smart Battle Automation", Opened = true })

SecBattle:Toggle({
    Title = "Smart Auto Ultimates",
    Desc = "Fires Special the instant any alive ally reaches 100 energy",
    Value = false,
    Flag = "AutoSpecials",
    Callback = function(v)
        State.autoSpecials = v
    end,
})

SecBattle:Toggle({
    Title = "Auto Gear Abilities",
    Desc = "Automatically triggers active Gear abilities whenever ready",
    Value = false,
    Flag = "AutoGearAbility",
    Callback = function(v)
        State.autoGearAbility = v
    end,
})

SecBattle:Dropdown({
    Title = "Target Priority",
    Values = { "Boss First", "Lowest HP", "Highest HP", "Healer/Support First" },
    Value = "Boss First",
    Flag = "TargetPriority",
    Callback = function(v)
        State.targetPriority = v
    end,
})

SecBattle:Toggle({
    Title = "Auto Target Focus",
    Desc = "Locks team focus onto the highest-priority enemy in real time",
    Value = false,
    Flag = "AutoTarget",
    Callback = function(v)
        State.autoTarget = v
    end,
})

SecBattle:Toggle({
    Title = "Auto Use Revive Token",
    Desc = "Uses a Revive Token automatically when your team falls",
    Value = false,
    Flag = "AutoReviveToken",
    Callback = function(v)
        State.autoReviveToken = v
    end,
})

SecBattle:Toggle({
    Title = "Auto Retry on Defeat",
    Desc = "Automatically retries the stage/battle when defeated",
    Value = false,
    Flag = "AutoRetryDefeat",
    Callback = function(v)
        State.autoRetryDefeat = v
    end,
})

SecBattle:Dropdown({
    Title = "Set Game Battle Speed",
    Values = { "1x", "2x", "3x" },
    Value = "2x",
    Flag = "BattleSpeed",
    Callback = function(v)
        local spd = tonumber(v:match("%d+")) or 2
        fireRemote("Setting", "speed", spd)
    end,
})
end

-- =========================================================
-- TAB 2: RAIDS & BOSSES
-- =========================================================
do
BossesStatusPara = TabBosses:Paragraph({
    Title = "Bosses & Events Status",
    Desc = "Scanning team power, cooldowns, Arena Season & Guild Boss...",
})

local SecRaid = TabBosses:Section({ Title = "Raid Automation", Opened = true })

SecRaid:Dropdown({
    Title = "Raid Boss",
    Values = RaidBossNames,
    Value = RaidBossNames[1],
    MenuWidth = 230,
    Flag = "RaidBoss",
    Callback = function(v)
        State.raidBoss = RaidBossByName[v] or State.raidBoss
    end,
})

SecRaid:Dropdown({
    Title = "Raid Difficulty",
    Values = RaidDiffNames,
    Value = RaidDiffNames[1],
    Flag = "RaidDiff",
    Callback = function(v)
        State.raidDiff = RaidDiffByName[v] or 1
    end,
})

SecRaid:Toggle({
    Title = "Auto Solo Raid",
    Desc = "Creates solo Raid lobby, starts immediately, and loops on clear",
    Value = false,
    Flag = "AutoSoloRaid",
    Callback = function(v)
        State.autoSoloRaid = v
        if v then
            ModeCooldownUntil["raid"] = nil
            LastSkipReason = "Ready"
        end
        fireRemote("Setting", "raidAuto", v)
    end,
})

SecRaid:Toggle({
    Title = "Auto Join Public Raid",
    Desc = "Polls public Raid parties matching selected boss/difficulty and joins",
    Value = false,
    Flag = "AutoJoinRaid",
    Callback = function(v)
        State.autoJoinRaid = v
        if v then
            ModeCooldownUntil["raid"] = nil
            LastSkipReason = "Ready"
        end
    end,
})

local SecRush = TabBosses:Section({ Title = "Boss Rush & Elemental Rush", Opened = true })

SecRush:Slider({
    Title = "Boss Rush Stop & Bank At",
    Desc = "Automatically quits & banks rewards after defeating this many bosses",
    Step = 1,
    Value = { Min = 1, Max = 10, Default = 10 },
    Flag = "BossRushStopAt",
    Callback = function(v)
        State.bossRushStopAt = tonumber(v) or 10
    end,
})

SecRush:Toggle({
    Title = "Auto Boss Rush",
    Desc = "Starts Tailed Beast Rush when off cooldown and handles Continue/Quit",
    Value = false,
    Flag = "AutoBossRush",
    Callback = function(v)
        State.autoBossRush = v
        if v then
            Sched.rushRetryAt = 0
            ModeCooldownUntil["rush"] = nil
        end
    end,
})

SecRush:Dropdown({
    Title = "Elemental Rush Boss",
    Values = ElemBossNames,
    Value = ElemBossNames[1],
    MenuWidth = 230,
    Flag = "ElemBoss",
    Callback = function(v)
        State.elemBoss = ElemBossByName[v] or State.elemBoss
    end,
})

SecRush:Toggle({
    Title = "Auto Elemental Rush",
    Desc = "Starts and loops selected Elemental Rush boss",
    Value = false,
    Flag = "AutoElemRush",
    Callback = function(v)
        State.autoElemRush = v
    end,
})

SecRush:Dropdown({
    Title = "Elemental Team Slot",
    Values = { "Slot 5 (Dedicated)", "Slot 4", "Slot 3", "Slot 2" },
    Value = "Slot 5 (Dedicated)",
    MenuWidth = 200,
    Flag = "ElemTeamSlot",
    Callback = function(v)
        State.elemTeamSlot = tonumber(tostring(v):match("%d+")) or 5
    end,
})

SecRush:Button({
    Title = "Build Elemental Team Now",
    Desc = "Builds optimal element-matching team in saved slot & binds to selected boss",
    Callback = function()
        if buildElemRushTeamOnce then
            local ok, msg = buildElemRushTeamOnce(State.elemBoss, State.elemTeamSlot)
            notify(ok and "Elemental Team Ready" or "Elemental Team Info", tostring(msg), 3.5)
        end
    end,
})

SecRush:Toggle({
    Title = "Auto Prepare Elemental Team",
    Desc = "Automatically keeps dedicated slot synced with best element fighters for active boss",
    Value = false,
    Flag = "AutoPrepareElemTeam",
    Callback = function(v)
        State.autoPrepareElemTeam = v
    end,
})

SecRush:Toggle({
    Title = "Auto Daily Elemental Rush (All Bosses)",
    Desc = "Auto-builds elemental teams and clears remaining daily Elemental Rush wins",
    Value = false,
    Flag = "AutoElemAllDaily",
    Callback = function(v)
        State.autoElemAllDaily = v
    end,
})

local SecDungeon = TabBosses:Section({ Title = "Dungeon Precision Engine", Opened = true })

SecDungeon:Toggle({
    Title = "Auto Perfect Timing (Dodge & Crit)",
    Desc = "Automatically hits exact green-zone center on Dodge and Attack timings",
    Value = false,
    Flag = "AutoDungeonPerfect",
    Callback = function(v)
        State.autoDungeonPerfect = v
    end,
})

SecDungeon:Toggle({
    Title = "Auto Dungeon Turn Action",
    Desc = "Automatically executes Ult -> Skill -> Attack on your Dungeon turn",
    Value = false,
    Flag = "AutoDungeonTurn",
    Callback = function(v)
        State.autoDungeonTurn = v
    end,
})

SecDungeon:Toggle({
    Title = "Auto Pick Best Dungeon Boon",
    Desc = "Selects optimal floor clear boon automatically",
    Value = false,
    Flag = "AutoDungeonBoon",
    Callback = function(v)
        State.autoDungeonBoon = v
    end,
})

SecDungeon:Toggle({
    Title = "Auto Solo Dungeon",
    Desc = "Starts a solo Dungeon run automatically when idle",
    Value = false,
    Flag = "AutoDungeonSolo",
    Callback = function(v)
        State.autoDungeonSolo = v
    end,
})

local SecOtherBoss = TabBosses:Section({ Title = "World Boss, Secret Boss, Guild & Arena", Opened = false })

SecOtherBoss:Input({
    Title = "World Boss Min Team Power",
    Desc = "Skips World Boss automatically if your Team Power is below this value",
    Placeholder = "e.g. 100000",
    Value = "100000",
    Flag = "MinWorldBossPower",
    Callback = function(v)
        local n = math.max(0, math.floor(tonumber(v) or 0))
        State.minWorldBossPower = n
    end,
})

SecOtherBoss:Dropdown({
    Title = "World Boss Run Policy",
    Values = {
        "Once Per Spawn (No Loop)",
        "Cooldown Re-Entry (3m)",
        "Allow Multi-Run (Stop on Wipe)",
    },
    Value = "Once Per Spawn (No Loop)",
    MenuWidth = 235,
    Flag = "WorldBossRunPolicy",
    Callback = function(v)
        State.worldBossRunPolicy = v
    end,
})

SecOtherBoss:Toggle({
    Title = "Auto Fight World Boss",
    Desc = "Enters World Boss when alive, power meets Min Power, and policy allows",
    Value = false,
    Flag = "AutoWorldBoss",
    Callback = function(v)
        State.autoWorldBoss = v
    end,
})

SecOtherBoss:Dropdown({
    Title = "Secret Boss Policy",
    Values = { "None", "Auto Fight", "Ignore" },
    Value = "None",
    Flag = "SecretBossMode",
    Callback = function(v)
        State.secretBossMode = v
        fireRemote("Setting", "opt", { "sbAuto", v == "Auto Fight" })
        fireRemote("Setting", "opt", { "sbIgnore", v == "Ignore" })
    end,
})

SecOtherBoss:Toggle({
    Title = "Auto Respond Secret Boss Offer",
    Desc = "Actively answers live Secret Boss popups according to policy above",
    Value = false,
    Flag = "AutoSecretBoss",
    Callback = function(v)
        State.autoSecretBoss = v
    end,
})

SecOtherBoss:Toggle({
    Title = "Auto Guild Boss, Check-In & Quests",
    Desc = "Claims Guild daily/quests/milestones and runs Guild Boss attempts",
    Value = false,
    Flag = "AutoGuildAll",
    Callback = function(v)
        State.autoGuildAll = v
    end,
})

SecOtherBoss:Toggle({
    Title = "Auto Arena (Weakest Target)",
    Desc = "Finds Arena opponents and challenges the lowest-power opponent",
    Value = false,
    Flag = "AutoArena",
    Callback = function(v)
        State.autoArena = v
    end,
})
end

-- =========================================================
-- TAB 3: TEAM & GACHA
-- =========================================================
do
local SecTeam = TabTeam:Section({ Title = "Team & Fighter Progression", Opened = true })

equipBestTeamOnce = function()
    local d = getData()
    local list = {}
    for k, grade in pairs(d.owned or {}) do
        local rar = Defs.RarityOf and Defs.RarityOf(k)
        local isEvo = d.evo and d.evo[k] == true
        local starRank = Defs.StarRank and Defs.StarRank(k, isEvo) or (rar and rar.stars or 1)
        local stars = rar and rar.stars or 1
        local okSt, st = safeGameCall(Meta.FighterStats, d, k)
        local okPw, pw = safeGameCall(Meta.Power, st)
        local ch = Defs.Chars and Defs.Chars[k]
        local role = (okSt and type(st) == "table" and st.role) or (ch and ch.class) or "balanced"
        table.insert(list, {
            key = k,
            name = ch and ch.name or k,
            rarityName = rar and rar.name or "Rare",
            stars = stars,
            starRank = starRank,
            evo = isEvo and 1 or 0,
            grade = tonumber(grade) or 0,
            power = (okSt and okPw and pw) or 0,
            front = (role == "tank" or role == "balanced" or role == "fighter") and 1 or 0,
        })
    end

    local prio = State.bestTeamPriority
    table.sort(list, function(a, b)
        if prio == "Current Power First" then
            if a.power ~= b.power then return a.power > b.power end
            if a.stars ~= b.stars then return a.stars > b.stars end
            return a.starRank > b.starRank
        elseif prio == "Rarity + Grade First" then
            if a.stars ~= b.stars then return a.stars > b.stars end
            if a.starRank ~= b.starRank then return a.starRank > b.starRank end
            if a.evo ~= b.evo then return a.evo > b.evo end
            if a.grade ~= b.grade then return a.grade > b.grade end
            return a.power > b.power
        else -- "Rarity & Tier First"
            if a.stars ~= b.stars then return a.stars > b.stars end
            if a.starRank ~= b.starRank then return a.starRank > b.starRank end
            if a.evo ~= b.evo then return a.evo > b.evo end
            if a.power ~= b.power then return a.power > b.power end
            return a.grade > b.grade
        end
    end)

    -- Pick top 4 and place frontliners (tank/fighter) in slots 1-2
    local picked = {}
    for i = 1, math.min(Defs.TeamSize or 4, #list) do
        picked[i] = list[i]
    end
    table.sort(picked, function(a, b)
        if a.front ~= b.front then return a.front > b.front end
        if a.stars ~= b.stars then return a.stars > b.stars end
        return a.power > b.power
    end)

    local best4, names, totalPw = {}, {}, 0
    for i, item in ipairs(picked) do
        best4[i] = item.key
        names[i] = string.format("%s (%s)", item.name, item.rarityName)
        totalPw += item.power
    end

    if #best4 > 0 then
        local cur = d.team or {}
        local same = (#cur == #best4)
        if same then
            for i = 1, #best4 do
                if cur[i] ~= best4[i] then same = false break end
            end
        end
        if not same then
            fireRemote("SetTeam", best4)
            return true, names, totalPw
        end
    end
    return false, names, totalPw
end

SecTeam:Dropdown({
    Title = "Best Team Priority",
    Values = { "Rarity & Tier First", "Rarity + Grade First", "Current Power First" },
    Value = "Rarity & Tier First",
    MenuWidth = 230,
    Flag = "BestTeamPriority",
    Callback = function(v)
        State.bestTeamPriority = v
    end,
})

SecTeam:Button({
    Title = "Equip Best Team Now",
    Desc = "Equips top 4 heroes based on selected Rarity/Tier/Power priority",
    Callback = function()
        local changed, names, totalPw = equipBestTeamOnce()
        local summary = table.concat(names, ", ") .. " (Power: " .. tostring(math.floor(totalPw)) .. ")"
        if changed then
            notify("Best Team Equipped", summary, 3.5)
        else
            notify("Team Already Optimal", summary, 3.5)
        end
    end,
})

SecTeam:Toggle({
    Title = "Auto Equip Best Team",
    Desc = "Continuously keeps your top 4 heroes equipped by selected priority",
    Value = false,
    Flag = "AutoBestTeam",
    Callback = function(v)
        State.autoBestTeam = v
    end,
})

SecTeam:Dropdown({
    Title = "XP Scroll Target Scope",
    Values = { "Current Team", "All Owned Fighters" },
    Value = "Current Team",
    Flag = "ScrollScope",
    Callback = function(v)
        State.scrollScope = v
    end,
})

SecTeam:Toggle({
    Title = "Auto Feed XP Scrolls",
    Desc = "Feeds L/M/S XP scrolls efficiently up to each fighter's level cap",
    Value = false,
    Flag = "AutoScrolls",
    Callback = function(v)
        State.autoScrolls = v
    end,
})

SecTeam:Toggle({
    Title = "Auto Grade-Up (Feed Dupes)",
    Desc = "Automatically feeds duplicate fighter copies for +Star upgrades",
    Value = false,
    Flag = "AutoDupes",
    Callback = function(v)
        State.autoDupes = v
    end,
})

SecTeam:Toggle({
    Title = "Auto Awaken / Evolve",
    Desc = "Automatically awakens owned fighters when medals & requirements are met",
    Value = false,
    Flag = "AutoAwaken",
    Callback = function(v)
        State.autoAwaken = v
    end,
})

SecTeam:Dropdown({
    Title = "Gear Equip Strategy",
    Values = {
        "Role-Matched Stats (Smart Fit)",
        "Max Team Power (Raw Power)",
        "Rarity & Tier First (Legacy)",
    },
    Value = "Role-Matched Stats (Smart Fit)",
    MenuWidth = 260,
    Flag = "BestGearStrategy",
    Callback = function(v)
        State.bestGearStrategy = v
    end,
})

SecTeam:Button({
    Title = "Equip Best Gear Now",
    Desc = "Matches and equips optimal gear per hero role across your active team",
    Callback = function()
        if equipBestGearOnce then
            local changed, summary = equipBestGearOnce()
            notify(changed and "Role-Matched Gear Equipped" or "Gear Already Optimal", tostring(summary), 4.5)
        end
    end,
})

SecTeam:Toggle({
    Title = "Auto Equip Best Gear on Team",
    Desc = "Continuously keeps your active team equipped using selected Gear Strategy",
    Value = false,
    Flag = "AutoBestGear",
    Callback = function(v)
        State.autoBestGear = v
    end,
})

SecTeam:Toggle({
    Title = "Auto Rotate Bond Focus",
    Desc = "Automatically shifts Bond focus across active team fighters below Max Bond Lv 10",
    Value = false,
    Flag = "AutoBondFocus",
    Callback = function(v)
        State.autoBondFocus = v
    end,
})

SecTeam:Dropdown({
    Title = "Skill Tree Build Preset",
    Values = { "Branch 1 (Offense)", "Branch 2 (Special)", "Branch 3 (Utility)", "Spread Evenly" },
    Value = "Branch 1 (Offense)",
    MenuWidth = 220,
    Flag = "SkillPreset",
    Callback = function(v)
        State.skillPreset = v
    end,
})

SecTeam:Toggle({
    Title = "Auto Allocate Skill Tree",
    Desc = "Spends free Skill Tree points automatically when Skill Tree is unlocked & enabled",
    Value = false,
    Flag = "AutoSkillTree",
    Callback = function(v)
        State.autoSkillTree = v
        if v and not SkillTree.Enabled then
            notify("Skill Tree Notice", "Skill Tree is currently disabled on the server; auto-allocator will run once enabled.", 4)
        end
    end,
})

local SecSummon = TabTeam:Section({ Title = "Summon / Gacha", Opened = true })

SecSummon:Dropdown({
    Title = "Summon Banner",
    Values = BannerChoices,
    Value = "Featured Rate-Up",
    MenuWidth = 250,
    Flag = "SummonBanner",
    Callback = function(v)
        State.summonBanner = v
    end,
})

local SummonLuckChoices = { "Normal (1x)", "Gold (15x)", "Diamond (75x)" }
local SummonLuckIdMap = {
    ["Normal (1x)"] = "normal",
    ["Gold (15x)"] = "gold",
    ["Diamond (75x)"] = "diamond",
}

SecSummon:Dropdown({
    Title = "Summon Luck Tier",
    Values = SummonLuckChoices,
    Value = SummonLuckChoices[1],
    MenuWidth = 200,
    Flag = "SummonLuck",
    Callback = function(v)
        local tid = SummonLuckIdMap[v] or "normal"
        State.summonLuck = tid
        pcall(safeGameCall, BannerUI.SetTier, tid)
    end,
})

SecSummon:Dropdown({
    Title = "Pull Amount",
    Values = { "1", "10", "50" },
    Value = "10",
    Flag = "SummonAmount",
    Callback = function(v)
        State.summonAmount = tonumber(v) or 10
    end,
})

SecSummon:Toggle({
    Title = "Auto Summon",
    Desc = "Continuously summons on selected banner while you have enough gems",
    Value = false,
    Flag = "AutoSummon",
    Callback = function(v)
        State.autoSummon = v
        if v then
            local d = getData()
            local bId = BannerIdMap[State.summonBanner] or "feat"
            local bannerArg = (bId ~= "std" and bId ~= "feat") and bId or nil
            local tierId = State.summonLuck or "normal"
            local okTr, tierObj = safeGameCall(Defs.Tier, tierId)
            if not okTr or not tierObj then
                okTr, tierObj = safeGameCall(BannerUI.Tier)
            end
            local amt = State.summonAmount or 10
            local bannerDef = bannerArg and Defs.BannerById and Defs.BannerById[bannerArg] or nil
            local okC, cost = safeGameCall(Defs.SummonCost, d, amt, nil, okTr and tierObj or nil, bannerDef)
            cost = okC and cost or (amt * 100)
            if (d.gems or 0) < cost and not (tierId == "normal" and not bannerArg and (d.rolls or 0) >= amt) then
                notify("Auto Summon", string.format("Need %d gems for %dx (%s) on %s (have %d).", cost, amt, tierId:upper(), tostring(State.summonBanner), d.gems or 0), 4)
            end
        end
    end,
})

SecSummon:Toggle({
    Title = "Auto Claim Free Daily Pull",
    Desc = "Claims your free 10x daily summon automatically when off cooldown",
    Value = false,
    Flag = "AutoFreePull",
    Callback = function(v)
        State.autoFreePull = v
        if v then
            local d = getData()
            local okF, freeLeft = safeGameCall(Defs.FreeLeft, d, getNow())
            if okF and (freeLeft or 0) > 0 then
                local hrs = math.floor(freeLeft / 3600)
                local mins = math.floor((freeLeft % 3600) / 60)
                notify("Free Daily Pull", string.format("Next free pull ready in %dh %02dm.", hrs, mins), 3.5)
            end
        end
    end,
})

local SecLife = TabTeam:Section({ Title = "Ramen & Tavern", Opened = false })

FoodInfoPara = SecLife:Paragraph({
    Title = "Food Buff Details & Stock",
    Desc = "Loading food guide...",
})

SecLife:Dropdown({
    Title = "Select Foods / Ramen (Multi)",
    Values = FoodChoices,
    Value = { FoodChoices[1] },
    Multi = true,
    AllowNone = true,
    MenuWidth = 320,
    Flag = "SelectedFoods",
    Callback = function(v)
        local ids = {}
        local seen = {}
        if type(v) == "table" then
            for _, item in ipairs(v) do
                local key = (type(item) == "table" and item.Title) or tostring(item)
                local id = FoodByChoice[key]
                if id and not seen[id] then
                    seen[id] = true
                    table.insert(ids, id)
                end
            end
        elseif type(v) == "string" then
            local id = FoodByChoice[v]
            if id then
                table.insert(ids, id)
            end
        end
        if #ids == 0 then
            ids = { "AUTO_BEST" }
        end
        State.selectedFoods = ids
        if formatFoodInfoDesc then
            pcall(function()
                FoodInfoPara:SetDesc(formatFoodInfoDesc())
            end)
        end
    end,
})

SecLife:Button({
    Title = "Cook Selected Foods Now",
    Desc = "Cooks available servings of your selected foods using ingredients",
    Callback = function()
        if cookSelectedFoodsOnce then
            local ok, msg = cookSelectedFoodsOnce()
            notify(ok and "Cooked Food" or "Cook Notice", tostring(msg), 3.5)
        end
    end,
})

SecLife:Toggle({
    Title = "Auto Cook Selected Foods",
    Desc = "Automatically cooks selected foods whenever ingredients are available",
    Value = false,
    Flag = "AutoCookRamen",
    Callback = function(v)
        State.autoCookRamen = v
    end,
})

SecLife:Button({
    Title = "Eat Selected Food Now",
    Desc = "Eats the best in-stock food from your selected list immediately",
    Callback = function()
        if eatSelectedFoodsOnce then
            local ok, msg = eatSelectedFoodsOnce(true)
            notify(ok and "Food Buff Applied" or "Eat Notice", tostring(msg), 3.5)
        end
    end,
})

SecLife:Toggle({
    Title = "Auto Eat Selected Foods",
    Desc = "Automatically eats in-stock selected foods to maintain your active buff",
    Value = false,
    Flag = "AutoEatRamen",
    Callback = function(v)
        State.autoEatRamen = v
    end,
})

SecLife:Toggle({
    Title = "Auto Tavern Quests (Collect & Send)",
    Desc = "Collects finished Tavern expeditions and dispatches idle fighters",
    Value = false,
    Flag = "AutoTavern",
    Callback = function(v)
        State.autoTavern = v
        if v then
            local d = getData()
            if type(d.guild) ~= "string" or d.guild == "" then
                notify("Tavern Requires Guild", "Join a guild first to dispatch Tavern quests.", 3.5)
            end
        end
    end,
})
end

-- =========================================================
-- TAB 4: INVENTORY & FORGE
-- =========================================================
do
local SecBags = TabForge:Section({ Title = "Containers & Eggs", Opened = true })

SecBags:Toggle({
    Title = "Auto Open Guild Loot Bags",
    Value = false,
    Flag = "AutoOpenGuildBag",
    Callback = function(v) State.autoOpenGuildBag = v end,
})

SecBags:Toggle({
    Title = "Auto Open World Boss Bags",
    Value = false,
    Flag = "AutoOpenWbBag",
    Callback = function(v) State.autoOpenWbBag = v end,
})

SecBags:Toggle({
    Title = "Auto Hatch Pet Eggs",
    Value = false,
    Flag = "AutoHatchPet",
    Callback = function(v) State.autoHatchPet = v end,
})

SecBags:Toggle({
    Title = "Auto Hatch Beast Eggs",
    Value = false,
    Flag = "AutoHatchBeast",
    Callback = function(v) State.autoHatchBeast = v end,
})

local SecPets = TabForge:Section({ Title = "Pets Management", Opened = true })

SecPets:Toggle({
    Title = "Auto Equip Best Pet",
    Desc = "Equips the highest-multiplier pet in your bag",
    Value = false,
    Flag = "AutoBestPet",
    Callback = function(v) State.autoBestPet = v end,
})

SecPets:Toggle({
    Title = "Auto Fuse Spare Pets",
    Desc = "Fuses non-shiny, non-S, 0-star duplicate pets into your best copy",
    Value = false,
    Flag = "AutoFusePets",
    Callback = function(v) State.autoFusePets = v end,
})

SecPets:Dropdown({
    Title = "Max Pet Rarity to Sell",
    Values = { "Rare (1)", "Epic (2)", "Legendary (3)" },
    Value = "Epic (2)",
    Flag = "SellPetMaxRarity",
    Callback = function(v)
        State.sellPetMaxRarity = tonumber(v:match("%d+")) or 2
    end,
})

SecPets:Toggle({
    Title = "Auto Sell Low-Rarity Pets",
    Desc = "Sells unlocked, non-shiny, unequipped pets at or below selected rarity",
    Value = false,
    Flag = "AutoSellPets",
    Callback = function(v) State.autoSellPets = v end,
})

local SecGear = TabForge:Section({ Title = "Gear & Crests", Opened = true })

SecGear:Dropdown({
    Title = "Max Gear Rarity to Salvage",
    Values = { "Common (1)", "Epic (3)", "Legendary (4)" },
    Value = "Epic (3)",
    Flag = "SalvageGearMaxRarity",
    Callback = function(v)
        State.salvageGearMaxRarity = tonumber(v:match("%d+")) or 3
    end,
})

SecGear:Toggle({
    Title = "Auto Salvage Gear",
    Desc = "Salvages unlocked, unequipped gear at or below selected rarity",
    Value = false,
    Flag = "AutoSalvageGear",
    Callback = function(v) State.autoSalvageGear = v end,
})

SecGear:Toggle({
    Title = "Auto Upgrade Equipped Gear",
    Desc = "Upgrades gear currently worn by your active team",
    Value = false,
    Flag = "AutoUpgradeGear",
    Callback = function(v) State.autoUpgradeGear = v end,
})

CrestStatusPara = SecGear:Paragraph({
    Title = "Active Team Crest & Role Status",
    Desc = "Loading team crests...",
})

SecGear:Dropdown({
    Title = "Crest Roll Mode",
    Values = {
        "Active Team (Role-Matched)",
        "Selected Fighter (Role-Matched)",
        "Selected Fighter (Any At Min Rarity)",
    },
    Value = "Active Team (Role-Matched)",
    MenuWidth = 260,
    Flag = "CrestRollMode",
    Callback = function(v)
        State.crestRollMode = v
        if formatCrestStatusDesc then
            pcall(function() CrestStatusPara:SetDesc(formatCrestStatusDesc()) end)
        end
    end,
})

local CrestFighterDropdown = SecGear:Dropdown({
    Title = "Crest Target Fighter (Single Mode)",
    Values = #FighterChoices > 0 and FighterChoices or { "None" },
    Value = #FighterChoices > 0 and FighterChoices[1] or "None",
    MenuWidth = 280,
    Flag = "CrestFighter",
    Callback = function(v)
        State.crestFighter = FighterByChoice[v] or ""
        if formatCrestStatusDesc then
            pcall(function() CrestStatusPara:SetDesc(formatCrestStatusDesc()) end)
        end
    end,
})

refreshCrestHeroDropdown = function(showToast)
    local d = getData()
    rebuildFighterChoices(d)
    local vals = #FighterChoices > 0 and FighterChoices or { "None" }
    local targetLbl = FighterChoiceById[State.crestFighter] or vals[1]
    restoreIdentity()
    pcall(function()
        CrestFighterDropdown:Refresh(vals)
        if CrestFighterDropdown.Select and targetLbl then
            CrestFighterDropdown:Select(targetLbl)
        end
    end)
    if formatCrestStatusDesc then
        pcall(function() CrestStatusPara:SetDesc(formatCrestStatusDesc()) end)
    end
    if showToast then
        local activeCount = #(d.team or {})
        local isId = (State.uiLanguage == "Indonesia (ID)")
        notify(
            isId and "Daftar Hero Diperbarui" or "Crest Heroes Refreshed",
            isId and string.format("Berhasil scan %d hero tim aktif & %d total hero dimiliki.", activeCount, #FighterChoices)
                or string.format("Scanned %d active team heroes & %d total owned heroes.", activeCount, #FighterChoices),
            3
        )
    end
end

SecGear:Button({
    Title = "Refresh Crest Hero List",
    Desc = "Rescans active team & newly owned heroes into the Crest dropdown above",
    Callback = function()
        refreshCrestHeroDropdown(true)
    end,
})

SecGear:Dropdown({
    Title = "Crest Target Min Rarity",
    Values = { "Epic (2)", "Legendary (3)", "Mythic (4)", "Secret (5)" },
    Value = "Mythic (4)",
    Flag = "CrestTargetRarity",
    Callback = function(v)
        State.crestTargetRarity = tonumber(v:match("%d+")) or 4
        if formatCrestStatusDesc then
            pcall(function() CrestStatusPara:SetDesc(formatCrestStatusDesc()) end)
        end
    end,
})

SecGear:Input({
    Title = "Min Crest Token Reserve",
    Desc = "Stops rolling when remaining Crest Tokens reach this number; resumes automatically above it",
    Placeholder = "e.g. 50 (0 = use all)",
    Value = "50",
    Flag = "CrestMinReserve",
    Callback = function(v)
        State.crestMinReserve = math.max(0, math.floor(tonumber(v) or 0))
        if formatCrestStatusDesc then
            pcall(function() CrestStatusPara:SetDesc(formatCrestStatusDesc()) end)
        end
    end,
})

SecGear:Toggle({
    Title = "Auto Roll Crest",
    Desc = "Rolls only active team (or selected fighter), matching role + min rarity, pausing at Token Reserve",
    Value = false,
    Flag = "AutoRollCrest",
    Callback = function(v)
        State.autoRollCrest = v
        if formatCrestStatusDesc then
            pcall(function() CrestStatusPara:SetDesc(formatCrestStatusDesc()) end)
        end
    end,
})

local SecBlacksmith = TabForge:Section({ Title = "Blacksmith AFK Suite", Opened = true })

SecBlacksmith:Dropdown({
    Title = "Server Auto-Keep Policy",
    Values = {
        "Keep All (No Filter)",
        "Keep A / S Only",
        "Keep S Only",
        "Legendary+ Only (Auto-Sell Common/Epic)",
        "Mythic S Only (Max AFK Filter)",
    },
    Value = "Keep All (No Filter)",
    MenuWidth = 260,
    Flag = "BlacksmithKeepPolicy",
    Callback = function(v)
        State.blacksmithKeepPolicy = v
    end,
})

SecBlacksmith:Button({
    Title = "Apply Server Auto-Keep Filter",
    Desc = "Pushes your chosen Auto-Keep tier filter to the game server",
    Callback = function()
        if applyServerAutoKeepOnce then
            local ok, msg = applyServerAutoKeepOnce()
            notify(ok and "Server Auto-Keep Synced" or "Auto-Keep Failed", tostring(msg), 3)
        end
    end,
})

SecBlacksmith:Toggle({
    Title = "Auto Sync Server Keep Filter",
    Desc = "Periodically keeps server-side gear auto-keep settings matched to your policy",
    Value = false,
    Flag = "AutoSyncKeepFilter",
    Callback = function(v)
        State.autoSyncKeepFilter = v
        if v and applyServerAutoKeepOnce then
            applyServerAutoKeepOnce()
        end
    end,
})

SecBlacksmith:Dropdown({
    Title = "Reforge Target Grade",
    Values = { "A", "S", "X" },
    Value = "S",
    Flag = "ReforgeTargetGrade",
    Callback = function(v)
        State.reforgeTargetGrade = v
    end,
})

SecBlacksmith:Toggle({
    Title = "Auto Reforge Team Gear",
    Desc = "Auto-reforges equipped team gear until target grade (and resolves pending rolls)",
    Value = false,
    Flag = "AutoReforgeGear",
    Callback = function(v)
        State.autoReforgeGear = v
    end,
})

SecBlacksmith:Dropdown({
    Title = "Craft Gear Target Mode",
    Values = {
        "Highest Map Best (Leg > Epic)",
        "Highest Map Legendary",
        "Highest Map Epic",
        "Cheapest Common (Quest 25 Crafts)",
    },
    Value = "Highest Map Best (Leg > Epic)",
    MenuWidth = 250,
    Flag = "CraftTargetMode",
    Callback = function(v)
        State.craftTargetMode = v
    end,
})

SecBlacksmith:Toggle({
    Title = "Auto Craft Gear From Fragments",
    Desc = "Crafts map gear automatically from accumulated map fragments while bag has room",
    Value = false,
    Flag = "AutoCraftGear",
    Callback = function(v)
        State.autoCraftGear = v
    end,
})
end

-- =========================================================
-- TAB 5: REWARDS & MISC
-- =========================================================
do
local SecRewards = TabMisc:Section({ Title = "Claims & Codes", Opened = true })

SecRewards:Toggle({
    Title = "Auto Claim All Quests & Milestones",
    Value = false,
    Flag = "AutoClaimAll",
    Callback = function(v) State.autoClaimAll = v end,
})

SecRewards:Toggle({
    Title = "Auto Claim Daily Gift",
    Value = false,
    Flag = "AutoClaimDaily",
    Callback = function(v) State.autoClaimDaily = v end,
})

SecRewards:Toggle({
    Title = "Auto Claim Offline Rewards",
    Value = false,
    Flag = "AutoClaimOffline",
    Callback = function(v) State.autoClaimOffline = v end,
})

SecRewards:Toggle({
    Title = "Auto Claim Group Gift",
    Value = false,
    Flag = "AutoClaimGroup",
    Callback = function(v) State.autoClaimGroup = v end,
})

local KnownActiveCodes = {
    "CONTRACTQUEEN",
    "50KCCU",
    "100KCCU",
    "150KCCU",
    "200KCCU",
    "310KCCU",
}

SecRewards:Button({
    Title = "Auto Claim All Active Codes",
    Desc = "Claims all built-in known game codes automatically (CONTRACTQUEEN, CCU milestones) without typing manually",
    Callback = function()
        local claimed, notes = {}, {}
        for _, codeStr in ipairs(KnownActiveCodes) do
            local res = invokeRemote("Code", codeStr)
            if type(res) == "table" and res.ok then
                table.insert(claimed, codeStr)
            elseif type(res) == "table" and res.msg then
                table.insert(notes, codeStr .. ": " .. tostring(res.msg))
            end
            task.wait(0.22)
        end
        local isId = (State.uiLanguage == "Indonesia (ID)")
        if #claimed > 0 then
            notify(
                isId and "Kode Berhasil Diklaim" or "Codes Redeemed",
                (isId and "Berhasil klaim: " or "Claimed: ") .. table.concat(claimed, ", "),
                4.5
            )
        else
            notify(
                isId and "Info Klaim Kode" or "Code Claim Info",
                #notes > 0 and table.concat(notes, " | ") or (isId and "Tidak ada kode baru yang bisa diklaim." or "No new codes claimed."),
                4.5
            )
        end
    end,
})

local SecTokenShop = TabMisc:Section({ Title = "Token Shop Auto Buyer", Opened = false })

SecTokenShop:Dropdown({
    Title = "Guild Token Shop Priority",
    Values = {
        "Best Rotation",
        "Elemental Keys Only",
        "500 Ore Only",
        "5 Large XP Scrolls Only",
        "25 Crest Tokens Only",
        "Pet Egg Only",
        "Guild Loot Bag Only",
        "Mythic Token Only",
    },
    Value = "Best Rotation",
    MenuWidth = 230,
    Flag = "GuildShopPriority",
    Callback = function(v)
        State.guildShopPriority = v
    end,
})

SecTokenShop:Toggle({
    Title = "Auto Buy Guild Token Shop",
    Desc = "Automatically purchases available Guild Token Shop items matching priority",
    Value = false,
    Flag = "AutoBuyGuildShop",
    Callback = function(v)
        State.autoBuyGuildShop = v
    end,
})

SecTokenShop:Dropdown({
    Title = "Arena Token Shop Priority",
    Values = {
        "Best Rotation",
        "1,000 Gems Only",
        "50 Crest Tokens Only",
        "5 Large XP Scrolls Only",
        "Pet Egg Only",
        "Mythic Token Only",
    },
    Value = "Best Rotation",
    MenuWidth = 230,
    Flag = "ArenaShopPriority",
    Callback = function(v)
        State.arenaShopPriority = v
    end,
})

SecTokenShop:Toggle({
    Title = "Auto Buy Arena Token Shop",
    Desc = "Automatically purchases available Arena Token Shop items matching priority",
    Value = false,
    Flag = "AutoBuyArenaShop",
    Callback = function(v)
        State.autoBuyArenaShop = v
    end,
})

local SecUtility = TabMisc:Section({ Title = "Anti-AFK & Client Optimization", Opened = true })

SecUtility:Toggle({
    Title = "Anti-AFK (No Kick / No Game Rejoin)",
    Desc = "Prevents Roblox idle kick and resets the game's built-in AFK timer",
    Value = false,
    Flag = "AntiAfk",
    Callback = function(v)
        State.antiAfk = v
        if Sched.syncAntiAfk then
            Sched.syncAntiAfk(v)
        end
    end,
})

SecUtility:Toggle({
    Title = "Low-FX Performance Mode",
    Desc = "Disables heavy VFX, flashes, damage numbers, cut-ins, and screen shake",
    Value = false,
    Flag = "LowFxMode",
    Callback = function(v)
        State.lowFxMode = v
        fireRemote("Setting", "opt", { "fx", v and 1 or 2 })
        fireRemote("Setting", "opt", { "shake", not v })
        fireRemote("Setting", "opt", { "nums", not v })
        fireRemote("Setting", "opt", { "flash", not v })
        fireRemote("Setting", "opt", { "cutin", not v })
    end,
})

SecUtility:Toggle({
    Title = "Hide Summon Animation",
    Value = false,
    Flag = "HideSummonAnim",
    Callback = function(v)
        State.hideSummonAnim = v
        fireRemote("Setting", "opt", { "hideSummon", v })
    end,
})

SecUtility:Toggle({
    Title = "Auto Skip Summon Reveal",
    Value = false,
    Flag = "AutoSkipSummon",
    Callback = function(v)
        State.autoSkipSummon = v
        fireRemote("Setting", "opt", { "skipSummon", v })
    end,
})

SecUtility:Dropdown({
    Title = "Anti-Stall Timeout",
    Values = { "30s", "45s", "60s", "90s" },
    Value = "45s",
    Flag = "AntiStallSeconds",
    Callback = function(v)
        State.antiStallSeconds = tonumber(tostring(v):match("%d+")) or 45
    end,
})

SecUtility:Toggle({
    Title = "Anti-Stall Watchdog (Auto Resync)",
    Desc = "Detects combat/wave freezes and triggers server Resync automatically",
    Value = false,
    Flag = "AntiStall",
    Callback = function(v)
        State.antiStall = v
        if v then
            SessionStats.lastProgressAt = os.clock()
        end
    end,
})

SecUtility:Button({
    Title = "Reset AFK Session Stats",
    Desc = "Resets Gems/hr, Waves/hr, battle count, and session timer",
    Callback = function()
        local d = getData()
        SessionStats.startedAt = os.clock()
        SessionStats.lastGems = tonumber(d.gems) or 0
        SessionStats.earnedGems = 0
        SessionStats.lastWave = tonumber(d.wave) or 1
        SessionStats.wavesCleared = 0
        SessionStats.battlesCleared = 0
        SessionStats.resyncs = 0
        SessionStats.lastProgressAt = os.clock()
        notify("Session Reset", "AFK telemetry counters have been reset.", 2.5)
    end,
})
end

-- =========================================================
-- TAB 6: EVENT (PIXELMAS)
-- =========================================================
do
PixelmasStatusPara = TabEvent:Paragraph({
    Title = "Pixelmas Event Telemetry",
    Desc = "Scanning Pixelmas status, Frost Shards, Quests & Bags...",
})

local SecPxRaid = TabEvent:Section({ Title = "Krampus Winter Raid", Opened = true })

SecPxRaid:Dropdown({
    Title = "Krampus Raid Difficulty",
    Values = RaidDiffNames,
    Value = RaidDiffNames[1],
    Flag = "KrampusDiff",
    Callback = function(v)
        State.krampusDiff = RaidDiffByName[v] or 1
    end,
})

SecPxRaid:Toggle({
    Title = "Auto Solo Krampus Raid",
    Desc = "Runs private solo Krampus raids for Frost Shards, Gems, Ore, and Glacier Leash",
    Value = false,
    Flag = "AutoSoloKrampus",
    Callback = function(v)
        State.autoSoloKrampus = v
        if v then
            ModeCooldownUntil["raid"] = nil
            LastSkipReason = "Ready"
        end
        fireRemote("Setting", "raidAuto", v)
    end,
})

SecPxRaid:Toggle({
    Title = "Auto Join Public Krampus Raid",
    Desc = "Joins open public Krampus Raid lobbies matching selected difficulty",
    Value = false,
    Flag = "AutoJoinKrampus",
    Callback = function(v)
        State.autoJoinKrampus = v
        if v then
            ModeCooldownUntil["raid"] = nil
            LastSkipReason = "Ready"
        end
    end,
})

local SecPxQuests = TabEvent:Section({ Title = "Pixelmas Daily Quests", Opened = true })

SecPxQuests:Button({
    Title = "Claim Ready Pixelmas Quests Now",
    Desc = "Claims all completed Pixelmas daily quests and the 5/5 Bonus Shards reward",
    Callback = function()
        if claimPixelmasQuestsOnce then
            local claimed, gained = claimPixelmasQuestsOnce(getData())
            notify("Pixelmas Quests", string.format("Claimed %d reward(s) (+%d Frost Shards).", claimed or 0, gained or 0), 3)
        end
    end,
})

SecPxQuests:Toggle({
    Title = "Auto Claim Pixelmas Quests & Bonus",
    Desc = "Automatically claims completed Pixelmas daily quests and the 5/5 Bonus reward",
    Value = false,
    Flag = "AutoClaimPixelmasQuests",
    Callback = function(v)
        State.autoClaimPixelmasQuests = v
    end,
})

local SecPxCrystal = TabEvent:Section({ Title = "Frost Crystals, Winter Eggs & Charm Capsules", Opened = true })

SecPxCrystal:Dropdown({
    Title = "Frost Crystal Pull Count",
    Values = { "Auto Max (10x > 3x > 1x)", "10x", "3x", "1x" },
    Value = "Auto Max (10x > 3x > 1x)",
    MenuWidth = 230,
    Flag = "PixelmasCrystalCount",
    Callback = function(v)
        State.pixelmasCrystalPullMode = v
    end,
})

SecPxCrystal:Input({
    Title = "Min Frost Shards Reserve",
    Desc = "Keeps this many Frost Shards untouched when opening Frost Crystals (for saving Shop Skins)",
    Placeholder = "e.g. 8000",
    Value = "0",
    Flag = "PixelmasMinShardReserve",
    Callback = function(v)
        State.pixelmasMinShardReserve = math.max(0, math.floor(tonumber(v) or 0))
    end,
})

SecPxCrystal:Button({
    Title = "Open Frost Crystals Now",
    Desc = "Spends Frost Shards above reserve to open Frost Crystals immediately",
    Callback = function()
        if openFrostCrystalsOnce then
            local ok, msg = openFrostCrystalsOnce(getData(), false)
            notify("Frost Crystal", tostring(msg or (ok and "Opened!" or "Not enough Shards")), 3.5)
        end
    end,
})

SecPxCrystal:Toggle({
    Title = "Auto Open Frost Crystals",
    Desc = "Continuously opens Frost Crystals while Frost Shards stay above reserve",
    Value = false,
    Flag = "AutoOpenFrostCrystals",
    Callback = function(v)
        State.autoOpenFrostCrystals = v
    end,
})

SecPxCrystal:Toggle({
    Title = "Auto Hatch Winter Eggs",
    Desc = "Automatically hatches Winter Eggs from Frost Crystals while Pet Bag has room",
    Value = false,
    Flag = "AutoHatchWinterEggs",
    Callback = function(v)
        State.autoHatchWinterEggs = v
    end,
})

SecPxCrystal:Toggle({
    Title = "Auto Open Christmas Charm Capsules",
    Desc = "Automatically opens Christmas Charm Capsules in your bag",
    Value = false,
    Flag = "AutoOpenChristmasCapsules",
    Callback = function(v)
        State.autoOpenChristmasCapsules = v
    end,
})

local SecPxShop = TabEvent:Section({ Title = "Pixelmas Frost Shard Shop", Opened = true })

SecPxShop:Dropdown({
    Title = "Pixelmas Shop Priority",
    Values = {
        "All Shop (Skins > Mythic > Daily)",
        "Skins Only (Yule King > Santa Saw Pup)",
        "Progression (Mythic > Capsule > Crest > Ore > Egg > Ticket)",
        "Daily Items Only (Crest > Ore > Egg > Ticket)",
        "Selected Item Only",
    },
    Value = "All Shop (Skins > Mythic > Daily)",
    MenuWidth = 270,
    Flag = "PixelmasShopMode",
    Callback = function(v)
        State.pixelmasShopMode = v
    end,
})

SecPxShop:Dropdown({
    Title = "Pixelmas Shop Target Item",
    Values = PixelmasShopChoices,
    Value = PixelmasShopChoices[1],
    MenuWidth = 270,
    Flag = "PixelmasShopTarget",
    Callback = function(v)
        State.pixelmasShopTarget = PixelmasShopByChoice[v] or State.pixelmasShopTarget
    end,
})

SecPxShop:Button({
    Title = "Buy Available Pixelmas Shop Now",
    Desc = "Purchases affordable Pixelmas Shop items up to stock limit according to priority",
    Callback = function()
        if buyPixelmasShopOnce then
            local boughtCount, spent = buyPixelmasShopOnce(getData())
            notify("Pixelmas Shop", string.format("Purchased %d item(s) (%d Shards spent).", boughtCount or 0, spent or 0), 3)
        end
    end,
})

SecPxShop:Toggle({
    Title = "Auto Buy Pixelmas Shop",
    Desc = "Automatically buys Pixelmas Shop items as Frost Shards become available",
    Value = false,
    Flag = "AutoBuyPixelmasShop",
    Callback = function(v)
        State.autoBuyPixelmasShop = v
    end,
})
end

-- =========================================================
-- TAB 7: CONFIG (Save & Load Config + Keybind Info)
-- =========================================================
do
local ConfigManager = Window.ConfigManager

local function refreshConfigList()
    if not ConfigManager then return { "default" } end
    local ok, list = pcall(function() return ConfigManager:AllConfigs() end)
    if ok and type(list) == "table" and #list > 0 then
        return list
    end
    return { "default" }
end

local SecLang = TabConfig:Section({ Title = "Language Settings", Opened = true })

SecLang:Dropdown({
    Title = "Language / Bahasa",
    Values = { "English (EN)", "Indonesia (ID)" },
    Value = "English (EN)",
    MenuWidth = 220,
    Flag = "UiLanguage",
    Callback = function(v)
        State.pendingLanguage = (v == "Indonesia (ID)") and "Indonesia (ID)" or "English (EN)"
    end,
})

SecLang:Button({
    Title = "Confirm Language",
    Desc = "Applies selected language across the entire interface",
    Callback = function()
        local chosen = State.pendingLanguage or "English (EN)"
        applyLanguage(chosen)
        if chosen == "Indonesia (ID)" then
            notify("Bahasa Diubah", "Seluruh menu UI sekarang menggunakan Bahasa Indonesia.", 3)
        else
            notify("Language Updated", "Interface switched to English.", 3)
        end
    end,
})

local SecCfg = TabConfig:Section({ Title = "Configuration Manager", Opened = true })

SecCfg:Input({
    Title = "Config Name",
    Placeholder = "default",
    Value = "default",
    Callback = function(v)
        if v and v ~= "" then
            State.configNameInput = v
        end
    end,
})

local ConfigDropdown = SecCfg:Dropdown({
    Title = "Saved Configs",
    Values = refreshConfigList(),
    Value = refreshConfigList()[1],
    Callback = function(v)
        State.selectedConfig = v
        State.configNameInput = v
    end,
})

SecCfg:Button({
    Title = "Save Config",
    Desc = "Saves all current settings and options to file",
    Callback = function()
        if not ConfigManager then
            notify("Config Error", "ConfigManager unavailable on this executor.", 3)
            return
        end
        local name = (State.configNameInput ~= "" and State.configNameInput) or "default"
        local cfg = ConfigManager:CreateConfig(name)
        if cfg and cfg.Save then
            local ok, err = pcall(function() cfg:Save() end)
            if ok then
                ConfigDropdown:Refresh(refreshConfigList())
                notify("Config Saved", "Saved configuration '" .. name .. "'.", 2.5)
            else
                notify("Save Failed", tostring(err), 3)
            end
        end
    end,
})

SecCfg:Button({
    Title = "Load Config",
    Desc = "Loads the selected configuration",
    Callback = function()
        if not ConfigManager then
            notify("Config Error", "ConfigManager unavailable on this executor.", 3)
            return
        end
        local name = State.selectedConfig or State.configNameInput or "default"
        local cfg = ConfigManager:CreateConfig(name)
        if cfg and cfg.Load then
            local ok, err = pcall(function() cfg:Load() end)
            if ok then
                task.defer(function()
                    applyLanguage(State.pendingLanguage or State.uiLanguage)
                end)
                notify("Config Loaded", "Loaded configuration '" .. name .. "'.", 2.5)
            else
                notify("Load Failed", tostring(err), 3)
            end
        end
    end,
})

SecCfg:Button({
    Title = "Refresh Config List",
    Callback = function()
        ConfigDropdown:Refresh(refreshConfigList())
        notify("Configs", "Config list refreshed.", 2)
    end,
})

SecCfg:Button({
    Title = "Delete Selected Config",
    Callback = function()
        local name = State.selectedConfig
        if name and ConfigManager and ConfigManager.DeleteConfig then
            pcall(function() ConfigManager:DeleteConfig(name) end)
            ConfigDropdown:Refresh(refreshConfigList())
            notify("Config Deleted", "Deleted '" .. tostring(name) .. "'.", 2.5)
        end
    end,
})

local SecInfo = TabConfig:Section({ Title = "Controls & Session", Opened = true })

SecInfo:Paragraph({
    Title = "UI Controls — By XLunaHUB",
    Desc = "Press LeftCTRL to Show/Hide the window, or use the floating XLunaHUB button.",
})

SecInfo:Button({
    Title = "ALL FEATURE OFF",
    Desc = "Turns OFF every active toggle and automation across all tabs immediately",
    Callback = function()
        if disableAllFeatures then
            disableAllFeatures()
        end
    end,
})

SecInfo:Button({
    Title = "Unload XLunaHUB",
    Desc = "Stops all automation loops and closes the interface",
    Callback = function()
        if getgenv().XLunaHUB_Cleanup then
            getgenv().XLunaHUB_Cleanup()
        end
    end,
})
end

-- =========================================================
-- BACKGROUND AUTOMATION ENGINE
-- =========================================================

disableAllFeatures = function()
    restoreIdentity()
    local turnedOff = 0
    for _, t in ipairs(TrackedToggles) do
        if type(t) == "table" and t.Set then
            local wasOn = (t.Value == true)
            if wasOn then
                turnedOff += 1
            end
            pcall(function()
                t:Set(false)
            end)
        end
    end
    for k, v in pairs(State) do
        if type(v) == "boolean" then
            State[k] = false
        end
    end
    fireRemote("Setting", "storyAuto", false)
    fireRemote("Setting", "raidAuto", false)
    BattleState.raidLobby = false
    ModeCooldownUntil["raid"] = nil
    LastSkipReason = (State.uiLanguage == "Indonesia (ID)") and "Semua fitur dimatikan" or "All features OFF"
    if refreshTelemetryNow then pcall(refreshTelemetryNow) end
    local isId = (State.uiLanguage == "Indonesia (ID)")
    notify(
        isId and "ALL FEATURE OFF" or "ALL FEATURE OFF",
        isId and string.format("Seluruh settingan aktif (%d toggle) berhasil diubah ke OFF seketika.", turnedOff)
            or string.format("Turned OFF %d active toggle(s) and all automation immediately.", turnedOff),
        3.5
    )
end

-- Anti-AFK Connections, Input Pulse & Client Rejoin Guard
do
    local origAfkDue = nil
    local hookedWithHookFn = false
    local disabledClientConns = {}

    local function pulseAntiAfk()
        local cam = workspace.CurrentCamera
        local cf = cam and cam.CFrame or CFrame.new()
        pcall(function()
            VirtualUser:CaptureController()
            VirtualUser:Button2Down(Vector2.new(0, 0), cf)
            task.wait(0.06)
            VirtualUser:Button2Up(Vector2.new(0, 0), cf)
            VirtualUser:ClickButton2(Vector2.new(0, 0), cf)
        end)
        pcall(function()
            -- Triggers UserInputService.InputBegan without interfering with game controls
            VirtualInputManager:SendKeyEvent(true, Enum.KeyCode.F15, false, game)
            task.wait(0.04)
            VirtualInputManager:SendKeyEvent(false, Enum.KeyCode.F15, false, game)
        end)
    end

    if type(Defs) == "table" and type(Defs.AfkDue) == "function" then
        origAfkDue = Defs.AfkDue
        if type(hookfunction) == "function" then
            local okH, prev = pcall(function()
                local ref
                ref = hookfunction(origAfkDue, function(...)
                    if State.antiAfk then
                        return false
                    end
                    return ref(...)
                end)
                return ref
            end)
            if okH and type(prev) == "function" then
                origAfkDue = prev
                hookedWithHookFn = true
            end
        end
        if not hookedWithHookFn then
            local rawAfkDue = origAfkDue
            Defs.AfkDue = function(...)
                if State.antiAfk then
                    return false
                end
                return rawAfkDue(...)
            end
        end
    end

    Sched.syncAntiAfk = function(enabled)
        if type(getconnections) == "function" then
            if enabled then
                for _, conn in ipairs(getconnections(LocalPlayer.Idled)) do
                    local fn = conn.Function
                    if fn and islclosure and islclosure(fn) then
                        local okS, src = pcall(debug.info, fn, "s")
                        if okS and type(src) == "string" and (src:find("PlayerScripts") or src:find("Client")) then
                            pcall(function()
                                if conn.Enabled ~= false then
                                    conn:Disable()
                                    table.insert(disabledClientConns, conn)
                                end
                            end)
                        end
                    end
                end
            else
                for _, conn in ipairs(disabledClientConns) do
                    pcall(function()
                        if conn and conn.Enable then
                            conn:Enable()
                        end
                    end)
                end
                table.clear(disabledClientConns)
            end
        end
        if enabled then
            task.spawn(pulseAntiAfk)
        end
    end

    Sched.cleanupAntiAfk = function()
        Sched.syncAntiAfk(false)
        if origAfkDue then
            if hookedWithHookFn and type(hookfunction) == "function" then
                pcall(hookfunction, Defs.AfkDue, origAfkDue)
            elseif type(Defs) == "table" then
                Defs.AfkDue = origAfkDue
            end
            origAfkDue = nil
        end
    end

    trackConnection(LocalPlayer.Idled:Connect(function()
        if State.antiAfk then
            pulseAntiAfk()
        end
    end))

    spawnLoop(45, function() return State.antiAfk end, function()
        pulseAntiAfk()
    end)

    if State.antiAfk then
        Sched.syncAntiAfk(true)
    end
end

-- Power & Combat Readiness Guards (Shared Single Source of Truth)
local function getTeamPower(d)
    d = d or getData()
    local okP, tp = safeGameCall(Meta.TeamPower, d)
    if okP and type(tp) == "number" then
        return math.floor(tp)
    end
    local sum = 0
    for _, fk in ipairs(d.team or {}) do
        local okSt, st = safeGameCall(Meta.FighterStats, d, fk)
        local okPw, pw = safeGameCall(Meta.Power, st)
        if okSt and okPw and type(pw) == "number" then
            sum += pw
        end
    end
    return math.floor(sum)
end

local function getRosterPower(d, roster)
    d = d or getData()
    local sum = 0
    for _, fk in ipairs(roster or {}) do
        if type(fk) == "string" and fk ~= "" then
            local okSt, st = safeGameCall(Meta.FighterStats, d, fk)
            local okPw, pw = safeGameCall(Meta.Power, st)
            if okSt and okPw and type(pw) == "number" then
                sum += pw
            end
        end
    end
    return math.floor(sum)
end

local function getPowerRatio()
    local mode = State.powerSafetyMode or "Balanced (75% Recommended)"
    if mode == "Strict (100% Recommended)" then
        return 1.0
    elseif mode == "Disabled (Ignore Power)" then
        return 0
    end
    return 0.75
end

local function isModeOnCooldown(modeKey)
    local untilAt = ModeCooldownUntil[modeKey]
    if untilAt and os.clock() < untilAt then
        return true, math.ceil(untilAt - os.clock())
    end
    return false, 0
end

local function getRushDef()
    if BossRush.Rushes and BossRush.Rushes[1] then
        return BossRush.Rushes[1]
    end
    if BossRush.ById then
        return BossRush.ById["bijuu"] or next(BossRush.ById)
    end
    return nil
end

local function checkBossRushPower(d, bossIdx)
    local onCd, rem = isModeOnCooldown("rush")
    if onCd then
        return false, string.format("BossRush cooldown %ds", rem)
    end
    local ratio = getPowerRatio()
    if ratio <= 0 then
        return true, "OK"
    end
    local rushDef = getRushDef()
    if not rushDef then
        return true, "OK"
    end
    local okRec, rec = safeGameCall(BossRush.RecPower, rushDef, bossIdx or 1)
    rec = (okRec and tonumber(rec)) or 0
    if rec <= 0 then
        return true, "OK"
    end
    local tp = getTeamPower(d)
    local req = math.floor(rec * ratio)
    if tp < req then
        return false, string.format("Rush#%d Power %d < %d (Rec %d)", bossIdx or 1, tp, req, rec)
    end
    return true, "OK"
end

local function checkElemRushPower(d, bossKey, customRoster)
    local onCd, rem = isModeOnCooldown("elem")
    if onCd then
        return false, string.format("ElemRush cooldown %ds", rem)
    end
    local ratio = getPowerRatio()
    if ratio <= 0 then
        return true, "OK"
    end
    local rec = tonumber(ElemRush.Rec) or 350000
    local roster = customRoster
    if not roster then
        local okT, rt = safeGameCall(ElemRush.TeamOf, d, bossKey)
        roster = (okT and type(rt) == "table") and rt or (d.team or {})
    end
    local rp = getRosterPower(d, roster)
    local req = math.floor(rec * ratio)
    if rp < req then
        return false, string.format("Elem Power %d < %d (Rec %d)", rp, req, rec)
    end
    return true, "OK"
end

local function checkRaidPower(d, bossKey, diffIdx)
    if bossKey ~= "krampus" and not (State.autoSoloKrampus or State.autoJoinKrampus or State.autoSoloRaid or State.autoJoinRaid) then
        local onCd, rem = isModeOnCooldown("raid")
        if onCd then
            return false, string.format("Raid cooldown %ds", rem)
        end
    end
    local ratio = getPowerRatio()
    if ratio <= 0 then
        return true, "OK"
    end
    local okRec, rec = safeGameCall(Raid.Rec, bossKey, diffIdx)
    rec = (okRec and tonumber(rec)) or 0
    if rec <= 0 then
        return true, "OK"
    end
    local tp = getTeamPower(d)
    local req = math.floor(rec * ratio)
    if tp < req then
        return false, string.format("Raid Power %d < %d (Rec %d)", tp, req, rec)
    end
    return true, "OK"
end

local function checkWorldBossReady(d, wb)
    if type(wb) ~= "table" or not wb.ok or not wb.up or wb.dead then
        return false, "World Boss inactive"
    end
    local onCd, rem = isModeOnCooldown("worldboss")
    if onCd then
        return false, string.format("WB cooldown %ds", rem)
    end
    local epKey = tostring(wb.e or math.floor(getNow() / (WorldBoss.Every or 21600)))
    local policy = State.worldBossRunPolicy or "Once Per Spawn (No Loop)"
    if policy == "Once Per Spawn (No Loop)" and LastWbEpochTried == epKey then
        return false, "WB already done this spawn"
    end
    if getPowerRatio() > 0 then
        local minWb = tonumber(State.minWorldBossPower) or 100000
        local tp = getTeamPower(d)
        if tp < minWb then
            return false, string.format("WB Power %d < Min %d", tp, minWb)
        end
    end
    return true, epKey
end

refreshTelemetryNow = function()
    local d = getData()
    local aliveFoes = 0
    for _, v in pairs(Field.views or {}) do
        if v.side == "foe" and v.alive then
            aliveFoes += 1
        end
    end

    local curGems = tonumber(d.gems) or 0
    if SessionStats.lastGems == nil then
        SessionStats.lastGems = curGems
    elseif curGems > SessionStats.lastGems then
        SessionStats.earnedGems += (curGems - SessionStats.lastGems)
    end
    SessionStats.lastGems = curGems

    local curWave = tonumber(d.wave) or 1
    if SessionStats.lastWave == nil then
        SessionStats.lastWave = curWave
    elseif curWave ~= SessionStats.lastWave then
        SessionStats.lastProgressAt = os.clock()
        if curWave > SessionStats.lastWave then
            SessionStats.wavesCleared += (curWave - SessionStats.lastWave)
        end
        SessionStats.lastWave = curWave
    end

    if aliveFoes ~= SessionStats.lastAliveFoes then
        SessionStats.lastAliveFoes = aliveFoes
        SessionStats.lastProgressAt = os.clock()
    end

    if not Window.Closed then
        local elapsed = math.max(1, os.clock() - SessionStats.startedAt)
        local hrs = elapsed / 3600
        local gemsPerHr = math.floor((SessionStats.earnedGems / hrs) + 0.5)
        local wavesPerHr = math.floor((SessionStats.wavesCleared / hrs) + 0.5)
        local hh = math.floor(elapsed / 3600)
        local mm = math.floor((elapsed % 3600) / 60)
        local ss = math.floor(elapsed % 60)
        local idleSec = math.max(0, math.floor(os.clock() - SessionStats.lastProgressAt))
        local gTok = (type(d.gr) == "table" and tonumber(d.gr.tok)) or 0
        local aTok = tonumber(d.arenaTokens) or 0
        local teamPw = getTeamPower(d)

        local msg
        if State.uiLanguage == "Indonesia (ID)" then
            msg = string.format(
                "Mode: %s | Power Tim: %d | Wave: %d (Rekor: %d) | Musuh: %d\n" ..
                "Gems: %d (+%d/jam) | Wave/jam: %d | Clear: %d | Diam: %ds | Resync: %d\n" ..
                "Sesi: %02d:%02d:%02d | Ore: %d | Crest: %d | Tok G/A: %d/%d | %s",
                string.upper(BattleState.mode),
                teamPw,
                curWave,
                tonumber(d.best) or 0,
                aliveFoes,
                curGems,
                gemsPerHr,
                wavesPerHr,
                SessionStats.battlesCleared,
                idleSec,
                SessionStats.resyncs,
                hh, mm, ss,
                tonumber(d.ore) or 0,
                tonumber(d.crestTokens) or 0,
                gTok, aTok,
                LastSkipReason
            )
        else
            msg = string.format(
                "Mode: %s | Team Power: %d | Wave: %d (Best: %d) | Foes: %d\n" ..
                "Gems: %d (+%d/hr) | Waves/hr: %d | Clears: %d | Idle: %ds | Resync: %d\n" ..
                "Session: %02d:%02d:%02d | Ore: %d | Crest: %d | G/A Tok: %d/%d | %s",
                string.upper(BattleState.mode),
                teamPw,
                curWave,
                tonumber(d.best) or 0,
                aliveFoes,
                curGems,
                gemsPerHr,
                wavesPerHr,
                SessionStats.battlesCleared,
                idleSec,
                SessionStats.resyncs,
                hh, mm, ss,
                tonumber(d.ore) or 0,
                tonumber(d.crestTokens) or 0,
                gTok, aTok,
                LastSkipReason
            )
        end
        restoreIdentity()
        pcall(function()
            StatusPara:SetDesc(msg)
        end)
        if formatFoodInfoDesc then
            pcall(function()
                FoodInfoPara:SetDesc(formatFoodInfoDesc())
            end)
        end
        local curTeamSig = table.concat(d.team or {}, ",")
        local curOwnedCount = 0
        for _ in pairs(d.owned or {}) do curOwnedCount += 1 end
        if curTeamSig ~= lastTeamSigForCrest or curOwnedCount ~= lastOwnedSigForCrest then
            refreshCrestHeroDropdown(false)
        end
        if formatCrestStatusDesc then
            pcall(function()
                CrestStatusPara:SetDesc(formatCrestStatusDesc())
            end)
        end
        if formatBossesStatusDesc and BossesStatusPara then
            pcall(function()
                BossesStatusPara:SetDesc(formatBossesStatusDesc())
            end)
        end
        if formatPixelmasStatusDesc and PixelmasStatusPara then
            pcall(function()
                PixelmasStatusPara:SetDesc(formatPixelmasStatusDesc())
            end)
        end
    end
end

-- Telemetry Updater
spawnLoop(1.0, function() return Running end, refreshTelemetryNow)

-- Combat Helpers (Ultimates, Gear Abilities, Target Focus, Revive)
local specialCd = {}
local gearCd = {}

spawnLoop(0.2, function()
    return State.autoSpecials or State.autoGearAbility or State.autoTarget
end, function()
    local nowClock = os.clock()
    local foes = {}

    for _, v in pairs(Field.views or {}) do
        if v.alive then
            if v.side == "team" then
                if State.autoSpecials and (v.energy or 0) >= 100 then
                    if nowClock - (specialCd[v.id] or 0) >= 0.45 then
                        specialCd[v.id] = nowClock
                        fireRemote("Special", v.id)
                    end
                end
                if State.autoGearAbility and type(v.gr) == "table" then
                    for itemId, isReady in pairs(v.gr) do
                        if isReady == true then
                            local key = tostring(v.id) .. "_" .. tostring(itemId)
                            if nowClock - (gearCd[key] or 0) >= 0.6 then
                                gearCd[key] = nowClock
                                fireRemote("GearAbility", v.id, itemId)
                            end
                        end
                    end
                end
            elseif v.side == "foe" then
                table.insert(foes, v)
            end
        end
    end

    if State.autoTarget and #foes > 0 then
        local prio = State.targetPriority
        table.sort(foes, function(a, b)
            if prio == "Boss First" then
                if (a.boss == true) ~= (b.boss == true) then return a.boss == true end
                if (a.elite == true) ~= (b.elite == true) then return a.elite == true end
                return (a.hp or 0) < (b.hp or 0)
            elseif prio == "Lowest HP" then
                return (a.hp or 0) < (b.hp or 0)
            elseif prio == "Highest HP" then
                return (a.hp or 0) > (b.hp or 0)
            else -- Healer/Support First
                local da = Defs.Enemies and Defs.Enemies[a.key]
                local db = Defs.Enemies and Defs.Enemies[b.key]
                local ca = (da and (da.class == "healer" or da.class == "support")) and 1 or 0
                local cb = (db and (db.class == "healer" or db.class == "support")) and 1 or 0
                if ca ~= cb then return ca > cb end
                return (a.hp or 0) < (b.hp or 0)
            end
        end)
        local best = foes[1]
        if best and Field.focus ~= best.id then
            fireRemote("Target", best.id)
        end
    end
end)

spawnLoop(0.8, function() return State.autoReviveToken or State.autoRetryDefeat end, function()
    if not BattleState.reviveOffer then return end
    local d = getData()
    if State.autoReviveToken and (d.reviveTokens or 0) > 0 then
        local res = invokeRemote("Revive", "token")
        if type(res) == "table" and res.ok then
            BattleState.reviveOffer = nil
            return
        end
    end
    if State.autoRetryDefeat then
        local res = invokeRemote("Revive", "again")
        if type(res) == "table" and res.ok then
            BattleState.reviveOffer = nil
        end
    end
end)

-- Story Resolver & Standalone Story/Waves Loop
Sched.resolveStoryTarget = function(d, advance, forceHighest)
    d = d or getData()
    local perCh = Story.PerChapter or 5
    local maxStage = Story.Count or 65
    if forceHighest then
        if advance and BattleState.storyLastStage and BattleState.storyLastDiff and Story.AfterWin then
            local okA, nStage, nDiff = safeGameCall(Story.AfterWin, d, BattleState.storyLastStage, BattleState.storyLastDiff)
            if okA and tonumber(nStage) and tonumber(nDiff) then
                return math.floor(nStage), math.floor(nDiff)
            end
        end
        if Story.Continue then
            local okC, cDiff, cStage = safeGameCall(Story.Continue, d)
            if okC and tonumber(cStage) and tonumber(cDiff) then
                return math.floor(cStage), math.floor(cDiff)
            end
        end
    end

    local diff = math.max(1, tonumber(State.storyDiff) or 1)
    if Story.DiffUnlocked then
        local okDU, diffOk = safeGameCall(Story.DiffUnlocked, d, diff)
        if okDU and not diffOk then
            for di = diff - 1, 1, -1 do
                local okD2, ok2 = safeGameCall(Story.DiffUnlocked, d, di)
                if okD2 and ok2 then
                    diff = di
                    LastSkipReason = string.format("Story diff locked -> %s", tostring(StoryDiffNames[di] or di))
                    break
                end
            end
        end
    end

    local stageN = math.clamp(math.max(1, (State.storyChapter - 1) * perCh + State.storyStage), 1, maxStage)
    local okP, prog = safeGameCall(Story.Prog, d, diff)
    if not okP or type(prog) ~= "table" then
        prog = nil
    end

    if advance and (State.storyMode or "Next Stage") == "Next Stage" then
        local nextS = stageN + 1
        if nextS <= maxStage and Story.Stage and Story.Stage(nextS) then
            local okN, nextOk = safeGameCall(Story.Unlocked, prog, nextS)
            if (not okN) or nextOk then
                stageN = nextS
            end
        end
    end

    if prog and Story.Unlocked then
        local okSU, stageOk = safeGameCall(Story.Unlocked, prog, stageN)
        if okSU and not stageOk then
            local fallbackS = 1
            for s = stageN - 1, 1, -1 do
                local okS2, sOk2 = safeGameCall(Story.Unlocked, prog, s)
                if okS2 and sOk2 then
                    fallbackS = s
                    break
                end
            end
            stageN = fallbackS
            LastSkipReason = string.format("Stage locked -> %d-%d", math.floor((stageN - 1) / perCh) + 1, ((stageN - 1) % perCh) + 1)
        end
    end

    return stageN, diff
end

Sched.needsSelectedStorySwitch = function(forceHighest)
    if forceHighest then return false end
    if BattleState.mode ~= "story" then return false end
    if Sched.storyDirty then return true end
    local perCh = Story.PerChapter or 5
    local wantedStage = math.clamp(math.max(1, (State.storyChapter - 1) * perCh + State.storyStage), 1, Story.Count or 65)
    local wantedDiff = math.max(1, tonumber(State.storyDiff) or 1)
    if BattleState.storyLastStage and BattleState.storyLastStage ~= wantedStage then
        return true
    end
    if BattleState.storyLastDiff and BattleState.storyLastDiff ~= wantedDiff then
        return true
    end
    return false
end

Sched.enterStoryStep = function(d, advance, forceHighest)
    d = d or getData()
    local perCh = Story.PerChapter or 5
    local stageN, diff = Sched.resolveStoryTarget(d, advance, forceHighest)
    if not forceHighest then
        State.storyChapter = math.floor((stageN - 1) / perCh) + 1
        State.storyStage = ((stageN - 1) % perCh) + 1
        State.storyDiff = diff
    end
    local res = invokeRemote("Story", "start", stageN, diff)
    if type(res) == "table" and res.ok then
        BattleState.storyEnded = false
        BattleState.mode = "story"
        BattleState.storyLastStage = stageN
        BattleState.storyLastDiff = diff
        Sched.storyDirty = false
        LastSkipReason = string.format("Story %d-%d (%s)", math.floor((stageN - 1) / perCh) + 1, ((stageN - 1) % perCh) + 1, tostring(StoryDiffNames[diff] or diff))
        return true
    end
    local msg = tostring(type(res) == "table" and res.msg or "")
    local mLow = msg:lower()
    if BattleState.mode == "story" or mLow:find("finish") or mLow:find("fight") or mLow:find("wait") then
        invokeRemote("Story", "leave")
        task.wait(0.45)
        res = invokeRemote("Story", "start", stageN, diff)
        if type(res) == "table" and res.ok then
            BattleState.storyEnded = false
            BattleState.mode = "story"
            BattleState.storyLastStage = stageN
            BattleState.storyLastDiff = diff
            Sched.storyDirty = false
            LastSkipReason = string.format("Story %d-%d (%s)", math.floor((stageN - 1) / perCh) + 1, ((stageN - 1) % perCh) + 1, tostring(StoryDiffNames[diff] or diff))
            return true
        end
        msg = tostring(type(res) == "table" and res.msg or msg)
    end
    if forceHighest and Story.Continue then
        local okC, cDiff, cStage = safeGameCall(Story.Continue, d)
        if okC and tonumber(cStage) and tonumber(cDiff) and (cStage ~= stageN or cDiff ~= diff) then
            local res2 = invokeRemote("Story", "start", cStage, cDiff)
            if type(res2) == "table" and res2.ok then
                BattleState.storyEnded = false
                BattleState.mode = "story"
                BattleState.storyLastStage = cStage
                BattleState.storyLastDiff = cDiff
                Sched.storyDirty = false
                LastSkipReason = string.format("Story %d-%d (%s)", math.floor((cStage - 1) / perCh) + 1, ((cStage - 1) % perCh) + 1, tostring(StoryDiffNames[cDiff] or cDiff))
                return true
            end
        end
    end
    if msg ~= "" then
        LastSkipReason = "Story: " .. msg
    end
    return false
end

spawnLoop(1.2, function() return (not State.autoAfkScheduler) and (State.autoStory or State.autoReturnWaves) end, function()
    if State.autoStory then
        syncBattleModeFromGame()
        if BattleState.mode ~= "story" or BattleState.storyEnded or Sched.needsSelectedStorySwitch(false) then
            local advance = BattleState.storyEnded and BattleState.storyWin and (State.storyMode == "Next Stage")
            Sched.enterStoryStep(getData(), advance, false)
            task.wait(0.8)
        end
    elseif State.autoReturnWaves then
        if BattleState.storyEnded then
            invokeRemote("Story", "leave")
        elseif BattleState.raidEnded then
            invokeRemote("Raid", "leave")
        elseif BattleState.rushEnded then
            invokeRemote("Rush", "leave")
        elseif BattleState.elemEnded then
            invokeRemote("Elem", "leave")
        elseif BattleState.dungeonEnded then
            invokeRemote("Dungeon", "leave")
        end
    end
end)

-- Raid, Rush, Elem, Dungeon, WorldBoss, Secret, Guild, Arena Shared Runners
local lastWbCheckAt = 0
local lastWbView = nil
local lastGuildCache = nil
local elemBossCooldownUntil = {}

local function fetchWorldBossView(maxAgeSec)
    local now = os.clock()
    if lastWbView and (now - lastWbCheckAt) < (maxAgeSec or 5) then
        return lastWbView
    end
    lastWbCheckAt = now
    local res = invokeRemote("WorldBoss", "view")
    if type(res) == "table" then
        lastWbView = res
    end
    return res
end

local function prepareWavesEntry()
    syncBattleModeFromGame()
    if BattleState.storyEnded then
        invokeRemote("Story", "leave")
        BattleState.storyEnded = false
        task.wait(0.35)
    elseif BattleState.raidEnded then
        invokeRemote("Raid", "leave")
        BattleState.raidEnded = false
        BattleState.raidLobby = false
        task.wait(0.35)
    elseif BattleState.rushEnded then
        invokeRemote("Rush", "leave")
        BattleState.rushEnded = false
        task.wait(0.35)
    elseif BattleState.elemEnded then
        invokeRemote("Elem", "leave")
        BattleState.elemEnded = false
        task.wait(0.35)
    elseif BattleState.dungeonEnded then
        invokeRemote("Dungeon", "leave")
        BattleState.dungeonEnded = false
        task.wait(0.35)
    elseif BattleState.gbossEnded then
        invokeRemote("Guild", "bossquit")
        BattleState.gbossEnded = false
        task.wait(0.35)
    elseif BattleState.arenaEnded then
        invokeRemote((ArenaSeason and ArenaSeason.IsOn()) and "ArenaSeason" or "Arena", "leave")
        BattleState.arenaEnded = false
        task.wait(0.35)
    end
    syncBattleModeFromGame()
    if BattleState.mode == "story" then
        invokeRemote("Story", "leave")
        BattleState.storyEnded = false
        BattleState.mode = "waves"
        task.wait(0.4)
        syncBattleModeFromGame()
    end
    return BattleState.mode == "waves"
end

local function runSoloRaidStep(d, bossOverride, diffOverride)
    d = d or getData()
    local bossKey = bossOverride or State.raidBoss
    local diffIdx = diffOverride or State.raidDiff
    if bossKey == "krampus" then
        if Pixelmas and Pixelmas.Active and not Pixelmas.Active(getNow()) then
            LastSkipReason = "Pixelmas ended or paused"
            return false
        end
        if Raid.KrampusEnabled and Raid.KrampusEnabled.Get and Raid.KrampusEnabled:Get() == false then
            LastSkipReason = "Krampus Raid paused"
            return false
        end
    end
    syncBattleModeFromGame()
    if BattleState.raidEnded then
        if bossKey == "krampus" and BattleState.raidReplayId and not BattleState.raidAutoIn then
            local rp = invokeRemote("Raid", "replayWinter", BattleState.raidReplayId)
            if type(rp) == "table" and rp.ok then
                BattleState.raidEnded = false
                BattleState.raidLobby = false
                BattleState.raidReplayId = nil
                LastSkipReason = "Krampus replayed"
                return true
            end
        end
        if BattleState.raidAutoIn and (os.clock() - (BattleState.lastEndAt or 0)) < ((Raid.AutoDelay or 5) + 3) then
            LastSkipReason = "Krampus auto-restarting..."
            return true
        end
        invokeRemote("Raid", "leave")
        BattleState.raidEnded = false
        BattleState.raidLobby = false
        BattleState.raidReplayId = nil
        BattleState.raidAutoIn = nil
        task.wait(0.45)
    end
    if BattleState.mode == "raid" and not BattleState.raidLobby then
        return false
    end
    local canRaid, whyRaid = checkRaidPower(d, bossKey, diffIdx)
    if not canRaid then
        LastSkipReason = whyRaid
        notifyOnce("raid_pw_" .. tostring(bossKey), "Solo Raid Blocked", whyRaid, 25)
        return false
    end
    if not BattleState.raidLobby then
        if not prepareWavesEntry() then
            return false
        end
        local cmd = (bossKey == "krampus") and "soloWinter" or "create"
        local c = invokeRemote("Raid", cmd, diffIdx, bossKey)
        if type(c) == "table" and c.ok then
            BattleState.raidLobby = true
            task.wait(0.25)
        else
            local msg = tostring(type(c) == "table" and c.msg or "Cannot create Raid")
            LastSkipReason = "Raid: " .. msg
            notifyOnce("raid_err", "Solo Raid", LastSkipReason, 20)
            return false
        end
    end
    if BattleState.raidLobby or BattleState.mode == "raid" then
        local sr = invokeRemote("Raid", "start")
        if type(sr) == "table" and sr.ok then
            BattleState.raidLobby = false
            LastSkipReason = (bossKey == "krampus") and "Krampus Raid started" or "Raid started"
            return true
        end
        local msg = tostring(type(sr) == "table" and sr.msg or "Waiting to start")
        LastSkipReason = "Raid lobby: " .. msg
        local low = msg:lower()
        if not (low:find("in %d") or low:find("wait") or low:find("soon")) then
            BattleState.raidLobby = false
        end
        return true
    end
    return false
end

local function runJoinRaidStep(d, bossOverride, diffOverride)
    d = d or getData()
    local bossKey = bossOverride or State.raidBoss
    local diffIdx = diffOverride or State.raidDiff
    syncBattleModeFromGame()
    if BattleState.raidEnded then
        invokeRemote("Raid", "leave")
        BattleState.raidEnded = false
        BattleState.raidLobby = false
        task.wait(0.45)
    end
    if BattleState.mode == "raid" then
        return false
    end
    local canRaid, whyRaid = checkRaidPower(d, bossKey, diffIdx)
    if not canRaid then
        LastSkipReason = whyRaid
        return false
    end
    if not prepareWavesEntry() then
        return false
    end
    local listRes = invokeRemote("Raid", "list")
    if type(listRes) == "table" and type(listRes.parties) == "table" then
        for _, p in ipairs(listRes.parties) do
            if (not bossKey or p.boss == bossKey) and (not diffIdx or p.diff == diffIdx) then
                local jr = invokeRemote("Raid", "join", p.id)
                if type(jr) == "table" and jr.ok then
                    LastSkipReason = "Joined Raid lobby"
                    return true
                end
            end
        end
        LastSkipReason = "Join Raid: No matching public lobby"
    end
    return false
end

local function runBossRushStep(d)
    d = d or getData()
    syncBattleModeFromGame()
    if BattleState.rushChoice then
        local nextIdx = BattleState.rushBossIndex + 1
        local canNext, whyNext = checkBossRushPower(d, nextIdx)
        if BattleState.rushBossIndex >= State.bossRushStopAt or not canNext then
            if not canNext then LastSkipReason = whyNext end
            invokeRemote("Rush", "quit")
        else
            invokeRemote("Rush", "continue")
        end
        BattleState.rushChoice = false
        return true
    end
    if BattleState.rushEnded then
        invokeRemote("Rush", "leave")
        BattleState.rushEnded = false
        task.wait(0.45)
    end
    if BattleState.mode == "rush" then
        return false
    end
    local okRest, left = safeGameCall(BossRush.RestLeft, d.rushClearAt, getNow())
    if okRest and (tonumber(left) or 0) > 0 then
        LastSkipReason = string.format("BossRush rest %dm %ds", math.floor(left / 60), math.floor(left % 60))
        return false
    end
    local canRush, whyRush = checkBossRushPower(d, 1)
    if not canRush then
        LastSkipReason = whyRush
        notifyOnce("rush_pw", "Boss Rush Blocked", whyRush .. " (Adjust Power Safety Check in Combat tab)", 25)
        return false
    end
    if not prepareWavesEntry() then
        return false
    end
    local rr = invokeRemote("Rush", "start", "bijuu")
    if type(rr) == "table" and rr.ok then
        LastSkipReason = "Boss Rush started"
        return true
    end
    local msg = tostring(type(rr) == "table" and rr.msg or "Cannot start Boss Rush")
    LastSkipReason = "BossRush: " .. msg
    ModeCooldownUntil["rush"] = os.clock() + 8
    notifyOnce("rush_err", "Boss Rush", LastSkipReason, 20)
    return false
end

local function runElemRushBossStep(d, bossKey, checkDailyWins)
    d = d or getData()
    bossKey = bossKey or State.elemBoss
    syncBattleModeFromGame()
    if BattleState.elemEnded then
        invokeRemote("Elem", "leave")
        BattleState.elemEnded = false
        task.wait(0.45)
    end
    if BattleState.mode == "elem" then
        return false
    end
    local nowClock = os.clock()
    if (elemBossCooldownUntil[bossKey] or 0) > nowClock then
        return false
    end
    if checkDailyWins then
        local okW, left = safeGameCall(ElemRush.WinsLeft, d, bossKey, getNow() / 86400)
        if not okW or (tonumber(left) or 0) <= 0 then
            return false
        end
    end
    local okT0, curTeam0 = safeGameCall(ElemRush.TeamOf, d, bossKey)
    local okOk0, curValid0 = safeGameCall(ElemRush.TeamOk, d, bossKey, Elements, curTeam0)
    if State.autoPrepareElemTeam or checkDailyWins or not (okOk0 and curValid0) then
        if buildElemRushTeamOnce then
            local okB, bMsg = pcall(buildElemRushTeamOnce, bossKey, State.elemTeamSlot)
            d = getData()
        end
    end
    local okT, teamForBoss = safeGameCall(ElemRush.TeamOf, d, bossKey)
    local okOk, teamValid = safeGameCall(ElemRush.TeamOk, d, bossKey, Elements, teamForBoss)
    if not (okOk and teamValid) then
        LastSkipReason = "ElemRush: No valid elemental team for " .. tostring(bossKey)
        elemBossCooldownUntil[bossKey] = nowClock + 25
        notifyOnce("elem_team", "Elemental Rush", LastSkipReason, 25)
        return false
    end
    local canEr, whyEr = checkElemRushPower(d, bossKey, teamForBoss)
    if not canEr then
        LastSkipReason = whyEr
        elemBossCooldownUntil[bossKey] = nowClock + 20
        notifyOnce("elem_pw", "Elemental Rush Blocked", whyEr .. " (Set Power Safety Check = Disabled in Combat tab to force entry)", 25)
        return false
    end
    if not prepareWavesEntry() then
        return false
    end
    local er = invokeRemote("Elem", "start", bossKey)
    if type(er) == "table" and er.ok then
        LastSkipReason = "Elemental Rush: " .. tostring(bossKey)
        return true
    end
    local msg = tostring(type(er) == "table" and er.msg or "Cannot start Elemental Rush")
    LastSkipReason = "ElemRush: " .. msg
    elemBossCooldownUntil[bossKey] = nowClock + 15
    notifyOnce("elem_err", "Elemental Rush", LastSkipReason, 20)
    return false
end

local function runDungeonSoloStep(d)
    d = d or getData()
    syncBattleModeFromGame()
    if BattleState.dungeonEnded then
        invokeRemote("Dungeon", "leave")
        BattleState.dungeonEnded = false
        task.wait(0.4)
    end
    if BattleState.mode == "dungeon" then
        return false
    end
    local onCd, rem = isModeOnCooldown("dungeon")
    if onCd then
        LastSkipReason = string.format("Dungeon cooldown %ds", rem)
        return false
    end
    if not prepareWavesEntry() then
        return false
    end
    local res = invokeRemote("Dungeon", "solo", nil)
    if type(res) == "table" and res.ok then
        if res.party then
            invokeRemote("Dungeon", "begin", nil)
        end
        LastSkipReason = "Dungeon entered"
        return true
    end
    local msg = tostring(type(res) == "table" and res.msg or "Dungeon unavailable")
    LastSkipReason = "Dungeon: " .. msg
    ModeCooldownUntil["dungeon"] = os.clock() + (msg:lower():find("coming soon") and 45 or 10)
    notifyOnce("dg_err", "Solo Dungeon", LastSkipReason, 30)
    return false
end

local function runWorldBossStep(d)
    d = d or getData()
    syncBattleModeFromGame()
    if BattleState.mode ~= "waves" and BattleState.mode ~= "story" then
        return false
    end
    local wb = fetchWorldBossView(5.0)
    local ready, info = checkWorldBossReady(d, wb)
    if not ready then
        LastSkipReason = info
        return false
    end
    if not prepareWavesEntry() then
        return false
    end
    local res = invokeRemote("WorldBoss", "fight")
    if type(res) == "table" and res.ok then
        LastWbEpochTried = info
        if State.worldBossRunPolicy == "Cooldown Re-Entry (3m)" then
            ModeCooldownUntil["worldboss"] = os.clock() + 180
        end
        LastSkipReason = "Entered World Boss"
        return true
    end
    local msg = tostring(type(res) == "table" and res.msg or "Cannot enter World Boss")
    LastSkipReason = "WB: " .. msg
    ModeCooldownUntil["worldboss"] = os.clock() + 15
    return false
end

local function runGuildStep(d, allowStartBoss)
    d = d or getData()
    if type(d.guild) ~= "string" or d.guild == "" then
        return false
    end
    if BattleState.gbossEnded then
        invokeRemote("Guild", "bossquit")
        BattleState.gbossEnded = false
        task.wait(0.35)
    end
    local view = invokeRemote("Guild", "view")
    if type(view) ~= "table" or not view.ok then
        return false
    end
    lastGuildCache = view
    if view.checked == false then
        invokeRemote("Guild", "checkin")
    end
    local g = view.guild
    if type(g) ~= "table" then
        return false
    end
    if type(g.chest) == "table" and g.chest.claim == true then
        invokeRemote("Guild", "claim")
    end
    local qList = (type(g.quests) == "table" and type(g.quests.list) == "table") and g.quests.list or {}
    for _, q in ipairs(qList) do
        if (tonumber(q.have) or 0) >= (tonumber(q.goal) or 1) and not q.got then
            invokeRemote("Guild", "quest", q.id)
        end
    end
    for _, m in ipairs(g.milestones or {}) do
        if (tonumber(m.have) or 0) >= (tonumber(m.goal) or 1) and not m.got then
            invokeRemote("Guild", "milestone", m.id)
        end
    end
    local boss = g.boss
    if type(boss) == "table" then
        if boss.claim == true then
            invokeRemote("Guild", "bossclaim")
        end
        if allowStartBoss and (tonumber(boss.tries) or 0) > 0 and not boss.dead and not isModeOnCooldown("gboss") then
            syncBattleModeFromGame()
            if BattleState.mode == "waves" or BattleState.mode == "story" then
                if prepareWavesEntry() then
                    local bs = invokeRemote("Guild", "bossstart")
                    if type(bs) == "table" and bs.ok then
                        LastSkipReason = "Guild Boss started"
                        return true
                    end
                    ModeCooldownUntil["gboss"] = os.clock() + 12
                end
            end
        end
    end
    return false
end

local function runArenaStep(d)
    d = d or getData()
    syncBattleModeFromGame()
    local isSeasonOn = ArenaSeason and ArenaSeason.IsOn and ArenaSeason.IsOn()
    local arenaRemote = isSeasonOn and "ArenaSeason" or "Arena"
    if BattleState.arenaEnded then
        invokeRemote(arenaRemote, "leave")
        BattleState.arenaEnded = false
        task.wait(0.4)
    end
    if isModeOnCooldown("arena") then
        return false
    end
    if BattleState.mode ~= "waves" and BattleState.mode ~= "story" then
        return false
    end
    if isSeasonOn then
        if ArenaSeason.LevelOk and not ArenaSeason.LevelOk(d) then
            LastSkipReason = "Arena requires Lv " .. tostring(ArenaSeason.MinLevel or 25)
            ModeCooldownUntil["arena"] = os.clock() + 60
            notifyOnce("arena_lv", "Auto Arena", LastSkipReason, 45)
            return false
        end
        local openRes = invokeRemote("ArenaSeason", "open")
        local save = (type(openRes) == "table" and openRes.ar) or d.ar
        if type(save) == "table" and ArenaSeason.Tickets then
            local okTk, tks = safeGameCall(ArenaSeason.Tickets, save, getNow())
            if okTk and (tonumber(tks) or 0) <= 0 then
                LastSkipReason = "Arena: 0 tickets left"
                ModeCooldownUntil["arena"] = os.clock() + 30
                return false
            end
        end
        local res = invokeRemote("ArenaSeason", "find")
        if type(res) ~= "table" or not res.ok or type(res.list) ~= "table" or #res.list == 0 then
            LastSkipReason = "Arena: " .. tostring(type(res) == "table" and res.msg or "No opponents")
            ModeCooldownUntil["arena"] = os.clock() + 12
            return false
        end
        local opps = {}
        local sameMax = ArenaSeason.SamePlayerFights or 5
        for _, o in ipairs(res.list) do
            if type(o) == "table" and o.userId then
                local fights = (type(save) == "table" and ArenaSeason.FightsAgainst) and select(2, safeGameCall(ArenaSeason.FightsAgainst, save, o.userId, getNow())) or 0
                if (tonumber(fights) or 0) < sameMax then
                    table.insert(opps, o)
                end
            end
        end
        if #opps == 0 then
            local refRes = invokeRemote("ArenaSeason", "refresh")
            ModeCooldownUntil["arena"] = os.clock() + 8
            LastSkipReason = (type(refRes) == "table" and refRes.ok) and "Arena: Refreshed opponents" or "Arena: No eligible opponents"
            return false
        end
        table.sort(opps, function(a, b)
            return (tonumber(a.power) or 9e18) < (tonumber(b.power) or 9e18)
        end)
        if not prepareWavesEntry() then
            return false
        end
        local fRes = invokeRemote("ArenaSeason", "fight", opps[1].userId)
        if type(fRes) == "table" and fRes.ok then
            LastSkipReason = string.format("Arena fight vs Pwr %s", tostring(math.floor(tonumber(opps[1].power) or 0)))
            return true
        end
        LastSkipReason = "Arena: " .. tostring(type(fRes) == "table" and fRes.msg or "Fight refused")
        ModeCooldownUntil["arena"] = os.clock() + 15
        return false
    else
        local res = invokeRemote("Arena", "find")
        if type(res) ~= "table" or not res.ok or type(res.list) ~= "table" or #res.list == 0 then
            LastSkipReason = "Arena: " .. tostring(type(res) == "table" and res.msg or "No opponents")
            ModeCooldownUntil["arena"] = os.clock() + 15
            return false
        end
        local opps = table.clone(res.list)
        table.sort(opps, function(a, b)
            return (tonumber(a.power) or 9e18) < (tonumber(b.power) or 9e18)
        end)
        if opps[1] and opps[1].userId then
            if not prepareWavesEntry() then
                return false
            end
            local fRes = invokeRemote("Arena", "fight", opps[1].userId)
            if type(fRes) == "table" and fRes.ok then
                LastSkipReason = "Arena fight started"
                return true
            end
        end
        ModeCooldownUntil["arena"] = os.clock() + 15
        return false
    end
end

formatBossesStatusDesc = function()
    local d = getData()
    local tp = getTeamPower(d)
    local ratio = getPowerRatio()
    local pctText = (ratio <= 0) and "OFF" or string.format("%d%%", math.floor(ratio * 100 + 0.5))

    local okRaidRec, raidRec = safeGameCall(Raid.Rec, State.raidBoss, State.raidDiff)
    raidRec = (okRaidRec and tonumber(raidRec)) or 0
    local raidReq = math.floor(raidRec * ratio)

    local rushDef = getRushDef()
    local okRushRec, rushRec = safeGameCall(BossRush.RecPower, rushDef, 1)
    rushRec = (okRushRec and tonumber(rushRec)) or 0
    local rushReq = math.floor(rushRec * ratio)
    local okRest, restLeft = safeGameCall(BossRush.RestLeft, d.rushClearAt, getNow())
    restLeft = (okRest and tonumber(restLeft)) or 0
    local rushStr = (restLeft > 0) and string.format("%ds cd", math.ceil(restLeft)) or "Ready"

    local okElemW, elemLeft = safeGameCall(ElemRush.WinsLeft, d, State.elemBoss, getNow() / 86400)
    elemLeft = (okElemW and tonumber(elemLeft)) or 0
    local elemReq = math.floor((tonumber(ElemRush.Rec) or 350000) * ratio)

    local arenaStr = "Legacy"
    if ArenaSeason and ArenaSeason.IsOn and ArenaSeason.IsOn() then
        if ArenaSeason.LevelOk and not ArenaSeason.LevelOk(d) then
            arenaStr = "Lv<" .. tostring(ArenaSeason.MinLevel or 25)
        elseif type(d.ar) == "table" and ArenaSeason.Tickets then
            local okTk, tks = safeGameCall(ArenaSeason.Tickets, d.ar, getNow())
            arenaStr = string.format("%d tix", (okTk and tonumber(tks)) or 0)
        else
            arenaStr = "Season On"
        end
    end

    local gTries = "?"
    if type(lastGuildCache) == "table" and type(lastGuildCache.guild) == "table" and type(lastGuildCache.guild.boss) == "table" then
        gTries = tostring(tonumber(lastGuildCache.guild.boss.tries) or 0)
    elseif type(d.guild) ~= "string" or d.guild == "" then
        gTries = "No Guild"
    end

    local wbStr = "Scanning"
    if type(lastWbView) == "table" and lastWbView.ok then
        if lastWbView.up and not lastWbView.dead then
            wbStr = string.format("ALIVE (Min %d)", tonumber(State.minWorldBossPower) or 0)
        else
            local nx = tonumber(lastWbView.nextIn) or 0
            wbStr = string.format("Wait %dm", math.ceil(nx / 60))
        end
    end

    if State.uiLanguage == "Indonesia (ID)" then
        return string.format(
            "Mode: %s | Power Tim: %d | Safety Guard: %s\n" ..
            "Raid Req: %d | Rush (%s) Req: %d | Elem (%d/3 left) Req: %d\n" ..
            "Arena: %s | Guild Boss Sisa: %s | World Boss: %s\nStatus: %s",
            string.upper(BattleState.mode), tp, pctText,
            raidReq, rushStr, rushReq, elemLeft, elemReq,
            arenaStr, gTries, wbStr, tostring(LastSkipReason)
        )
    end
    return string.format(
        "Mode: %s | Team Power: %d | Safety Guard: %s\n" ..
        "Raid Req: %d | Rush (%s) Req: %d | Elem (%d/3 left) Req: %d\n" ..
        "Arena: %s | Guild Boss Tries: %s | World Boss: %s\nStatus: %s",
        string.upper(BattleState.mode), tp, pctText,
        raidReq, rushStr, rushReq, elemLeft, elemReq,
        arenaStr, gTries, wbStr, tostring(LastSkipReason)
    )
end

-- Pixelmas Event Automation Helpers & Loops
local function getPixelmasDay(nowTs)
    local sec = (Pixelmas and Pixelmas.SecondsPerDay) or 86400
    return math.floor((nowTs or getNow()) / sec)
end

local function isPixelmasLive()
    if not Pixelmas then return false end
    local now = getNow()
    if Pixelmas.Active and not Pixelmas.Active(now) then
        return false
    end
    return true
end

formatPixelmasStatusDesc = function()
    local d = getData()
    local now = getNow()
    if not Pixelmas then
        return "Pixelmas module not detected in this game build."
    end
    local secPerDay = Pixelmas.SecondsPerDay or 86400
    local day = math.floor(now / secPerDay)
    local remEvent = math.max(0, (Pixelmas.EndAt or now) - now)
    local dLeft = math.floor(remEvent / secPerDay)
    local hLeft = math.floor((remEvent % secPerDay) / 3600)
    local qRem = secPerDay - (now % secPerDay)
    local qClock = string.format("%02d:%02d:%02d", math.floor(qRem / 3600), math.floor((qRem % 3600) / 60), math.floor(qRem % 60))

    local px = type(d.pixelmas) == "table" and d.pixelmas or {}
    local shards = tonumber(px.shards) or 0
    local cPrice = (Pixelmas.CrystalPrice and select(2, safeGameCall(Pixelmas.CrystalPrice))) or 200
    local cOpens = math.floor(shards / math.max(1, cPrice))
    local wEggs = (Pets.Eggs and select(2, safeGameCall(Pets.Eggs, d, "winter_egg"))) or (tonumber(d.winterEggs) or 0)
    local cCaps = (Pets.CapsuleCount and select(2, safeGameCall(Pets.CapsuleCount, d, 3))) or (tonumber(d.christmasCapsules) or 0)

    local claimedCnt, readyCnt = 0, 0
    local okRows, rows = safeGameCall(Pixelmas.Rows, d.quest, d.pixelmas, day)
    if okRows and type(rows) == "table" then
        for _, r in ipairs(rows) do
            if r.claimed then
                claimedCnt += 1
            elseif (tonumber(r.progress) or 0) >= (tonumber(r.goal) or 1) then
                readyCnt += 1
            end
        end
    end

    local okKrRec, krRec = safeGameCall(Raid.Rec, "krampus", State.krampusDiff or 1)
    krRec = (okKrRec and tonumber(krRec)) or 35000
    local krReq = math.floor(krRec * getPowerRatio())
    local tp = getTeamPower(d)
    local statusWord = isPixelmasLive() and "ACTIVE" or "PAUSED/ENDED"
    local krState = (Raid.KrampusEnabled and Raid.KrampusEnabled.Get and Raid.KrampusEnabled:Get() == false) and "PAUSED" or "OPEN"

    if State.uiLanguage == "Indonesia (ID)" then
        return string.format(
            "Event: %s (%dd %dj tersisa) | Reset Misi: %s | Krampus: %s\n" ..
            "Frost Shards: %d (%d Crystal) | Winter Eggs: %d | Kapsul Natal: %d\n" ..
            "Misi Pixelmas: %d/6 Diklaim (%d Siap) | Power: %d / Krampus Req: %d",
            statusWord, dLeft, hLeft, qClock, krState,
            shards, cOpens, wEggs, cCaps,
            claimedCnt, readyCnt, tp, krReq
        )
    end
    return string.format(
        "Event: %s (%dd %dh left) | Quests Reset: %s | Krampus: %s\n" ..
        "Frost Shards: %d (%d Crystals) | Winter Eggs: %d | Xmas Capsules: %d\n" ..
        "Pixelmas Quests: %d/6 Claimed (%d Ready) | Team: %d / Krampus Req: %d",
        statusWord, dLeft, hLeft, qClock, krState,
        shards, cOpens, wEggs, cCaps,
        claimedCnt, readyCnt, tp, krReq
    )
end

claimPixelmasQuestsOnce = function(d)
    if not Pixelmas or not isPixelmasLive() then return 0, 0 end
    d = d or getData()
    local day = getPixelmasDay()
    local okRows, rows = safeGameCall(Pixelmas.Rows, d.quest, d.pixelmas, day)
    if not okRows or type(rows) ~= "table" then return 0, 0 end

    local claimedCount, totalGained = 0, 0
    for idx = 1, #rows do
        local r = rows[idx]
        if type(r) == "table" and not r.claimed and (tonumber(r.progress) or 0) >= (tonumber(r.goal) or 1) then
            local okCall, r1, r2, r3 = invokeMultiRemote("PixelmasClaim", day, idx)
            if okCall and (r1 == true or (type(r1) == "table" and r1.ok)) then
                claimedCount += 1
                totalGained += (tonumber(r3) or tonumber(r.reward) or 0)
                task.wait(0.15)
            end
        end
    end
    if claimedCount > 0 then
        -- Check bonus slot 6 right after claiming rows 1..5
        local fresh = getData()
        local okR2, rows2 = safeGameCall(Pixelmas.Rows, fresh.quest, fresh.pixelmas, day)
        if okR2 and type(rows2) == "table" and type(rows2[6]) == "table" then
            local b = rows2[6]
            if not b.claimed and (tonumber(b.progress) or 0) >= (tonumber(b.goal) or 5) then
                local okB, b1, _, b3 = invokeMultiRemote("PixelmasClaim", day, 6)
                if okB and (b1 == true or (type(b1) == "table" and b1.ok)) then
                    claimedCount += 1
                    totalGained += (tonumber(b3) or tonumber(b.reward) or 0)
                end
            end
        end
    end
    return claimedCount, totalGained
end

openFrostCrystalsOnce = function(d, silent)
    if not Pixelmas or not isPixelmasLive() then return false, "Pixelmas paused" end
    d = d or getData()
    local px = type(d.pixelmas) == "table" and d.pixelmas or {}
    local shards = tonumber(px.shards) or 0
    local reserve = tonumber(State.pixelmasMinShardReserve) or 0
    local avail = shards - reserve
    local price = (Pixelmas.CrystalPrice and select(2, safeGameCall(Pixelmas.CrystalPrice))) or 200
    if avail < price then
        return false, string.format("Shards %d - Reserve %d < %d", shards, reserve, price)
    end

    local mode = State.pixelmasCrystalPullMode or "Auto Max (10x > 3x > 1x)"
    local n = 1
    if mode == "Auto Max (10x > 3x > 1x)" then
        if avail >= price * 10 then n = 10
        elseif avail >= price * 3 then n = 3
        else n = 1 end
    elseif mode == "10x" then
        n = 10
    elseif mode == "3x" then
        n = 3
    else
        n = 1
    end
    if avail < price * n then
        return false, string.format("Need %d Shards above reserve for %dx pull", price * n, n)
    end

    local opened = tonumber(px.opened) or 0
    local okCall, r1, r2, r3 = invokeMultiRemote("PixelmasCrystal", n, opened, nil, price)
    if okCall and (r1 == true or (type(r1) == "table" and r1.ok)) then
        local names = {}
        if type(r3) == "table" and type(Pixelmas.ResultRewards) == "table" then
            for _, rewardIdx in ipairs(r3) do
                local def = Pixelmas.ResultRewards[rewardIdx]
                if def and def.Name then
                    table.insert(names, tostring(def.Name))
                end
            end
        end
        return true, (#names > 0) and table.concat(names, ", ") or string.format("Opened %dx Frost Crystal", n)
    end
    local msg = tostring(r2 or (type(r1) == "table" and r1.msg) or "Try again")
    if not silent then LastSkipReason = "Crystal: " .. msg end
    return false, msg
end

hatchWinterEggsOnce = function(d)
    if not Pixelmas then return 0 end
    d = d or getData()
    local eggCount = (Pets.Eggs and select(2, safeGameCall(Pets.Eggs, d, "winter_egg"))) or (tonumber(d.winterEggs) or 0)
    if eggCount <= 0 then return 0 end
    local okR, room = safeGameCall(Pets.Room, d)
    if not okR or (tonumber(room) or 0) <= 0 then
        return 0
    end
    local n = math.min(math.floor(room), math.floor(eggCount), Pets.HatchMany or 10)
    if n <= 0 then return 0 end
    local okCall, r1 = invokeMultiRemote("PixelmasCrystal", "winter_egg", eggCount, n)
    if okCall and (r1 == true or (type(r1) == "table" and r1.ok)) then
        return n
    end
    return 0
end

openChristmasCapsulesOnce = function(d)
    d = d or getData()
    local cnt = (Pets.CapsuleCount and select(2, safeGameCall(Pets.CapsuleCount, d, 3))) or (tonumber(d.christmasCapsules) or 0)
    if cnt <= 0 then return 0 end
    local n = math.min(math.floor(cnt), 10)
    local res = invokeRemote("Pet", "capsule", 3, n)
    if res == true or (type(res) == "table" and res.ok ~= false) then
        return n
    end
    return 0
end

local PixelmasShopOrderByMode = {
    ["All Shop (Skins > Mythic > Daily)"] = { "yule", "santa", "mythic", "capsule", "crest", "ore", "egg", "ticket" },
    ["Skins Only (Yule King > Santa Saw Pup)"] = { "yule", "santa" },
    ["Progression (Mythic > Capsule > Crest > Ore > Egg > Ticket)"] = { "mythic", "capsule", "crest", "ore", "egg", "ticket" },
    ["Daily Items Only (Crest > Ore > Egg > Ticket)"] = { "crest", "ore", "egg", "ticket" },
}

buyPixelmasShopOnce = function(d)
    if not Pixelmas or not isPixelmasLive() then return 0, 0 end
    d = d or getData()
    local day = getPixelmasDay()
    local mode = State.pixelmasShopMode or "All Shop (Skins > Mythic > Daily)"
    local orderList = (mode == "Selected Item Only") and { State.pixelmasShopTarget or "yule" } or (PixelmasShopOrderByMode[mode] or PixelmasShopOrderByMode["All Shop (Skins > Mythic > Daily)"])

    local itemById = {}
    for _, item in ipairs(Pixelmas.Shop or {}) do
        itemById[item.Id] = item
    end

    local totalBought, totalSpent = 0, 0
    for _, id in ipairs(orderList) do
        local item = itemById[id]
        if item then
            local limit = (type(item.Limit) == "table" and item.Limit.Get) and item.Limit:Get() or tonumber(item.Limit) or 0
            local price = (type(item.Price) == "table" and item.Price.Get) and item.Price:Get() or tonumber(item.Price) or 0
            for _ = 1, limit do
                d = getData()
                local shards = (type(d.pixelmas) == "table" and tonumber(d.pixelmas.shards)) or 0
                local bought = (Pixelmas.Purchased and select(2, safeGameCall(Pixelmas.Purchased, d.pixelmas, id, item.Daily, day))) or 0
                if bought >= limit or shards < price or price <= 0 then
                    break
                end
                local okCall, r1 = invokeMultiRemote("PixelmasBuy", day, id, bought, price)
                if okCall and (r1 == true or (type(r1) == "table" and r1.ok)) then
                    totalBought += 1
                    totalSpent += price
                    task.wait(0.18)
                else
                    break
                end
            end
        end
    end
    return totalBought, totalSpent
end

-- Raid & Krampus Raid Loop (Standalone when AFK Scheduler is OFF)
spawnLoop(1.4, function() return (not State.autoAfkScheduler) and (State.autoSoloRaid or State.autoJoinRaid or State.autoSoloKrampus or State.autoJoinKrampus) end, function()
    local d = getData()
    if State.autoSoloKrampus then
        runSoloRaidStep(d, "krampus", State.krampusDiff)
    elseif State.autoSoloRaid then
        runSoloRaidStep(d)
    elseif State.autoJoinKrampus then
        runJoinRaidStep(d, "krampus", State.krampusDiff)
    elseif State.autoJoinRaid then
        runJoinRaidStep(d)
    end
end)

-- Pixelmas Quests, Crystals, Winter Eggs, Christmas Capsules & Shop Loops
spawnLoop(2.5, function() return State.autoClaimPixelmasQuests end, function()
    claimPixelmasQuestsOnce(getData())
end)

spawnLoop(1.2, function() return State.autoOpenFrostCrystals or State.autoHatchWinterEggs or State.autoOpenChristmasCapsules end, function()
    local d = getData()
    if State.autoOpenFrostCrystals then
        openFrostCrystalsOnce(d, true)
        task.wait(0.25)
    end
    if State.autoHatchWinterEggs then
        hatchWinterEggsOnce(getData())
        task.wait(0.25)
    end
    if State.autoOpenChristmasCapsules then
        openChristmasCapsulesOnce(getData())
    end
end)

spawnLoop(4.0, function() return State.autoBuyPixelmasShop end, function()
    buyPixelmasShopOnce(getData())
end)

-- Boss Rush Loop (Standalone when AFK Scheduler is OFF)
spawnLoop(1.0, function() return (not State.autoAfkScheduler) and State.autoBossRush end, function()
    runBossRushStep(getData())
end)

-- Elemental Rush Loop (Standalone when AFK Scheduler is OFF)
spawnLoop(1.5, function() return (not State.autoAfkScheduler) and State.autoElemRush and (not State.autoElemAllDaily) end, function()
    runElemRushBossStep(getData(), State.elemBoss, false)
end)

-- Dungeon Precision Engine
do
local handledDodgeK = nil
local handledTurnKey = nil
local handledChoiceFloor = nil

spawnLoop(0.15, function()
    return State.autoDungeonPerfect or State.autoDungeonTurn or State.autoDungeonBoon or State.autoDungeonSolo
end, function()
    syncBattleModeFromGame()
    if State.autoDungeonSolo and (not State.autoAfkScheduler) and BattleState.mode ~= "dungeon" then
        runDungeonSoloStep(getData())
        task.wait(0.8)
        return
    end

    if BattleState.mode ~= "dungeon" then return end

    -- Auto Boon Picker (DungeonUI uses "boon", NOT "pick")
    local choice = BattleState.dungeonChoice
    if State.autoDungeonBoon and type(choice) == "table" and type(choice.options) == "table" and #choice.options > 0 then
        if handledChoiceFloor ~= choice.floor then
            handledChoiceFloor = choice.floor
            local bestIdx, bestScore = 1, -1
            for i, opt in ipairs(choice.options) do
                local s = 1
                if opt.tier == "chest" then s = 50
                elseif opt.tier == "rare" then s = 40
                elseif opt.tier == "common" then s = 20
                elseif opt.tier == "cursed" then s = 5
                end
                if opt.id == "atk" or opt.id == "bars" or opt.id == "surge" then s += 10 end
                if s > bestScore then
                    bestScore = s
                    bestIdx = i
                end
            end
            invokeRemote("Dungeon", "boon", bestIdx)
            BattleState.dungeonChoice = nil
        end
    end

    local turn = BattleState.dungeonTurn
    if type(turn) ~= "table" then return end

    -- Perfect Dodge
    if State.autoDungeonPerfect and type(turn.def) == "table" and type(turn.def.who) == "table" then
        local uid = LocalPlayer and LocalPlayer.UserId or 0
        if table.find(turn.def.who, uid) or table.find(turn.def.who, 0) then
            if handledDodgeK ~= turn.def.k then
                handledDodgeK = turn.def.k
                local zone = tonumber(turn.def.zone) or 0.6
                invokeRemote("Dungeon", "act", { a = "dodge", aim = zone })
            end
        end
    end

    -- Player Turn Auto Action + Perfect Aim
    if State.autoDungeonTurn and turn.wait == true and turn.actor ~= nil then
        local uid = LocalPlayer and LocalPlayer.UserId or 0
        if turn.owner == nil or turn.owner == uid then
            local tKey = tostring(turn.floor) .. "_" .. tostring(turn.round) .. "_" .. tostring(turn.actor)
            if handledTurnKey ~= tKey then
                handledTurnKey = tKey
                local action = "attack"
                -- Check skill readiness & ult bars
                local skillReady = false
                for _, sk in ipairs(turn.skills or {}) do
                    if (sk[1] == uid or sk[1] == 0) and (sk[4] or 0) <= 0 then
                        skillReady = true
                        break
                    end
                end
                local haveBars, needBars = 0, 99
                if type(turn.bars) == "table" and type(turn.bars[turn.actor]) == "table" then
                    haveBars = tonumber(turn.bars[turn.actor].v or turn.bars[turn.actor][1]) or 0
                    needBars = tonumber(turn.bars[turn.actor].max or turn.bars[turn.actor][2]) or 3
                end
                if haveBars >= needBars then
                    action = "ult"
                elseif skillReady then
                    action = "skill"
                end
                local aim = State.autoDungeonPerfect and (tonumber(turn.zone) or 0.6) or 0.5
                invokeRemote("Dungeon", "act", { a = action, aim = aim })
            end
        end
    end
end)
end

spawnLoop(4.0, function() return (not State.autoAfkScheduler) and State.autoWorldBoss end, function()
    runWorldBossStep(getData())
end)

spawnLoop(1.0, function() return State.autoSecretBoss end, function()
    if BattleState.secretOffer and State.secretBossMode ~= "None" then
        local cmd = (State.secretBossMode == "Auto Fight") and "fight" or "ignore"
        invokeRemote("Secret", cmd)
        BattleState.secretOffer = false
    end
end)

spawnLoop(8.0, function() return State.autoGuildAll end, function()
    runGuildStep(getData(), not State.autoAfkScheduler)
end)

spawnLoop(4.0, function() return (not State.autoAfkScheduler) and State.autoArena end, function()
    runArenaStep(getData())
end)

-- Team, Progression, Gacha, Ramen, Tavern Loops
spawnLoop(1.5, function()
    return State.autoBestTeam or State.autoScrolls or State.autoDupes or State.autoAwaken or State.autoBestGear
end, function()
    if State.autoBestTeam then
        pcall(equipBestTeamOnce)
    end

    if State.autoDupes then
        pcall(function()
            local d = getData()
            for k, count in pairs(d.dupes or {}) do
                local left = tonumber(count) or 0
                local curStars = (d.owned and d.owned[k]) or 0
                while left > 0 and curStars < (Defs.MaxStars or 5) and State.autoDupes and Running do
                    local r = invokeRemote("Level", "dupe", k)
                    if type(r) ~= "table" or not r.ok then break end
                    left -= 1
                    curStars = tonumber(r.stars) or (curStars + 1)
                    task.wait(0.08)
                end
            end
        end)
    end

    if State.autoAwaken then
        pcall(function()
            local d = getData()
            for k in pairs(d.owned or {}) do
                local ch = Defs.Chars and Defs.Chars[k]
                local isEvo = d.evo and d.evo[k] == true
                if ch and (ch.evo or ch.evolved) and not isEvo then
                    local okReq, req = safeGameCall(Defs.AwakenReq, k)
                    local okLv, lv = safeGameCall(Defs.LevelOf, d, k)
                    if okReq and type(req) == "table" and okLv and (lv or 1) >= (req.level or 60) then
                        local hasMat = false
                        if req.medal then
                            hasMat = ((d.medals and d.medals[k]) or 0) > 0
                        else
                            hasMat = (d.gems or 0) >= (req.gems or 0)
                        end
                        if hasMat then
                            invokeRemote("Evolve", k)
                            task.wait(0.15)
                            d = getData()
                        end
                    end
                end
            end
        end)
    end

    if State.autoScrolls then
        pcall(function()
            local d = getData()
            local targets = {}
            if State.scrollScope == "Current Team" then
                for _, k in ipairs(d.team or {}) do table.insert(targets, k) end
            else
                for k in pairs(d.owned or {}) do table.insert(targets, k) end
            end
            for _, k in ipairs(targets) do
                for _, sId in ipairs({ "l", "m", "s" }) do
                    while State.autoScrolls and Running do
                        d = getData()
                        local okLv, lv, cap = safeGameCall(Defs.LevelOf, d, k)
                        local count = (d.scrolls and d.scrolls[sId]) or 0
                        if not okLv or lv >= cap or count <= 0 then break end
                        local qty = (count >= 10) and 10 or 1
                        local r = invokeRemote("Level", "scroll", k, sId, qty)
                        if type(r) ~= "table" or not r.ok then break end
                        task.wait(0.08)
                    end
                end
            end
        end)
    end

    if State.autoBestGear and equipBestGearOnce then
        pcall(equipBestGearOnce)
    end
end)

local lastRollAt = 0
spawnLoop(0.35, function() return State.autoSummon or State.autoFreePull end, function()
    local d = getData()
    local now = getNow()

    if State.autoFreePull then
        local okF, freeLeft = safeGameCall(Defs.FreeLeft, d, now)
        if okF and (freeLeft or 1) <= 0 and (os.clock() - lastRollAt) >= 1.4 then
            lastRollAt = os.clock()
            invokeRemote("Roll", 10, nil, "free", nil, nil)
            task.wait(0.3)
            d = getData()
        end
    end

    if State.autoSummon then
        local bId = BannerIdMap[State.summonBanner] or "feat"
        local bannerArg = (bId ~= "std" and bId ~= "feat") and bId or nil
        local featuredArg = (bId == "feat") and (BannerUI.FeaturedNow and BannerUI.FeaturedNow() or nil) or nil
        local tierId = State.summonLuck or "normal"
        local okTr, tierObj = safeGameCall(Defs.Tier, tierId)
        if not okTr or not tierObj then
            okTr, tierObj = safeGameCall(BannerUI.Tier)
        end
        local amt = State.summonAmount or 10

        local okW, waitSec = safeGameCall(Defs.SummonWait, amt)
        local gap = (okW and waitSec or 1) + 0.35
        if (os.clock() - lastRollAt) < gap then
            return
        end

        local bannerDef = bannerArg and Defs.BannerById and Defs.BannerById[bannerArg] or nil
        local okC, cost = safeGameCall(Defs.SummonCost, d, amt, nil, okTr and tierObj or nil, bannerDef)
        cost = okC and cost or (amt * 100)

        local canAfford = ((d.gems or 0) >= cost) or (tierId == "normal" and not bannerArg and (d.rolls or 0) >= amt)
        if canAfford then
            lastRollAt = os.clock()
            local res = invokeRemote("Roll", amt, bannerArg, nil, featuredArg, tierId)
            if type(res) == "table" and not res.ok and type(res.msg) == "string" and res.msg:lower():find("too fast", 1, true) then
                task.wait(0.6)
            end
        end
    end
end)

local function resolveTargetMealIds()
    local selectedMap = {}
    local useAll = false
    local list = State.selectedFoods
    if type(list) ~= "table" or #list == 0 then
        useAll = true
    else
        for _, id in ipairs(list) do
            if id == "AUTO_BEST" then
                useAll = true
                break
            end
            selectedMap[id] = true
        end
    end

    local result = {}
    local meals = Ramen.Meals or {}
    for i = #meals, 1, -1 do
        local id = meals[i].id
        if useAll or selectedMap[id] then
            table.insert(result, id)
        end
    end
    return result, useAll
end

formatFoodInfoDesc = function()
    local d = getData()
    local now = getNow()
    local isId = (State.uiLanguage == "Indonesia (ID)")
    local okM, activeMeal, remSec = safeGameCall(Ramen.Meal, d, now)
    local activeStr = isId and "Belum ada" or "None"
    if okM and type(activeMeal) == "table" then
        local rm = math.max(0, math.floor(tonumber(remSec) or 0))
        local mm = math.floor(rm / 60)
        local ss = rm % 60
        activeStr = string.format(isId and "%s [%s] (sisa %dm %02ds)" or "%s [%s] (%dm %02ds left)", titleCaseFood(activeMeal.name or activeMeal.id), tostring(activeMeal.text or ""), mm, ss)
    end

    local targetIds, isAutoAll = resolveTargetMealIds()
    local selNames = {}
    if isAutoAll then
        table.insert(selNames, isId and "Auto Terbaik (Semua Tier)" or "Auto Best Available (All Tiers)")
    else
        for _, id in ipairs(targetIds) do
            local m = Ramen.MealById and Ramen.MealById[id]
            table.insert(selNames, titleCaseFood((m and m.name) or id))
        end
    end

    local lines = {
        (isId and "Buff Aktif: " or "Active Buff: ") .. activeStr,
        string.format(isId and "Dipilih (%s): %s" or "Selected (%s): %s", isAutoAll and (isId and "Semua" or "All") or tostring(#targetIds), table.concat(selNames, ", ")),
    }

    if not isAutoAll and #targetIds == 1 then
        local m = Ramen.MealById and Ramen.MealById[targetIds[1]]
        if m then
            local okF, qty = safeGameCall(Ramen.Food, d, m.id)
            local okC, canCk = safeGameCall(Ramen.MaxCook, d, m.id)
            local ingParts = {}
            for ingId, reqAmt in pairs(m.cost or {}) do
                local ingDef = Ramen.IngredientById and Ramen.IngredientById[ingId]
                local ingName = ingDef and titleCaseFood(ingDef.name or ingId) or titleCaseFood(ingId)
                local okH, haveAmt = safeGameCall(Ramen.Have, d, ingId)
                table.insert(ingParts, string.format("%s %d/%d", ingName, okH and (haveAmt or 0) or 0, tonumber(reqAmt) or 1))
            end
            table.sort(ingParts)
            table.insert(lines, string.format(isId and "Efek: %s (60m/makan) | Tas: %d | Bisa Masak: %d" or "Effect: %s (60m each) | Owned: %d | Can Cook: %d", tostring(m.text or ""), okF and (qty or 0) or 0, okC and (canCk or 0) or 0))
            table.insert(lines, (isId and "Bahan: " or "Recipe: ") .. (#ingParts > 0 and table.concat(ingParts, ", ") or (isId and "Kosong" or "None")))
            return table.concat(lines, "\n")
        end
    end

    local selLookup = {}
    for _, id in ipairs(targetIds) do selLookup[id] = true end
    for _, m in ipairs(Ramen.Meals or {}) do
        local okF, qty = safeGameCall(Ramen.Food, d, m.id)
        local okC, canCk = safeGameCall(Ramen.MaxCook, d, m.id)
        local mark = (not isAutoAll and selLookup[m.id]) and "[*] " or "- "
        table.insert(lines, string.format(isId and "%s%s: %s (Tas: %d | Masak: %d)" or "%s%s: %s (Owned: %d | Cook: %d)", mark, titleCaseFood(m.name or m.id), tostring(m.text or ""), okF and (qty or 0) or 0, okC and (canCk or 0) or 0))
    end
    return table.concat(lines, "\n")
end

cookSelectedFoodsOnce = function()
    local targetIds = resolveTargetMealIds()
    local cookedAny = false
    local summary = {}
    for _, id in ipairs(targetIds) do
        local d = getData()
        local okC, maxCook = safeGameCall(Ramen.MaxCook, d, id)
        if okC and (tonumber(maxCook) or 0) >= 1 then
            local qty = math.min(math.floor(maxCook), 10)
            local cr = invokeRemote("Ramen", "cook", id, qty)
            if type(cr) == "table" and cr.ok then
                cookedAny = true
                local m = Ramen.MealById and Ramen.MealById[id]
                table.insert(summary, string.format("%dx %s", qty, titleCaseFood((m and m.name) or id)))
                task.wait(0.2)
            end
        end
    end
    if cookedAny then
        return true, "Cooked " .. table.concat(summary, ", ")
    end
    return false, "Insufficient ingredients to cook selected foods"
end

eatSelectedFoodsOnce = function(allowReplace)
    local d = getData()
    local now = getNow()
    local okM, activeMeal, remSec = safeGameCall(Ramen.Meal, d, now)
    local targetIds = resolveTargetMealIds()

    if okM and type(activeMeal) == "table" and not allowReplace then
        local activeSelected = false
        for _, id in ipairs(targetIds) do
            if id == activeMeal.id then
                activeSelected = true
                break
            end
        end
        if not activeSelected or (tonumber(remSec) or 0) > 120 then
            return false, "Buff already active: " .. titleCaseFood(activeMeal.name or activeMeal.id)
        end
    end

    for _, id in ipairs(targetIds) do
        local okF, qty = safeGameCall(Ramen.Food, d, id)
        if okF and (tonumber(qty) or 0) >= 1 then
            local er = invokeRemote("Ramen", "eat", id, allowReplace == true)
            if type(er) == "table" and er.ok then
                local m = Ramen.MealById and Ramen.MealById[id]
                return true, string.format("Ate %s (%s)", titleCaseFood((m and m.name) or id), tostring((m and m.text) or ""))
            end
        end
    end
    return false, "No selected food owned in bag"
end

spawnLoop(6.0, function() return State.autoCookRamen end, function()
    pcall(cookSelectedFoodsOnce)
end)

spawnLoop(6.0, function() return State.autoEatRamen end, function()
    pcall(eatSelectedFoodsOnce, false)
end)

spawnLoop(8.0, function() return State.autoTavern end, function()
    local d = getData()
    if type(d.guild) ~= "string" or d.guild == "" then return end
    local tav = d.tav or {}
    local now = getNow()

    -- Collect finished runs
    for slot, run in pairs(tav.run or {}) do
        if type(run) == "table" and (tonumber(run.at) or 0) <= now then
            invokeRemote("Tavern", "collect", slot)
            task.wait(0.2)
        end
    end

    -- Refresh data & dispatch idle fighters
    d = getData()
    local okB, board = safeGameCall(Tavern.Board, LocalPlayer.UserId, Tavern.Day(now), (d.tav and d.tav.re) or 0)
    if not okB or type(board) ~= "table" then return end

    local busy = {}
    for _, k in ipairs(d.team or {}) do busy[k] = true end
    for _, run in pairs((d.tav and d.tav.run) or {}) do
        if type(run) == "table" and type(run.party) == "table" then
            for _, k in ipairs(run.party) do busy[k] = true end
        end
    end

    local idle = {}
    for k in pairs(d.owned or {}) do
        if not busy[k] then table.insert(idle, k) end
    end

    for idx, mission in ipairs(board) do
        if not (d.tav and d.tav.took and d.tav.took[idx]) and #idle >= mission.size then
            local party = {}
            for _, req in ipairs(mission.reqs or {}) do
                local picked = 0
                for i = #idle, 1, -1 do
                    local fk = idle[i]
                    local okFits, fits = safeGameCall(Tavern.Fits, req, fk)
                    if okFits and fits then
                        table.insert(party, fk)
                        table.remove(idle, i)
                        picked += 1
                        if picked >= (req.n or 1) then break end
                    end
                end
            end
            while #party < mission.size and #idle > 0 do
                table.insert(party, table.remove(idle, 1))
            end
            if #party == mission.size then
                local okMet, met = safeGameCall(Tavern.Met, d, mission, party)
                if okMet and met and met.all then
                    invokeRemote("Tavern", "send", idx, party)
                    task.wait(0.25)
                    d = getData()
                end
            end
        end
    end
end)

-- Inventory, Pets, Gear & Crests Loops
spawnLoop(2.0, function()
    return State.autoOpenGuildBag or State.autoOpenWbBag or State.autoHatchPet or State.autoHatchBeast
end, function()
    local d = getData()
    if State.autoOpenGuildBag and (d.lootBags or 0) > 0 then
        invokeRemote("Guild", "openbag")
        task.wait(0.25)
    end
    if State.autoOpenWbBag and (d.wbBags or 0) > 0 then
        invokeRemote("WorldBoss", "openbag")
        task.wait(0.25)
    end
    if State.autoHatchPet and (d.petEggs or 0) > 0 then
        local okR, room = safeGameCall(Pets.Room, d)
        if okR and room > 0 then
            local n = math.min(room, d.petEggs, Pets.HatchMany or 10)
            if n > 0 then invokeRemote("Pet", "hatch", n) end
        end
    end
    if State.autoHatchBeast and (d.beastEggs or 0) > 0 then
        local okR, room = safeGameCall(Pets.Room, d)
        if okR and room > 0 then
            local n = math.min(room, d.beastEggs, Pets.HatchMany or 10)
            if n > 0 then invokeRemote("Pet", "beast", n) end
        end
    end
end)

spawnLoop(3.5, function()
    return State.autoBestPet or State.autoFusePets or State.autoSellPets
end, function()
    local d = getData()
    local bag = d.petBag or {}

    local function petScore(p)
        local def = Pets.Defs and Pets.Defs[p.k]
        local r = def and def.rarity or 1
        local sh = (p.sh ~= nil) and 1 or 0
        return r * 10000 + (p.st or 0) * 500 + sh * 200 + (tonumber(p.s) or 0) * 100
    end

    if State.autoBestPet then
        local bestId, bestSc = nil, -1
        for id, p in pairs(bag) do
            local sc = petScore(p)
            if sc > bestSc then
                bestSc = sc
                bestId = id
            end
        end
        if bestId and d.petId ~= bestId then
            invokeRemote("Pet", "equip", bestId)
            d = getData()
            bag = d.petBag or {}
        end
    end

    if State.autoFusePets then
        local byKind = {}
        for id, p in pairs(bag) do
            byKind[p.k] = byKind[p.k] or {}
            table.insert(byKind[p.k], { id = id, p = p, sc = petScore(p) })
        end
        for _, grp in pairs(byKind) do
            if #grp >= 2 then
                table.sort(grp, function(a, b) return a.sc > b.sc end)
                local main = grp[1]
                if (main.p.st or 0) < (Pets.MaxStars or 5) then
                    for i = #grp, 2, -1 do
                        local fod = grp[i]
                        local okG, grade = safeGameCall(Pets.Grade, fod.p.k, fod.p.s)
                        local gId = okG and grade and grade.id or "D"
                        if fod.id ~= d.petId and not fod.p.lk and fod.p.sh == nil and (fod.p.st or 0) == 0 and gId ~= "S" then
                            local res = invokeRemote("Pet", "fuse", main.id, fod.id)
                            if type(res) == "table" and res.ok then
                                task.wait(0.2)
                            end
                            break
                        end
                    end
                end
            end
        end
    end

    if State.autoSellPets then
        d = getData()
        local toSell = {}
        for id, p in pairs(d.petBag or {}) do
            local def = Pets.Defs and Pets.Defs[p.k]
            local r = def and def.rarity or 1
            if id ~= d.petId and not p.lk and p.sh == nil and r <= State.sellPetMaxRarity then
                table.insert(toSell, id)
            end
        end
        if #toSell > 0 then
            invokeRemote("Pet", "sellmany", toSell)
        end
    end
end)

spawnLoop(3.5, function()
    return State.autoSalvageGear or State.autoUpgradeGear
end, function()
    local d = getData()
    local worn = {}
    for _, slots in pairs(d.equip or {}) do
        for _, pid in pairs(slots) do
            worn[pid] = true
        end
    end

    if State.autoSalvageGear then
        local toSalvage = {}
        for id, piece in pairs(d.gear or {}) do
            if not worn[id] and not piece.lk and (piece.r or 1) <= State.salvageGearMaxRarity then
                table.insert(toSalvage, id)
            end
        end
        if #toSalvage > 0 then
            invokeRemote("Gear", "salvagemany", toSalvage)
            d = getData()
        end
    end

    if State.autoUpgradeGear then
        for _, fk in ipairs(d.team or {}) do
            for _, pid in pairs((d.equip and d.equip[fk]) or {}) do
                local piece = d.gear and d.gear[pid]
                if piece and (piece.l or 0) < (Meta.GearMaxLevel or 10) then
                    local res = invokeRemote("Gear", "upgrade", pid)
                    if type(res) == "table" and not res.ok then
                        return
                    end
                    task.wait(0.15)
                end
            end
        end
    end
end)

-- Role-Matched Smart Auto Roll Crest System
local CrestRoleFitMap = {
    -- Common (1)
    crest_fire      = { tank = true, healer = true, support = true },
    crest_thunder   = { fighter = true, ranged = true },
    crest_wings     = { healer = true, support = true, fighter = true, ranged = true },
    -- Epic (2)
    crest_frozen    = { healer = true, support = true },
    crest_sharingan = { fighter = true, ranged = true, tank = true },
    crest_water     = { fighter = true, ranged = true, support = true },
    -- Legendary (3)
    crest_dragon    = { tank = true, healer = true, support = true },
    crest_phoenix   = { fighter = true, ranged = true },
    crest_susanoo   = { tank = true, fighter = true, ranged = true },
    -- Mythic (4)
    crest_drums     = { fighter = true, ranged = true },
    crest_moon      = { tank = true },
    crest_twin      = { healer = true, support = true },
    -- Secret (5)
    crest_celestial = { tank = true, healer = true, support = true, fighter = true, ranged = true },
    crest_void      = { tank = true, healer = true, support = true, fighter = true, ranged = true },
}

local function isCrestFitForRole(crestId, heroRole, requireRoleMatch)
    if not requireRoleMatch then
        return true
    end
    if type(crestId) ~= "string" or crestId == "" then
        return false
    end
    local def = Crests.Defs and Crests.Defs[crestId]
    if not def then
        return false
    end
    if (tonumber(def.r) or 0) >= 5 then
        return true
    end
    local role = tostring(heroRole or "fighter"):lower()
    if role == "balanced" or role == "assassin" or role == "dps" then
        role = "fighter"
    end
    local fitRow = CrestRoleFitMap[crestId]
    if fitRow then
        return fitRow[role] == true
    end
    -- Dynamic stat fallback for future added crests
    local st = def.stats or {}
    if role == "tank" then
        return (st.dr or 0) > 0 or (st.hp or 0) >= 0.25 or (st.dodge or 0) > 0
    elseif role == "healer" or role == "support" then
        return (st.sp or 0) > 0 or (st.en or 0) > 0 or (st.heal or 0) > 0 or (st.spd or 0) >= 0.15
    end
    return (st.atk or 0) > 0 or (st.crit or 0) > 0 or (st.critDmg or 0) > 0 or (st.spd or 0) > 0
end

local function isCrestDoneForHero(d, fk, minRarity, requireRoleMatch)
    local curId = d.crests and d.crests[fk]
    local curDef = curId and Crests.Defs and Crests.Defs[curId]
    if not curDef then
        return false
    end
    if (tonumber(curDef.r) or 0) < (tonumber(minRarity) or 4) then
        return false
    end
    local role = getHeroGearRole(d, fk)
    return isCrestFitForRole(curId, role, requireRoleMatch)
end

local function listTargetCrestsSummary(heroRole, minRarity, requireRoleMatch)
    local names = {}
    local minR = tonumber(minRarity) or 4
    for id, def in pairs(Crests.Defs or {}) do
        if (tonumber(def.r) or 0) >= minR and isCrestFitForRole(id, heroRole, requireRoleMatch) then
            table.insert(names, tostring(def.name or id))
        end
    end
    table.sort(names)
    return table.concat(names, "/")
end

formatCrestStatusDesc = function()
    local d = getData()
    local isId = (State.uiLanguage == "Indonesia (ID)")
    local tokens = tonumber(d.crestTokens) or 0
    local cost = Crests.RollCost or 1
    local reserve = tonumber(State.crestMinReserve) or 0
    local minR = tonumber(State.crestTargetRarity) or 4
    local rollMode = State.crestRollMode or "Active Team (Role-Matched)"
    local requireRole = (rollMode ~= "Selected Fighter (Any At Min Rarity)")
    local rollBudget = math.max(0, tokens - reserve)
    local statusText
    if (tokens - cost) < reserve then
        statusText = string.format(isId and "JEDA di batas (%d <= %d token)" or "PAUSED at reserve (%d <= %d tokens)", tokens, reserve)
    elseif not State.autoRollCrest then
        statusText = string.format(isId and "Standby (%d roll sebelum batas %d)" or "Standby (%d rolls until reserve %d)", math.floor(rollBudget / cost), reserve)
    else
        statusText = string.format(isId and "AKTIF (%d roll tersedia di atas batas)" or "ACTIVE (%d rolls available above reserve)", math.floor(rollBudget / cost))
    end

    local lines = {
        string.format(isId and "Token: %d | Batas Sisa: %d | Status: %s" or "Tokens: %d | Reserve Stop: %d | State: %s", tokens, reserve, statusText),
    }

    local targets = {}
    if rollMode == "Active Team (Role-Matched)" then
        for _, fk in ipairs(d.team or {}) do table.insert(targets, fk) end
    elseif State.crestFighter ~= "" then
        table.insert(targets, State.crestFighter)
    end

    for _, fk in ipairs(targets) do
        local ch = Defs.Chars and Defs.Chars[fk]
        local role = getHeroGearRole(d, fk)
        local curId = d.crests and d.crests[fk]
        local curDef = curId and Crests.Defs and Crests.Defs[curId]
        local curText = curDef and string.format("%s (R%d)", curDef.name, curDef.r or 1) or (isId and "Kosong" or "None")
        local done = isCrestDoneForHero(d, fk, minR, requireRole)
        local tag = done and (isId and "COCOK" or "MATCHED") or ((isId and "CARI R" or "NEED R") .. tostring(minR) .. "+ [" .. listTargetCrestsSummary(role, minR, requireRole) .. "]")
        table.insert(lines, string.format("- %s [%s]: %s -> %s", (ch and ch.name) or fk, role, curText, tag))
    end
    return table.concat(lines, "\n")
end

spawnLoop(0.35, function() return State.autoRollCrest end, function()
    local d = getData()
    local rollMode = State.crestRollMode or "Active Team (Role-Matched)"
    local requireRole = (rollMode ~= "Selected Fighter (Any At Min Rarity)")
    local minR = tonumber(State.crestTargetRarity) or 4

    -- Resolve any waiting crestPending before spending new tokens
    if type(d.crestPending) == "table" and d.crestPending.k and d.crestPending.c then
        local pk = d.crestPending.k
        local pc = d.crestPending.c
        local pDef = Crests.Defs and Crests.Defs[pc]
        local pRole = getHeroGearRole(d, pk)
        if pDef and (tonumber(pDef.r) or 0) >= minR and isCrestFitForRole(pc, pRole, requireRole) then
            invokeRemote("Crest", "replace")
        else
            invokeRemote("Crest", "keep")
        end
        task.wait(0.2)
        return
    end

    -- Enforce Crest Token reserve floor (pause cleanly without turning toggle OFF so it auto-resumes later)
    local tokens = tonumber(d.crestTokens) or 0
    local cost = Crests.RollCost or 1
    local reserve = math.max(0, math.floor(tonumber(State.crestMinReserve) or 0))
    if tokens < cost or (tokens - cost) < reserve then
        return
    end

    -- Build target list strictly from Active Team (or single chosen fighter)
    local targets = {}
    if rollMode == "Active Team (Role-Matched)" then
        for _, fk in ipairs(d.team or {}) do
            if type(fk) == "string" and fk ~= "" then
                table.insert(targets, fk)
            end
        end
    elseif State.crestFighter ~= "" then
        table.insert(targets, State.crestFighter)
    end

    local nextHero = nil
    for _, fk in ipairs(targets) do
        if not isCrestDoneForHero(d, fk, minR, requireRole) then
            nextHero = fk
            break
        end
    end

    if not nextHero then
        return
    end

    local curId = d.crests and d.crests[nextHero]
    local heroRole = getHeroGearRole(d, nextHero)
    local r = invokeRemote("Crest", "auto", { nextHero, minR })
    if type(r) == "table" and r.ok and type(r.res) == "table" then
        if r.res.pending then
            local rolledId = r.res.crest or (getData().crestPending and getData().crestPending.c)
            local rolledDef = rolledId and Crests.Defs and Crests.Defs[rolledId]
            if rolledDef and (tonumber(rolledDef.r) or 0) >= minR and isCrestFitForRole(rolledId, heroRole, requireRole) then
                invokeRemote("Crest", "replace")
            else
                invokeRemote("Crest", "keep")
            end
        elseif r.res.hit and not curId then
            -- If hero had no prior crest, check if the newly equipped crest fits role; otherwise next cycle keeps rolling
            task.wait(0.05)
        end
    end
end)

-- Rewards & Claims Loop
spawnLoop(5.0, function()
    return State.autoClaimAll or State.autoClaimDaily or State.autoClaimOffline or State.autoClaimGroup
end, function()
    local d = getData()
    if State.autoClaimAll then
        local okC, cl = safeGameCall(Meta.Claimable, d)
        if okC and type(cl) == "table" and (cl.missions or cl.milestones) then
            invokeRemote("Claim", "all")
        end
    end
    if State.autoClaimDaily and type(d.daily) == "table" and not d.daily.claimed then
        invokeRemote("Claim", "daily")
    end
    if State.autoClaimOffline and type(d.offline) == "table" and (d.offline.secs or 0) > (Meta.OfflineMinSeconds or 60) then
        invokeRemote("Claim", "offline")
    end
    if State.autoClaimGroup and not d.groupGift then
        invokeRemote("Claim", "group")
    end
end)

-- =========================================================
-- PREMIUM v2 HELPERS & AUTOMATION ENGINES
-- =========================================================

local function countTable(tbl)
    local n = 0
    if type(tbl) == "table" then
        for _ in pairs(tbl) do
            n += 1
        end
    end
    return n
end

buildElemRushTeamOnce = function(bossKey, slotIdx)
    bossKey = bossKey or State.elemBoss
    slotIdx = math.clamp(math.floor(tonumber(slotIdx) or State.elemTeamSlot or 5), 2, Defs.TeamSlots or 5)
    local d = getData()

    local candidates = {}
    for k, grade in pairs(d.owned or {}) do
        local okAllowed, isAllowed = safeGameCall(ElemRush.Allowed, bossKey, k, Elements)
        if okAllowed and isAllowed then
            local rar = Defs.RarityOf and Defs.RarityOf(k)
            local isEvo = d.evo and d.evo[k] == true
            local starRank = Defs.StarRank and Defs.StarRank(k, isEvo) or (rar and rar.stars or 1)
            local stars = rar and rar.stars or 1
            local okSt, st = safeGameCall(Meta.FighterStats, d, k)
            local okPw, pw = safeGameCall(Meta.Power, st)
            local ch = Defs.Chars and Defs.Chars[k]
            local role = (okSt and type(st) == "table" and st.role) or (ch and ch.class) or "balanced"
            table.insert(candidates, {
                key = k,
                name = ch and ch.name or k,
                stars = stars,
                starRank = starRank,
                evo = isEvo and 1 or 0,
                grade = tonumber(grade) or 0,
                power = (okSt and okPw and pw) or 0,
                front = (role == "tank" or role == "balanced" or role == "fighter") and 1 or 0,
            })
        end
    end

    if #candidates == 0 then
        return false, "No owned fighters match element requirement for " .. tostring(bossKey)
    end

    table.sort(candidates, function(a, b)
        if a.stars ~= b.stars then return a.stars > b.stars end
        if a.starRank ~= b.starRank then return a.starRank > b.starRank end
        if a.evo ~= b.evo then return a.evo > b.evo end
        if a.power ~= b.power then return a.power > b.power end
        return a.grade > b.grade
    end)

    local pickedObjs = {}
    for i = 1, math.min(ElemRush.TeamSize or Defs.TeamSize or 4, #candidates) do
        pickedObjs[i] = candidates[i]
    end
    table.sort(pickedObjs, function(a, b)
        if a.front ~= b.front then return a.front > b.front end
        if a.stars ~= b.stars then return a.stars > b.stars end
        return a.power > b.power
    end)

    local teamKeys, names = {}, {}
    for i, item in ipairs(pickedObjs) do
        teamKeys[i] = item.key
        names[i] = item.name
    end

    local curSlotTeam = (type(d.teams) == "table" and type(d.teams[slotIdx]) == "table") and d.teams[slotIdx] or {}
    local slotSame = (#curSlotTeam == #teamKeys)
    if slotSame then
        for i = 1, #teamKeys do
            if curSlotTeam[i] ~= teamKeys[i] then
                slotSame = false
                break
            end
        end
    end

    if not slotSame then
        fireRemote("TeamSave", slotIdx, teamKeys)
        task.wait(0.22)
        d = getData()
    end

    local okCurSlot, boundSlot = safeGameCall(ElemRush.SlotOf, d, bossKey)
    if not okCurSlot or boundSlot ~= slotIdx then
        invokeRemote("Elem", "slot", bossKey, slotIdx)
        task.wait(0.15)
        d = getData()
    end

    local bDef = Defs.Bosses and Defs.Bosses[bossKey]
    local bName = (bDef and bDef.name) or bossKey
    return true, string.format("%s -> Slot %d (%d/%d): %s", bName, slotIdx, #teamKeys, ElemRush.TeamSize or 4, table.concat(names, ", "))
end

getHeroGearRole = function(d, fk)
    local ch = Defs.Chars and Defs.Chars[fk]
    local cls = ch and ch.class
    if type(cls) == "string" and cls ~= "" then
        return cls:lower()
    end
    local okSt, st = safeGameCall(Meta.FighterStats, d, fk)
    if okSt and type(st) == "table" and type(st.role) == "string" then
        return st.role:lower()
    end
    return "fighter"
end

local function scoreGearForHero(pieceId, piece, val, def, q, heroRole, strategy, currentlyWornByHero)
    local mapTier = (def and Equip.Maps and Equip.Maps[def.map] and Equip.Maps[def.map].tier) or 1
    local rarity = tonumber(piece.r) or 1
    local lv = tonumber(piece.l) or 0
    local qual = tonumber(q) or 0
    local tieStay = currentlyWornByHero and 0.25 or 0

    if strategy == "Rarity & Tier First (Legacy)" then
        return rarity * 10000 + mapTier * 200 + lv * 50 + qual * 100 + tieStay
    end

    val = val or {}
    local atk = (tonumber(val.atk) or 0) * 3.2
    local hp = (tonumber(val.hp) or 0) * 0.12
    local dr = (tonumber(val.dr) or 0) * 100
    local dodge = (tonumber(val.dodge) or 0) * 100
    local heal = (tonumber(val.heal) or 0) * 100
    local sp = (tonumber(val.sp) or 0) * 100
    local en = (tonumber(val.en) or 0) * 100
    local crit = (tonumber(val.crit) or 0) * 100
    local critDmg = (tonumber(val.critDmg) or 0) * 100
    local spd = (tonumber(val.spd) or 0) * 100
    local ls = (tonumber(val.ls) or 0) * 100

    local baseFloor = rarity * 120 + mapTier * 15 + lv * 15 + qual * 40

    if strategy == "Max Team Power (Raw Power)" then
        local raw = atk * 10 + hp * 8 + crit * 11 + critDmg * 9 + spd * 9 + sp * 8 + dr * 8 + en * 7 + heal * 7 + ls * 5 + dodge * 6
        return baseFloor + raw + tieStay
    end

    -- Role-Matched Stats (Smart Fit)
    local roleScore = 0
    if heroRole == "tank" then
        roleScore = dr * 22 + hp * 14 + dodge * 12 + ls * 8 + en * 5 + spd * 2 + atk * 1 + sp * 1
    elseif heroRole == "healer" then
        roleScore = heal * 24 + sp * 14 + en * 14 + spd * 8 + hp * 5 + dr * 4 + atk * 1
    elseif heroRole == "support" then
        roleScore = en * 18 + sp * 15 + spd * 12 + hp * 6 + dr * 5 + heal * 4 + atk * 2
    else -- fighter, ranged, balanced, assassin
        roleScore = atk * 14 + crit * 16 + critDmg * 13 + spd * 12 + sp * 7 + ls * 4 + en * 4 + hp * 1
    end
    return baseFloor + roleScore + tieStay
end

equipBestGearOnce = function()
    local d = getData()
    if type(d.gear) ~= "table" or type(d.team) ~= "table" or #d.team == 0 then
        return false, "No active team or gear"
    end

    local strategy = State.bestGearStrategy or "Role-Matched Stats (Smart Fit)"
    local maxSlots = Meta.GearSlots or 2

    -- Precompute piece values, definitions, qualities, and canonical names
    local pieceInfo = {}
    for gid, piece in pairs(d.gear) do
        local okIs, isValid = safeGameCall(Equip.Is, piece)
        if okIs and isValid then
            local okV, val = safeGameCall(Equip.Value, piece)
            local okD, def = safeGameCall(Equip.Def, piece.t)
            local okQ, q = safeGameCall(Equip.Quality, piece)
            local okN, gName = safeGameCall(Meta.GearName, piece)
            pieceInfo[gid] = {
                id = gid,
                piece = piece,
                val = okV and val or {},
                def = okD and def or nil,
                q = okQ and q or 0,
                name = (okN and gName) or tostring(piece.t),
            }
        end
    end

    -- Track what each hero is currently wearing
    local curWorn = {}
    local curWearerOfPiece = {}
    for _, fk in ipairs(d.team) do
        curWorn[fk] = {}
        local eq = (d.equip and d.equip[fk]) or {}
        for s = 1, maxSlots do
            local pid = eq[s]
            if type(pid) == "string" and pid ~= "" and pieceInfo[pid] then
                curWorn[fk][s] = pid
                curWearerOfPiece[pid] = { fk = fk, slot = s }
            end
        end
    end

    -- Build global candidate edges (hero, gear) and match optimally without name collisions
    local edges = {}
    local heroRoleMap = {}
    for hIdx, fk in ipairs(d.team) do
        local role = getHeroGearRole(d, fk)
        heroRoleMap[fk] = role
        for gid, info in pairs(pieceInfo) do
            local sameHero = curWearerOfPiece[gid] and curWearerOfPiece[gid].fk == fk
            local sc = scoreGearForHero(gid, info.piece, info.val, info.def, info.q, role, strategy, sameHero)
            table.insert(edges, {
                hIdx = hIdx,
                fk = fk,
                gid = gid,
                name = info.name,
                score = sc,
            })
        end
    end

    table.sort(edges, function(a, b)
        if math.abs(a.score - b.score) > 0.001 then
            return a.score > b.score
        end
        if a.hIdx ~= b.hIdx then return a.hIdx < b.hIdx end
        return a.gid < b.gid
    end)

    local desiredSet = {}
    local usedGear = {}
    local usedNames = {}
    local slotsLeft = {}
    for _, fk in ipairs(d.team) do
        desiredSet[fk] = {}
        usedNames[fk] = {}
        slotsLeft[fk] = maxSlots
    end

    for _, e in ipairs(edges) do
        if (slotsLeft[e.fk] or 0) > 0 and not usedGear[e.gid] and not usedNames[e.fk][e.name] then
            usedGear[e.gid] = true
            usedNames[e.fk][e.name] = true
            slotsLeft[e.fk] -= 1
            table.insert(desiredSet[e.fk], e.gid)
        end
    end

    -- Map desired items into exact slot 1..maxSlots (preserving current slot when staying on same hero)
    local targetSlots = {}
    for _, fk in ipairs(d.team) do
        targetSlots[fk] = {}
        local stay, incoming = {}, {}
        for _, gid in ipairs(desiredSet[fk]) do
            local kept = false
            for s = 1, maxSlots do
                if curWorn[fk][s] == gid and not targetSlots[fk][s] then
                    targetSlots[fk][s] = gid
                    stay[gid] = true
                    kept = true
                    break
                end
            end
            if not kept then
                table.insert(incoming, gid)
            end
        end
        for s = 1, maxSlots do
            if not targetSlots[fk][s] and #incoming > 0 then
                targetSlots[fk][s] = table.remove(incoming, 1)
            end
        end
    end

    -- Pass 1: Unequip any changing slots or pieces needed elsewhere so swaps never collide
    local swapsNeeded = 0
    for _, fk in ipairs(d.team) do
        for s = 1, maxSlots do
            local curId = curWorn[fk][s]
            local tgtId = targetSlots[fk][s]
            if curId ~= tgtId then
                swapsNeeded += 1
                if curId then
                    invokeRemote("Gear", "unequip", fk, s)
                    task.wait(0.08)
                end
            end
        end
    end

    if swapsNeeded == 0 then
        return false, "Team gear already matches " .. strategy
    end

    -- Also unequip any target piece worn by a bench hero or another slot
    d = getData()
    for _, fk in ipairs(d.team) do
        for s = 1, maxSlots do
            local tgtId = targetSlots[fk][s]
            if tgtId then
                local okW, curWho, curSlot = safeGameCall(Meta.Wearer, d, tgtId)
                if okW and curWho and (curWho ~= fk or curSlot ~= s) then
                    invokeRemote("Gear", "unequip", curWho, curSlot)
                    task.wait(0.08)
                    d = getData()
                end
            end
        end
    end

    -- Pass 2: Equip all target pieces onto their matched hero slots
    local summaryParts = {}
    for _, fk in ipairs(d.team) do
        local ch = Defs.Chars and Defs.Chars[fk]
        local heroNames = {}
        for s = 1, maxSlots do
            local tgtId = targetSlots[fk][s]
            if tgtId then
                local eq = (d.equip and d.equip[fk]) or {}
                if eq[s] ~= tgtId then
                    invokeRemote("Gear", "equip", fk, s, tgtId)
                    task.wait(0.1)
                    d = getData()
                end
                local info = pieceInfo[tgtId]
                table.insert(heroNames, info and info.name or tgtId)
            end
        end
        table.insert(summaryParts, string.format("%s (%s): %s", (ch and ch.name) or fk, heroRoleMap[fk], table.concat(heroNames, " + ")))
    end

    return true, table.concat(summaryParts, " | ")
end

local KeepPolicyTables = {
    ["Keep All (No Filter)"] = { common = "SABCD", epic = "SABCD", legendary = "SABCD", mythic = "SABCD" },
    ["Keep A / S Only"] = { common = "SA", epic = "SA", legendary = "SA", mythic = "SA" },
    ["Keep S Only"] = { common = "S", epic = "S", legendary = "S", mythic = "S" },
    ["Legendary+ Only (Auto-Sell Common/Epic)"] = { common = "", epic = "", legendary = "SABCD", mythic = "SABCD" },
    ["Mythic S Only (Max AFK Filter)"] = { common = "", epic = "", legendary = "", mythic = "S" },
}

applyServerAutoKeepOnce = function()
    local policyName = State.blacksmithKeepPolicy or "Keep All (No Filter)"
    local raw = KeepPolicyTables[policyName] or KeepPolicyTables["Keep All (No Filter)"]
    local okN, norm = safeGameCall(Meta.AutoKeep, raw)
    local payload = (okN and type(norm) == "table") and norm or raw
    local res = invokeRemote("Gear", "autokeep", payload)
    if type(res) == "table" and res.ok then
        return true, policyName
    end
    return false, (type(res) == "table" and tostring(res.msg or "Rejected")) or "Request failed"
end

-- Smart Auto Bond Focus Loop
spawnLoop(3.0, function() return State.autoBondFocus end, function()
    local d = getData()
    local maxLv = Bond.Max or 10
    local targetKey = nil
    for _, fk in ipairs(d.team or {}) do
        if type(fk) == "string" and fk ~= "" then
            local okL, lv = safeGameCall(Bond.LevelOf, d, fk)
            if okL and (tonumber(lv) or 0) < maxLv then
                targetKey = fk
                break
            end
        end
    end
    if targetKey and d.bondOn ~= targetKey then
        invokeRemote("Bond", "focus", targetKey)
        task.wait(0.25)
    end
end)

-- Auto Skill Tree Allocator Loop
spawnLoop(4.0, function() return State.autoSkillTree end, function()
    if not SkillTree.Enabled then
        return
    end
    local d = getData()
    for _, fk in ipairs(d.team or {}) do
        if type(fk) == "string" and fk ~= "" then
            local okU, unlocked = safeGameCall(SkillTree.Unlocked, d, fk)
            local okF, freePts = safeGameCall(SkillTree.Free, d, fk)
            if okU and unlocked and okF and (tonumber(freePts) or 0) >= 1 then
                local okT, tree = safeGameCall(SkillTree.TreeOf, fk)
                local okC, counts = safeGameCall(SkillTree.Counts, d, fk)
                if okT and type(tree) == "table" and okC and type(counts) == "table" then
                    local order = { 1, 2, 3 }
                    if State.skillPreset == "Branch 2 (Special)" then
                        order = { 2, 1, 3 }
                    elseif State.skillPreset == "Branch 3 (Utility)" then
                        order = { 3, 1, 2 }
                    elseif State.skillPreset == "Spread Evenly" then
                        order = { 1, 2, 3 }
                        table.sort(order, function(a, b)
                            return (counts[a] or 0) < (counts[b] or 0)
                        end)
                    end
                    for _, bIdx in ipairs(order) do
                        local br = tree[bIdx]
                        local maxNodes = (br and type(br.nodes) == "table") and #br.nodes or 0
                        local curCount = tonumber(counts[bIdx]) or 0
                        if curCount < maxNodes then
                            local res = invokeRemote("Skill", "spend", fk, bIdx, { b = bIdx, i = curCount + 1 })
                            if type(res) == "table" and res.ok then
                                task.wait(0.2)
                            end
                            break
                        end
                    end
                end
            end
        end
    end
end)

-- Elemental Rush Standalone Team Sync & Daily Multi-Boss Runner
spawnLoop(3.5, function() return State.autoPrepareElemTeam and (not State.autoElemAllDaily) end, function()
    pcall(buildElemRushTeamOnce, State.elemBoss, State.elemTeamSlot)
end)

spawnLoop(1.8, function() return (not State.autoAfkScheduler) and State.autoElemAllDaily end, function()
    local d = getData()
    for _, bossKey in ipairs(ElemRush.List or {}) do
        if runElemRushBossStep(d, bossKey, true) then
            task.wait(0.6)
            return
        end
    end
end)

-- Token Shop Auto Buyer Loop
local GuildShopMap = {
    ["Best Rotation"] = { "ekey", "ore", "scroll", "crest", "egg", "bag", "mtoken" },
    ["Elemental Keys Only"] = { "ekey" },
    ["500 Ore Only"] = { "ore" },
    ["5 Large XP Scrolls Only"] = { "scroll" },
    ["25 Crest Tokens Only"] = { "crest" },
    ["Pet Egg Only"] = { "egg" },
    ["Guild Loot Bag Only"] = { "bag" },
    ["Mythic Token Only"] = { "mtoken" },
}

local ArenaShopMap = {
    ["Best Rotation"] = { "gems", "crest", "scroll", "egg", "mtoken" },
    ["1,000 Gems Only"] = { "gems" },
    ["50 Crest Tokens Only"] = { "crest" },
    ["5 Large XP Scrolls Only"] = { "scroll" },
    ["Pet Egg Only"] = { "egg" },
    ["Mythic Token Only"] = { "mtoken" },
}

local function processTokenShop(shopId, prioList)
    local d = getData()
    local now = getNow()
    local okDay, dayNow = safeGameCall(Meta.Day, now)
    local okWk, weekNow = safeGameCall(Guild.Week, okDay and dayNow or 0)
    if not okDay or not okWk then return end

    for _, itemId in ipairs(prioList or {}) do
        local okItem, itemDef = safeGameCall(TokenShop.Item, shopId, itemId)
        if okItem and type(itemDef) == "table" then
            for _ = 1, 5 do
                if not Running then return end
                d = getData()
                local okC, coins = safeGameCall(TokenShop.Coins, d, shopId)
                local okL, left = safeGameCall(TokenShop.Left, d, shopId, itemId, weekNow, dayNow)
                if not (okC and okL and (left or 0) > 0 and (coins or 0) >= (itemDef.price or 9e9)) then
                    break
                end
                local res = invokeRemote("TokenShop", "buy", shopId, itemId)
                if type(res) ~= "table" or not res.ok then
                    break
                end
                task.wait(0.18)
            end
        end
    end
end

spawnLoop(6.0, function() return State.autoBuyGuildShop or State.autoBuyArenaShop end, function()
    if State.autoBuyGuildShop then
        pcall(processTokenShop, "guild", GuildShopMap[State.guildShopPriority] or GuildShopMap["Best Rotation"])
    end
    if State.autoBuyArenaShop then
        pcall(processTokenShop, "arena", ArenaShopMap[State.arenaShopPriority] or ArenaShopMap["Best Rotation"])
    end
end)

-- Blacksmith AFK Suite Loops
local CraftableItems = {}
do
    local mapRank = {}
    for idx, mapId in ipairs(Equip.MapOrder or {}) do
        mapRank[mapId] = idx
    end
    for id, def in pairs(Equip.Defs or {}) do
        local okC, cost = safeGameCall(Meta.CraftCostOf, id)
        if okC and type(cost) == "table" then
            table.insert(CraftableItems, {
                id = id,
                map = cost.map,
                mapIndex = mapRank[cost.map] or 0,
                r = tonumber(def.r) or 1,
                frags = tonumber(cost.frags) or 999999,
            })
        end
    end
    table.sort(CraftableItems, function(a, b)
        if a.mapIndex ~= b.mapIndex then return a.mapIndex > b.mapIndex end
        if a.r ~= b.r then return a.r > b.r end
        return a.id < b.id
    end)
end

local lastKeepSyncAt = 0
spawnLoop(2.5, function()
    return State.autoSyncKeepFilter or State.autoReforgeGear or State.autoCraftGear
end, function()
    if State.autoSyncKeepFilter and (os.clock() - lastKeepSyncAt) >= 30 then
        lastKeepSyncAt = os.clock()
        pcall(applyServerAutoKeepOnce)
    end

    if State.autoReforgeGear then
        local d = getData()
        if type(d.smithPending) == "table" and d.smithPending.id then
            local pending = d.smithPending
            local curPiece = d.gear and d.gear[pending.id]
            local oldQ = curPiece and (select(2, safeGameCall(Equip.Quality, curPiece)) or 0) or 0
            local cand = pending.s and curPiece and { t = curPiece.t, r = curPiece.r, s = pending.s } or pending
            local newQ = select(2, safeGameCall(Equip.Quality, cand)) or 0
            if newQ >= oldQ then
                invokeRemote("Gear", "take")
            else
                invokeRemote("Gear", "keep")
            end
            task.wait(0.25)
            d = getData()
        end

        local okTarget, targetGradeObj = safeGameCall(Equip.GradeById, State.reforgeTargetGrade or "S")
        if okTarget and targetGradeObj then
            for _, fk in ipairs(d.team or {}) do
                for _, pid in pairs((d.equip and d.equip[fk]) or {}) do
                    if not State.autoReforgeGear or not Running then return end
                    d = getData()
                    if d.smithPending then break end
                    local piece = d.gear and d.gear[pid]
                    local okIs, validPiece = safeGameCall(Equip.Is, piece)
                    if okIs and validPiece then
                        for _ = 1, 10 do
                            if not State.autoReforgeGear or not Running then return end
                            d = getData()
                            if d.smithPending then break end
                            piece = d.gear and d.gear[pid]
                            if not piece then break end
                            local okG, curGrade = safeGameCall(Equip.Grade, piece)
                            local okR, reached = safeGameCall(Equip.GradeReached, curGrade, targetGradeObj)
                            local oreCost = (Meta.ReforgeOre and Meta.ReforgeOre[piece.r or 1]) or 4
                            if not okG or not curGrade or curGrade.x or (okR and reached) or (d.ore or 0) < oreCost then
                                break
                            end
                            local res = invokeRemote("Gear", "autoreforge", { pid, State.reforgeTargetGrade or "S" })
                            if type(res) ~= "table" or not res.ok then
                                break
                            end
                            if type(res.extra) == "table" and (res.extra.hit or res.extra.out) then
                                break
                            end
                            task.wait(0.22)
                        end
                    end
                end
            end
        end
    end

    if State.autoCraftGear then
        local d = getData()
        local okCap, cap = safeGameCall(Meta.BagCap, d, "gear")
        local maxGear = (okCap and tonumber(cap)) or Meta.GearCap or 100
        if countTable(d.gear) < (maxGear - 1) then
            local mode = State.craftTargetMode or "Highest Map Best (Leg > Epic)"
            local chosenId = nil
            local bestScore = -1
            for _, item in ipairs(CraftableItems) do
                local okMap, mapOpen = safeGameCall(Meta.MapReached, d, item.map)
                local haveFrags = (type(d.frags) == "table" and tonumber(d.frags[item.map])) or 0
                if okMap and mapOpen and haveFrags >= item.frags then
                    local score = -1
                    if mode == "Highest Map Legendary" and item.r == 4 then
                        score = item.mapIndex * 100 + 40
                    elseif mode == "Highest Map Epic" and item.r == 3 then
                        score = item.mapIndex * 100 + 30
                    elseif mode == "Cheapest Common (Quest 25 Crafts)" and item.r == 1 then
                        score = 1000 - item.frags + item.mapIndex
                    elseif mode == "Highest Map Best (Leg > Epic)" and (item.r == 4 or item.r == 3) then
                        score = item.mapIndex * 100 + item.r * 10
                    end
                    if score > bestScore then
                        bestScore = score
                        chosenId = item.id
                    end
                end
            end
            if chosenId then
                invokeRemote("Gear", "craft", chosenId)
                task.wait(0.25)
            end
        end
    end
end)

-- Anti-Stall Watchdog Loop
spawnLoop(2.0, function() return State.antiStall end, function()
    local timeout = math.max(15, tonumber(State.antiStallSeconds) or 45)
    if (os.clock() - SessionStats.lastProgressAt) >= timeout then
        SessionStats.lastProgressAt = os.clock()
        SessionStats.resyncs += 1
        fireRemote("Resync")
        BattleState.storyEnded = false
        BattleState.raidEnded = false
        BattleState.raidReplayId = nil
        BattleState.raidAutoIn = nil
        BattleState.rushEnded = false
        BattleState.elemEnded = false
        BattleState.dungeonEnded = false
    end
end)

-- AFK Master Scheduler (Balanced Progress Rotation + Opportunistic Events + Sticky Fallback)
do
local lastGuildSchedCheckAt = 0
local rotationSlots = { "guild", "arena", "elem", "rush", "krampus", "raid", "dungeon", "story", "waves" }

local function getSchedulerFlags(prof)
    prof = prof or State.schedEventProfile or "Balanced Progress (All Modes)"
    local balanced = (prof == "Balanced Progress (All Modes)")
    local allDaily = (prof == "All Daily & World Events")
    local worldSecret = (prof == "World & Secret Boss Only")
    local guildElem = (prof == "Guild & Elemental Rush Only")
    return {
        balanced = balanced,
        doWorld = balanced or allDaily or worldSecret or State.autoWorldBoss,
        doSecret = balanced or allDaily or worldSecret or State.autoSecretBoss,
        doGuild = balanced or allDaily or guildElem or State.autoGuildAll,
        doRush = (balanced or allDaily or State.autoBossRush) and (prof ~= "Primary Farm Only") and (not worldSecret) and (not guildElem),
        doElem = balanced or allDaily or guildElem or State.autoElemAllDaily or State.autoElemRush,
        primary = State.schedPrimaryMode or "Endless Waves",
    }
end

local function isStoryPrimary(primary)
    return primary == "Selected Story" or primary == "Auto Story (Continue Highest)"
end

local function canRunBossRushNow(d, cfg)
    if not cfg.doRush then return false end
    if (not State.autoBossRush) and os.clock() < (Sched.rushRetryAt or 0) then
        return false
    end
    if State.autoBossRush and cfg.balanced and os.clock() < (Sched.rushRetryAt or 0) then
        return false
    end
    local okRest, left = safeGameCall(BossRush.RestLeft, d.rushClearAt, getNow())
    if not (okRest and (tonumber(left) or 0) <= 0) then
        return false
    end
    return checkBossRushPower(d, 1)
end

local function isSlotEnabledAndReady(slotName, d, cfg)
    if slotName == "guild" then
        if not cfg.doGuild or type(d.guild) ~= "string" or d.guild == "" or isModeOnCooldown("gboss") then
            return false
        end
        if type(lastGuildCache) == "table" and type(lastGuildCache.guild) == "table" and type(lastGuildCache.guild.boss) == "table" then
            if (tonumber(lastGuildCache.guild.boss.tries) or 0) <= 0 or lastGuildCache.guild.boss.dead then
                if (os.clock() - lastGuildSchedCheckAt) < 45 then
                    return false
                end
            end
        end
        return (os.clock() - lastGuildSchedCheckAt) >= 18
    elseif slotName == "arena" then
        if not State.autoArena or isModeOnCooldown("arena") then return false end
        if ArenaSeason and ArenaSeason.IsOn and ArenaSeason.IsOn() then
            if ArenaSeason.LevelOk and not ArenaSeason.LevelOk(d) then return false end
            if type(d.ar) == "table" and ArenaSeason.Tickets then
                local okTk, tks = safeGameCall(ArenaSeason.Tickets, d.ar, getNow())
                if okTk and (tonumber(tks) or 0) <= 0 then return false end
            end
        end
        return true
    elseif slotName == "elem" then
        if not cfg.doElem then return false end
        local nowClock = os.clock()
        for _, bossKey in ipairs(ElemRush.List or {}) do
            if (elemBossCooldownUntil[bossKey] or 0) <= nowClock then
                local okW, left = safeGameCall(ElemRush.WinsLeft, d, bossKey, getNow() / 86400)
                if okW and (tonumber(left) or 0) > 0 then
                    local okT, teamForBoss = safeGameCall(ElemRush.TeamOf, d, bossKey)
                    local okOk, teamValid = safeGameCall(ElemRush.TeamOk, d, bossKey, Elements, teamForBoss)
                    if okOk and teamValid and checkElemRushPower(d, bossKey, teamForBoss) then
                        return true
                    end
                end
            end
        end
        if State.autoElemRush and (elemBossCooldownUntil[State.elemBoss] or 0) <= nowClock and checkElemRushPower(d, State.elemBoss) then
            return true
        end
        return false
    elseif slotName == "rush" then
        return canRunBossRushNow(d, cfg)
    elseif slotName == "krampus" then
        if not (State.autoSoloKrampus or State.autoJoinKrampus or cfg.primary == "Krampus Winter Raid") then
            return false
        end
        if Pixelmas and Pixelmas.Active and not Pixelmas.Active(getNow()) then return false end
        if Raid.KrampusEnabled and Raid.KrampusEnabled.Get and Raid.KrampusEnabled:Get() == false then return false end
        return checkRaidPower(d, "krampus", State.krampusDiff)
    elseif slotName == "raid" then
        if not (State.autoSoloRaid or State.autoJoinRaid or cfg.primary == "Solo Raid") then return false end
        return checkRaidPower(d, State.raidBoss, State.raidDiff)
    elseif slotName == "dungeon" then
        if not (State.autoDungeonSolo or cfg.primary == "Solo Dungeon") then return false end
        return not isModeOnCooldown("dungeon")
    elseif slotName == "story" then
        return State.autoStory or isStoryPrimary(cfg.primary)
    elseif slotName == "waves" then
        return cfg.primary == "Endless Waves"
    end
    return false
end

local function hasOtherRotationWork(d, cfg, excludeSlot)
    for _, sName in ipairs(rotationSlots) do
        if sName ~= excludeSlot and sName ~= "waves" then
            if isSlotEnabledAndReady(sName, d, cfg) then
                return true
            end
        end
    end
    if cfg.doWorld and checkWorldBossReady(d, fetchWorldBossView(6.0)) then
        return true
    end
    return false
end

local function executeSlot(slotName, d, cfg)
    if slotName == "guild" then
        lastGuildSchedCheckAt = os.clock()
        return runGuildStep(d, true)
    elseif slotName == "arena" then
        return runArenaStep(d)
    elseif slotName == "elem" then
        if State.autoElemAllDaily or cfg.doElem then
            for _, bossKey in ipairs(ElemRush.List or {}) do
                if runElemRushBossStep(d, bossKey, true) then
                    return true
                end
            end
        end
        if State.autoElemRush then
            return runElemRushBossStep(d, State.elemBoss, false)
        end
        return false
    elseif slotName == "rush" then
        return runBossRushStep(d)
    elseif slotName == "krampus" then
        if State.autoJoinKrampus and not State.autoSoloKrampus and cfg.primary ~= "Krampus Winter Raid" then
            return runJoinRaidStep(d, "krampus", State.krampusDiff)
        end
        return runSoloRaidStep(d, "krampus", State.krampusDiff)
    elseif slotName == "raid" then
        if State.autoJoinRaid and not State.autoSoloRaid and cfg.primary ~= "Solo Raid" then
            return runJoinRaidStep(d)
        end
        return runSoloRaidStep(d)
    elseif slotName == "dungeon" then
        return runDungeonSoloStep(d)
    elseif slotName == "story" then
        local forceH = (cfg.primary == "Auto Story (Continue Highest)")
        local adv = BattleState.storyWin and (State.storyMode == "Next Stage")
        return Sched.enterStoryStep(d, adv, forceH)
    elseif slotName == "waves" then
        prepareWavesEntry()
        Sched.wavesUntil = os.clock() + 18
        LastSkipReason = "Endless Waves turn"
        return true
    end
    return false
end

local function runPrimaryFallbackStep(d, cfg)
    local p = cfg.primary
    if isStoryPrimary(p) or State.autoStory then
        local forceH = (p == "Auto Story (Continue Highest)")
        local adv = BattleState.storyWin and (State.storyMode == "Next Stage")
        return Sched.enterStoryStep(d, adv, forceH)
    elseif p == "Krampus Winter Raid" then
        return runSoloRaidStep(d, "krampus", State.krampusDiff)
    elseif p == "Solo Raid" then
        return runSoloRaidStep(d)
    elseif p == "Solo Dungeon" then
        return runDungeonSoloStep(d)
    end
    return false
end

spawnLoop(1.5, function() return State.autoAfkScheduler end, function()
    syncBattleModeFromGame()
    local d = getData()
    local cfg = getSchedulerFlags(State.schedEventProfile)

    -- 0. Handle Revive Offer or Ended Modals first
    if BattleState.reviveOffer then
        if State.autoReviveToken and (d.reviveTokens or 0) > 0 then
            local res = invokeRemote("Revive", "token")
            if type(res) == "table" and res.ok then
                BattleState.reviveOffer = nil
                return
            end
        end
        if State.autoRetryDefeat then
            local res = invokeRemote("Revive", "again")
            if type(res) == "table" and res.ok then
                BattleState.reviveOffer = nil
                return
            end
        end
    end

    if BattleState.rushChoice then
        local nextIdx = BattleState.rushBossIndex + 1
        local canNext, whyNext = checkBossRushPower(d, nextIdx)
        if BattleState.rushBossIndex >= State.bossRushStopAt or not canNext then
            if not canNext then LastSkipReason = whyNext end
            invokeRemote("Rush", "quit")
        else
            invokeRemote("Rush", "continue")
        end
        BattleState.rushChoice = false
        return
    end

    if BattleState.storyEnded then
        local storyWanted = isStoryPrimary(cfg.primary) or State.autoStory
        local worldReady = cfg.doWorld and checkWorldBossReady(d, fetchWorldBossView(6.0))
        local wantYield = worldReady
        if not wantYield then
            if cfg.balanced then
                wantYield = (Sched.storyRuns >= 2) and hasOtherRotationWork(d, cfg, "story")
            else
                wantYield = (not storyWanted) or hasOtherRotationWork(d, cfg, "story")
            end
        end
        if storyWanted and not wantYield then
            Sched.storyRuns += 1
            local forceH = (cfg.primary == "Auto Story (Continue Highest)")
            local adv = BattleState.storyWin and (forceH or State.storyMode == "Next Stage")
            if Sched.enterStoryStep(d, adv, forceH) then
                task.wait(0.6)
                return
            end
        end
        Sched.storyRuns = 0
        invokeRemote("Story", "leave")
        BattleState.storyEnded = false
        task.wait(0.35)
        syncBattleModeFromGame()
    elseif BattleState.raidEnded then
        local yieldRaid = cfg.balanced and hasOtherRotationWork(d, cfg, (State.autoSoloKrampus or cfg.primary == "Krampus Winter Raid") and "krampus" or "raid")
        if not yieldRaid and (State.autoSoloKrampus or cfg.primary == "Krampus Winter Raid" or State.autoSoloRaid or cfg.primary == "Solo Raid") then
            local bKey = (State.autoSoloKrampus or cfg.primary == "Krampus Winter Raid") and "krampus" or State.raidBoss
            local dIdx = (bKey == "krampus") and State.krampusDiff or State.raidDiff
            if runSoloRaidStep(d, bKey, dIdx) then
                return
            end
        end
        invokeRemote("Raid", "leave")
        BattleState.raidEnded = false
        BattleState.raidLobby = false
        BattleState.raidReplayId = nil
        BattleState.raidAutoIn = nil
        task.wait(0.35)
        syncBattleModeFromGame()
    elseif BattleState.rushEnded then
        invokeRemote("Rush", "leave")
        BattleState.rushEnded = false
        task.wait(0.35)
        syncBattleModeFromGame()
    elseif BattleState.elemEnded then
        invokeRemote("Elem", "leave")
        BattleState.elemEnded = false
        task.wait(0.35)
        syncBattleModeFromGame()
    elseif BattleState.dungeonEnded then
        invokeRemote("Dungeon", "leave")
        BattleState.dungeonEnded = false
        task.wait(0.35)
        syncBattleModeFromGame()
    elseif BattleState.gbossEnded then
        invokeRemote("Guild", "bossquit")
        BattleState.gbossEnded = false
        task.wait(0.35)
        syncBattleModeFromGame()
    elseif BattleState.arenaEnded then
        invokeRemote((ArenaSeason and ArenaSeason.IsOn()) and "ArenaSeason" or "Arena", "leave")
        BattleState.arenaEnded = false
        task.wait(0.35)
        syncBattleModeFromGame()
    end

    -- 1. Secret Boss Offer (always handle popup immediately)
    if cfg.doSecret and BattleState.secretOffer then
        local cmd = (State.secretBossMode == "Ignore") and "ignore" or "fight"
        invokeRemote("Secret", cmd)
        BattleState.secretOffer = false
        return
    end

    -- Hold/continue pending Raid lobby
    if BattleState.mode == "raid" and BattleState.raidLobby and (State.autoSoloKrampus or State.autoSoloRaid or cfg.primary == "Krampus Winter Raid" or cfg.primary == "Solo Raid") then
        if State.autoSoloKrampus or cfg.primary == "Krampus Winter Raid" then
            runSoloRaidStep(d, "krampus", State.krampusDiff)
        else
            runSoloRaidStep(d)
        end
        return
    end

    -- Do not interrupt non-waves/non-story active boss encounters
    if BattleState.mode ~= "waves" and BattleState.mode ~= "story" then
        return
    end

    -- 2. World Boss (Timed live spawn interrupt)
    if cfg.doWorld and runWorldBossStep(d) then
        task.wait(0.6)
        return
    end

    -- 3A. Balanced Progress Rotation (All Active Modes move fairly without getting stuck in 1 mode)
    if cfg.balanced then
        if BattleState.mode == "waves" and os.clock() < (Sched.wavesUntil or 0) and hasOtherRotationWork(d, cfg, "waves") then
            return
        end
        if BattleState.mode == "story" and (isStoryPrimary(cfg.primary) or State.autoStory) then
            local forceH = (cfg.primary == "Auto Story (Continue Highest)")
            if Sched.needsSelectedStorySwitch(forceH) then
                Sched.enterStoryStep(d, false, false)
                task.wait(0.6)
                return
            end
            -- Let current Story stage finish before rotating
            return
        end
        local nSlots = #rotationSlots
        for step = 0, nSlots - 1 do
            local idx = ((Sched.cursor - 1 + step) % nSlots) + 1
            local sName = rotationSlots[idx]
            if isSlotEnabledAndReady(sName, d, cfg) then
                if executeSlot(sName, d, cfg) then
                    Sched.cursor = (idx % nSlots) + 1
                    task.wait(0.6)
                    return
                end
            end
        end
        Sched.wavesUntil = 0
        runPrimaryFallbackStep(d, cfg)
        return
    end

    -- 3B. Priority Sweep Profiles (All Daily / World&Secret / Guild&Elem / Primary Only)
    if BattleState.mode == "story" and isStoryPrimary(cfg.primary) then
        local forceH = (cfg.primary == "Auto Story (Continue Highest)")
        if Sched.needsSelectedStorySwitch(forceH) then
            Sched.enterStoryStep(d, false, false)
            task.wait(0.6)
            return
        end
        -- Wait for Story stage completion unless World Boss already interrupted above
        return
    end

    if cfg.doGuild and type(d.guild) == "string" and d.guild ~= "" and (os.clock() - lastGuildSchedCheckAt) >= 18 then
        lastGuildSchedCheckAt = os.clock()
        if runGuildStep(d, true) then
            task.wait(0.6)
            return
        end
    end
    if canRunBossRushNow(d, cfg) and runBossRushStep(d) then
        task.wait(0.6)
        return
    end
    if cfg.doElem then
        for _, bossKey in ipairs(ElemRush.List or {}) do
            if runElemRushBossStep(d, bossKey, true) then
                task.wait(0.6)
                return
            end
        end
        if State.autoElemRush and runElemRushBossStep(d, State.elemBoss, false) then
            task.wait(0.6)
            return
        end
    end
    if State.autoSoloKrampus and runSoloRaidStep(d, "krampus", State.krampusDiff) then
        task.wait(0.6)
        return
    end
    if State.autoJoinKrampus and runJoinRaidStep(d, "krampus", State.krampusDiff) then
        task.wait(0.6)
        return
    end
    if State.autoSoloRaid and runSoloRaidStep(d) then
        task.wait(0.6)
        return
    end
    if State.autoJoinRaid and runJoinRaidStep(d) then
        task.wait(0.6)
        return
    end
    if State.autoDungeonSolo and runDungeonSoloStep(d) then
        task.wait(0.6)
        return
    end
    if State.autoArena and runArenaStep(d) then
        task.wait(0.6)
        return
    end

    runPrimaryFallbackStep(d, cfg)
end)
end

-- Global Cleanup Hook
getgenv().XLunaHUB_Cleanup = function()
    Running = false
    if Sched.cleanupAntiAfk then
        pcall(Sched.cleanupAntiAfk)
    end
    for _, c in ipairs(Connections) do
        pcall(function() c:Disconnect() end)
    end
    table.clear(Connections)
    for _, co in ipairs(Threads) do
        pcall(task.cancel, co)
    end
    table.clear(Threads)
    restoreIdentity()
    pcall(function()
        Window:Destroy()
    end)
end

-- Select first tab after initialization
restoreIdentity()
Window:SelectTab(1)
notify("XLunaHUB Ready", "Anime Pixel Legends loaded. Press LeftCTRL to toggle UI.", 4)
