-- AC8RealTimeRank: Display live Rank, S-Rank percentage, Time Bonus, and special
-- mission/ACE conditions underneath the top-left SCORE HUD in Ace Combat 8.

local generation = (ModRef:GetSharedVariable("AC8RealTimeRank.Generation") or 0) + 1
ModRef:SetSharedVariable("AC8RealTimeRank.Generation", generation)

local function current()
    return ModRef:GetSharedVariable("AC8RealTimeRank.Generation") == generation
end

local function valid(o)
    if o == nil then return false end
    local ok, res = pcall(function() return o:IsValid() end)
    return ok and res == true
end

local function log(msg)
    print("[AC8RealTimeRank] " .. tostring(msg) .. "\n")
end

local function getModDir()
    local info = debug.getinfo(1, "S")
    local scriptPath = info and info.source or ""
    if scriptPath:sub(1, 1) == "@" then
        scriptPath = scriptPath:sub(2)
    end
    return scriptPath:match("^(.*)[/\\]Scripts[/\\][^/\\]+$")
end

local modDir = getModDir()

local function loadConfig()
    local defaults = {
        UpdateIntervalMs = 200,
        IncludeTimeBonus = true,
        ShowDetailLine = true,
        ShowTgtLine = true,
        ShowSpecialLine = true,
        ShowRawScorePercent = false,
        FontSizeScale = 1.0,
        OverrideFontSize = 0,
        TextOutlineSize = 1,
        TopMargin = 14.0,
        LineSpacing = 4.0,
        UseDynamicRankColors = true,
        DebugLog = false,
    }
    if modDir then
        local chunk, err = loadfile(modDir .. "/config.lua")
        if chunk then
            local ok, cfg = pcall(chunk)
            if ok and type(cfg) == "table" then
                for k, v in pairs(cfg) do
                    defaults[k] = v
                end
                return defaults
            end
            log("Failed to execute config.lua: " .. tostring(cfg))
        elseif err then
            log("Could not load config.lua (" .. tostring(err) .. "), using defaults.")
        end
    end
    return defaults
end

local function loadMissionData()
    if modDir then
        local chunk, err = loadfile(modDir .. "/Scripts/mission_data.lua")
        if chunk then
            local ok, mod = pcall(chunk)
            if ok and type(mod) == "table" then
                return mod
            end
            error("Failed to execute Scripts/mission_data.lua: " .. tostring(mod))
        end
        error("Could not load Scripts/mission_data.lua: " .. tostring(err))
    end
    error("Could not determine mod directory for Scripts/mission_data.lua")
end

local config = loadConfig()
local M = loadMissionData()

local function dlog(msg)
    if config.DebugLog then
        log(msg)
    end
end

-- Register custom properties for exact engine internals (guarded by pcall + runtime sanity checks).
local customPropsRegistered = false
local function ensureCustomProperties()
    if customPropsRegistered then return end
    customPropsRegistered = true
    if type(RegisterCustomProperty) ~= "function" or type(PropertyTypes) ~= "table" then
        dlog("RegisterCustomProperty unavailable; falling back to UPROPERTY/UI heuristics.")
        return
    end
    pcall(function()
        RegisterCustomProperty({
            Name = "AC8RTR_PhaseIndex",
            Type = PropertyTypes.IntProperty,
            BelongsToClass = "/Script/Live.LiveCampaignGameMode",
            OffsetInternal = 0x58c,
        })
        RegisterCustomProperty({
            Name = "AC8RTR_CheckpointRestarts",
            Type = PropertyTypes.IntProperty,
            BelongsToClass = "/Script/Live.LiveCampaignGameMode",
            OffsetInternal = 0x828,
        })
        RegisterCustomProperty({
            Name = "AC8RTR_MissionId",
            Type = PropertyTypes.IntProperty,
            BelongsToClass = "/Script/Live.LiveUserDataManager",
            OffsetInternal = 0xf38,
        })
        dlog("Registered custom properties.")
    end)
end

-- Runtime DataTable synchronization so game updates automatically override embedded tables.
local syncedTables = {}
local CLEAR_RANK_ENUM = { [1] = "G", [2] = "F", [3] = "E", [4] = "D", [5] = "C", [6] = "B", [7] = "A", [8] = "S" }

local function syncDataTable(dt)
    if not current() or not valid(dt) then return end
    local fullName = dt:GetFullName()
    if fullName:find("Default__", 1, true) then return end
    local addr = dt:GetAddress()
    if syncedTables[addr] then return end

    pcall(function()
        local rowStruct = dt.RowStruct
        if not valid(rowStruct) then return end
        local structName = rowStruct:GetFName():ToString()

        if structName == "LiveCampaignClearRankBorderScoreTable" then
            local count = 0
            dt:ForEachRow(function(_, rowData)
                local patId = tonumber(rowData.RankPatternId)
                local mission = patId and M.Missions[patId]
                if mission and rowData.ClearRank then
                    local updated = {}
                    rowData.ClearRank:ForEach(function(_, elem)
                        local item = elem:get()
                        local rName = CLEAR_RANK_ENUM[tonumber(item.Rank)]
                        local val = tonumber(item.Value)
                        if rName and val then
                            updated[rName] = val
                        end
                    end)
                    if updated.S ~= nil then
                        mission.borders = updated
                        count = count + 1
                    end
                end
            end)
            if count > 0 then
                syncedTables[addr] = true
                dlog("Synced " .. count .. " rows from DT_CampaignClearRankBorderScore")
            end
        elseif structName == "LiveClearTimeBonusTable" then
            local count = 0
            dt:ForEachRow(function(_, rowData)
                local mid = tonumber(rowData.MissionId)
                local mission = mid and M.Missions[mid]
                if mission then
                    local maxB = tonumber(rowData.MaxTimeBonus)
                    local startS = tonumber(rowData.DeductionStartTime)
                    local endS = tonumber(rowData.DeductionEndTime)
                    if maxB and startS and endS then
                        mission.timeBonus = { max = maxB, startSec = startS, endSec = endS }
                        count = count + 1
                    end
                end
            end)
            if count > 0 then
                syncedTables[addr] = true
                dlog("Synced " .. count .. " rows from DT_ClearTimeBonus")
            end
        end
    end)
end

local function scanDataTables()
    if not current() then return end
    local tables = FindAllOf("DataTable")
    if not tables then return end
    for _, dt in pairs(tables) do
        syncDataTable(dt)
    end
end

-- Cached engine singletons & per-mission state
local gameInstance, statics, kismetText, diffManager, actorManager
local activeInfoAddr, activeWorldName
local uiBox, lineRank, lineNeed, lineTime, lineTgt, lineCp, lineSpecial
local lastAppliedText = { "", "", "", "", "", "" }
local warnedOnce = {}
local worldDataStatsCache = {}

local missionState = {
    completedPhaseTime = 0.0,
    lastPhaseElapsed = 0.0,
    lastPhaseIndex = nil,
    lastConfigAddr = nil,
    lastConfigLimit = 0.0,
    lastCpCount = 0,
    cpStartCompletedTime = 0.0,
    seenTgtAddrs = {},
    seenTgtTotal = 0,
    lastActivePhaseKey = nil,
}

local function warnOnce(tag, msg)
    if not warnedOnce[tag] then
        warnedOnce[tag] = true
        log(msg)
    end
end

local lastLoggedMissionKey = nil

local function resetMissionState()
    missionState.completedPhaseTime = 0.0
    missionState.lastPhaseElapsed = 0.0
    missionState.lastPhaseIndex = nil
    missionState.lastConfigAddr = nil
    missionState.lastConfigLimit = 0.0
    missionState.lastCpCount = 0
    missionState.cpStartCompletedTime = 0.0
    missionState.seenTgtAddrs = {}
    missionState.seenTgtTotal = 0
    missionState.lastActivePhaseKey = nil
    worldDataStatsCache = {}
    lastLoggedMissionKey = nil
end

local function clearWidgetRefs()
    activeInfoAddr = nil
    uiBox = nil
    lineRank = nil
    lineNeed = nil
    lineTime = nil
    lineTgt = nil
    lineCp = nil
    lineSpecial = nil
    lastAppliedText = { "", "", "", "", "", "" }
end

local function makeFText(str)
    if type(FText) == "function" then
        local ok, res = pcall(FText, str)
        if ok and res ~= nil then return res end
    end
    if not valid(kismetText) then
        kismetText = StaticFindObject("/Script/Engine.Default__KismetTextLibrary")
    end
    if valid(kismetText) then
        local ok, res = pcall(function()
            return kismetText:Conv_StringToText(str)
        end)
        if ok and res ~= nil then return res end
    end
    return nil
end

local function setTextBlockText(tb, idx, str)
    if not valid(tb) then return end
    if lastAppliedText[idx] == str then return end
    local ft = makeFText(str)
    if ft ~= nil then
        local ok = pcall(function() tb:SetText(ft) end)
        if ok then
            lastAppliedText[idx] = str
        end
    end
end

local function setTextBlockColor(tb, rgba)
    if not valid(tb) or not rgba then return end
    pcall(function()
        tb:SetColorAndOpacity({
            SpecifiedColor = { R = rgba[1], G = rgba[2], B = rgba[3], A = rgba[4] or 1.0 },
            ColorUseRule = 0,
        })
    end)
end

local function setWidgetVisibility(w, visible)
    if not valid(w) then return end
    -- ESlateVisibility: 0=Visible, 1=Collapsed, 2=Hidden, 3=HitTestInvisible, 4=SelfHitTestInvisible
    pcall(function()
        w:SetVisibility(visible and 3 or 1)
    end)
end

local function copyStyleFromScoreText(tb, scoreText, sizeScale)
    -- NOTE: UE4SS v3.0.1 crashes inside push_structproperty::lua_to_memory if a
    -- UScriptStruct userdata (like srcFont.OutlineSettings) is nested inside a Lua
    -- table passed to a UFunction. Only pass plain Lua values / plain tables here.
    pcall(function()
        local srcFont = scoreText.Font
        if srcFont then
            local baseSize = tonumber(srcFont.Size) or 28
            local newSize = (config.OverrideFontSize and config.OverrideFontSize > 0)
                and config.OverrideFontSize
                or math.max(12, math.floor(baseSize * (sizeScale or 1.0) + 0.5))

            local fontTbl = {
                Size = newSize,
                LetterSpacing = tonumber(srcFont.LetterSpacing) or 0,
                SkewAmount = tonumber(srcFont.SkewAmount) or 0,
            }

            local okFO, fo = pcall(function() return srcFont.FontObject end)
            if okFO and valid(fo) then
                fontTbl.FontObject = fo
            end
            local okFM, fm = pcall(function() return srcFont.FontMaterial end)
            if okFM and valid(fm) then
                fontTbl.FontMaterial = fm
            end
            local okTF, tf = pcall(function() return srcFont.TypefaceFontName:ToString() end)
            if okTF and type(tf) == "string" and tf ~= "" and tf ~= "None" then
                fontTbl.TypefaceFontName = FName(tf)
            end

            local okOL, osize = pcall(function() return tonumber(srcFont.OutlineSettings.OutlineSize) end)
            if okOL and osize and osize > 0 then
                local outlineTbl = { OutlineSize = osize }
                local okOC, oc = pcall(function() return srcFont.OutlineSettings.OutlineColor end)
                if okOC and oc then
                    outlineTbl.OutlineColor = {
                        R = tonumber(oc.R) or 0.0,
                        G = tonumber(oc.G) or 0.0,
                        B = tonumber(oc.B) or 0.0,
                        A = tonumber(oc.A) or 1.0,
                    }
                end
                fontTbl.OutlineSettings = outlineTbl
            elseif config.TextOutlineSize and config.TextOutlineSize > 0 then
                fontTbl.OutlineSettings = {
                    OutlineSize = math.floor(config.TextOutlineSize),
                    OutlineColor = { R = 0.0, G = 0.0, B = 0.0, A = 0.72 },
                }
            end

            tb:SetFont(fontTbl)
        end
    end)
    local hasShadow = false
    pcall(function()
        local so = scoreText.ShadowOffset
        local sc = scoreText.ShadowColorAndOpacity
        local scAlpha = sc and tonumber(sc.A) or 0.0
        if so and sc and scAlpha >= 0.1 then
            tb:SetShadowOffset({
                X = tonumber(so.X) or 0.0,
                Y = tonumber(so.Y) or 0.0,
            })
            tb:SetShadowColorAndOpacity({
                R = tonumber(sc.R) or 0.0,
                G = tonumber(sc.G) or 0.0,
                B = tonumber(sc.B) or 0.0,
                A = scAlpha,
            })
            hasShadow = true
        end
    end)
    if not hasShadow and config.TextOutlineSize and config.TextOutlineSize > 0 then
        pcall(function()
            tb:SetShadowOffset({ X = 1.5, Y = 1.5 })
            tb:SetShadowColorAndOpacity({ R = 0.0, G = 0.0, B = 0.0, A = 0.75 })
        end)
    end
    pcall(function()
        local co = scoreText.ColorAndOpacity
        if co and co.SpecifiedColor then
            local c = co.SpecifiedColor
            tb:SetColorAndOpacity({
                SpecifiedColor = {
                    R = tonumber(c.R) or 1.0,
                    G = tonumber(c.G) or 1.0,
                    B = tonumber(c.B) or 1.0,
                    A = tonumber(c.A) or 1.0,
                },
                ColorUseRule = tonumber(co.ColorUseRule) or 0,
            })
        end
    end)
end

local function findChildByName(panel, targetName)
    if not valid(panel) or not panel.GetChildrenCount then return nil end
    local cnt = panel:GetChildrenCount()
    for i = 0, cnt - 1 do
        local ch = panel:GetChildAt(i)
        if valid(ch) and ch:GetFName():ToString() == targetName then
            return ch
        end
    end
    return nil
end

local function ensureLine(box, outer, tbClass, name, scoreText, isFirst)
    local tb = findChildByName(box, name)
    local slot = nil
    if not valid(tb) then
        tb = StaticConstructObject(tbClass, outer, FName(name))
        if not valid(tb) then return nil end
        slot = box:AddChildToVerticalBox(tb)
    else
        pcall(function() slot = tb.Slot end)
    end
    copyStyleFromScoreText(tb, scoreText, config.FontSizeScale)
    if not isFirst then
        local targetSlot = valid(slot) and slot or nil
        if not targetSlot then
            pcall(function()
                if valid(tb.Slot) then targetSlot = tb.Slot end
            end)
        end
        if valid(targetSlot) then
            pcall(function()
                targetSlot:SetPadding({ Left = 0, Top = config.LineSpacing, Right = 0, Bottom = 0 })
            end)
        end
    end
    return tb
end

local function attachHudLines(infoWidget, scoreText)
    local vboxClass = StaticFindObject("/Script/UMG.VerticalBox")
    local canvasClass = StaticFindObject("/Script/UMG.CanvasPanel")
    local tbClass = StaticFindObject("/Script/UMG.TextBlock")
    if not valid(vboxClass) or not valid(tbClass) then
        warnOnce("umg_classes", "UMG classes (VerticalBox/TextBlock) not found.")
        return false
    end

    -- Walk up from ScoreText to locate the containing VerticalBox (or fallback to CanvasPanel).
    local targetVerticalBox, targetCanvas
    local cur = scoreText
    for _ = 1, 6 do
        local p = cur:GetParent()
        if not valid(p) then break end
        if not targetVerticalBox and p:IsA(vboxClass) then
            targetVerticalBox = p
        end
        if valid(canvasClass) and p:IsA(canvasClass) then
            targetCanvas = p
        end
        cur = p
    end

    local hostPanel = targetVerticalBox or targetCanvas
    if not valid(hostPanel) then
        warnOnce("host_panel", "Could not find parent VerticalBox or CanvasPanel for ScoreText.")
        return false
    end

    local outer = valid(infoWidget.WidgetTree) and infoWidget.WidgetTree or infoWidget

    -- Reuse existing AC8RTR_Box on hot-reload to avoid duplicates.
    local box = findChildByName(hostPanel, "AC8RTR_Box")
    if valid(box) then
        local legacyDetail = findChildByName(box, "AC8RTR_DetailLine")
        if valid(legacyDetail) then
            setWidgetVisibility(legacyDetail, false)
        end
        local legacyAce = findChildByName(box, "AC8RTR_AceLine")
        if valid(legacyAce) then
            setWidgetVisibility(legacyAce, false)
        end
        if targetVerticalBox then
            pcall(function()
                if valid(box.Slot) then
                    box.Slot:SetPadding({ Left = 0, Top = config.TopMargin, Right = 0, Bottom = 0 })
                end
            end)
        end
    else
        box = StaticConstructObject(vboxClass, outer, FName("AC8RTR_Box"))
        if not valid(box) then
            warnOnce("construct_fail", "StaticConstructObject failed for HUD container.")
            return false
        end
        if targetVerticalBox then
            local slot = targetVerticalBox:AddChildToVerticalBox(box)
            if valid(slot) then
                pcall(function() slot:SetPadding({ Left = 0, Top = config.TopMargin, Right = 0, Bottom = 0 }) end)
                pcall(function() slot:SetHorizontalAlignment(1) end) -- HAlign_Left
            end
        else
            local slot = targetCanvas:AddChildToCanvas(box)
            if valid(slot) then
                pcall(function()
                    slot:SetAutoSize(true)
                    slot:SetAnchors({ Minimum = { X = 0, Y = 0 }, Maximum = { X = 0, Y = 0 } })
                    slot:SetPosition({ X = 120, Y = 220 })
                end)
            end
        end
        dlog("Attached AC8RTR_Box to " .. hostPanel:GetFName():ToString())
    end

    local tb1 = ensureLine(box, outer, tbClass, "AC8RTR_RankLine", scoreText, true)
    local tb2 = ensureLine(box, outer, tbClass, "AC8RTR_NeedLine", scoreText, false)
    local tb3 = ensureLine(box, outer, tbClass, "AC8RTR_TimeLine", scoreText, false)
    local tb4 = ensureLine(box, outer, tbClass, "AC8RTR_TgtLine", scoreText, false)
    local tb5 = ensureLine(box, outer, tbClass, "AC8RTR_CpLine", scoreText, false)
    local tb6 = ensureLine(box, outer, tbClass, "AC8RTR_SpecialLine", scoreText, false)
    if not valid(tb1) or not valid(tb2) or not valid(tb3) or not valid(tb4)
        or not valid(tb5) or not valid(tb6) then
        warnOnce("construct_fail", "StaticConstructObject failed for HUD text lines.")
        return false
    end

    setWidgetVisibility(box, true)
    uiBox = box
    lineRank = tb1
    lineNeed = tb2
    lineTime = tb3
    lineTgt = tb4
    lineCp = tb5
    lineSpecial = tb6
    return true
end

local RANK_COLORS = {
    S = { 1.00, 0.58, 0.02, 1.0 }, -- Rich Gold
    A = { 0.04, 0.72, 1.00, 1.0 }, -- Electric Cyan
    B = { 0.08, 0.95, 0.30, 1.0 }, -- Bright Emerald
    C = { 1.00, 0.78, 0.04, 1.0 }, -- Vivid Yellow
    D = { 1.00, 0.28, 0.02, 1.0 }, -- Bold Orange
    E = { 1.00, 0.08, 0.06, 1.0 }, -- Alert Red
}

local COLOR_NEED       = { 1.00, 0.42, 0.04, 1.0 } -- Vibrant Amber-Orange (points needed for S)
local COLOR_S_OK       = { 1.00, 0.58, 0.02, 1.0 } -- Gold (S-Rank reached)
local COLOR_TIME_SAFE  = { 0.08, 0.82, 0.95, 1.0 } -- Crisp Cyan (full bonus >60s left)
local COLOR_TIME_WARN  = { 1.00, 0.62, 0.03, 1.0 } -- Vivid Amber (<60s to decay or decaying)
local COLOR_ALERT      = { 1.00, 0.10, 0.06, 1.0 } -- Alert Red (expired / <60s to 0 / CP penalty)
local COLOR_TGT_NORMAL = { 0.92, 0.96, 1.00, 1.0 } -- Crisp Tactical White (active TGT count)
local COLOR_TGT_CLEAR  = { 0.08, 0.95, 0.30, 1.0 } -- Bright Emerald (all TGTs cleared)
local COLOR_SPECIAL    = { 0.12, 0.68, 1.00, 1.0 } -- Sky Cyan (special mission quota/info)
local COLOR_ACE        = { 1.00, 0.36, 0.04, 1.0 } -- Vivid Orange-Amber (ACE warning)

local function getMissionId(worldName)
    local idFromWorld = M.matchMissionIdFromWorldName(worldName)
    local idFromMgr = nil
    pcall(function()
        if valid(gameInstance) and valid(gameInstance.UserDataManager_) then
            local v = tonumber(gameInstance.UserDataManager_.AC8RTR_MissionId)
            if v and v >= 1 and v <= 31 and math.floor(v) == v then
                idFromMgr = v
            end
        end
    end)
    if idFromMgr and M.Missions[idFromMgr] then
        return idFromMgr
    end
    return idFromWorld
end

local function getDifficulty()
    if not valid(diffManager) or diffManager:GetFullName():find("Default__", 1, true) then
        diffManager = nil
        local list = FindAllOf("LiveDifficultyManager")
        if list then
            for _, obj in pairs(list) do
                if valid(obj) and not obj:GetFullName():find("Default__", 1, true) then
                    diffManager = obj
                    break
                end
            end
        end
    end
    if valid(diffManager) then
        local ok, d = pcall(function() return tonumber(diffManager.CurrentDifficulty) end)
        if ok and d and d >= 1 and d <= 6 then
            return d
        end
    end
    return 3 -- Default Normal
end

local function getActorManager(world)
    local worldAddr = valid(world) and world:GetAddress() or nil
    if valid(actorManager) and not actorManager:GetFullName():find("Default__", 1, true) then
        if worldAddr then
            local okW, mgrWorld = pcall(function() return actorManager:GetWorld() end)
            if not okW or not valid(mgrWorld) or mgrWorld:GetAddress() ~= worldAddr then
                actorManager = nil
            end
        end
    else
        actorManager = nil
    end

    if not valid(actorManager) then
        local list = FindAllOf("LiveActorManager")
        if list then
            for _, obj in pairs(list) do
                if valid(obj) and not obj:GetFullName():find("Default__", 1, true) then
                    if not worldAddr then
                        actorManager = obj
                        break
                    end
                    local okW, ow = pcall(function() return obj:GetWorld() end)
                    if okW and valid(ow) and ow:GetAddress() == worldAddr then
                        actorManager = obj
                        break
                    end
                end
            end
        end
    end

    return actorManager
end

local function getWorldDataStats(wd)
    if not valid(wd) then return 0, 0 end
    local addr = wd:GetAddress()
    local cached = worldDataStatsCache[addr]
    if cached then
        return cached.unitCount, cached.tgtCount
    end

    local unitCount = 0
    local tgtCount = 0

    local function isTgtMark(tm)
        return tm == 1 or tm == 5
    end

    pcall(function()
        local units = wd.UnitDescList
        if not units then return end
        units:ForEach(function(_, uElem)
            local okU, uDesc = pcall(function() return uElem:get() end)
            if not okU or not uDesc then return end
            unitCount = unitCount + 1

            pcall(function()
                local aiList = uDesc.AIObjectDescList
                if not aiList then return end
                aiList:ForEach(function(_, aElem)
                    local okA, aiDesc = pcall(function() return aElem:get() end)
                    if not okA or not aiDesc then return end

                    local okT, tm = pcall(function() return tonumber(aiDesc.TargetMarkType) end)
                    local okB, sb = pcall(function() return aiDesc.bShowHUDBox end)
                    local showBox = (not okB) or (sb ~= false)
                    if okT and isTgtMark(tm) and showBox then
                        tgtCount = tgtCount + 1
                    end

                    pcall(function()
                        local children = aiDesc.ChildAIObjectDescs
                        if not children then return end
                        children:ForEach(function(_, cElem)
                            local okC, cDesc = pcall(function() return cElem:get() end)
                            if not okC or not cDesc then return end
                            pcall(function()
                                local cTm = tonumber(cDesc.Data.TargetMarkType)
                                if isTgtMark(cTm) then
                                    tgtCount = tgtCount + 1
                                end
                            end)
                            pcall(function()
                                local gList = cDesc.GrandChildrens
                                if not gList then return end
                                gList:ForEach(function(_, gElem)
                                    local okG, gDesc = pcall(function() return gElem:get() end)
                                    if not okG or not gDesc then return end
                                    pcall(function()
                                        local gTm = tonumber(gDesc.Data.TargetMarkType)
                                        if isTgtMark(gTm) then
                                            tgtCount = tgtCount + 1
                                        end
                                    end)
                                end)
                            end)
                        end)
                    end)
                end)
            end)
        end)
    end)

    worldDataStatsCache[addr] = { unitCount = unitCount, tgtCount = tgtCount }
    return unitCount, tgtCount
end

local function inspectSpawnerPhases(world, mgr)
    local phaseInfo = {
        hasPhaseInfo = false,
        activePhaseKey = nil,
        currentPhaseNum = 0,
        totalCombatPhases = 0,
        futurePhases = 0,
        isFinalPhase = false,
        activeWdTgtTotal = 0,
        rawWaitingAddrs = {},
    }

    local spawner = nil
    if valid(mgr) then
        pcall(function()
            local s = mgr.CachedUnitSpawner
            if valid(s) then spawner = s end
        end)
    end
    if not valid(spawner) then
        pcall(function()
            local wAddr = valid(world) and world:GetAddress() or nil
            local list = FindAllOf("LiveUnitSpawner")
            if not list then return end
            for _, obj in pairs(list) do
                if valid(obj) and not obj:GetFullName():find("Default__", 1, true) then
                    local okW, ow = pcall(function() return obj:GetWorld() end)
                    if not wAddr or (okW and valid(ow) and ow:GetAddress() == wAddr) then
                        spawner = obj
                        break
                    end
                end
            end
        end)
    end
    if not valid(spawner) then
        return phaseInfo
    end

    local endedCount = 0
    local activeCount = 0
    local futureCount = 0
    local activeKeys = {}

    pcall(function()
        local phases = spawner.Phases
        if not phases then return end
        phases:ForEach(function(k, v)
            local okP, phase = pcall(function() return v:get() end)
            if not okP or not phase then return end

            local isGlobal = false
            local ignoreResults = false
            pcall(function() isGlobal = (phase.bGlobal == true) end)
            pcall(function() ignoreResults = (phase.bIgnoreInResults == true) end)
            if isGlobal or ignoreResults then return end

            local keyStr = ""
            pcall(function() keyStr = k:get():ToString() end)

            local isInit = false
            local isEnded = false
            pcall(function() isInit = (phase.bInitialize == true) end)
            pcall(function() isEnded = (phase.bEnded == true) end)

            local wd = nil
            pcall(function() wd = phase.WorldData end)
            local uCnt, wdTgt = getWorldDataStats(wd)
            if not isInit and uCnt == 0 then
                return
            end

            if isEnded then
                endedCount = endedCount + 1
            elseif isInit then
                activeCount = activeCount + 1
                activeKeys[#activeKeys + 1] = keyStr
                phaseInfo.activeWdTgtTotal = phaseInfo.activeWdTgtTotal + wdTgt

                pcall(function()
                    local manip = phase.ManipulableObjects
                    local aiObjs = manip and manip.AIObjectList
                    if not aiObjs then return end
                    aiObjs:ForEach(function(_, elem)
                        local okE, obj = pcall(function() return elem:get() end)
                        if not okE or not valid(obj) then return end
                        pcall(function()
                            if obj:IsTGT() == true and obj:IsActivated() ~= true and obj:IsAlive() == true then
                                local okB, sb = pcall(function() return obj.bShowHUDBox end)
                                local showBox = (not okB) or (sb == true)
                                if showBox then
                                    local addr = obj:GetAddress()
                                    phaseInfo.rawWaitingAddrs[addr] = true
                                end
                            end
                        end)
                    end)
                end)
            else
                futureCount = futureCount + 1
            end
        end)
    end)

    local totalCombatPhases = endedCount + activeCount + futureCount
    if totalCombatPhases > 0 then
        phaseInfo.hasPhaseInfo = true
        phaseInfo.totalCombatPhases = totalCombatPhases
        phaseInfo.currentPhaseNum = math.min(totalCombatPhases, endedCount + 1)
        phaseInfo.futurePhases = futureCount
        phaseInfo.isFinalPhase = (futureCount == 0)
        if #activeKeys > 0 then
            table.sort(activeKeys)
            phaseInfo.activePhaseKey = table.concat(activeKeys, "+")
        end
    end

    return phaseInfo
end

local function countMissionTargets(world)
    local mgr = getActorManager(world)
    local pInfo = inspectSpawnerPhases(world, mgr)

    if pInfo.activePhaseKey and missionState.lastActivePhaseKey and pInfo.activePhaseKey ~= missionState.lastActivePhaseKey then
        missionState.seenTgtAddrs = {}
        missionState.seenTgtTotal = 0
    end
    if pInfo.activePhaseKey then
        missionState.lastActivePhaseKey = pInfo.activePhaseKey
    end

    local aliveCount = 0
    local aliveAddrs = {}

    local function inspectObj(obj)
        if not valid(obj) then return end
        local addr = obj:GetAddress()
        local isTgt = (obj:IsTGT() == true)
        if isTgt then
            local isAct = (obj:IsActivated() == true)
            local isAlive = (obj:IsAlive() == true)
            local okB, sb = pcall(function() return obj.bShowHUDBox end)
            local showBox = (not okB) or (sb == true)
            if isAct and isAlive and showBox then
                if not aliveAddrs[addr] then
                    aliveAddrs[addr] = true
                    aliveCount = aliveCount + 1
                    if not missionState.seenTgtAddrs[addr] then
                        missionState.seenTgtAddrs[addr] = true
                        missionState.seenTgtTotal = missionState.seenTgtTotal + 1
                    end
                end
            end
        elseif missionState.seenTgtAddrs[addr] then
            if obj:IsActivated() == true and obj:IsAlive() == true then
                missionState.seenTgtAddrs[addr] = nil
                missionState.seenTgtTotal = math.max(0, missionState.seenTgtTotal - 1)
            end
        end
    end

    local scanned = false
    if valid(mgr) then
        pcall(function()
            local arr = mgr.CachedAIGameObjects
            if arr then
                arr:ForEach(function(_, elem)
                    local okE, obj = pcall(function() return elem:get() end)
                    if okE and obj then
                        pcall(inspectObj, obj)
                    end
                end)
                scanned = true
            end
        end)
    end

    if not scanned then
        pcall(function()
            local list = FindAllOf("LiveAIGameObject")
            if not list then return end
            local wAddr = valid(world) and world:GetAddress() or nil
            for _, obj in pairs(list) do
                if valid(obj) and not obj:GetFullName():find("Default__", 1, true) then
                    local okW, ow = pcall(function() return obj:GetWorld() end)
                    if not wAddr or (okW and valid(ow) and ow:GetAddress() == wAddr) then
                        pcall(inspectObj, obj)
                    end
                end
            end
        end)
    end

    local waitingInstCount = 0
    for addr, _ in pairs(pInfo.rawWaitingAddrs) do
        if not missionState.seenTgtAddrs[addr] then
            waitingInstCount = waitingInstCount + 1
        end
    end

    local total = math.max(missionState.seenTgtTotal, aliveCount)
    local wdRemain = math.max(0, (pInfo.activeWdTgtTotal or 0) - total)
    local waitCount = math.max(waitingInstCount, wdRemain)
    return aliveCount, total, waitCount, pInfo
end

local function isWidgetVisible(w)
    if not valid(w) then return false end
    local okVis, isVis = pcall(function() return w:IsVisible() end)
    if okVis and isVis == false then
        return false
    end
    local ok, vis = pcall(function() return tonumber(w:GetVisibility()) end)
    if not ok or vis == 1 or vis == 2 then
        return false
    end
    local okP, parent = pcall(function() return w:GetParent() end)
    if okP and valid(parent) then
        local okPV, pvis = pcall(function() return tonumber(parent:GetVisibility()) end)
        if okPV and (pvis == 1 or pvis == 2) then
            return false
        end
    end
    return true
end

local function readWidgetNumber(w)
    if not valid(w) then return nil, nil end
    local ok, txt = pcall(function() return w:GetText():ToString() end)
    if ok and type(txt) == "string" then
        return M.parseScoreText(txt), txt
    end
    return nil, nil
end

local function readLiveScore(infoWidget)
    local priv = infoWidget.PrivateScoreText
    local stxt = infoWidget.ScoreText

    -- Standard campaign missions show live score digits in ULiveMissionInfoWidget::PrivateScoreText
    -- (PrivateScore is only the static "SCORE : " label), while ScoreText holds placeholder "100000"
    -- unless in Extermination / Team-Score phases.
    if isWidgetVisible(priv) then
        local val = readWidgetNumber(priv)
        if val ~= nil then return val, "PrivateScoreText" end
    end
    if isWidgetVisible(stxt) then
        local val = readWidgetNumber(stxt)
        if val ~= nil then return val, "ScoreText" end
    end

    -- Fallback during HUD fade transitions
    local pVal, pRaw = readWidgetNumber(priv)
    local sVal, sRaw = readWidgetNumber(stxt)
    if pVal ~= nil and pRaw ~= "100000" then
        return pVal, "PrivateScoreText(fb)"
    end
    if sVal ~= nil and sRaw ~= "100000" then
        return sVal, "ScoreText(fb)"
    end
    return pVal or sVal or 0, "None"
end

local function updateAndTrackMission(infoWidget, controller, worldName)
    local world = controller:GetWorld()
    local curWorldName = valid(world) and world:GetFullName() or worldName or ""
    if curWorldName ~= activeWorldName then
        activeWorldName = curWorldName
        resetMissionState()
        dlog("World changed: " .. curWorldName)
    end

    local difficulty = getDifficulty()
    if difficulty == 6 then -- FreeFlight
        setWidgetVisibility(uiBox, false)
        return
    end

    local missionId = getMissionId(curWorldName)
    local mission = missionId and M.Missions[missionId]
    if not mission then
        setWidgetVisibility(uiBox, false)
        return
    end

    setWidgetVisibility(uiBox, true)

    -- 1. Live Score (auto-select PrivateScore vs ScoreText based on widget visibility)
    local score, scoreSrc = readLiveScore(infoWidget)

    -- 2. GameMode: Checkpoint restarts & Phase / MissionConfig tracking
    local gameMode = valid(world) and world.AuthorityGameMode or nil
    local cpCount = 0
    local phaseIdx = nil
    local limitTime = 0.0
    local configAddr = nil

    if valid(gameMode) then
        pcall(function()
            local cp = tonumber(gameMode.AC8RTR_CheckpointRestarts)
            if cp and cp >= 0 and cp <= 20 and math.floor(cp) == cp then
                cpCount = cp
            end
        end)
        pcall(function()
            local ph = tonumber(gameMode.AC8RTR_PhaseIndex)
            if ph and ph >= 0 and ph <= 50 and math.floor(ph) == ph then
                phaseIdx = ph
            end
        end)
        pcall(function()
            local mc = gameMode.MissionConfig
            if valid(mc) then
                configAddr = mc:GetAddress()
                limitTime = tonumber(mc.MissionLimitTime) or 0.0
            end
        end)
    end

    -- Handle checkpoint restart snapshot vs phase transition
    if cpCount > missionState.lastCpCount then
        missionState.completedPhaseTime = missionState.cpStartCompletedTime
        missionState.lastPhaseElapsed = 0.0
        missionState.lastCpCount = cpCount
        missionState.seenTgtAddrs = {}
        missionState.seenTgtTotal = 0
        missionState.lastActivePhaseKey = nil
    end

    local phaseAdvanced = false
    if phaseIdx ~= nil and missionState.lastPhaseIndex ~= nil and phaseIdx > missionState.lastPhaseIndex then
        phaseAdvanced = true
    elseif configAddr ~= nil and missionState.lastConfigAddr ~= nil and configAddr ~= missionState.lastConfigAddr then
        phaseAdvanced = true
    end

    if phaseAdvanced then
        missionState.completedPhaseTime = missionState.completedPhaseTime + missionState.lastPhaseElapsed
        missionState.cpStartCompletedTime = missionState.completedPhaseTime
        missionState.lastPhaseElapsed = 0.0
        missionState.seenTgtAddrs = {}
        missionState.seenTgtTotal = 0
        missionState.lastActivePhaseKey = nil
    end

    if phaseIdx ~= nil then missionState.lastPhaseIndex = phaseIdx end
    if configAddr ~= nil then missionState.lastConfigAddr = configAddr end
    if limitTime > 0 then missionState.lastConfigLimit = limitTime end

    -- 3. Parse countdown timer to compute elapsed clearTime
    -- In ULiveTimerAndGauge, TimeText is the static "TIME:" label and RemainingTimeText holds "MM:SS:cc".
    local remainingSec = nil
    local timerRaw = "nil"
    local tg = infoWidget.TimerAndGauge
    if valid(tg) then
        local timerWidget = (valid(tg.RemainingTimeText) and tg.RemainingTimeText) or tg.TimeText
        if valid(timerWidget) then
            local ok, tstr = pcall(function() return timerWidget:GetText():ToString() end)
            if ok and type(tstr) == "string" then
                timerRaw = tstr
                remainingSec = M.parseTimerText(tstr)
            end
        end
        if remainingSec == nil and valid(tg.TimeText) and timerWidget ~= tg.TimeText then
            local ok, tstr = pcall(function() return tg.TimeText:GetText():ToString() end)
            if ok and type(tstr) == "string" then
                local parsed = M.parseTimerText(tstr)
                if parsed ~= nil then
                    timerRaw = tstr
                    remainingSec = parsed
                end
            end
        end
    end

    local effectiveLimit = (limitTime > 0) and limitTime or missionState.lastConfigLimit
    local phaseElapsed = 0.0
    if remainingSec ~= nil and effectiveLimit > 0 and remainingSec <= effectiveLimit + 1.0 then
        phaseElapsed = math.max(0.0, effectiveLimit - remainingSec)
        missionState.lastPhaseElapsed = phaseElapsed
    else
        phaseElapsed = missionState.lastPhaseElapsed
    end

    local clearTime = missionState.completedPhaseTime + phaseElapsed
    local timeBonus = M.calcTimeBonus(mission.timeBonus, clearTime)
    local cpMult = M.calcCheckpointMultiplier(cpCount)
    local evalScore = config.IncludeTimeBonus and M.calcRankScore(score, timeBonus, cpCount) or score
    local rank, pct, need = M.evaluateRank(mission.borders, evalScore)
    local sBorder = mission.borders.S or 0

    local tgtAlive, tgtTotal, tgtWait, phaseInfo = 0, 0, 0, nil
    if config.ShowTgtLine and mission.id ~= 1 then
        tgtAlive, tgtTotal, tgtWait, phaseInfo = countMissionTargets(world)
    end

    local phaseLogTag = "-"
    if phaseInfo and phaseInfo.hasPhaseInfo then
        if phaseInfo.futurePhases > 0 then
            phaseLogTag = string.format("P%d/%d", phaseInfo.currentPhaseNum, phaseInfo.totalCombatPhases)
        elseif phaseInfo.totalCombatPhases > 1 then
            phaseLogTag = string.format("P%d/%dF", phaseInfo.currentPhaseNum, phaseInfo.totalCombatPhases)
        else
            phaseLogTag = "F"
        end
    end

    local mKey = string.format("%s|%d|%s|%.0f|%d|%d/%d+%d|%s",
        mission.code, difficulty, scoreSrc, effectiveLimit, score, tgtAlive, tgtTotal, tgtWait, phaseLogTag)
    if lastLoggedMissionKey ~= mKey then
        lastLoggedMissionKey = mKey
        dlog(string.format("Mission=%s(%d) Difficulty=%d(%s) ScoreSrc=%s Score=%d Limit=%.0fs TimerRaw=%s TGT=%d/%d Wait=%d Phase=%s",
            mission.code, mission.id, difficulty, M.DifficultyNames[difficulty] or "?", scoreSrc, score, effectiveLimit, timerRaw, tgtAlive, tgtTotal, tgtWait, phaseLogTag))
    end

    -- 4. Format Line 1: Rank + % vs S
    local line1
    if mission.id == 1 then
        line1 = "RANK  : S  AUTO"
    else
        line1 = string.format("RANK  : %s  %.1f%%", rank, pct)
        if config.IncludeTimeBonus and config.ShowRawScorePercent and sBorder > 0 then
            line1 = line1 .. string.format("  (RAW %.1f%%)", (score / sBorder) * 100.0)
        end
    end

    setTextBlockText(lineRank, 1, line1)
    if config.UseDynamicRankColors then
        setTextBlockColor(lineRank, RANK_COLORS[rank] or RANK_COLORS.E)
    end

    -- 5. Format Line 2: Points Needed for S (or Surplus once S is reached)
    if config.ShowDetailLine and mission.id ~= 1 then
        setWidgetVisibility(lineNeed, true)
        if need > 0 then
            setTextBlockText(lineNeed, 2, string.format("NEED  : %s  (%s / %s)",
                M.formatNumber(need), M.formatNumber(evalScore), M.formatNumber(sBorder)))
            setTextBlockColor(lineNeed, COLOR_NEED)
        else
            local surplus = math.max(0, evalScore - sBorder)
            setTextBlockText(lineNeed, 2, string.format("S-RANK: REACHED  (+%s)", M.formatNumber(surplus)))
            setTextBlockColor(lineNeed, COLOR_S_OK)
        end
    else
        setWidgetVisibility(lineNeed, false)
    end

    -- 6. Format Line 3: Remaining Time Bonus Window & Live Value
    if config.ShowDetailLine and mission.id ~= 1 then
        setWidgetVisibility(lineTime, true)
        local tb = mission.timeBonus
        local timeText, timeColor
        if tb.max <= 0 then
            timeText = "BONUS : +0  (NO TIME BONUS)"
            timeColor = COLOR_TIME_SAFE
        elseif clearTime <= tb.startSec then
            local fullLeft = math.max(0, math.floor(tb.startSec - clearTime))
            timeText = string.format("FULL  : %s LEFT  (+%s)", M.formatTime(fullLeft), M.formatNumber(timeBonus))
            timeColor = (fullLeft <= 60) and COLOR_TIME_WARN or COLOR_TIME_SAFE
        elseif clearTime < tb.endSec then
            local zeroLeft = math.max(0, math.floor(tb.endSec - clearTime))
            timeText = string.format("DECAY : %s TO 0  (+%s)", M.formatTime(zeroLeft), M.formatNumber(timeBonus))
            timeColor = (zeroLeft <= 60) and COLOR_ALERT or COLOR_TIME_WARN
        else
            timeText = "BONUS : EXPIRED  (+0)"
            timeColor = COLOR_ALERT
        end
        setTextBlockText(lineTime, 3, timeText)
        setTextBlockColor(lineTime, timeColor)
    else
        setWidgetVisibility(lineTime, false)
    end

    -- 7. Format Line 4: Live TGT Remaining / Total + Pending Waves + Phase Progress
    if config.ShowTgtLine and mission.id ~= 1 and (tgtTotal > 0 or tgtWait > 0) then
        setWidgetVisibility(lineTgt, true)
        local baseText
        if tgtAlive == 0 and tgtWait == 0 and tgtTotal > 0 then
            baseText = string.format("TGT   : 0 / %d  (ALL CLEAR)", tgtTotal)
        elseif tgtWait > 0 then
            baseText = string.format("TGT   : %d / %d (+%d WAIT)", tgtAlive, tgtTotal, tgtWait)
        else
            baseText = string.format("TGT   : %d / %d", tgtAlive, tgtTotal)
        end

        local phaseTag = ""
        if phaseInfo and phaseInfo.hasPhaseInfo then
            if phaseInfo.futurePhases > 0 then
                phaseTag = string.format("  [P%d/%d]", phaseInfo.currentPhaseNum, phaseInfo.totalCombatPhases)
            elseif phaseInfo.totalCombatPhases > 1 then
                phaseTag = string.format("  [P%d/%d FINAL]", phaseInfo.currentPhaseNum, phaseInfo.totalCombatPhases)
            else
                phaseTag = "  [FINAL]"
            end
        end

        local tgtColor
        local isFinal = (not phaseInfo) or (not phaseInfo.hasPhaseInfo) or phaseInfo.isFinalPhase
        if tgtAlive == 0 and tgtWait == 0 and tgtTotal > 0 then
            tgtColor = COLOR_TGT_CLEAR
        elseif tgtAlive == 1 and tgtWait == 0 and isFinal and need > 0 then
            tgtColor = COLOR_ALERT
        elseif tgtAlive == 1 or (tgtAlive <= 3 and tgtWait == 0 and tgtTotal > 3) then
            tgtColor = COLOR_TIME_WARN
        else
            tgtColor = COLOR_TGT_NORMAL
        end

        setTextBlockText(lineTgt, 4, baseText .. phaseTag)
        setTextBlockColor(lineTgt, tgtColor)
    else
        setWidgetVisibility(lineTgt, false)
    end

    -- 8. Format Line 5: Checkpoint Penalty (shown only when cpCount > 0)
    if config.ShowDetailLine and cpCount > 0 then
        setWidgetVisibility(lineCp, true)
        local penPct = math.min(cpCount, 3) * 10
        local maxTag = (cpCount >= 3) and " MAX" or ""
        setTextBlockText(lineCp, 5, string.format("RETRY : CP x%d  (-%d%%%s)", cpCount, penPct, maxTag))
        setTextBlockColor(lineCp, COLOR_ALERT)
    else
        setWidgetVisibility(lineCp, false)
    end

    -- 9. Format Line 6: Special Mission Conditions / Extermination Quotas
    local diffKey = M.DifficultyKeys[difficulty] or "Normal"
    local diffName = M.DifficultyNames[difficulty] or "NORMAL"
    if config.ShowSpecialLine and mission.special then
        local sp = mission.special
        local specText
        if sp.kind == "Extermination" and sp.quotas and sp.quotas[diffKey] then
            local q = sp.quotas[diffKey]
            if q.p2Pass then
                specText = string.format("QUOTA : [%s] P1 %s (S %s) / P2 %s (S %s)",
                    diffName, M.formatNumber(q.pass), M.formatNumber(q.phS),
                    M.formatNumber(q.p2Pass), M.formatNumber(q.p2S))
            elseif q.pass == q.phS then
                specText = string.format("QUOTA : [%s] %s", diffName, M.formatNumber(q.pass))
            else
                specText = string.format("QUOTA : [%s] PASS %s / S %s",
                    diffName, M.formatNumber(q.pass), M.formatNumber(q.phS))
            end
        else
            specText = "SPEC  : " .. sp.label
        end
        setWidgetVisibility(lineSpecial, true)
        setTextBlockText(lineSpecial, 6, specText)
        setTextBlockColor(lineSpecial, (difficulty == 5) and COLOR_ACE or COLOR_SPECIAL)
    else
        setWidgetVisibility(lineSpecial, false)
    end
end

local function tick()
    if not current() then return end
    ensureCustomProperties()

    if not valid(gameInstance) then
        local gi = FindFirstOf("BP_LiveGameInstance_C") or FindFirstOf("LiveGameInstance")
        if valid(gi) and not gi:GetFullName():find("Default__", 1, true) then
            gameInstance = gi
        end
    end
    if not valid(gameInstance) then
        clearWidgetRefs()
        return
    end

    if not valid(statics) then
        statics = StaticFindObject("/Script/Engine.Default__GameplayStatics")
    end
    if not valid(statics) then return end

    local controller = statics:GetPlayerController(gameInstance, 0)
    if not valid(controller) or not controller:IsLocalController() then
        clearWidgetRefs()
        return
    end

    local hud = controller:GetHUD()
    if not valid(hud) or not hud:IsA("/Script/Live.LiveHUD") then
        clearWidgetRefs()
        return
    end

    local forEach = hud.ForEachWidget
    if not valid(forEach) then
        clearWidgetRefs()
        return
    end

    local infoWidget = forEach.InfoWidget
    if not valid(infoWidget) or not infoWidget:IsA("/Script/Live.LiveCampaignInfoWidget") then
        clearWidgetRefs()
        return
    end

    local infoAddr = infoWidget:GetAddress()
    if infoAddr ~= activeInfoAddr or not valid(uiBox) then
        clearWidgetRefs()
        local styleSource = (valid(infoWidget.PrivateScoreText) and infoWidget.PrivateScoreText)
            or (valid(infoWidget.PrivateScore) and infoWidget.PrivateScore)
            or infoWidget.ScoreText
        if not valid(styleSource) then return end
        if not attachHudLines(infoWidget, styleSource) then return end
        activeInfoAddr = infoAddr
    end

    updateAndTrackMission(infoWidget, controller, "")
end

NotifyOnNewObject("/Script/Engine.GameInstance", function(o)
    ExecuteInGameThread(function()
        if current() and valid(o) and not o:GetFullName():find("Default__", 1, true) then
            gameInstance = o
        end
    end)
end)

NotifyOnNewObject("/Script/Engine.DataTable", function(dt)
    ExecuteInGameThread(function()
        syncDataTable(dt)
    end)
end)

RegisterLoadMapPostHook(function()
    ExecuteInGameThread(function()
        if not current() then return end
        clearWidgetRefs()
        resetMissionState()
        activeWorldName = nil
        diffManager = nil
        actorManager = nil
        worldDataStatsCache = {}
        scanDataTables()
    end)
end)

ExecuteInGameThread(function()
    if not current() then return end
    ensureCustomProperties()
    scanDataTables()
end)

local interval = math.max(50, tonumber(config.UpdateIntervalMs) or 200)
LoopInGameThreadWithDelay(interval, function()
    if not current() then return end
    local ok, err = pcall(tick)
    if not ok then
        clearWidgetRefs()
        warnOnce("tick_err", "Tick error (further errors suppressed): " .. tostring(err))
    end
end)

log(string.format("Ready (Interval=%dms, IncludeTimeBonus=%s)", interval, tostring(config.IncludeTimeBonus)))
