-- AC8RealTimeRank mission data & rank calculation helpers.
-- Data extracted from DT_CampaignClearRankBorderScore, DT_ClearTimeBonus,
-- DT_Difficulty, DT_LiveMissionTable, and MC_Mission* assets.

local M = {}

M.DifficultyNames = {
    [1] = "CASUAL",
    [2] = "EASY",
    [3] = "NORMAL",
    [4] = "HARD",
    [5] = "ACE",
    [6] = "FREE FLIGHT",
}

M.DifficultyKeys = {
    [1] = "Casual",
    [2] = "Easy",
    [3] = "Normal",
    [4] = "Hard",
    [5] = "Ace",
}

-- 31 Campaign Missions (IDs 1..31, matching DT_CampaignClearRankBorderScore / DT_ClearTimeBonus)
M.Missions = {
    [1] = {
        id = 1, code = "MS01", mapPattern = "/Mission001/",
        borders = { S = 0, A = 0, B = 0, C = 0, D = 0, E = 0 },
        timeBonus = { max = 0, startSec = 0, endSec = 60 },
        special = { kind = "IGCOnly", label = "IGC MISSION - AUTO S RANK" },
    },
    [2] = {
        id = 2, code = "MS02", mapPattern = "/Mission002/",
        borders = { S = 3000, A = 2700, B = 2300, C = 2000, D = 1700, E = 1400 },
        timeBonus = { max = 1000, startSec = 310, endSec = 530 },
    },
    [3] = {
        id = 3, code = "MS03", mapPattern = "/Mission003/",
        borders = { S = 16000, A = 14000, B = 12000, C = 10000, D = 8000, E = 6000 },
        timeBonus = { max = 2400, startSec = 600, endSec = 900 },
    },
    [4] = {
        id = 4, code = "MS04", mapPattern = "/Mission004/",
        borders = { S = 16500, A = 14000, B = 11500, C = 9000, D = 6500, E = 4000 },
        timeBonus = { max = 3000, startSec = 980, endSec = 1640 },
    },
    [5] = {
        id = 5, code = "MS05", mapPattern = "/Mission005/",
        borders = { S = 21000, A = 18000, B = 15500, C = 12000, D = 10000, E = 8000 },
        timeBonus = { max = 4500, startSec = 660, endSec = 1670 },
    },
    [6] = {
        id = 6, code = "MS06", mapPattern = "/Mission006/",
        borders = { S = 17500, A = 15500, B = 13500, C = 11500, D = 9500, E = 8000 },
        timeBonus = { max = 4000, startSec = 670, endSec = 1140 },
    },
    [7] = {
        id = 7, code = "MS07", mapPattern = "/Mission007/",
        borders = { S = 17000, A = 14500, B = 12000, C = 9500, D = 7000, E = 4000 },
        timeBonus = { max = 3500, startSec = 1040, endSec = 1320 },
    },
    [8] = {
        id = 8, code = "MS08", mapPattern = "/Mission008/",
        borders = { S = 53000, A = 50000, B = 45000, C = 40000, D = 33000, E = 25000 },
        timeBonus = { max = 8000, startSec = 910, endSec = 970 },
        special = {
            kind = "Extermination",
            label = "EXTERM P1/P2",
            quotas = {
                Casual = { pass = 15000, phS = 24000, p2Pass = 12000, p2S = 20000 },
                Easy   = { pass = 24000, phS = 38400, p2Pass = 13500, p2S = 22500 },
                Normal = { pass = 30000, phS = 48000, p2Pass = 18000, p2S = 30000 },
                Hard   = { pass = 33000, phS = 52800, p2Pass = 18000, p2S = 30000 },
                Ace    = { pass = 36000, phS = 57600, p2Pass = 22500, p2S = 37500 },
            },
        },
    },
    [9] = {
        id = 9, code = "MS09", mapPattern = "/Mission009/",
        borders = { S = 36900, A = 33100, B = 25000, C = 16000, D = 13000, E = 10000 },
        timeBonus = { max = 7000, startSec = 1350, endSec = 1610 },
    },
    [10] = {
        id = 10, code = "MS10", mapPattern = "/Mission010/",
        borders = { S = 12500, A = 11000, B = 9500, C = 8000, D = 6500, E = 5000 },
        timeBonus = { max = 3000, startSec = 910, endSec = 970 },
    },
    [11] = {
        id = 11, code = "MS11", mapPattern = "/Mission011/",
        borders = { S = 14200, A = 11500, B = 10000, C = 7000, D = 6000, E = 5000 },
        timeBonus = { max = 3000, startSec = 720, endSec = 900 },
    },
    [12] = {
        id = 12, code = "MS12", mapPattern = "/Mission012/",
        borders = { S = 44000, A = 36000, B = 31000, C = 26000, D = 21000, E = 15000 },
        timeBonus = { max = 7900, startSec = 760, endSec = 1320 },
    },
    [13] = {
        id = 13, code = "MS13", mapPattern = "/Mission013/",
        borders = { S = 21500, A = 19200, B = 16900, C = 14600, D = 12300, E = 10000 },
        timeBonus = { max = 4000, startSec = 690, endSec = 870 },
        special = { kind = "Escort", label = "ESCORT P2: PROTECT TARGET" },
    },
    [14] = {
        id = 14, code = "MS14", mapPattern = "/Mission014/",
        borders = { S = 22000, A = 20500, B = 18500, C = 15000, D = 12500, E = 9500 },
        timeBonus = { max = 5000, startSec = 970, endSec = 1080 },
    },
    [15] = {
        id = 15, code = "MS15", mapPattern = "/Mission015/",
        borders = { S = 10700, A = 9200, B = 6400, C = 4000, D = 1000, E = 500 },
        timeBonus = { max = 10000, startSec = 720, endSec = 900 },
        special = { kind = "TimeCritical", label = "TIME-CRIT: TIME BONUS = 93% OF S" },
    },
    [16] = {
        id = 16, code = "MS16", mapPattern = "/Mission016/",
        borders = { S = 19000, A = 16400, B = 13800, C = 11200, D = 8600, E = 6000 },
        timeBonus = { max = 4500, startSec = 760, endSec = 1020 },
    },
    [17] = {
        id = 17, code = "MS17", mapPattern = "/Mission017/",
        borders = { S = 40000, A = 34000, B = 27500, C = 21300, D = 16000, E = 11000 },
        timeBonus = { max = 20000, startSec = 430, endSec = 710 },
        special = { kind = "TimeCritical", label = "TIME-CRIT: TIME BONUS = 50% OF S | P2 OBJ" },
    },
    [18] = {
        id = 18, code = "MS18", mapPattern = "/Mission018/",
        borders = { S = 15600, A = 14000, B = 12000, C = 10000, D = 7500, E = 6000 },
        timeBonus = { max = 3000, startSec = 780, endSec = 920 },
        special = { kind = "LevelObjectives", label = "P2 LEVEL OBJ (LIMIT 05:14)" },
    },
    [19] = {
        id = 19, code = "MS19", mapPattern = "/Mission019/",
        borders = { S = 15000, A = 13500, B = 12000, C = 8500, D = 7000, E = 5000 },
        timeBonus = { max = 3000, startSec = 550, endSec = 700 },
    },
    [20] = {
        id = 20, code = "MS20", mapPattern = "/Mission020/",
        borders = { S = 26400, A = 24900, B = 18500, C = 14000, D = 12000, E = 10000 },
        timeBonus = { max = 4600, startSec = 1030, endSec = 1600 },
    },
    [21] = {
        id = 21, code = "MS21", mapPattern = "/Mission021/",
        borders = { S = 25000, A = 23000, B = 19000, C = 14000, D = 12000, E = 9000 },
        timeBonus = { max = 5500, startSec = 820, endSec = 1050 },
    },
    [22] = {
        id = 22, code = "MS22", mapPattern = "/Mission022/",
        borders = { S = 41500, A = 38500, B = 36000, C = 33000, D = 30000, E = 19000 },
        timeBonus = { max = 8500, startSec = 910, endSec = 970 },
        special = {
            kind = "Extermination",
            label = "EXTERM",
            quotas = {
                Casual = { pass = 13000, phS = 19000 },
                Easy   = { pass = 21000, phS = 26000 },
                Normal = { pass = 27000, phS = 33000 },
                Hard   = { pass = 29000, phS = 36000 },
                Ace    = { pass = 32000, phS = 39000 },
            },
        },
    },
    [23] = {
        id = 23, code = "MS23", mapPattern = "/Mission023/",
        borders = { S = 18500, A = 16000, B = 14000, C = 11000, D = 9000, E = 7000 },
        timeBonus = { max = 4000, startSec = 750, endSec = 2400 },
    },
    [24] = {
        id = 24, code = "MS24", mapPattern = "/Mission024/",
        borders = { S = 51000, A = 47000, B = 44000, C = 40000, D = 36000, E = 23000 },
        timeBonus = { max = 8500, startSec = 910, endSec = 970 },
        special = {
            kind = "Extermination",
            label = "EXTERM",
            quotas = {
                Casual = { pass = 15500, phS = 20150 },
                Easy   = { pass = 24800, phS = 32240 },
                Normal = { pass = 31000, phS = 40300 },
                Hard   = { pass = 34100, phS = 44330 },
                Ace    = { pass = 37200, phS = 48360 },
            },
        },
    },
    [25] = {
        id = 25, code = "MS25_1", mapPattern = "/Mission025/",
        borders = { S = 39000, A = 34000, B = 29000, C = 24000, D = 19000, E = 15000 },
        timeBonus = { max = 8500, startSec = 1020, endSec = 1270 },
        special = { kind = "TwoPart", label = "MS25 PART 1 (DAY 1)" },
    },
    [26] = {
        id = 26, code = "MS25_2", mapPattern = "/Mission025_2/",
        borders = { S = 87000, A = 81000, B = 75000, C = 60000, D = 50000, E = 40000 },
        timeBonus = { max = 13400, startSec = 1450, endSec = 1770 },
        special = {
            kind = "Extermination",
            label = "EXTERM DAY2",
            quotas = {
                Casual = { pass = 10000, phS = 18000 },
                Easy   = { pass = 16000, phS = 24000 },
                Normal = { pass = 21000, phS = 29000 },
                Hard   = { pass = 23000, phS = 31000 },
                Ace    = { pass = 25000, phS = 33000 },
            },
        },
    },
    [27] = {
        id = 27, code = "MS26", mapPattern = "/Mission026/",
        borders = { S = 45500, A = 40800, B = 38500, C = 26000, D = 24000, E = 19000 },
        timeBonus = { max = 11000, startSec = 1420, endSec = 1480 },
        special = {
            kind = "Extermination",
            label = "EXTERM P1",
            quotas = {
                Casual = { pass = 13000, phS = 19000 },
                Easy   = { pass = 20000, phS = 26000 },
                Normal = { pass = 25000, phS = 31000 },
                Hard   = { pass = 28000, phS = 31000 },
                Ace    = { pass = 30000, phS = 33000 },
            },
        },
    },
    [28] = {
        id = 28, code = "MS27", mapPattern = "/Mission027/",
        borders = { S = 130000, A = 110000, B = 90000, C = 75000, D = 60000, E = 50000 },
        timeBonus = { max = 37000, startSec = 910, endSec = 1020 },
        special = {
            kind = "Extermination",
            label = "EXTERM P1/P2",
            quotas = {
                Casual = { pass = 30000, phS = 30000 },
                Easy   = { pass = 48000, phS = 48000 },
                Normal = { pass = 60000, phS = 60000 },
                Hard   = { pass = 66000, phS = 66000 },
                Ace    = { pass = 72000, phS = 72000 },
            },
        },
    },
    [29] = {
        id = 29, code = "MS28", mapPattern = "/Mission028/",
        borders = { S = 154000, A = 140000, B = 112000, C = 105000, D = 90000, E = 70000 },
        timeBonus = { max = 57000, startSec = 1860, endSec = 2220 },
        special = {
            kind = "Extermination",
            label = "EXTERM P1/P2",
            quotas = {
                Casual = { pass = 40000, phS = 47500, p2Pass = 37000, p2S = 44000 },
                Easy   = { pass = 45000, phS = 52500, p2Pass = 60000, p2S = 72000 },
                Normal = { pass = 50000, phS = 57500, p2Pass = 75000, p2S = 90000 },
                Hard   = { pass = 60000, phS = 67500, p2Pass = 82000, p2S = 97000 },
                Ace    = { pass = 70000, phS = 77500, p2Pass = 90000, p2S = 105000 },
            },
        },
    },
    [30] = {
        id = 30, code = "MS29", mapPattern = "/Mission029/",
        borders = { S = 30300, A = 25500, B = 17500, C = 15000, D = 7000, E = 1200 },
        timeBonus = { max = 30000, startSec = 630, endSec = 1360 },
        special = { kind = "TimeCritical", label = "TIME-CRIT: TIME BONUS = 99% OF S" },
    },
    [31] = {
        id = 31, code = "MS30", mapPattern = "/Mission030/",
        borders = { S = 60000, A = 55000, B = 50000, C = 45000, D = 40000, E = 20000 },
        timeBonus = { max = 14000, startSec = 1500, endSec = 1810 },
    },
}

function M.calcTimeBonus(tbCfg, clearTimeSec)
    if not tbCfg or tbCfg.max <= 0 then
        return 0
    end
    local maxB = tbCfg.max
    local startS = tbCfg.startSec or 0
    local endS = tbCfg.endSec or 0
    local tSec = clearTimeSec or 0
    local span = endS - startS
    local t
    if math.abs(span) > 1e-6 then
        t = (tSec - startS) / span
    else
        t = (tSec >= endS) and 1.0 or 0.0
    end
    if t < 0.0 then t = 0.0 end
    if t > 1.0 then t = 1.0 end
    local raw = maxB * (1.0 - t)
    if raw <= 0.0 then
        return 0
    end
    -- Game rounds UP to nearest multiple of 10 (see 0x14799efc0..0x14799eff8)
    return math.ceil(raw / 10.0 - 1e-9) * 10
end

function M.calcCheckpointMultiplier(cpCount)
    local k = tonumber(cpCount) or 0
    if k < 0 then k = 0 end
    if k > 3 then k = 3 end
    return 1.0 - 0.1 * k
end

function M.calcRankScore(destructionScore, timeBonus, cpCount)
    local total = (tonumber(destructionScore) or 0) + (tonumber(timeBonus) or 0)
    local mult = M.calcCheckpointMultiplier(cpCount)
    return math.floor(total * mult + 0.5)
end

local RANK_ORDER = { "S", "A", "B", "C", "D", "E" }

function M.evaluateRank(borders, rankScore)
    if not borders then
        return "E", 0.0, 0
    end
    local sBorder = borders.S or 0
    local score = tonumber(rankScore) or 0
    local rank = "E"
    for _, r in ipairs(RANK_ORDER) do
        local threshold = borders[r]
        if threshold ~= nil and score >= threshold then
            rank = r
            break
        end
    end
    local pct
    if sBorder <= 0 then
        pct = 100.0
    else
        pct = (score / sBorder) * 100.0
    end
    local need = math.max(0, sBorder - score)
    return rank, pct, need
end

function M.matchMissionIdFromWorldName(worldName)
    if type(worldName) ~= "string" or worldName == "" then
        return nil
    end
    -- Check /Mission025_2/ before /Mission025/ (both maps use PL_Mission025)
    if worldName:find("/Mission025_2/", 1, true) or worldName:find("Mission025_2", 1, true) then
        return 26
    end
    -- Check all other patterns
    for id, m in pairs(M.Missions) do
        if id ~= 26 and worldName:find(m.mapPattern, 1, true) then
            return id
        end
    end
    -- Fallback match without trailing slash (e.g., Mission008)
    for id, m in pairs(M.Missions) do
        if id ~= 26 then
            local bare = m.mapPattern:gsub("/", "")
            if worldName:find(bare, 1, true) then
                return id
            end
        end
    end
    return nil
end

function M.formatTime(sec)
    local s = math.max(0, math.floor((tonumber(sec) or 0) + 0.5))
    local m = math.floor(s / 60)
    local r = s % 60
    return string.format("%02d:%02d", m, r)
end

function M.formatNumber(n)
    local v = math.floor((tonumber(n) or 0) + 0.5)
    local sign = ""
    if v < 0 then
        sign = "-"
        v = -v
    end
    local s = tostring(v)
    local rev = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
    if rev:sub(1, 1) == "," then
        rev = rev:sub(2)
    end
    return sign .. rev
end

function M.parseScoreText(text)
    if type(text) ~= "string" then return nil end
    local digits = text:gsub("[^%d]", "")
    if digits == "" then return nil end
    return tonumber(digits)
end

function M.parseTimerText(text)
    if type(text) ~= "string" then return nil end
    -- AC8 HUD timer uses MM:SS:cc (minutes:seconds:centiseconds with colons)
    local m, s, cs = text:match("(%d+):(%d+):(%d+)")
    if m then
        return tonumber(m) * 60 + tonumber(s) + (tonumber(cs) / 100.0)
    end
    local mm, ss = text:match("(%d+):(%d+%.?%d*)")
    if mm then
        return tonumber(mm) * 60 + tonumber(ss)
    end
    return nil
end

return M
