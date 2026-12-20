"""Test the handoff to a real, populated raid header separately from tier math."""

from lupa.lua51 import LuaRuntime

from test_aura_cooldown import GROUP_UI, MOCK, ROOT
from test_group_chrome import CHROME_UI
from test_group_layout_profiles import PROFILE_UI

BATTLEGROUND = r'''
local methods = getmetatable(UIParent).__index
local show, hide, create = methods.Show, methods.Hide, CreateFrame
local pending = {}
C_Timer = {NewTimer=function(_, callback)
    local ticket={Cancel=function(self) self.cancelled=true end}
    pending[#pending+1]=function() if not ticket.cancelled then callback() end end
    return ticket
end}
function Settle()
    for pass=1,4 do
        local batch = pending
        pending = {}
        for _, callback in ipairs(batch) do callback() end
    end
    assert(#pending == 0, "unbounded roster polling")
end
function methods:GetParent() return self.parent end
function methods:SetParent(parent)
    assert(not combat, "reparented a protected frame in combat")
    local wasVisible=self:IsVisible()
    self.parent = parent
    if not wasVisible and self:IsVisible() and self.scripts.OnShow then self.scripts.OnShow(self) end
end
function CreateFrame(kind, name, parent, template)
    if template == "SecureGroupHeaderTemplate" then
        assert(not _G[name], "allocated a second named secure header")
    end
    return create(kind, name, parent, template)
end
CompactRaidFrameContainer = CreateFrame("Frame", nil, UIParent)
LE_PARTY_CATEGORY_INSTANCE = 2
C_Map = {GetBestMapForUnit=function(unit) assert(unit == "player"); return uiMap end}
C_PvP = {IsBattleground=function() return inBattle end}
function IsInRaid(category)
    if category == LE_PARTY_CATEGORY_INSTANCE then return inBattle and rosterCount > 0 end
    return partyKind == "raid"
end
function GetNumGroupMembers(category)
    if category ~= LE_PARTY_CATEGORY_INSTANCE and partyKind == "party" then return 2 end
    return rosterCount
end
function UnitExists(unit)
    local index = unit and unit:match("^raid(%d+)$")
    if index then return inBattle and tonumber(index) <= rosterCount end
    return unit ~= nil
end

-- The client, never the addon, assigns the secure unit token and shows the button.
function NativeRoster(header)
    for i=1,40 do
        local child=assert(header:GetAttribute("child"..i))
        local present=not blocked and i<=rosterCount
        child:SetAttribute("unit", present and "raid"..i or nil)
        child:SetShown(present)
    end
end
function methods:Hide()
    assert(not (combat and self.template == "SecureGroupHeaderTemplate"), "hid a header during combat")
    hide(self)
end
function methods:Show()
    local wasShown=self.shown
    if self.template == "SecureGroupHeaderTemplate" then assert(not combat, "showed a header during combat") end
    show(self)
    if self~=DakUF_RaidHeader or wasShown then return end
    if self.attrs.startingIndex<=0 then
        if attributesOnly then for i=1,40 do self[i]=nil end end
        if failSeed then self.attrs.child40=nil; failSeed=false end
    else
        NativeRoster(self)
    end
end
driverCount=0
function RegisterStateDriver(header, key, condition)
    assert(key=="visibility" and not combat)
    if header==DakUF_RaidHeader then
        if failDriver then failDriver=false; error("injected driver failure") end
        driverCount=driverCount+1
        if not (IsInRaid() or condition:find("@raid1,exists",1,true) and UnitExists("raid1")) then return end
    end
    header:Show()
end
function Enter(count)
    partyKind, rosterCount, inBattle = "raid", count, true
    instanceType, instanceCapacity, instanceID = "pvp", 0, 529
end
function CheckAB()
    local header=assert(DakUF_RaidHeader, "no Dak raid header")
    assert(header:IsVisible(), "Dak raid header hidden")
    assert(driverCount==1, "visibility driver missing or reinstalled")
    assert(addon.GetRaidLayoutCapacity()==20 and header.point[4]==221 and header.point[5]==-271,
           "lost saved Raid 20 anchor")
    local _,_,_,_,_,_,count=addon.GetGroupLayout("raid")
    assert(count==rosterCount, "wrong roster category")
    for i=1,40 do
        local cell=header:GetAttribute("child"..i)
        assert(cell:GetWidth()==93 and cell:GetHeight()==41, "wrong raid cell size")
        if i<=rosterCount then
            assert(cell:IsVisible() and cell.boundUnit=="raid"..i and cell.visual, "missing bound raid cell")
        else assert(not cell:IsVisible(), "empty cell shown") end
    end
    assert(not CompactRaidFrameContainer:IsVisible(), "Blizzard raid frames still visible")
end
opts.raid20CellWidth, opts.raid20CellHeight = 93,41
DakUnitFramesDB={options=opts,groupPositions={raid20={221,271}}}
'''


def verify_arathi_basin(sources):
    def exercise(label, case):
        lua = LuaRuntime()
        lua.execute(MOCK + GROUP_UI + CHROME_UI + PROFILE_UI + BATTLEGROUND)
        for module in ("BarChrome.lua", "GroupRaid.lua"):
            lua.execute(sources[module], "DakUnitFrames", lua.globals().addon)
        lua.execute(case)
        print("PASS: Arathi Basin " + label)

    exercise("late Blizzard takeover at nine members, filling to fifteen, then party", r'''
        addon.InitializeGroupRaid()
        Enter(9)
        GroupEvent("PLAYER_ENTERING_WORLD")
        CheckAB()
        CompactRaidFrameContainer:SetParent(UIParent)
        DakUF_RaidHeader:Hide()
        Settle()
        CheckAB()
        rosterCount=15
        NativeRoster(DakUF_RaidHeader)
        GroupEvent("GROUP_ROSTER_UPDATE")
        Settle()
        CheckAB()
        -- Blizzard may reparent again without a roster event.
        CompactRaidFrameContainer:SetParent(UIParent)
        Settle()
        CheckAB()
        GroupEvent("PLAYER_LEAVING_WORLD")
        inBattle, partyKind, rosterCount, instanceType, instanceID = false, "party", 2, "none", 0
        GroupEvent("PLAYER_ENTERING_WORLD")
        Settle()
        assert(DakUF_PartyHeader:IsVisible() and not DakUF_RaidHeader:IsVisible())
        assert(addon.GetRaidLayoutCapacity()==10)
    ''')
    exercise("instance raid over queued party, late battlefield event and UI map fallback", r'''
        partyKind="party"
        addon.InitializeGroupRaid()
        Enter(9)
        partyKind, instanceID, instanceCapacity, uiMap = "party", opaqueCapacity, 10, 1461
        GroupEvent("UPDATE_BATTLEFIELD_STATUS")
        assert(not DakUF_PartyHeader:IsVisible(), "home party still visible")
        CheckAB()
        instanceID, instanceCapacity, uiMap = 0, 0, opaqueCapacity
        GroupEvent("GROUP_ROSTER_UPDATE")
        Settle()
        CheckAB()
    ''')
    exercise("incomplete first seed and attribute-only secure children", r'''
        addon.InitializeGroupRaid()
        Enter(9)
        failSeed, attributesOnly = true, true
        GroupEvent("PLAYER_ENTERING_WORLD")
        assert(CompactRaidFrameContainer:IsVisible(), "default hidden after failed seed")
        GroupEvent("LOADING_SCREEN_DISABLED")
        Settle()
        CheckAB()
    ''')
    exercise("retry after interrupted visibility registration", r'''
        addon.InitializeGroupRaid()
        Enter(9)
        failDriver=true
        pcall(GroupEvent,"PLAYER_ENTERING_WORLD")
        assert(CompactRaidFrameContainer:IsVisible(), "default hidden before driver")
        GroupEvent("GROUP_ROSTER_UPDATE")
        Settle()
        CheckAB()
    ''')
    exercise("empty header keeps Blizzard fallback, delayed binding and combat recovery", r'''
        addon.InitializeGroupRaid()
        Enter(9)
        combat=true
        GroupEvent("PLAYER_ENTERING_WORLD")
        Settle()
        assert(not DakUF_RaidHeader and CompactRaidFrameContainer:IsVisible())
        combat,blocked=false,true
        GroupEvent("PLAYER_REGEN_ENABLED")
        Settle()
        assert(CompactRaidFrameContainer:IsVisible(), "empty Dak roster suppressed the fallback")
        blocked=false
        GroupEvent("ZONE_CHANGED_NEW_AREA")
        Settle()
        CheckAB()
        CompactRaidFrameContainer:SetParent(UIParent)
        combat=true
        GroupEvent("GROUP_ROSTER_UPDATE")
        Settle()
        assert(CompactRaidFrameContainer:IsVisible())
        combat=false
        GroupEvent("PLAYER_REGEN_ENABLED")
        Settle()
        CheckAB()
    ''')
    exercise("disabled raid module preserves Blizzard frames", r'''
        opts.raidFrames=false
        addon.InitializeGroupRaid()
        Enter(9)
        GroupEvent("PLAYER_ENTERING_WORLD")
        GroupEvent("GROUP_ROSTER_UPDATE")
        Settle()
        assert(not DakUF_RaidHeader and CompactRaidFrameContainer:IsVisible())
    ''')
    exercise("zone exit cancels a delayed check and clears the team size", r'''
        addon.InitializeGroupRaid()
        Enter(9)
        GroupEvent("PLAYER_ENTERING_WORLD")
        CheckAB()
        GroupEvent("PLAYER_LEAVING_WORLD")
        DakUF_RaidHeader:Hide()
        Settle()
        assert(not DakUF_RaidHeader:IsVisible(), "old zone callback revived the roster")
        instanceID, uiMap = 0, nil
        assert(addon.GetRaidLayoutCapacity()==10, "stale team size after exit")
        for map, expected in pairs({[1459]=40,[1460]=10,[1461]=20,[2524]=20}) do
            uiMap=map
            GroupEvent("PLAYER_ENTERING_WORLD")
            Settle()
            assert(addon.GetRaidLayoutCapacity()==expected)
            GroupEvent("PLAYER_LEAVING_WORLD")
        end
    ''')


if __name__ == "__main__":
    verify_arathi_basin({p.name:p.read_text() for p in (ROOT/"DakUnitFrames").glob("*.lua")})
