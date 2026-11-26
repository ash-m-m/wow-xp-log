-- XPLog: append-only XP snapshots for leveling check-ins.
-- Saved to WTF/Account/<acct>/<realm>/<char>/SavedVariables/XPLog.lua
-- Events: "login" (fresh login), "reload", "levelup", "mark" (/xplog), "logout" (logout or /reload).
-- Note: the game writes SavedVariables only on logout or /reload.

local MAX_ENTRIES = 5000
local played, playedLevel, playedAt -- /played baseline and GetTime() when received

local function questXP()
    local total = 0
    local modern = C_QuestLog and C_QuestLog.GetNumQuestLogEntries and C_QuestLog.GetInfo
    local ok, n = pcall(function()
        return modern and C_QuestLog.GetNumQuestLogEntries() or GetNumQuestLogEntries()
    end)
    if not ok or type(n) ~= "number" then return nil end
    for i = 1, math.min(n, 200) do
        pcall(function()
            local id, complete, header
            if modern then
                local info = C_QuestLog.GetInfo(i)
                if not info then return end
                header, id, complete = info.isHeader, info.questID, info.isComplete
            else
                local _, _, _, h, _, c, _, qid = GetQuestLogTitle(i)
                header, id, complete = h, qid, c
            end
            if header then return end
            complete = complete == true or complete == 1
            if not complete and id and C_QuestLog and C_QuestLog.IsComplete then
                complete = C_QuestLog.IsComplete(id) == true
            end
            if not complete then return end
            local xp
            if id and C_QuestLog and C_QuestLog.GetQuestLogRewardXP then
                local k, v = pcall(C_QuestLog.GetQuestLogRewardXP, id); if k and type(v) == "number" and v > 0 then xp = v end
            end
            if not xp and id and GetQuestLogRewardXP then
                local k, v = pcall(GetQuestLogRewardXP, id); if k and type(v) == "number" and v > 0 then xp = v end
            end
            if not xp and GetQuestLogRewardXP then
                local k, v = pcall(GetQuestLogRewardXP, i); if k and type(v) == "number" and v > 0 then xp = v end
            end
            total = total + (xp or 0)
        end)
    end
    return total
end

-- Last good reading. On a real logout the game has already cleared XP data
-- (UnitXPMax returns 0) by PLAYER_LOGOUT, so snapshots fall back to this.
local last

local function refresh()
    local max = UnitXPMax("player")
    if not max or max <= 0 then return false end
    last = {
        level = UnitLevel("player"),
        xp = UnitXP("player"),
        max = max,
        rested = GetXPExhaustion and GetXPExhaustion() or 0,
        questXP = questXP(),
        zone = GetZoneText and GetZoneText() or nil,
    }
    return true
end

local function snap(ev, levelOverride)
    XPLogDB = XPLogDB or {}
    XPLogDB.entries = XPLogDB.entries or {}
    local e = { t = time(), ev = ev }
    if levelOverride then
        -- XPMax can lag on level-up, so record the new level only.
        e.level, e.xp = levelOverride, 0
        e.rested = GetXPExhaustion and GetXPExhaustion() or 0
        e.zone = GetZoneText and GetZoneText() or nil
    else
        local live = refresh()
        if last then
            for k, v in pairs(last) do e[k] = v end
            if not live then e.cached = true end -- values from the last good reading
        else
            e.level = UnitLevel("player")
        end
    end
    if played then
        local d = math.floor(GetTime() - playedAt)
        e.played = played + d
        e.playedLevel = playedLevel and (playedLevel + d) or nil
    end
    local list = XPLogDB.entries
    list[#list + 1] = e
    while #list > MAX_ENTRIES do table.remove(list, 1) end
    return e
end

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_ENTERING_WORLD")
f:RegisterEvent("PLAYER_LEVEL_UP")
f:RegisterEvent("TIME_PLAYED_MSG")
f:RegisterEvent("PLAYER_LOGOUT")
-- Keep the cached reading fresh while playing.
f:RegisterEvent("PLAYER_XP_UPDATE")
f:RegisterEvent("UPDATE_EXHAUSTION")
f:RegisterEvent("QUEST_LOG_UPDATE")
f:RegisterEvent("ZONE_CHANGED_NEW_AREA")
f:RegisterEvent("PLAYER_LEAVING_WORLD")

local entered = false
f:SetScript("OnEvent", function(_, event, a1, a2)
    if event == "PLAYER_ENTERING_WORLD" then
        if entered then return end -- ignore zoning/instances
        entered = true
        XPLogDB = XPLogDB or {}
        XPLogDB.name = UnitName("player")
        XPLogDB.realm = (GetRealmName and GetRealmName()) or ""
        XPLogDB.class = select(2, UnitClass("player"))
        XPLogDB.race = select(2, UnitRace("player"))
        local isLogin, isReload = a1, a2
        -- Delay so XP, rested and quest log are populated.
        C_Timer.After(5, function()
            snap(isReload and "reload" or "login")
            -- Other addons (ForeverXPBar) usually request /played; ask only if nobody did.
            C_Timer.After(5, function() if not played and RequestTimePlayed then RequestTimePlayed() end end)
        end)
    elseif event == "TIME_PLAYED_MSG" then
        played, playedLevel, playedAt = a1, a2, GetTime()
    elseif event == "PLAYER_LEVEL_UP" then
        if played then playedLevel = 0; played = played + math.floor(GetTime() - playedAt); playedAt = GetTime() end
        snap("levelup", a1)
    elseif event == "PLAYER_LOGOUT" then
        snap("logout")
    elseif entered then
        refresh()
    end
end)

SLASH_XPLOG1 = "/xplog"
SlashCmdList.XPLOG = function()
    local e = snap("mark")
    print(string.format("|cff8ee6deXPLog|r marked: %d %d/%d, rested %d. /reload to write it to disk.",
        e.level or 0, e.xp or 0, e.max or 0, e.rested or 0))
end
