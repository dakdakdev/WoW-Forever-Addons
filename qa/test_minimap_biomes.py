"""Check Forever terrain lookup and the existing minimap's one-line zone control."""

import re
from pathlib import Path
from test_minimap_header import _load_minimap


WORLD = r'''
secret={}
function issecretvalue(value) return value==secret end
function GetLocale() return locale or 'enUS' end
function GetRealZoneText() return outdoor end
function GetZoneText() return zoneName end
function GetSubZoneText() return sub end
function GetMinimapZoneText() return mini end
function GetInstanceInfo() return instance,kind or 'none',0,'',0,false,false,instanceID end
function InCombatLockdown() return combat or false end
mapLookups,areaLookups=0,0
maps,localized={},{}
C_Map={
 GetBestMapForUnit=function(unit) assert(unit=='player');return playerMap end,
 GetAreaInfo=function(id)
  areaLookups=areaLookups+1
  assert(id<100000)
  return localized[id]
 end,
 GetMapInfo=function(id)
  mapLookups=mapLookups+1
  assert(type(id)=='number' and mapLookups<40)
  return maps[id]
 end,
}
function reset()
 outdoor,zoneName,sub,mini,instance,kind,instanceID,playerMap=nil,nil,nil,nil,nil,nil,nil,nil
 mapLookups=0
end
local timers={}
C_Timer={NewTimer=function(_,callback)
 local t={run=callback,Cancel=function(self) self.cancel=true end}
 table.insert(timers,t)
 return t
end}
function settle()
 local batch=timers
 timers={}
 for _,t in ipairs(batch) do if not t.cancel then t.run() end end
 assert(#timers==0,'biome timer must not poll')
end
function showZone(name,section)
 reset()
 outdoor,sub,mini=name,section,section or name
 MinimapZoneText:SetText(mini)
 dispatch('ZONE_CHANGED')
 settle()
end
-- Native UI mock has a function for __index. Customize font measurements
-- per label to allow multiline detail rows and the UTF-8 separator.
local function measured(self)
 if self==MinimapZoneText and secretTitle then return secret end
 local width=0
 for line in (self.text or ''):gmatch('[^\n]+') do
  local n=0
  for ch in line:gmatch('[%z\1-\127\194-\244][\128-\191]*') do
   local w=.55
   if (' .,:il·'):find(ch,1,true) then w=.27
   elseif ('MW'):find(ch,1,true) then w=.83 end
   n=n+w
  end
  width=math.max(width,n*(self.fontSize or 11))
 end
 return width
end
MinimapZoneText.GetUnboundedStringWidth=measured
function MinimapZoneText:GetText() return self.text end
local create=CreateFrame
function CreateFrame(...)
 local f=create(...)
 if f.kind=='FontString' then f.GetUnboundedStringWidth=measured end
 function f:UnregisterAllEvents() self.events={} end
 return f
end
local setWidth=MinimapZoneText.SetWidth
function MinimapZoneText:SetWidth(width)
 assert(not combat,'changed the native title in combat')
 return setWidth(self,width)
end
function fireZone(event)
 for _,callback in ipairs(zone.hooks[event] or {}) do callback(zone) end
end
function checkDetail(expected)
 local detail=assert(DakUIMinimapHeader.biomeDetail)
 assert(detail:IsShown() and detail.mouse==false)
 if not rowDetails then
  assert(detail.list.text==table.concat(expected,'\n'))
  assert(detail.width>=detail.list:GetUnboundedStringWidth()+16)
  return
 end
 assert(detail.parent==UIParent and detail.point[2]==zone)
 assert(detail.count.text==#expected..(#expected==1 and ' biome' or ' biomes'))
 assert(detail.width>=detail.heading:GetUnboundedStringWidth()+detail.count:GetUnboundedStringWidth()+32)
 local bottom=22
 for i,value in ipairs(expected) do
  local row=assert(detail.rows[i])
  assert(row.parent==detail and row:IsShown() and row.text==value)
  assert(not row.text:find('\n',1,true),'biomes must have separate text fields')
  local p=row.point
  assert(p[2]==detail and p[1]=='TOPLEFT' and p[3]=='TOPLEFT')
  assert(p[4]>=8 and p[4]+row:GetUnboundedStringWidth()<=detail.width-8,'clipped biome name')
  assert(-p[5]>=bottom,'overlapping biome names')
  bottom=-p[5]+row.fontSize+2
 end
 assert(bottom<=detail.height-4,'clipped last biome')
 for i=#expected+1,#detail.rows do assert(not detail.rows[i]:IsShown(),'stale biome row') end
end
function checkFit()
 local label=DakUIMinimapHeader.biomes
 assert(label.wordWrap==false and not MinimapZoneText.wordWrap)
 if label:IsShown() then
  local offset=assert(label.point)[4]
  local titleWidth=math.min(MinimapZoneText:GetUnboundedStringWidth(),MinimapZoneText:GetWidth())
  local inset=MinimapZoneText.point[4]
  assert(offset>=inset+titleWidth+3,'biome overlaps title')
  assert(offset+label:GetUnboundedStringWidth()<=zone:GetWidth()-inset,'biome overlaps calendar')
  assert(label.point[2]==zone and label.point[5]==0)
 end
end
'''


def verify_minimap_biomes(sources, row_details=True):
    def load():
        lua = _load_minimap(sources["Minimap.lua"], sources["Typography.lua"])
        lua.globals().rowDetails = row_details
        lua.execute(WORLD)
        for name in ("Options", "Biomes"):
            lua.execute(sources[name+".lua"], "DakUnitFrames", lua.globals().addon)
        return lua

    lua = load()
    g = lua.globals()
    rows = re.findall(r'^ \[(\d+)\]=\{"([^"]+)","([^"]+)"(?:,(\d+))?\},', sources["Biomes.lua"], re.M)
    places = {key: name for key, name, _, _ in rows}
    assert len(rows) == len(places) >= 117
    for key,name,tags,parent in rows:
        g.outdoor = places[parent] if parent else name
        g.sub = name if parent else None
        assert g.addon.CurrentBiomes() == (tags,int(key)), name
    lua.execute(r'''
reset()
outdoor,sub='Elwynn Forest','Gadgetzan'
assert(addon.CurrentBiomes()=='Forest','subzone from another area leaked')
outdoor='Tanaris'
assert(addon.CurrentBiomes()=='Wasteland, Desert, City')
outdoor,sub='Stranglethorn Vale','Booty Bay'
assert(addon.CurrentBiomes()=='Forest, Mountain, City')
outdoor,sub='Burning Steppes','Blackrock Mountain'
assert(addon.CurrentBiomes()=='Mountain, City, Volcanic')
assert(areaLookups==0,'English client should not need localized lookups')
''')
    print("PASS: minimap biome matching across all mapped areas and parent-scoped subzones")

    lua.execute(r'''
reset()
kind,instance,outdoor,sub='pvp','Arathi Basin','Winterspring','Everlook'
for id,tags in pairs({[529]='Forest, Mountain',[489]='Forest, City',[30]='Forest, Snow, Mountain',[2997]='Forest'}) do
 instanceID=id
 assert(addon.CurrentBiomes()==tags,'battleground instance lookup')
end
instanceID,instance,playerMap=secret,secret,1461
assert(addon.CurrentBiomes()=='Forest, Mountain')
kind,instance='party','Lower Blackrock Spire'
assert(addon.CurrentBiomes()=='Underground, City, Volcanic')
instance='Stratholme (Undead)'
assert(addon.CurrentBiomes()=='Wasteland, Haunted, City')
instance,sub='Hyjal Summit','The Undergrove'
assert(addon.CurrentBiomes()=='Forest, Marsh, Mountain, Haunted, Underground')
instance,sub,mini='The Barrow Deeps',nil,'The Barrow Deeps'
assert(addon.CurrentBiomes()=='Underground')
sub='Lucent Grotto'
assert(addon.CurrentBiomes()=='Snow, Underground')
reset()
playerMap=901
maps[901]={name='Floor 1',parentMapID=902}
maps[902]={name='Scholomance'}
assert(addon.CurrentBiomes()=='Haunted, City')
maps[902]={name='Unknown',parentMapID=901}
assert(not addon.CurrentBiomes() and mapLookups<=8)
outdoor,zoneName,mini,sub,instance,instanceID,kind,playerMap=secret,secret,secret,secret,secret,secret,secret,secret
assert(not addon.CurrentBiomes())
''')
    print("PASS: battleground IDs, dungeon aliases, raid rooms, bounded map parents and restricted location data")

    load().execute(r'''
locale='deDE'
localized[440],localized[976]='Ödlandtest','Handelsstadt'
localized[1]=secret
outdoor,sub='Ödlandtest','Handelsstadt'
assert(addon.CurrentBiomes()=='Wasteland, Desert, City')
local reads=areaLookups
sub=''
assert(addon.CurrentBiomes()=='Wasteland, Desert' and areaLookups==reads)
''')
    print("PASS: localized zone and town matching with a single area index")

    lua = load()
    lua.execute(r'''
DakUnitFramesDB={options={minimapSize=270,minimapKeepAddonButtons=true}}
local opts=DakUnitFramesDB.options
assert(addon.OptionEnabled('minimapBiomes'))
outdoor='Arathi Basin'
MinimapZoneText:SetText(outdoor)
assert(addon.InitializeMinimap(DakUnitFramesDB))
local label=DakUIMinimapHeader.biomes
assert(label:IsShown() and label.text=='· Forest, Mountain')
assert(MinimapZoneText.text==outdoor and MinimapZoneText.color[2]==1 and zone.scripts.OnClick==nativeClick)
checkFit()
for _,size in ipairs({0,166,194,240}) do
 opts.minimapSize=size
 addon.RefreshMinimap()
 for _,place in ipairs({'Elwynn Forest','Ironforge','Blackrock Spire','Alterac Valley','Arathi Basin',
   'Warsong Gulch','Darkspear Islands','Felwood','The Barrens','Stratholme','Blackrock Depths','Duskwood'}) do
  showZone(place)
  checkFit()
  assert(label:IsShown(),place..' lacks an inline tag at '..size)
  fireZone('OnEnter')
  assert(DakUIMinimapHeader.biomeDetail.heading.text==place)
  fireZone('OnLeave')
 end
end
for _,place in ipairs({'Elwynn Forest','Arathi Basin','Eastern Plaguelands','Undercity','Ironforge','Blackrock Depths','Alterac Valley'}) do
 showZone(place)
 for size=75,395,5 do
  opts.minimapSize=size
  addon.RefreshMinimap()
  checkFit()
  if size==395 then assert(label:IsShown() and not label.text:find('+',1,true)) end
 end
end
opts.minimapSize=220
addon.RefreshMinimap()
showZone('Alterac Valley')
assert(label:IsShown() and label.text:match('%+%d$'))
fireZone('OnEnter')
local detail=assert(DakUIMinimapHeader.biomeDetail)
assert(detail:IsShown() and detail.mouse==false)
checkDetail({'Forest and Grassland','Snowy','Mountainous'})
showZone('Ironforge')
checkDetail({'Cavernous or Underground','Stronghold or City','Volcanic'})
fireZone('OnLeave')
assert(not detail:IsShown())
opts.minimapSize=90
addon.RefreshMinimap()
assert(not label:IsShown())
fireZone('OnEnter')
assert(detail:IsShown())
fireZone('OnLeave')
''')
    print("PASS: single-line biome display at 65 sizes, compact +N, hover expansion and native zone controls")

    lua.execute(r'''
local opts=DakUnitFramesDB.options
local label,detail=DakUIMinimapHeader.biomes,DakUIMinimapHeader.biomeDetail
opts.minimapSize=320
addon.RefreshMinimap()
showZone('Winterspring')
assert(label.text=='· Forest, Snow, Mountain')
sub='Everlook'
dispatch('ZONE_CHANGED_INDOORS')
settle()
assert(label.text:find('City'))
combat=true
showZone('Wetlands')
assert(label:IsShown() and label.text=='· Forest, Marsh')
checkFit()
secretTitle=true
dispatch('ZONE_CHANGED')
assert(not label:IsShown())
secretTitle=false
for _,region in ipairs({MinimapZoneText,zone}) do
 local previous=region.GetWidth
 region.GetWidth=function() return secret end
 dispatch('ZONE_CHANGED')
 assert(not label:IsShown())
 region.GetWidth=previous
end
combat=false
dispatch('PLAYER_REGEN_ENABLED')
settle()
assert(label:IsShown())
showZone('Unmapped future area')
assert(not label:IsShown())
dispatch('PLAYER_ENTERING_WORLD')
outdoor='Elwynn Forest'
MinimapZoneText:SetText(outdoor)
settle()
assert(label:IsShown() and label.text=='· Forest')
dispatch('ZONE_CHANGED')
dispatch('PLAYER_LEAVING_WORLD')
settle()
assert(not label:IsShown(),'previous zone revived during loading')
dispatch('LOADING_SCREEN_DISABLED')
assert(label:IsShown())
opts.minimapBiomes=false
addon.RefreshMinimap()
assert(MinimapZoneText:GetWidth()==zone:GetWidth()-16)
fireZone('OnEnter')
showZone('Arathi Basin')
assert(not label:IsShown() and not detail:IsShown())
opts.minimapBiomes=true
addon.RefreshMinimap()
assert(label:IsShown() and label.text=='· Forest, Mountain')
fireZone('OnLeave')
''')
    print("PASS: zone changes, combat-safe updates, loading races, unknown places and live minimap toggle")

    if row_details:
        lua.execute(r'''
local opts=DakUnitFramesDB.options
opts.minimapSize=185
addon.RefreshMinimap()
showZone('Ironforge')
local label,detail=DakUIMinimapHeader.biomes,DakUIMinimapHeader.biomeDetail
assert(label:IsShown() and label.text:match('%+2$'),label.text)
fireZone('OnEnter')
checkDetail({'Cavernous or Underground','Stronghold or City','Volcanic'})
showZone('Hyjal Summit','The Undergrove')
checkDetail({'Forest and Grassland','Marsh and Swamp','Mountainous','Haunted','Cavernous or Underground'})
local last=detail.rows[5]
showZone('Elwynn Forest')
checkDetail({'Forest and Grassland'})
opts.combatHideTooltips=true
combat=true
dispatch('PLAYER_REGEN_DISABLED')
assert(not detail:IsShown())
combat=false
dispatch('PLAYER_REGEN_ENABLED')
checkDetail({'Forest and Grassland'})
showZone('Unknown')
assert(not detail:IsShown())
showZone('Hyjal Summit','The Undergrove')
assert(detail.rows[5]==last and last:IsShown())
zone:Hide()
assert(not detail:IsShown())
zone:Show()
fireZone('OnEnter')
DakUIMinimapHeader:Hide()
assert(not detail:IsShown())
DakUIMinimapHeader:Show()
fireZone('OnEnter')
assert(zone.scripts.OnClick==nativeClick and not zone.hooks.OnClick)
''')
        expanded = {'Forest':'Forest and Grassland','Snow':'Snowy','Mountain':'Mountainous',
                    'Underground':'Cavernous or Underground','City':'Stronghold or City','Marsh':'Marsh and Swamp'}
        for key,name,tags,parent in rows:
            lua.globals().showZone(places[parent] if parent else name, name if parent else None)
            lua.globals().checkDetail(lua.table_from([expanded.get(tag,tag) for tag in tags.split(', ')]))
        lua.execute("dispatch('PLAYER_LEAVING_WORLD');settle();assert(not DakUIMinimapHeader.biomeDetail:IsShown())")
        print(f"PASS: compact +2, full biome rows at {len(rows)} areas, no overlap, clipping or stale rows in simulated layout")


if __name__ == "__main__":
    root=Path(__file__).resolve().parents[1]/"DakUnitFrames"
    verify_minimap_biomes({p.name:p.read_text() for p in root.glob("*.lua")})
