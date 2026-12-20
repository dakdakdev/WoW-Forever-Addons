local _,addon=...

-- Forever area classifications from BiomeInfo-v2.0.0-forever.zip, file 10386199.
-- By Lahume-wow (MIT, see Media/Biomes-LICENSE.txt). Two room keys are synthetic.
-- Each subzone lists all applicable biomes, including inherited terrain.
local areas={
 [1]={"Dun Morogh","Forest, Snow, Mountain"},
 [3]={"Badlands","Wasteland, Desert, Mountain"},
 [4]={"Blasted Lands","Wasteland, Desert"},
 [8]={"Swamp of Sorrows","Forest, Marsh, Haunted"},
 [10]={"Duskwood","Forest, Haunted"},
 [11]={"Wetlands","Forest, Marsh"},
 [12]={"Elwynn Forest","Forest"},
 [14]={"Durotar","Wasteland, Desert"},
 [15]={"Dustwallow Marsh","Forest, Marsh"},
 [16]={"Azshara","Forest, Mountain"},
 [17]={"The Barrens","Wasteland, Desert, Mountain"},
 [25]={"Blackrock Mountain","Mountain, City, Volcanic"},
 [28]={"Western Plaguelands","Forest, Wasteland, Haunted"},
 [33]={"Stranglethorn Vale","Forest, Mountain"},
 [36]={"Alterac Mountains","Snow, Mountain"},
 [38]={"Loch Modan","Forest, Mountain"},
 [40]={"Westfall","Forest, Wasteland"},
 [41]={"Deadwind Pass","Wasteland, Mountain, Haunted"},
 [44]={"Redridge Mountains","Forest, Mountain"},
 [45]={"Arathi Highlands","Forest, Mountain"},
 [46]={"Burning Steppes","Wasteland, Mountain, Volcanic"},
 [47]={"The Hinterlands","Forest, Mountain"},
 [51]={"Searing Gorge","Wasteland, Mountain, Volcanic"},
 [85]={"Tirisfal Glades","Forest, Wasteland, Haunted"},
 [130]={"Silverpine Forest","Forest, Wasteland, Haunted"},
 [139]={"Eastern Plaguelands","Forest, Wasteland, Haunted"},
 [141]={"Teldrassil","Forest"},
 [148]={"Darkshore","Forest, Marsh"},
 [209]={"Shadowfang Keep","Forest, Haunted, City"},
 [215]={"Mulgore","Forest, Mountain"},
 [267]={"Hillsbrad Foothills","Forest, Mountain"},
 [331]={"Ashenvale","Forest"},
 [357]={"Feralas","Forest, Marsh"},
 [361]={"Felwood","Forest, Wasteland, Haunted"},
 [400]={"Thousand Needles","Desert, Mountain"},
 [405]={"Desolace","Wasteland, Desert"},
 [406]={"Stonetalon Mountains","Forest, Mountain"},
 [440]={"Tanaris","Wasteland, Desert"},
 [490]={"Un'Goro Crater","Forest, Marsh"},
 [491]={"Razorfen Kraul","Wasteland, City"},
 [493]={"Moonglade","Forest"},
 [616]={"Mount Hyjal","Forest, Mountain"},
 [618]={"Winterspring","Forest, Snow, Mountain"},
 [717]={"The Stockade","Underground, City"},
 [718]={"Wailing Caverns","Marsh, Underground"},
 [719]={"Blackfathom Deeps","City"},
 [721]={"Gnomeregan","Underground, City"},
 [722]={"Razorfen Downs","Wasteland, Haunted, City"},
 [796]={"Scarlet Monastery","Haunted, City"},
 [1176]={"Zul'Farrak","Wasteland, Desert, Haunted, City"},
 [1337]={"Uldaman","Desert, Underground, City"},
 [1377]={"Silithus","Wasteland, Desert"},
 [1477]={"The Temple of Atal'Hakkar","Marsh, Haunted, City"},
 [1497]={"Undercity","Wasteland, Haunted, Underground, City"},
 [1519]={"Stormwind City","Forest, City"},
 [1537]={"Ironforge","Underground, City, Volcanic"},
 [1581]={"The Deadmines","Underground, City"},
 [1583]={"Blackrock Spire","Underground, City, Volcanic"},
 [1584]={"Blackrock Depths","Underground, City, Volcanic"},
 [1637]={"Orgrimmar","Wasteland, Desert, City"},
 [1638]={"Thunder Bluff","Mountain, City"},
 [1657]={"Darnassus","Forest, City"},
 [1977]={"Zul'Gurub","Forest, Haunted, City"},
 [2017]={"Stratholme","Wasteland, Haunted, City"},
 [2057]={"Scholomance","Haunted, City"},
 [2100]={"Maraudon","Marsh, Haunted, Underground"},
 [2159]={"Onyxia's Lair","Underground, Volcanic"},
 [2437]={"Ragefire Chasm","Underground"},
 [2557]={"Dire Maul","Forest, Haunted, City"},
 [2597]={"Alterac Valley","Forest, Snow, Mountain"},
 [2677]={"Blackwing Lair","Underground, City, Volcanic"},
 [2717]={"Molten Core","Underground, Volcanic"},
 [3277]={"Warsong Gulch","Forest, City"},
 [3358]={"Arathi Basin","Forest, Mountain"},
 [3428]={"Ahn'Qiraj","Desert, City"},
 [3429]={"Ruins of Ahn'Qiraj","Desert, City"},
 [3456]={"Naxxramas","Haunted, City"},
 [16076]={"Temple of Ahn'Qiraj","Desert, City"},
 [16544]={"City of Dalaran","City"},
 [16550]={"The Drowned City","Marsh, Haunted, City"},
 [16554]={"Blackmaw Hold","Forest, Mountain, Underground, City"},
 [16591]={"Riverglades","Forest, Marsh"},
 [16593]={"Zephras Isle","Forest, Mountain"},
 [16597]={"Hyjal Summit","Forest, Mountain"},
 [16606]={"Darkspear Islands","Forest"},
 [16611]={"Ruins of Lordaeron","Wasteland, Haunted, City"},
 [16620]={"Alcaz Prison","Underground, City"},
 [16651]={"Shen'dralas","Forest, Wasteland, Haunted"},
 [16667]={"The Shaper's Terrace","Forest, Marsh"},
 [16732]={"Excavation Site: Wetlands","Forest, Marsh"},
 [16842]={"Krol'dok Stronghold","Forest, Mountain, City"},
 [16871]={"The Barrow Deeps","Underground"},
 [16919]={"The Hall of Thanes","Haunted, Underground, City"},
 -- These names are only valid under the specified parent area.
 [35]={"Booty Bay","Forest, Mountain, City",33},
 [489]={"Thalanaar","Forest, Marsh",357},
 [976]={"Gadgetzan","Wasteland, Desert, City",440},
 [2177]={"Battle Ring","Forest, Mountain",33},
 [2255]={"Everlook","Forest, Snow, Mountain, City",618},
 [3217]={"The Maul","Forest, Marsh",357},
 [3478]={"Gates of Ahn'Qiraj","Desert, City",1377},
 [16558]={"Dalaran","City",16544},
 [16587]={"Southern Peaks","Forest, Snow, Mountain",16597},
 [16590]={"Verdant Labyrinth","Forest, Mountain, Haunted",16597},
 [16638]={"Valanaar","Forest, Mountain, City",16593},
 [16805]={"The Undergrove","Forest, Marsh, Mountain, Haunted, Underground",16597},
 [17179]={"Shimmering Cavern","Snow, Underground",16871},
 [17180]={"The Barrow Deeps","Haunted, Underground",16871},
 [17181]={"Vor'danar Prison","Wasteland, Underground, City",16871},
 [17182]={"Vault of Chains","Wasteland, Underground, City",16871},
 [17183]={"Blackmaw Den","Forest, Marsh, Underground",16871},
 [17184]={"Seat of the Raven","Snow, Underground, City",16871},
 [17185]={"Fungi Forest","Forest, Marsh, Underground",16871},
 [17186]={"Lucent Grotto","Snow, Underground",16871},
 [17187]={"Silken Hollow","Marsh, Underground",16871},
 [17188]={"Lair of the Seer","Forest, Marsh, Underground",16871},
 [17189]={"The Shadow Expanse","Underground",16871},
 [17845]={"Dreambound Pinnacle","Forest, Mountain",16597},
 [139391]={"Prison of Desire","Wasteland, Underground, City",16871},
 [139803]={"Enfeeblement Chamber","Wasteland, Underground, City",16871},
}

-- These three ID spaces are distinct. In particular 489 is both a
-- battleground instance ID and the area ID for Thalanaar.
local bgInstance={[30]=2597,[489]=3277,[529]=3358,[2997]=16606}
local bgMap={[1459]=2597,[1460]=3277,[1461]=3358,[2524]=16606}
local zones,subzones
local function readable(value)
 return not (issecretvalue and issecretvalue(value))
end

local function key(name)
 if readable(name) and type(name)=='string' and name~='' then
  return (name:lower():gsub('’',"'"):gsub('^%s+',''):gsub('%s+$',''))
 end
end

local function indexAreas()
 zones,subzones={},{}
 local locale=GetLocale and GetLocale()
 local localize=locale~='enUS' and locale~='enGB' and C_Map and C_Map.GetAreaInfo
 for id,area in pairs(areas) do
  local parent=area[3]
  local index=zones
  if parent then
   subzones[parent]=subzones[parent] or {}
   index=subzones[parent]
  end
  index[key(area[1])]=id
  -- The two large room keys are internal identifiers, not AreaTable entries.
  if localize and id<100000 then
   local ok,translated=pcall(localize,id)
   local translatedKey=ok and key(translated)
   if translatedKey then index[translatedKey]=id end
  end
 end
 zones['stormwind']=1519
 zones['hyjal']=616
 zones['dalaran']=16544
 zones['deadmines']=1581
 zones['stormwind stockade']=717
 zones['sunken temple']=1477
 zones["temple of atal'hakkar"]=1477
 zones['lower blackrock spire']=1583
 zones['upper blackrock spire']=1583
 zones['stratholme (live)']=2017
 zones['stratholme (undead)']=2017
 for _,wing in ipairs({'east','west','north'}) do
  zones['dire maul - '..wing]=2557
  zones['dire maul '..wing]=2557
 end
end

local function playerMap()
 if not (C_Map and C_Map.GetBestMapForUnit) then return end
 local map=C_Map.GetBestMapForUnit('player')
 -- The map for a dungeon floor may only have the name of the room.
 for _=1,6 do
  if not readable(map) or type(map)~='number' or map<=0 then break end
  if bgMap[map] then return bgMap[map] end
  if not C_Map.GetMapInfo then break end
  local info=C_Map.GetMapInfo(map)
  if not readable(info) or not info then break end
  local area=zones[key(info.name)]
  if area then return area end
  map=info.parentMapID
 end
end

-- Prefer the active instance over outdoor text left over from the loading
-- screen. A matching room can refine its own parent, never an unrelated zone.
function addon.CurrentBiomes()
 if not zones then indexAreas() end
 local area
 if GetInstanceInfo then
  local name,kind,_,_,_,_,_,id=GetInstanceInfo()
  if readable(kind) and (kind=='pvp' or kind=='raid' or kind=='party') then
   if kind=='pvp' and readable(id) then area=bgInstance[id] end
   area=area or zones[key(name)] or playerMap()
  end
 end
 local real=key(GetRealZoneText and GetRealZoneText())
 local zone=key(GetZoneText and GetZoneText())
 local sub=key(GetSubZoneText and GetSubZoneText())
 local mini=key(GetMinimapZoneText and GetMinimapZoneText())
 area=area or zones[real] or zones[zone] or playerMap() or zones[mini] or zones[sub]
 if not area then return end
 local rooms=subzones[area]
 if rooms then
  local room=rooms[sub]
  -- The Barrow Deeps contains a room named exactly like the instance.
  if not room and zones[mini]~=area then room=rooms[mini] end
  if not room and zones[zone]~=area then room=rooms[zone] end
  if not room and zones[real]~=area then room=rooms[real] end
  area=room or area
 elseif (area==46 or area==51) and (zones[sub]==25 or zones[mini]==25) then
  area=25
 end
 return areas[area][2],area
end
