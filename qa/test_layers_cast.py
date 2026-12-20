"""Optional dangerous-cast indicators and Mind Flay timing through real handlers."""
from lupa.lua51 import LuaRuntime
from test_nameplate_native_boundaries import ROOT, UI_MOCK


DANGER = r'''
function addon.OptionValue(key) return settings[key] end
local secret={}
function issecretvalue(value) return value==secret end
local count=0
SOUNDKIT={RAID_WARNING=8959}
function PlaySound(id,channel)
    assert(id==8959 and channel=="SFX")
    count=count+1
end
C_Spell={GetSpellName=function(id) if id==5782 then return "Fear" end end}
local name,spell,id="Fear",6215,17
function UnitCastingInfo()
    return name,nil,1,0,3000,false,nil,true,spell,id
end
local unit="nameplate1"
local controller=addon.CreateNameplateController(function() return settings end)
controller:Apply()
local _,native=makePlate(unit)
Fire("NAME_PLATE_UNIT_ADDED",unit)
local cast=assert(customPlate(native).cast)
assert(not cast.dangerMarker and count==0)
settings.nameplateDangerCasts=true
settings.nameplateDangerSound=true
settings.nameplateDangerSpells=" 5782, Greater Heal,  23 "
controller:Apply()
local marker=assert(cast.dangerMarker)
assert(visible(marker) and count==0,"localized rank on unselected enemy")
selectedUnit=unit
Fire("PLAYER_TARGET_CHANGED")
assert(count==1)
Fire("UNIT_SPELLCAST_START",unit)
Fire("UNIT_SPELLCAST_DELAYED",unit)
controller:Apply()
selectedUnit=nil
Fire("PLAYER_TARGET_CHANGED")
selectedUnit=unit
Fire("PLAYER_TARGET_CHANGED")
assert(count==1,"repeat event, settings or reselection replayed the warning")
name,spell,id=secret,secret,18
Fire("UNIT_SPELLCAST_START",unit)
assert(not visible(marker) and count==1 and cast.name.text==secret)
name,spell,id=secret,23,19
Fire("UNIT_SPELLCAST_START",unit)
assert(visible(marker) and count==2)
name,spell,id="GREATER HEAL",secret,20
Fire("UNIT_SPELLCAST_START",unit)
assert(visible(marker) and count==3)
FireForUnit(unit,"UNIT_SPELLCAST_INTERRUPTED",unit,nil,2060,"Player-42",id)
assert(not visible(marker) and visible(cast.interruptResult) and cast.resultText.text:find("Etta"))
settings.nameplateDangerSound=false
controller:Apply()
function UnitCastingInfo() end
function UnitChannelInfo() return "Fear",nil,1,0,3000,false,false,5782,false,nil,21 end
function UnitChannelDuration() return UnitCastingDuration() end
Fire("UNIT_SPELLCAST_CHANNEL_START",unit)
assert(visible(marker) and count==3)
settings.nameplateDangerSpells=""
controller:Apply()
assert(not visible(marker))
settings.nameplateDangerSpells="Fear"
controller:Apply()
assert(visible(marker))
settings.nameplateDangerCasts=false
controller:Apply()
assert(not visible(marker) and visible(cast))
'''

FLAY = r'''
local methods=getmetatable(UIParent).__index
methods.HookScript=methods.SetScript
function methods:SetVertexColorFromBoolean() end
function addon.OptionValue(key) return settings[key] end
function addon.OptionEnabled(key) return settings[key]==true end
function addon.SetRoundedBarOutline() end
function addon.NewUIFontString(frame) return frame:CreateFontString() end
local secret={}
function issecretvalue(value) return value==secret end
local now,start,finish,spell,latency,id=0,0,3000,18807,90,1
function GetTime() return now end
function GetNetStats() return 0,0,700,latency end
function UnitExists() return true end
function UnitCastingInfo() end
function UnitChannelInfo()
    if spell then return "Mind Flay",nil,1,start,finish,false,false,spell,false,nil,id end
end
function UnitChannelDuration() return UnitCastingDuration() end
local owner=CreateFrame("Frame")
owner.unit="player"
owner:SetWidth(300)
local function makeBar(parent)
    local bar=CreateFrame("StatusBar",nil,parent)
    bar:SetWidth(300)
    return bar
end
SetCombat(false)
local bar=addon.CreateCastBar(owner,makeBar,addon.NewUIFontString)
local function step(time)
    now=time
    bar.scripts.OnUpdate(bar,.03)
end
local function refresh() bar.scripts.OnEvent(bar,"UNIT_SPELLCAST_CHANNEL_UPDATE","player") end
assert(not bar.flayMarkers and not bar.flayLatency and bar.ticks[2].shown)
settings.castBarMindFlayTick=true
addon.RefreshCastBars()
local markers=assert(bar.flayMarkers)
assert(markers[1].alpha>0 and markers[2].alpha==0 and not bar.flayLatency)
assert(math.abs(markers[1].point[4]-200)<.001)
local initial=markers[1].alpha
step(.93)
assert(markers[1].alpha>initial)
step(1.05)
assert(markers[1].alpha>0 and markers[2].alpha>0)
step(1.2)
assert(markers[1].alpha==0 and markers[2].alpha>0 and markers[3].alpha==0)
settings.castBarMindFlayLatency=true
settings.castBarShowChannelTicks=false
addon.RefreshCastBars()
local band=assert(bar.flayLatency)
assert(band.shown and band.caption.text=="~90 ms" and math.abs(band.width-9)<.001)
assert(not bar.ticks[1].shown and markers[2].alpha>0)
finish=2000
refresh()
assert(not markers[3].atMS and markers[2].point[4]==0 and math.abs(band.width-13.5)<.001)
start,finish,id,now=2000,4000,2,2
refresh()
assert(markers[1].alpha>0 and markers[3].atMS==2000)
settings.castBarMindFlayTick=false
addon.RefreshCastBars()
assert(markers[1].alpha==0 and band.shown)
settings.castBarMindFlayTick=true
addon.RefreshCastBars()
latency=secret
refresh()
assert(markers[1].alpha>0 and not band.shown and not band.caption.shown)
latency,start=90,secret
refresh()
assert(bar.shown and markers[1].alpha==0 and not band.shown)
start,spell=2000,secret
refresh()
assert(bar.shown and markers[1].alpha==0 and not band.shown)
spell=5143
refresh()
assert(markers[1].alpha==0 and not band.shown,"Arcane Missiles shares the tick count")
spell=15407
refresh()
assert(markers[1].alpha>0 and band.shown)
spell=nil
refresh()
assert(not bar.shown and markers[1].alpha==0 and not band.shown)
'''


CHANNELS = r'''
local methods=getmetatable(UIParent).__index
methods.HookScript=methods.SetScript
function methods:SetVertexColorFromBoolean() end
function methods:SetColorTexture(r,g,b,a) self.tintAlpha=a end
function addon.OptionValue(key) return settings[key] end
function addon.OptionEnabled(key) return settings[key]==true end
function addon.SetRoundedBarOutline() end
function addon.NewUIFontString(frame) return frame:CreateFontString() end
local secret={}
function issecretvalue(value) return value==secret end
local start,finish,spell,id=0,6000,19305,1
function UnitExists() return true end
function UnitCastingInfo() end
function UnitChannelInfo() return 'Channel',nil,1,start,finish,false,false,spell,false,nil,id end
function UnitChannelDuration() return UnitCastingDuration() end
local function makeBar(parent)
    local bar=CreateFrame('StatusBar',nil,parent)
    bar:SetWidth(300)
    return bar
end
SetCombat(false)
local bars={}
for _,unit in ipairs({'player','target','targettarget'}) do
    local owner=CreateFrame('Frame')
    owner.unit=unit
    owner:SetWidth(300)
    local bar=addon.CreateCastBar(owner,makeBar,addon.NewUIFontString)
    table.insert(bars,bar)
end
local function check(count,guide)
    for _,bar in ipairs(bars) do
        bar.scripts.OnEvent(bar,'UNIT_SPELLCAST_CHANNEL_UPDATE',bar.unit)
        assert(bar.shown and bar.timeGuides==guide)
        for i=1,math.max(#bar.ticks,count) do
            local t=bar.ticks[i]
            if i<=count then
                assert(t and t.shown and (t.tintAlpha<.6)==guide)
                assert(t.point[4]>0 and t.point[4]<bar:GetWidth())
            else assert(not t.shown) end
        end
    end
end
check(5,false)
finish=4000
check(3,false)
assert(math.abs(bars[1].ticks[1].point[4]-225)<.01)
for _,entry in ipairs({{402261,2000,1},{1316994,2000,1},{15407,3000,2},{413259,6000,5},
    {20578,10000,4},{14295,6000,5},{1120,15000,4},{11695,10000,9},{11684,15000,14},
    {13544,5000,4},{25345,5000,4}}) do
    spell,finish,id=entry[1],entry[2],id+1
    check(entry[3],false)
end
spell,finish,id=9999999,4500,id+1
check(4,true)
assert(math.abs(bars[1].ticks[1].point[4]-300*3.5/4.5)<.01)
finish=3200
check(3,true)
finish,id=120000,id+1
check(19,true)
finish,id=850,id+1
check(1,true)
start,finish,spell,id=secret,secret,secret,secret
check(2,true)
spell=19305
check(5,false)
settings.castBarShowChannelTicks=false
addon.RefreshCastBars()
check(0,false)
settings.castBarShowChannelTicks=true
addon.RefreshCastBars()
check(5,false)
function UnitChannelInfo() end
for _,bar in ipairs(bars) do
    bar.scripts.OnEvent(bar,'UNIT_SPELLCAST_CHANNEL_STOP',bar.unit)
    assert(not bar.shown)
    for _,t in ipairs(bar.ticks) do assert(not t.shown) end
end
'''


def verify_layers_cast(nameplate_source, cast_source):
    for source, case in ((nameplate_source, DANGER), (cast_source, FLAY)):
        lua = LuaRuntime()
        lua.execute(UI_MOCK)
        lua.execute(source, "DakUnitFrames", lua.globals().addon)
        lua.execute(case)
    if "local function timeDivisions" in cast_source:
        lua=LuaRuntime()
        lua.execute(UI_MOCK)
        lua.execute(cast_source, "DakUnitFrames", lua.globals().addon)
        lua.execute(CHANNELS)
        print("PASS: channel timing, spell intervals, shortening, bounded guides and secret values on all unit cast bars")
    print("PASS: dangerous casts, selected sound, interrupt credit, Mind Flay ticks, latency, cancellation and restricted data")


if __name__ == "__main__":
    verify_layers_cast(*((ROOT / "DakUnitFrames" / name).read_text() for name in ("Nameplates.lua", "CastBar.lua")))
