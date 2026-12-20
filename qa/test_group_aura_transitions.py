"""Model native aura assignment across local and remote group transitions."""

from lupa.lua51 import LuaRuntime

from test_aura_cooldown import GROUP_UI, MOCK, ROOT


NATIVE_BUFF_FLOW = r'''
local methods = getmetatable(UIParent).__index
local previousHide, previousShow = methods.Hide, methods.Show
local previousUpdate = methods.UpdateAllAuras
local previousEnable = methods.SetAuraGroupEnabled
local previousSetEnabled = methods.SetEnabled
local previousVisible = methods.SimulateNativeVisibleAuras

local function refreshChildAuras(cell)
    if cell.buffs then cell.buffs:UpdateAllAuras() end
end

-- Secure header visibility changes also send OnHide/OnShow to visible cells.
function methods:Hide()
    local wasVisible = self:IsVisible()
    previousHide(self)
    if not wasVisible then return end
    if self.scripts.OnHide then self.scripts.OnHide(self) end
    refreshChildAuras(self)
    if self.template == "SecureGroupHeaderTemplate" then
        for _, cell in ipairs(self) do
            if cell.shown then
                if cell.scripts.OnHide then cell.scripts.OnHide(cell) end
                refreshChildAuras(cell)
            end
        end
    end
end
function methods:Show()
    local wasVisible = self:IsVisible()
    previousShow(self)
    if wasVisible or not self:IsVisible() then return end
    refreshChildAuras(self)
    if self.template == "SecureGroupHeaderTemplate" then
        for _, cell in ipairs(self) do
            if cell:IsVisible() then
                if cell.scripts.OnShow then cell.scripts.OnShow(cell) end
                refreshChildAuras(cell)
            end
        end
    end
end

for _, method in ipairs({"SetPoint", "SetSize", "SetAttribute"}) do
    local original = methods[method]
    methods[method] = function(self, ...)
        local protected = self.template == "SecureGroupHeaderTemplate"
            or (self.kind == "Button" and self.parent and self.parent.template == "SecureGroupHeaderTemplate")
        assert(not (combat and protected), "addon changed secure group geometry or state in combat")
        return original(self, ...)
    end
end

function methods:UpdateAllAuras()
    previousUpdate(self)
    self.fullAuraRefresh = true
end
function methods:SetEnabled(enabled)
    if not enabled and self.enabled ~= false then
        self.subscription = (self.subscription or 0) + 1
    end
    previousSetEnabled(self, enabled)
end
function methods:SetAuraGroupEnabled(key, enabled)
    local lane = self.groups[key]
    if lane.enabled and not enabled then
        lane.assignments = {}
        self.releasedAuraLanes = (self.releasedAuraLanes or 0) + 1
    end
    if lane.enabled ~= enabled then self:UpdateAllAuras() end
    previousEnable(self, key, enabled)
end

local function assignAura(lane, id, aura)
    lane.assignments = lane.assignments or {}
    local eligible = false
    if lane.enabled and aura then
        if lane.filter == "HELPFUL|PLAYER" then
            eligible = aura.isMine or aura.ownerAmbiguous
        elseif lane.filter == "HELPFUL|!PLAYER|RAID_IN_COMBAT" then
            eligible = aura.raidFlag and (not aura.isMine or aura.ownerAmbiguous)
        elseif lane.filter == "HELPFUL|RAID_IN_COMBAT" then
            eligible = aura.raidFlag
        elseif lane.filter == "HELPFUL" then
            eligible = true
        end
        -- Native metadata describes any player or player pet. Both members
        -- here are players even though their casts belong in distinct lanes.
        local candidates = lane.options.candidateFilters
        if candidates and candidates.isFromPlayerOrPlayerPet ~= nil then
            eligible = eligible and aura.isFromPlayerOrPlayerPet == candidates.isFromPlayerOrPlayerPet
        end
    end
    lane.assignments[id] = eligible and aura or nil
end

local function flushNativeAuras(container)
    if not container.fullAuraRefresh then return end
    container.fullAuraRefresh = false
    for _, lane in pairs(container.groups) do
        lane.assignments = {}
        if container.enabled ~= false then
            for _, aura in ipairs(auras[container.unit] or {}) do
                assignAura(lane, aura.id, aura)
            end
        end
    end
end
function methods:NativeAuraDelta(id, aura)
    if self.enabled == false then return end
    flushNativeAuras(self)
    for _, lane in pairs(self.groups) do assignAura(lane, id, aura) end
end
function methods:QueueNativeAuraDelta(aura)
    -- Simulate an incremental update queued on the old world subscription.
    -- An explicit unsubscribe invalidates it even if the unit token and GUID
    -- are unchanged when the party header is activated again.
    local subscription = self.subscription or 0
    return function()
        if (self.subscription or 0) == subscription then self:NativeAuraDelta(aura.id, aura) end
    end
end
function methods:SimulateNativeVisibleAuras(key, isSlot)
    if isSlot or not self.groups.own then return previousVisible(self, key, isSlot) end
    flushNativeAuras(self)
    local lane = self.groups[key]
    local ids, visible = {}, {}
    if self.enabled ~= false and lane.enabled then
        for id in pairs(lane.assignments or {}) do ids[#ids + 1] = id end
    end
    table.sort(ids)
    for index = 1, math.min(lane.cap, #ids) do
        visible[index] = lane.assignments[ids[index]].name
    end
    return visible
end

function GetInstanceInfo()
    if partyKind == "raid" then return "Alterac Valley", "pvp", 1, "", 0, false, false, 30 end
    return "", "none", 0, "", 0, false, false, 0
end

local function forbiddenAuraRead()
    error("addon tried to read aura identities or payloads instead of using native filters")
end
C_UnitAuras = setmetatable({}, {__index = forbiddenAuraRead})
UnitAura = forbiddenAuraRead
'''


REMOTE_STATE = r'''
remoteVisible, remoteInRange, remoteRangeChecked, remoteMaps = {}, {}, {}, {}
opaqueVisibility = {}
local previousSecret = issecretvalue
function issecretvalue(value)
    return rawequal(value, opaqueVisibility) or (previousSecret and previousSecret(value))
end
function UnitIsVisible(unit)
    local visible = remoteVisible[unit]
    if visible == nil then return true end
    return visible
end
function UnitInRange(unit)
    local inRange = remoteInRange[unit]
    if inRange == nil then inRange = true end
    return inRange, remoteRangeChecked[unit] ~= false
end
C_Map = {GetBestMapForUnit = function(unit) return remoteMaps[unit] end}
function GroupEvent(event, ...)
    for _, frame in ipairs(frames) do
        if frame.events[event] then frame.scripts.OnEvent(frame, event, ...) end
    end
end
function methods:SetAuraGroupFilterString(key, filter)
    local lane = self.groups[key]
    if lane.filter == filter then return end
    lane.filter = filter
    self:UpdateAllAuras()
end
'''


TRANSITIONS = r'''
local renew = { id = 11, name = "My Renew", spellId = 139, isMine = true,
    raidFlag = true, isFromPlayerOrPlayerPet = true }
local shield = { id = 12, name = "My shield", isMine = true, raidFlag = true, isFromPlayerOrPlayerPet = true }
local ally = { id = 13, name = "Ally Renew", spellId = 139, isMine = false,
    raidFlag = true, isFromPlayerOrPlayerPet = true }
auras.party1 = {renew, shield, ally}
auras.raid2 = {renew, shield, ally}
guid.party1, guid.raid2 = "Same queued party member", "Same queued party member"
opts.partyCellWidth, opts.partyCellHeight = 150, 48

addon.InitializeGroupRaid()
local function zone(kind, headerName, token)
    partyKind = kind
    GroupEvent("PLAYER_ENTERING_WORLD")
    local header = assert(_G[headerName])
    header:Show()
    local row = assert(header[2])
    row:SetAttribute("unit", token)
    row:Show()
    return header, row
end
local function expect(row, expected, context)
    local actual = table.concat(row.buffs:SimulateNativeClippedFlow(), ", ")
    assert(actual == expected, context .. ": expected " .. expected .. ", got " .. actual)
end

local partyHeader, party = zone("party", "DakUF_PartyHeader", "party1")
local expected = "My Renew, My shield, Ally Renew"
expect(party, expected, "initial party shows personal effects first and keeps a different caster's Renew")

local staleRenew = party.buffs:QueueNativeAuraDelta({
    id = 21, name = renew.name, spellId = renew.spellId, isMine = true, raidFlag = true,
    isFromPlayerOrPlayerPet = true,
})
local staleShield = party.buffs:QueueNativeAuraDelta({
    id = 22, name = shield.name, isMine = true, raidFlag = true, isFromPlayerOrPlayerPet = true,
})
GroupEvent("PLAYER_LEAVING_WORLD")
local detachedBeforeHide = party.buffs.enabled == false and party.debuffs.enabled == false and party.cleanse.enabled == false
partyHeader:Hide()
local raidHeader, raid = zone("raid", "DakUF_RaidHeader", "raid2")
expect(raid, expected, "the queued member has one icon per aura in AV")
GroupEvent("PLAYER_LEAVING_WORLD")
raidHeader:Hide()

local _, returned = zone("party", "DakUF_PartyHeader", "party1")
assert(returned == party and returned:GetAttribute("unit") == "party1", "secure party cell was not recycled")
staleRenew()
staleShield()
expect(returned, expected, "leaving AV must not paint buffs from the old party subscription")
assert(detachedBeforeHide, "a world transfer must unsubscribe buffs, debuffs and the dispel slot before visibility changes")

-- The native incremental path must use the same partition as a zone rebuild.
combat = true
returned.buffs:NativeAuraDelta(shield.id, nil)
expect(returned, "My Renew, Ally Renew", "removing a native aura clears its assignment")
returned.buffs:NativeAuraDelta(shield.id, shield)
expect(returned, expected, "adding a native aura in combat cannot produce a second icon")

partyHeader:Hide()
assert(returned.buffs.enabled == false and returned.debuffs.enabled == false and returned.cleanse.enabled == false,
    "hidden party cell still retains aura subscriptions")
partyHeader:Show()
expect(returned, expected, "reshowing the same party cell in combat restores clean aura assignments")
combat = false

local releases = returned.buffs.releasedAuraLanes
local subscription = returned.buffs.subscription
GroupEvent("PLAYER_ENTERING_WORLD")
assert(returned.buffs.releasedAuraLanes >= releases + 2 and returned.buffs.subscription > subscription,
    "a zone change must also clear assignments and subscriptions when the same token and GUID remain visible")
expect(returned, expected, "a same-token zone rebuild keeps both disjoint lanes")
'''


REMOTE_AURAS = r'''
local unit = "party1"
local ally = {id = 11, name = "Ally Renew", spellId = 139, isMine = false, raidFlag = true, ownerAmbiguous = true}
local mine = {id = 12, name = "My Renew", spellId = 139, isMine = true, raidFlag = true, ownerAmbiguous = true}
auras[unit] = {ally, mine}
guid[unit] = "Same cross-zone party member"
local playerMap, distantMap = 1453, 1455
remoteMaps.player, remoteMaps[unit] = playerMap, distantMap
remoteVisible[unit], remoteInRange[unit] = true, false
partyKind = "party"
opts.partyCellWidth, opts.partyCellHeight = 150, 48

addon.InitializeGroupRaid()
local row = assert(DakUF_PartyHeader[2])
row:SetAttribute("unit", unit)
row:Show()

local function expect(expected, context)
    local actual = table.concat(row.buffs:SimulateNativeClippedFlow(), ", ")
    assert(actual == expected, context .. ": expected " .. expected .. ", got " .. actual)
end
local function setAvailability(visible, map, ambiguousOwners)
    remoteVisible[unit], remoteMaps[unit] = visible, map
    ally.ownerAmbiguous, mine.ownerAmbiguous = ambiguousOwners, ambiguousOwners
end
local function expectOwnershipFilters()
    assert(row.buffs.groups.own.filter == "HELPFUL|PLAYER")
    assert(row.buffs.groups.healer.filter == "HELPFUL|!PLAYER|RAID_IN_COMBAT")
end

-- The member joined out of zone. There is no prior near-player bind or local
-- world transition. The roster still exposes the member and both native
-- ownership filters can report each same aura instance.
expect("Ally Renew, My Renew", "first display of a party member who was never in zone")
assert(row:GetAttribute("unit") == unit and row:IsVisible(), "the party member's secure cell was disturbed")
local updates, subscription = row.buffs.updates, row.buffs.subscription
local payload = setmetatable({}, {__index = function() error("addon inspected aura event payloads") end})
combat = true
GroupEvent("UNIT_AURA", unit, payload)
GroupEvent("UNIT_PHASE", unit)
GroupEvent("UNIT_IN_RANGE_UPDATE", unit)
expect("Ally Renew, My Renew", "ordinary remote member updates")
assert(row.buffs.updates == updates and row.buffs.subscription == subscription,
    "stable remote unit updates eagerly rebuilt aura assignments")

-- Visibility can recover separately from spell range, with the same token,
-- GUID and owner spell ID, without either player changing local worlds.
setAvailability(true, playerMap, false)
GroupEvent("UNIT_AURA", unit, payload)
expect("My Renew, Ally Renew", "same-zone unit still outside spell range")
expectOwnershipFilters()

setAvailability(opaqueVisibility, playerMap, false)
GroupEvent("UNIT_IN_RANGE_UPDATE", unit)
expect("My Renew, Ally Renew", "opaque visibility does not classify a unit as remote")
expectOwnershipFilters()

setAvailability(false, playerMap, true)
GroupEvent("UNIT_PHASE", unit)
expect("Ally Renew, My Renew", "a phase update identified a remote unit even with a cached local map")

-- A transient unreadable snapshot keeps the previous lane mode. A measured
-- out-of-range state is a fallback if the client has no map for the member.
setAvailability(opaqueVisibility, opaqueVisibility, true)
remoteRangeChecked[unit] = false
local remoteUpdates = row.buffs.updates
GroupEvent("UNIT_AURA", unit, payload)
expect("Ally Renew, My Renew", "unknown availability retained the remote aura lane")
assert(row.buffs.updates == remoteUpdates, "unknown availability churned aura assignments")

setAvailability(true, nil, false)
remoteInRange[unit], remoteRangeChecked[unit] = true, true
GroupEvent("UNIT_IN_RANGE_UPDATE", unit)
expect("My Renew, Ally Renew", "in-range member regained normal buff priority")
setAvailability(true, nil, true)
remoteInRange[unit] = false
GroupEvent("UNIT_IN_RANGE_UPDATE", unit)
expect("Ally Renew, My Renew", "out-of-range member with no zone information used the remote lane")

setAvailability(true, playerMap, false)
GroupEvent("UNIT_AURA", unit, payload)
expect("My Renew, Ally Renew", "known local map took precedence over spell range")

-- A same-token roster refresh can also discover a remote member. Keep the
-- exact selected ownership filter when a user disables either buff lane.
combat = false
setAvailability(true, distantMap, true)
remoteInRange[unit] = false
GroupEvent("GROUP_ROSTER_UPDATE")
expect("Ally Renew, My Renew", "roster refresh found a remote group member with unchanged identity")

opts.hideGroupHealerAuras = true
addon.ApplyGroupLayout()
expectOwnershipFilters()
assert(row.buffs.groups.own.enabled and not row.buffs.groups.healer.enabled,
    "merging remote buffs overrode the hide-other-healers preference")

opts.hideGroupBuffs, opts.hideGroupHealerAuras = true, false
addon.ApplyGroupLayout()
expectOwnershipFilters()
assert(not row.buffs.groups.own.enabled and row.buffs.groups.healer.enabled,
    "merging remote buffs overrode the hide-personal-buffs preference")

opts.hideGroupHealerAuras = true
addon.ApplyGroupLayout()
expect("", "both buff lanes disabled remotely")

opts.hideGroupBuffs, opts.hideGroupHealerAuras = false, false
addon.ApplyGroupLayout()
expect("Ally Renew, My Renew", "re-enabling both preferences restored a single remote lane")
'''


def verify_group_aura_transitions(group_source, cooldown_source, chrome_source, *, verify_remote_aura_updates=False):
    lua = LuaRuntime()
    lua.execute(MOCK + GROUP_UI + NATIVE_BUFF_FLOW)
    addon = lua.globals().addon
    for source in (cooldown_source, chrome_source, group_source):
        lua.execute(source, "DakUnitFrames", addon)
    lua.execute(TRANSITIONS)
    print("PASS: the same queued party member retains one aura per instance through AV zoning and combat updates")

    if verify_remote_aura_updates:
        lua = LuaRuntime()
        lua.execute(MOCK + GROUP_UI + NATIVE_BUFF_FLOW + REMOTE_STATE)
        addon = lua.globals().addon
        for source in (cooldown_source, chrome_source, group_source):
            lua.execute(source, "DakUnitFrames", addon)
        lua.execute(REMOTE_AURAS)
        print("PASS: remote party members show one icon per aura and retain nearby ownership ordering")


if __name__ == "__main__":
    addon_path = ROOT / "DakUnitFrames"
    verify_group_aura_transitions(*(addon_path.joinpath(name).read_text() for name in (
        "GroupRaid.lua", "AuraCooldown.lua", "BarChrome.lua",
    )), verify_remote_aura_updates=True)
