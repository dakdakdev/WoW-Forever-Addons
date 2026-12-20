local _, addon = ...
local title = 'Dak UI'
local function toggle(key,label,default,reload)
 return {key=key,label=label,default=default==true,reload=reload==true}
end
local function meter(key,label,min,max,step,default)
 return {key=key,label=label,min=min,max=max,step=step,default=default}
end
local function dimension(unit,index,label,max)
 local entry=meter(unit..'Dimension'..index,label,0,max,1,0)
 entry.unit,entry.index=unit,index
 return entry
end
local function choice(key,label,choices,default)
 return {key=key,label=label,choices=choices,default=default}
end
local function group(key,label)
 local entry=toggle(key,label,false,true)
 entry.group=true
 return entry
end
local function textEntry(key,label,default)
 return {key=key,label=label,default=default,editable=true}
end
local pages = {
 {name='Unit Frames',detail='Player, target, target of target, cast bars and target auras.',entries={
  toggle('unitFrames','Use Dak unit frames',true,true),
  toggle('castBarUnitPlayer','Show cast bar below the player frame',true),
  {key='showBlizzard',label='Also show Blizzard player and target frames',legacy=true,default=false,reload=true},
  meter('unitFrameOpacity','Frame opacity (%)',25,100,5,100),
  toggle('showUnitLevels','Show levels on player and target frames',true),
  toggle('dimOutOfRangeTarget','Dim target frame outside spell range',true),
  choice('unitFrameHealthStyle','Unit frame health colors',{'class','green'},'class'),
  toggle('abbreviatedHealth','Abbreviate health numbers'),
  toggle('combatHideTooltips','Hide unit hover tooltips in combat'),
  toggle('hideTargetAuras','Hide target aura rows'),
  toggle('targetDispelPriority','Prioritize enemy buffs you can dispel',true),
  toggle('hideTargetAuraSwipe','Hide target aura timer shading'),
  toggle('hideUnitHealPrediction','Hide incoming heals on unit, party, and raid frames'),
  toggle('hideUnitAbsorbPrediction','Hide absorbs on player, target, and group frames'),
  toggle('hideIncomingResurrection','Hide incoming resurrection icons on target and group frames'),
  toggle('hideExecute','Hide target execute marker'),
  toggle('unitFrameGoldBorder','Gold health bar border'),
  meter('targetAuraSize','Target aura icon size',14,40,1,24),
  dimension('player',1,'Player width (0 = auto)',600),
  dimension('player',2,'Player health height (0 = auto)',320),
  dimension('player',3,'Player power height (0 = auto)',80),
  dimension('target',1,'Target width (0 = auto)',600),
  dimension('target',2,'Target health height (0 = auto)',320),
  dimension('target',3,'Target power height (0 = auto)',80),
  dimension('targettarget',1,'Target of target width (0 = auto)',600),
  dimension('targettarget',2,'Target of target height (0 = auto)',320),
 }},
 {name='Cast Bars',reset='ResetCastBarLayout',detail='The standalone player bar replaces Blizzard’s cast bar and can run alongside the Dak bar below your player frame. Short, dim marks are progress guides when tick timing is unknown.',entries={
  toggle('hideCastBars','Hide Dak cast bars'),
  toggle('castBarStandalonePlayer','Show standalone player cast bar'),
  toggle('castBarStandaloneOutsideIcon','Place standalone spell icon outside the left edge',true),
  toggle('castBarShowChannelTicks','Show channel ticks and timing guides',true),
  meter('standalonePlayerCastWidth','Standalone player cast width (0 = auto)',0,600,1,0),
  meter('standalonePlayerCastHeight','Standalone player cast height (0 = auto)',0,48,1,0),
  meter('targetCastWidth','Target cast width (0 = attached width)',0,600,1,0),
  meter('targetCastHeight','Target cast height (0 = default)',0,48,1,0),
  meter('targettargetCastWidth','Target of target cast width (0 = attached width)',0,600,1,0),
  meter('targettargetCastHeight','Target of target cast height (0 = default)',0,48,1,0),
 }},
 {name='Cast Styling',detail='Adjust the appearance of Dak unit frame and standalone cast bars.',entries={
  choice('castBarTheme','Bar colors',{'gold','cool','highContrast'},'gold'),
  choice('castBarBorderStyle','Bar border',{'none','slate','gold'},'slate'),
  meter('castBarOpacity','Bar opacity (%)',0,100,1,100),
  meter('castBarBackgroundOpacity','Background opacity (%)',0,100,1,95),
  meter('castBarFontSize','Spell and timer text size (0 = fit bar)',0,24,1,0),
  toggle('castBarHideIcon','Hide spell icon'),
  choice('castBarIconSide','Target spell icon side',{'left','right'},'left'),
  meter('castBarIconSize','Spell icon size (0 = auto)',0,40,1,0),
  toggle('castBarHideTime','Hide remaining time'),
  choice('castBarTimePrecision','Timer decimal places',{0,1,2},1),
  toggle('castBarShowSpark','Show a spark at the fill edge'),
  choice('castBarTickStyle','Channel tick color',{'light','dark','gold'},'light'),
  meter('castBarTickWidth','Channel tick width',1,4,1,1),
 }},
 {name='Party & Raid',detail='Use the Party 5, Raid 10, Raid 20, and Raid 40 previews in Move / Resize to position each layout.',entries={
  group('partyFrames','Use Dak party frames'),
  group('raidFrames','Use Dak raid frames'),
  toggle('groupBlizzardControls','Keep Blizzard’s group controls at the screen edge'),
  toggle('highlightSelf','Outline your group frame'),
  toggle('groupGoldBorder','Gold health bar border'),
  toggle('showGroupRoles','Show assigned group role icons',true),
  toggle('showGroupReadyCheck','Show ready checks on party and raid frames',true),
  toggle('hideGroupBuffs','Hide personal buffs on group frames'),
  toggle('hideGroupHealerAuras','Hide other healers’ auras on group frames'),
  toggle('hideGroupDebuffs','Hide group debuff icons'),
  toggle('hideDispelTint','Hide dispel overlays'),
  toggle('groupLargeDispelIcon','Enlarge the debuff that triggers a dispel overlay',true),
  meter('groupHealthBrightness','Group health fill brightness (%)',45,100,1,72),
  meter('groupFrameOpacity','Group frame opacity (%)',25,100,5,100),
  meter('partyCellWidth','Party frame width (0 = auto)',0,300,5,0),
  meter('partyCellHeight','Party frame height (0 = auto)',0,100,2,0),
  meter('raid10CellWidth','Raid 10 frame width (0 = auto)',0,160,4,0),
  meter('raid10CellHeight','Raid 10 frame height (0 = auto)',0,80,2,0),
  meter('raid20CellWidth','Raid 20 frame width (0 = auto)',0,160,4,0),
  meter('raid20CellHeight','Raid 20 frame height (0 = auto)',0,80,2,0),
  meter('raid40CellWidth','Raid 40 frame width (0 = auto)',0,160,4,0),
  meter('raid40CellHeight','Raid 40 frame height (0 = auto)',0,80,2,0),
 }},
 {name='Nameplates',detail='Friendly player sizes follow the Blizzard bar. Move / Resize adjusts enemies. Protected plates stay with Blizzard.',entries={
  toggle('nameplates','Use Dak enemy nameplates',true),
  toggle('nameplateFriendly','Style friendly player health bars',true),
  meter('nameplateFriendlyWidth','Friendly width (% of Blizzard bar)',50,100,5,50),
  meter('nameplateFriendlyHeight','Friendly height (% of Blizzard bar)',60,100,5,80),
  toggle('nameplateFriendlyLevel','Show friendly level badge',true),
  toggle('showPlayerSurnames','Show player surnames on nameplates and unit frames',true),
  toggle('nameplateClassColors','Match enemy player colors to unit frames',true),
  toggle('nameplateShowHealth','Show enemy current and maximum health',true),
  toggle('nameplateShowPercent','Show health percentage',true),
  toggle('nameplateShowLevel','Show enemy level',true),
  toggle('nameplateSmoothHealth','Smooth health bar updates',true),
  choice('nameplateArrangement','Nameplate arrangement',{'stacked','overlap','client'},'stacked'),
  toggle('nameplateTargetGlow','Glow around the selected target',true),
  toggle('nameplateTargetArrow','Arrow on the selected target',true),
  toggle('nameplateGoldBorder','Keep gold target outline without glow'),
  toggle('nameplateQuietIdle','Dim and shrink idle hostile mobs',true),
  meter('nameplateIdleScale','Idle hostile nameplate scale (%)',60,100,1,80),
  meter('nameplateOpacity','Nameplate opacity (%)',35,100,5,100),
  meter('nameplateWidth','Enemy health bar width',70,340,1,154),
  meter('nameplateHeight','Enemy health bar height',8,56,1,16),
  meter('nameplateSelectedHeight','Selected height override (0 = use scale)',0,65,1,0),
  meter('nameplateSelectedScale','Selected target scale (%)',100,160,1,130),
  meter('nameplateNameSize','Enemy name size',8,22,1,12),
 }},
 {name='Plate Auras',detail='Major enemy defenses appear above the regular aura rows. Personal effects and crowd control keep their own spaces.',entries={
  toggle('hideNameplateAuras','Use Blizzard aura presentation'),
  toggle('nameplateShowPersonalAuras','Show your class effects',true),
  toggle('nameplateShowPriorityBuffs','Show major enemy defenses first',true),
  toggle('nameplateShowImportantBuffs','Show important enemy buffs',true),
  toggle('nameplateShowCrowdControl','Show crowd control',true),
  toggle('nameplateShowSpecialAuras','Show special effects such as Blackout',true),
  toggle('nameplateShowAuraTimers','Show aura timers',true),
  toggle('nameplateShowAuraSwipe','Show aura cooldown swipe',true),
  toggle('nameplateAuraPandemicColors','Change personal timer colors near expiration',true),
  meter('nameplateAuraSize','Aura icon size',10,40,1,21),
  meter('nameplateSpecialAuraSize','Special effect icon size',10,40,.2,22),
  meter('nameplateAuraTimerSize','Aura timer text size',7,22,1,10),
  meter('nameplateAurasPerRow','Icons per row',1,8,1,4),
  meter('nameplateAuraOffset','Gap above the nameplate',0,45,1,17),
 }},
 {name='Plate Combat',detail='Customize threat, spell casts, forecasts, and execute cues for spells you can use.',entries={
  toggle('nameplateThreatColors','Color enemy threat',true),
  toggle('nameplateAggroStripe','Add a stripe when you have aggro',true),
  toggle('nameplateThreatFlash','Show border cues when aggro changes',true),
  choice('nameplateThreatPalette','Threat palette',{'bright','original','amber'},'bright'),
  toggle('hideNameplateExecute','Hide the execute tick and glow'),
  toggle('nameplateShowHealPrediction','Show incoming heal prediction',true),
  toggle('nameplateShowShieldPrediction','Show absorb prediction',true),
  toggle('nameplateShowCast','Show enemy cast bars',true),
  toggle('nameplateShowCastProgress','Show cast progress',true),
  toggle('nameplateShowInterruptResult','Show who interrupted enemy casts',true),
  meter('nameplateInterruptLinger','Interrupt message duration (seconds)',.5,3,.1,1.5),
  meter('nameplateCastHeight','Cast bar height',6,30,1,12),
  meter('nameplateCastGap','Gap below the health bar',0,18,1,2),
 }},
 {name='Buffs & Debuffs',detail='Move and scale Blizzard’s square player aura groups in the same layout session as your other frames.',entries={
  toggle('playerAuras','Use Dak player aura layout',true,true),
  meter('playerBuffOpacity','Buff opacity (%)',25,100,1,100),
  meter('playerDebuffOpacity','Debuff opacity (%)',25,100,1,100),
  toggle('playerBuffGoldBorder','Gold border around buffs'),
  toggle('playerDebuffGoldBorder','Gold border around debuffs'),
 }},
 {name='Minimap',detail='Drag the minimap in layout mode or use its corner grip to resize it.',entries={
  toggle('minimap','Use Dak square minimap',true,true),
  meter('minimapSize','Size (0 = auto)',0,395,5,0),
  toggle('minimapBiomes','Show biomes after the zone name',true),
  toggle('minimapCoordinates','Show coordinates'),
  toggle('minimapMoonclothReminder','Show Mooncloth cooldown reminder'),
  toggle('minimapHideClock','Hide server clock'),
  toggle('minimapHideDayNight','Hide day and night icon'),
  toggle('minimapGoldBorder','Gold minimap border'),
  toggle('minimapHideTracking','Hide tracking control'),
  toggle('minimapHideCalendar','Hide calendar control'),
  toggle('minimapKeepAddonButtons','Leave addon icons on the minimap',false,true),
 }},
 {name='Bags',detail='Bags and bank can share the same skin. Disable bag snapping to move inventory independently.',entries={
  toggle('bagBar','Use Dak bag bar',true,true),
  toggle('bagBarBorder','Gold outline on bag bar'),
  toggle('bagBarFreeSlots','Show free bag slots'),
  meter('bagBarPanelOpacity','Bag bar panel opacity (%)',0,100,1,92),
  toggle('bagWindow','Use Dak bag windows',true,true),
  toggle('bankWindow','Use the bag skin on the bank',true),
  toggle('bagWindowSnapToBar','Snap the bag window above the bag bar',true),
  meter('bagWindowOpacity','Bag window opacity (%)',0,100,1,96),
  toggle('bagBarLowSpaceColor','Highlight low bag space'),
  toggle('bagWindowGoldTitle','Gold bag window title'),
  toggle('bagWindowGoldBorder','Gold bag window border'),
 }},
 {name='Action Bars',detail='Arrange gameplay action bars in Blizzard Edit Mode. Move the menu buttons in Dak Move / Resize.',entries={
  toggle('buttonBar','Use Dak button styling',true,true),
  toggle('buttonBarMenuButtons','Style and move the menu buttons',true,true),
  toggle('buttonBarGoldBorder','Gold button borders'),
  toggle('buttonBarKeepArtwork','Keep native button artwork'),
  meter('buttonBarBorderOpacity','Border opacity',0,1,.01,.82),
 }},
 {name='Damage Meter',detail='These controls change appearance. Use Blizzard Edit Mode for meter placement and bar height.',entries={
  toggle('damageMeter','Use Dak damage meter skin',true,true),
  meter('damageMeterOpacity','Dak panel opacity (%)',20,100,1,92),
  toggle('damageMeterOutline','Outline meter panels'),
  toggle('damageMeterGoldBorder','Gold meter border'),
 }},
 {name='Combat Text',detail='Use the Dak font for Blizzard’s scrolling combat messages and damage numbers above units. Fully quit and reopen WoW after installing or changing the font for numbers above units.',entries={
  toggle('floatingCombatTextFont','Use the Dak font for floating combat text',true),
 }},
 {name='Chat',detail='A compact chat with tabs, channels, voice, accessibility, and the usual chat controls.',entries={
  toggle('chat','Use Dak chat skin',true,true),
  toggle('chatCompactControls','Stack chat controls along the left edge',true),
  meter('chatPanelOpacity','Chat panel opacity (%)',0,100,1,60),
  toggle('chatInputSkin','Style the typing box',true),
  toggle('chatGoldBorder','Gold chat border'),
 }},
 {name='System Menu',detail='Match the Escape menu and Blizzard Settings to Dak UI.',entries={
  toggle('gameMenuSkin','Use Dak styling in the Escape menu and Settings',true),
  toggle('gameMenuGoldBorder','Gold system menu border'),
 }},
 {name='Tooltips',detail='Hold Shift for details. Fees apply to tooltips and GPH. Sales refund the deposit. Auctionator supplies optional market prices.',entries={
  toggle('itemAdvice','Show vendor, auction or disenchant advice',true),
  toggle('itemAdviceCraftCost','Show recipe material cost with item advice',true),
  choice('itemAdviceCut','Auction cut (%)',{5,15},5),
  choice('itemAdviceDuration','Auction duration',{0,2,8,24},0),
  choice('itemAdviceLosses','Failed listings before sale',{0,1,2,3},1),
  toggle('itemAdviceCrafted','Include crafted green gear in AH estimates'),
  toggle('tooltips','Use Dak item link tooltip skin',true,true),
  meter('tooltipOpacity','Tooltip opacity (%)',0,100,1,93),
  choice('tooltipAccent','Tooltip border',{'muted','gold'},'muted'),
  meter('tooltipScale','Tooltip scale (%)',75,150,1,100),
 }},
 {name='Objectives',detail='Hold Shift for manual turn-in. When there are multiple rewards, you choose which one to take.',entries={
  toggle('questAutoTurnIn','Instantly turn in completed quests and Scourgestones'),
  toggle('objectives','Use Dak objective tracker skin',true,true),
  toggle('objectivesCompactWithBags','Compact the tracker when bags overlap it',true),
  toggle('objectivesPanel','Show tracker background',true),
  meter('objectivesOpacity','Tracker panel opacity (%)',0,100,1,60),
  toggle('objectivesHeaders','Gold objective section headers',true),
  toggle('objectivesGoldBorder','Gold tracker border'),
  choice('objectivesFont','Objective text size (0 = default size)',{0,12,14,16,18,20},0),
 }},
 {name='Gold Tracker',reset='ResetGoldTrackerLayout',resetLabel='Reset tracker position',detail='Coin tracks cash per hour. Coin + items compares vendor, net AH and DE. Auctionator adds market quotes. Set fees under Tooltips.',entries={
  toggle('goldTracker','Enable the gold tracker'),
  toggle('goldTrackerShowRate','Show GPH for coin and coin + items',true),
  toggle('goldTrackerShowBagValues','Show bag totals in Details',true),
  toggle('goldTrackerShowDetails','Expand Details'),
  meter('goldTrackerOpacity','Panel opacity (%)',0,100,1,92),
 }},
 {name='Auction House',detail='Style the native Auction House window, including when Auctionator is active.',entries={
  toggle('auction','Use Dak auction window skin',true,true),
  meter('auctionOpacity','Auction window opacity (%)',0,100,1,92),
  toggle('auctionGoldBorder','Gold auction window border'),
 }},
 {name='Looking For Group',detail='Style Blizzard’s group browser and listing tabs. Select a listing to check its members.',entries={
  toggle('lfgWindow','Use Dak styling in Looking For Group',true),
  toggle('lfgMemberLookup','Show Check group on listings',true),
  meter('lfgWindowOpacity','Group finder opacity (%)',0,100,1,92),
  toggle('lfgWindowGoldBorder','Gold group finder border'),
 }},
 {name='Loot',open='OpenLootHistory',openLabel='Open Loot History',detail='Drag Loot Rolls in Move mode. If no rolls are active, turn on Show window previews to position the panel.',entries={
  toggle('lootWindows','Use Dak loot windows',true),
  meter('lootWindowsOpacity','Loot panel opacity (%)',0,100,1,92),
  toggle('lootWindowsGoldBorder','Gold loot window border'),
 }},
 {name='Character',detail='Style the character sheet, reputation, skills, currency, and statistics.',entries={
  toggle('character','Use Dak styling on character tabs',true),
  meter('characterOpacity','Character window opacity (%)',0,100,1,92),
  toggle('characterGoldBorder','Gold character window border'),
 }},
 {name='Honor',detail='Style the Honor tab of the character window.',entries={
  toggle('honor','Use Dak styling on the Honor tab',true),
  meter('honorOpacity','Honor tab opacity (%)',0,100,1,92),
  toggle('honorGoldBorder','Gold Honor tab border'),
 }},
 {name='Talents & Spellbook',detail='Style class talents, the Spellbook, and the Legacy window.',entries={
  toggle('talents','Use Dak talent window skin',true),
  toggle('spellbook','Use Dak Spellbook skin',true),
  toggle('legacyWindow','Use Dak Legacy window skin',true),
 }},
 {name='Trainers',detail='Style training windows for class skills and professions.',entries={
  toggle('trainer','Use Dak trainer window skin',true),
 }},
 {name='Collections',detail='Style the journal for mounts, pets, toys, heirlooms, and appearances.',entries={
  toggle('collections','Use Dak Collections skin',true),
 }},
 {name='Social & Guild',detail='Style Friends, Guild, Guild Bank, and Calendar.',entries={
  toggle('socialWindows','Use Dak social and guild window skins',true),
 }},
 {name='Other Windows',detail='Style vendor, quest, flight map, stable, trade, and other utility panels.',entries={
  toggle('interactionWindows','Style NPC windows and player trade',true),
  toggle('inspectWindow','Style Inspect and Dressing Room',true),
  toggle('macroWindow','Style the Macros window',true),
 }},
 {name='Mailbox',detail='Style the native inbox, send panel and open message window.',entries={
  toggle('mailbox','Use Dak mailbox skin',true,true),
  meter('mailboxOpacity','Mailbox opacity (%)',0,100,1,92),
  toggle('mailboxGoldBorder','Gold mailbox border'),
 }},
 {name='Crafting',detail='Style Forever’s profession windows while keeping their controls.',entries={
  toggle('crafting','Use Dak crafting window skin',true,true),
  meter('craftingOpacity','Crafting window opacity (%)',0,100,1,92),
  toggle('craftingGoldBorder','Gold crafting window border'),
 }},
 {name='World Map',detail='Style the Blizzard world map. OpenMap is optional. If another addon controls map positioning, Dak leaves it in place.',entries={
  toggle('worldMap','Use Dak world map skin',true,true),
  choice('worldMapStyle','Window background',{'navy','dark'},'navy'),
  choice('worldMapAccent','Window border',{'muted','gold'},'muted'),
 }},
 {name='Readability',detail='Optional changes to Dak frames, chat and objectives. Alignment applies when Move / Resize is locked and keeps your saved position.',entries={
  toggle('largerUnitHealth','Larger player and target health numbers'),
  toggle('softerUnitMana','Softer blue for player and target mana'),
  toggle('alignSmallTarget','Align target of target with the bottom of target mana'),
  toggle('chatReadableTabs','Keep inactive chat tabs readable'),
  toggle('chatQuietNPC','Soften outdoor NPC speech outside combat'),
  toggle('objectivesReadable','Darken the tracker and extend its badge margin'),
  toggle('objectivesCompactTitles','Use 12 pt quest titles to reduce wrapping'),
 }},
 {name='Spell Cues',detail='Use comma-separated spell IDs or names. Press Enter to save. Range checks use learned hostile spells. A question mark means range is unknown.',entries={
  toggle('spellReach','Show crossed icons for spells outside target range'),
  toggle('spellReachAlways','Also show in-range and unknown spells'),
  textEntry('spellReachList','Range spells (up to three)','15407,589,15487'),
  toggle('priestDispelShapes','Mark Magic and Disease on group frames'),
  toggle('priestWeakenedSoul','Show Weakened Soul on friendly frames'),
  toggle('priestPurgeCue','Flag enemy Magic candidates (removal uncertain)'),
  toggle('nameplateDangerCasts','Mark dangerous casts on enemy nameplates'),
  toggle('nameplateDangerSound','Play a sound for marked casts on the selected enemy'),
  textEntry('nameplateDangerSpells','Dangerous casts','5782,118,2061,2060,8004,331,5185,635,19750'),
  toggle('castBarMindFlayTick','Highlight the next Mind Flay tick'),
  toggle('castBarMindFlayLatency','Show estimated Mind Flay latency'),
 }},
 {name='Activity Views',detail='Temporarily hide selected panels. Normal restores your usual view. Automatic recognizes outdoor rest areas, dungeons and battlegrounds.',entries={
  toggle('contextViews','Enable activity views'),
  choice('contextViewMode','Active view',{'auto','normal','town','dungeon','bg'},'auto'),
  toggle('contextTownHideGold','Town · Hide Gold Tracker'),
  toggle('contextTownHideQuests','Town · Hide tracked quests'),
  toggle('contextDungeonHideGold','Dungeon · Hide Gold Tracker'),
  toggle('contextDungeonHideQuests','Dungeon · Hide tracked quests'),
  toggle('contextBGHideGold','Battleground · Hide Gold Tracker',true),
  toggle('contextBGHideQuests','Battleground · Hide tracked quests',true),
 }},
 {name='Dungeon Goals',open='OpenDungeonGoals',openLabel='Edit dungeon goals',reset='ResetDungeonGoalsLayout',resetLabel='Reset panel position',
  detail='Edit character goals anywhere. Move the panel in Move / Resize. Dungeon receipts require Gold Tracker under Interface.',entries={
  toggle('dungeonGoals','Show goals in dungeons'),
  toggle('goldTrackerDungeonReceipts','Track dungeon runs in Gold Tracker Details'),
 }},
}
local sections={
 {label='Frames',pageNames={'Unit Frames','Cast Bars','Cast Styling','Party & Raid','Nameplates','Plate Auras','Plate Combat','Buffs & Debuffs','Minimap'}},
 {label='Optional layers',pageNames={'Readability','Spell Cues','Activity Views','Dungeon Goals'}},
 {label='Windows',pageNames={'Bags','Character','Honor','Talents & Spellbook','Trainers','Collections','Looking For Group','Social & Guild','Loot',
  'Auction House','Mailbox','Crafting','World Map','Objectives','Other Windows'}},
 {label='Interface',pageNames={'Action Bars','Damage Meter','Combat Text','Chat','Tooltips','System Menu','Gold Tracker'}},
}
local navigation={}
for _,page in ipairs(pages) do navigation[page.name]=page end
local entries, initial, groupDefault = {}, {}, nil
local window, current, reload, hint
local initialized, refreshing
local frameAddOns={'ElvUI','VuhDo','Grid2','Cell','HealBot','PitBull4','ShadowedUnitFrames'}
local componentPages={
 ['Unit Frames']='units',['Cast Bars']='units',['Cast Styling']='units',['Party & Raid']='units',
 Nameplates='plates',['Plate Auras']='plates',['Plate Combat']='plates',
}
local readableUnits={largerUnitHealth=true,softerUnitMana=true,alignSmallTarget=true}
for _,page in ipairs(pages) do
 for _,entry in ipairs(page.entries) do
  entries[entry.key]=entry
  entry.component=componentPages[page.name] or 'all'
  if readableUnits[entry.key] then entry.component='units' end
  if page.name=='Spell Cues' then entry.component=entry.key:match('^nameplate') and 'plates' or 'units' end
 end
end
-- Older profiles and installer presets still use a shared raid size.
entries.raidCellWidth=meter('raidCellWidth',nil,0,160,4,0)
entries.raidCellHeight=meter('raidCellHeight',nil,0,80,2,0)
entries.raidCellWidth.component,entries.raidCellHeight.component='units','units'
entries.contextViewMode.labels={auto='Automatic',normal='Normal',town='Town',dungeon='Dungeon',bg='Battleground'}
entries.targetAuraSize.reload=true
entries.castBarTheme.labels={gold='Gold',cool='Cool',highContrast='High contrast'}
entries.castBarBorderStyle.labels={none='None',slate='Slate',gold='Gold'}
entries.unitFrameHealthStyle.labels={class='Class Colors',green='Blizzard Green Gradient'}
entries.castBarIconSide.labels={left='Left',right='Right'}
entries.castBarTickStyle.labels={light='Light',dark='Dark',gold='Gold'}
entries.nameplateThreatPalette.labels={bright='Bright orange',original='Original',amber='Amber'}
entries.nameplateArrangement.labels={stacked='Stacked',overlap='Overlap',client='Blizzard'}
entries.itemAdviceDuration.labels={[0]='Auto',[2]='2 hours',[8]='8 hours',[24]='24 hours'}
entries.itemAdviceCut.labels={[5]='5% faction',[15]='15% neutral'}

local function defaultGroupFrames()
 if not C_AddOns then return true end
 local ok,player=pcall(UnitName,'player')
 if not ok or (issecretvalue and issecretvalue(player)) then player=nil end
 for _,name in ipairs(frameAddOns) do
  if C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded(name) then return false end
  if C_AddOns.GetAddOnEnableState and player then
   local ok,state=pcall(C_AddOns.GetAddOnEnableState,name,player)
   if ok and type(state)=='number' and state>0 then return false end
  end
 end
 return true
end

local function store(entry)
 local db=DakUnitFramesDB
 if type(db)=='table' then return entry.legacy and db or db.options end
end

-- Default-on switches for unrelated modules stay off even after a profile
-- import. Both selected components can use the shared player-name setting.
function addon.IsInstallOption(key,scope)
 if not addon.IncludesComponent or key=='showPlayerSurnames' then return true end
 local entry=entries[key]
 return addon.IncludesComponent(entry and entry.component or 'all',scope)
end

-- Profiles change on reload, so the options window can be built once from
-- just the installed pages. Keep the complete option registry for lookups.
local function filterPages()
 if not addon.GetInstallScope or addon.GetInstallScope()=='all' then return end
 local units=addon.IncludesComponent('units')
 local plates=addon.IncludesComponent('plates')
 for _,page in ipairs(pages) do
  local visible={}
  for _,entry in ipairs(page.entries) do
   if addon.IsInstallOption(entry.key) and (entry.key~='showPlayerSurnames' or plates) then
    visible[#visible+1]=entry
   end
  end
  if page.name=='Unit Frames' and not plates then
   entries.showPlayerSurnames.label='Show player surnames on unit frames'
   visible[#visible+1]=entries.showPlayerSurnames
  elseif page.name=='Nameplates' and not units then
   entries.showPlayerSurnames.label='Show player surnames on nameplates'
  elseif page.name=='Readability' then
   page.detail='Adjust unit text and colors. Alignment applies when Move / Resize is locked.'
  elseif page.name=='Spell Cues' and not units then
   page.detail='Enter dangerous casts as comma-separated spell IDs or names. Press Enter to save.'
  end
  page.entries=visible
 end
end

function addon.OptionValue(key)
 local entry=entries[key]
 if not entry then return nil end
 if type(entry.default)=='boolean' and ((addon.UsesBlizzardLayout and addon.UsesBlizzardLayout()) or not addon.IsInstallOption(key)) then
  return key=='showBlizzard'
 end
 local storage=store(entry)
 local value=storage and storage[key]
 if entry.unit then
  local sizes=DakUnitFramesDB and DakUnitFramesDB.sizes
  value=sizes and sizes[entry.unit] and sizes[entry.unit][entry.index]
 end
 if type(value)==type(entry.default) then
  if entry.min then
   if value==value then return math.max(entry.min,math.min(entry.max,value)) end
  elseif entry.choices then
   for _,allowed in ipairs(entry.choices) do if value==allowed then return value end end
  else
   return value
  end
 end
 if entry.group then
  if groupDefault~=nil then return groupDefault end
  return defaultGroupFrames()
 end
 return entry.default
end

function addon.OptionEnabled(key)
 return addon.OptionValue(key)==true
end

local function panel(frame)
 frame:SetBackdrop({bgFile='Interface\\Buttons\\WHITE8X8',edgeFile='Interface\\Buttons\\WHITE8X8',edgeSize=1})
 frame:SetBackdropColor(.066667,.094118,.133333,.99)
 frame:SetBackdropBorderColor(.72,.56,.29,1)
end

local function fitButtonText(button)
 local text=button:GetFontString()
 if not (text and text.SetTextScale and text.GetUnboundedStringWidth) then return end
 text:SetTextScale(1)
 local available=button:GetWidth()-12
 local width=text:GetUnboundedStringWidth()
 if available>0 and width>available then text:SetTextScale(available/width) end
end

local function action(parent,caption,width,click)
 local button=CreateFrame('Button',nil,parent,'UIPanelButtonTemplate')
 addon.StyleUIButton(button)
 button:SetSize(width,23)
 button:SetText(caption)
 fitButtonText(button)
 button:HookScript('OnSizeChanged',fitButtonText)
 button:SetScript('OnClick',click)
 return button
end

local function label(parent,font,value)
 local text=addon.NewUIFontString(parent,'ARTWORK',font)
 text:SetJustifyH('LEFT')
 text:SetText(value)
 return text
end

local function displayNumber(entry,value)
 return entry.step<1 and string.format('%.2f',value) or tostring(value)
end

local function refresh()
 if not window then return end
 local combat=InCombatLockdown()
 local stock=addon.UsesBlizzardLayout and addon.UsesBlizzardLayout()
 local pending=false
 for key,prior in pairs(initial) do
  if addon.OptionValue(key)~=prior then pending=true;break end
 end
 refreshing=true
 if current then
  for _,control in ipairs(current.controls) do
   local value=addon.OptionValue(control.entry.key)
   control:SetEnabled(not combat and not stock)
   if control.entry.editable then
    if not control:HasFocus() then control:SetText(value) end
    control.restore:SetEnabled(not combat and not stock)
   elseif control.entry.min then
    control:SetValue(value)
    control.readout:SetText(displayNumber(control.entry,value))
   elseif control.entry.choices then
    local labels=control.entry.labels
    control:SetText(labels and labels[value] or tostring(value))
    fitButtonText(control)
   else
    control:SetChecked(value)
   end
  end
 end
 refreshing=false
 reload:SetShown(pending)
 reload:SetEnabled(not combat)
 window.move:SetEnabled(not combat and not stock)
 hint:SetText(combat and 'Layout changes resume after combat.' or
  (stock and 'Blizzard layout is active. Open the Installer to apply Dak UI.'
   or pending and 'Reload to switch UI modules.'
   or addon.GetInstallScope and addon.GetInstallScope()~='all' and 'Open Installer to change which modules are active.'
   or 'Use Move / Resize to preview and adjust your layout.'))
end

local function change(entry,value)
 if refreshing or not addon.IsInstallOption(entry.key) then return end
 if addon.UsesBlizzardLayout and addon.UsesBlizzardLayout() then return end
 if InCombatLockdown() then refresh();return end
 if addon.OptionValue(entry.key)==value then return end
 if entry.unit then
  local sizes=DakUnitFramesDB.sizes
  local size=sizes[entry.unit] or {}
  sizes[entry.unit]=size
  local min=entry.index==1 and (entry.unit=='targettarget' and 72 or 140) or (entry.index==2 and 16 or 4)
  size[entry.index]=value>0 and math.max(min,value) or nil
  if not next(size) then sizes[entry.unit]=nil end
  addon.ApplyFrameDimensions(entry.unit)
 else
  store(entry)[entry.key]=value
 end
 if not entry.reload and not entry.unit and addon.ApplyOption then addon.ApplyOption(entry.key,value) end
 refresh()
end

function addon.SetOptionValue(key,value)
 local entry=entries[key]
 if entry and addon.IsInstallOption(key) and not InCombatLockdown() then store(entry)[key]=value end
end

local function buildPage(page)
 local area=CreateFrame('ScrollFrame',nil,window,'UIPanelScrollFrameTemplate')
 area:SetPoint('TOPLEFT',window,'TOPLEFT',154,-64)
 area:SetPoint('BOTTOMRIGHT',window,'BOTTOMRIGHT',-32,45)
 local child=CreateFrame('Frame',nil,area)
 child:SetWidth(410)
 area:SetScrollChild(child)
 area:HookScript('OnSizeChanged',function(_,w) if w>0 then child:SetWidth(w) end end)
 local intro=label(child,'GameFontHighlightSmall',page.detail)
 intro:SetPoint('TOPLEFT',6,-4)
 intro:SetPoint('TOPRIGHT',-5,-4)
 local y=-40
 page.controls={}
 for _,entry in ipairs(page.entries) do
  local control
  if entry.editable then
   label(child,'GameFontHighlight',entry.label):SetPoint('TOPLEFT',8,y)
   control=CreateFrame('EditBox',nil,child,'InputBoxTemplate')
   control:SetPoint('TOPLEFT',14,y-19)
   control:SetPoint('TOPRIGHT',-84,y-19)
   control:SetHeight(23)
   control:SetAutoFocus(false)
   if control.SetMaxBytes then control:SetMaxBytes(128) else control:SetMaxLetters(128) end
   control:SetScript('OnEnterPressed',function(self) self:ClearFocus() end)
   control:SetScript('OnEscapePressed',function(self)
    self:SetText(addon.OptionValue(entry.key))
    self:ClearFocus()
   end)
   control:SetScript('OnEditFocusLost',function(self)
    local value=self:GetText()
    if #value<=128 then change(entry,value) end
    self:SetText(addon.OptionValue(entry.key))
    self:SetCursorPosition(0)
   end)
   control.restore=action(child,'Reset',65,function()
    control:ClearFocus()
    change(entry,entry.default)
   end)
   control.restore:SetPoint('TOPRIGHT',-7,y-19)
   y=y-56
  elseif entry.min then
   local caption=label(child,'GameFontHighlight',entry.label)
   caption:SetPoint('TOPLEFT',8,y)
   control=CreateFrame('Slider',nil,child,'OptionsSliderTemplate')
   control:SetPoint('TOPLEFT',10,y-24)
   control:SetPoint('TOPRIGHT',-52,y-24)
   control:SetHeight(16)
   control:SetMinMaxValues(entry.min,entry.max)
   control:SetValueStep(entry.step)
   control:SetObeyStepOnDrag(true)
   local readout=label(child,'GameFontNormalSmall','')
   readout:SetPoint('LEFT',control,'RIGHT',10,0)
   control.readout=readout
   control:SetScript('OnValueChanged',function(self,value)
    if refreshing then return end
    self.readout:SetText(displayNumber(entry,value))
    if not IsMouseButtonDown('LeftButton') then change(entry,value) end
   end)
   control:HookScript('OnMouseUp',function(self) change(entry,self:GetValue()) end)
   y=y-58
  elseif entry.choices then
   local caption=label(child,'GameFontHighlight',entry.label)
   caption:SetPoint('TOPLEFT',8,y-3)
   local width=entry.key=='unitFrameHealthStyle' and 170 or 95
   control=action(child,'',width,function()
    local active=addon.OptionValue(entry.key)
    for index,value in ipairs(entry.choices) do
     if value==active then change(entry,entry.choices[index%#entry.choices+1]);return end
    end
   end)
   control:SetPoint('TOPRIGHT',-7,y)
   y=y-32
  else
   control=CreateFrame('CheckButton',nil,child,'UICheckButtonTemplate')
   control:SetSize(25,25)
   control:SetPoint('TOPLEFT',5,y)
   local caption=label(child,'GameFontHighlight',entry.label)
   caption:SetPoint('LEFT',control,'RIGHT',4,0)
   control:SetScript('OnClick',function(self) change(entry,self:GetChecked()==true) end)
   y=y-30
  end
  control.entry=entry
  control.offset=control.offset or -y
  page.controls[#page.controls+1]=control
 end
 local pageAction=page.open or page.reset
 if pageAction then
  local button=action(child,page.openLabel or page.resetLabel or 'Reset cast bar layout',174,function()
   if not InCombatLockdown() and addon[pageAction] then
    if page.open then addon.HideOptions() end
    addon[pageAction]()
    if page.reset then refresh() end
   end
  end)
  button:SetPoint('TOPLEFT',8,y-4)
  if page.open and page.reset then
   local reset=action(child,page.resetLabel,160,function()
    if not InCombatLockdown() and addon[page.reset] then addon[page.reset]() end
   end)
   reset:SetPoint('LEFT',button,'RIGHT',8,0)
  end
  y=y-36
 end
 child:SetHeight(-y+8)
 page.area=area
 return area
end

local function searchTerm()
 return (window.search and window.search:GetText() or ''):lower():match('^%s*(.-)%s*$')
end

local function matches(value,query)
 return value:lower():find(query,1,true)~=nil
end

local function pageMatches(page,query)
 if #page.entries==0 then return false end
 if query=='' or matches(page.name,query) or matches(page.detail,query) then return true end
 for _,entry in ipairs(page.entries) do
  if matches(entry.label,query) then return true end
 end
 return false
end

local function layoutNavigation()
 local query=searchTerm()
 local y=-4
 local any=false
 for _,section in ipairs(sections) do
  local headingPlaced=false
  section.heading:Hide()
  for _,pageName in ipairs(section.pageNames) do
   local page=navigation[pageName]
   if pageMatches(page,query) then
    if not headingPlaced then
     section.heading:ClearAllPoints()
     section.heading:SetPoint('TOPLEFT',3,y)
     section.heading:Show()
     y=y-19
     headingPlaced=true
    end
    -- The current page must stay clickable so search can jump within it.
    page.tab:SetEnabled(page~=current or query~='')
    page.tab:ClearAllPoints()
    page.tab:SetPoint('TOPLEFT',2,y)
    page.tab:Show()
    page.navOffset=-y
    y=y-25
    any=true
   else
    page.tab:Hide()
   end
  end
  if headingPlaced then y=y-7 end
 end
 window.emptySearch:SetShown(not any)
 window.navChild:SetHeight(math.max(1,-y+4))
 window.nav:SetVerticalScroll(0)
end

local function selectPage(page)
 if current and current.area then current.area:Hide() end
 current=page
 local area=page.area or buildPage(page)
 area:Show()
 window.page:SetText(page.name)
 local query=searchTerm()
 for _,item in ipairs(pages) do item.tab:SetEnabled(item~=page or query~='') end
 if query~='' and not matches(page.name,query) then
  for _,control in ipairs(page.controls) do
   if matches(control.entry.label,query) then
    if area.GetVerticalScrollRange then
     area:SetVerticalScroll(math.min(area:GetVerticalScrollRange(),math.max(0,control.offset-58)))
    end
    break
   end
  end
 end
 refresh()
end

local function buildWindow()
 filterPages()
 window=CreateFrame('Frame','DakUIOptionsWindow',UIParent,'BackdropTemplate')
 window:SetFrameStrata('FULLSCREEN_DIALOG')
 window:SetClampedToScreen(true)
 window:SetPoint('CENTER')
 window:SetMovable(true)
 window:EnableMouse(true)
 window:RegisterForDrag('LeftButton')
 window:SetScript('OnDragStart',function(self) self:StartMoving() end)
 window:SetScript('OnDragStop',function(self) self:StopMovingOrSizing() end)
 panel(window)
 if UISpecialFrames then UISpecialFrames[#UISpecialFrames+1]='DakUIOptionsWindow' end
 local heading=label(window,'GameFontNormalLarge',title)
 heading:SetPoint('TOPLEFT',15,-14)
 window.page=label(window,'GameFontNormalLarge','')
 window.page:SetPoint('TOPLEFT',154,-42)
 local close=CreateFrame('Button',nil,window,'UIPanelCloseButton')
 close:SetPoint('TOPRIGHT',-1,-1)
 close:SetScript('OnClick',function() window:Hide() end)
 window.move=action(window,'Move / Resize',114,function()
  if addon.StartLayoutFromOptions and addon.StartLayoutFromOptions() then window:Hide() end
 end)
 window.move:SetPoint('TOPRIGHT',close,'TOPLEFT',-6,-5)
 if addon.OpenProfiles then
  local profileButton=action(window,'Profiles',80,function()
   window:Hide()
   addon.OpenProfiles()
  end)
  profileButton:SetPoint('RIGHT',window.move,'LEFT',-6,0)
  window.profiles=profileButton
 end
 if addon.ShowInstaller then
  window.install=action(window,'Installer',80,function()
   if addon.ShowInstaller() then window:Hide() end
  end)
  window.install:SetPoint('RIGHT',window.profiles or window.move,'LEFT',-6,0)
 end
 local search=CreateFrame('EditBox',nil,window,'InputBoxTemplate')
 addon.SetUIFont(search)
 search:SetPoint('TOPLEFT',18,-43)
 search:SetSize(122,20)
 search:SetAutoFocus(false)
 search:SetMaxLetters(40)
 local ghost=label(search,'GameFontDisableSmall','Find a setting')
 ghost:SetPoint('LEFT',1,0)
 search:SetScript('OnEscapePressed',function(self) self:ClearFocus() end)
 window.search=search
 local nav=CreateFrame('ScrollFrame',nil,window,'UIPanelScrollFrameTemplate')
 nav:SetPoint('TOPLEFT',13,-71)
 nav:SetPoint('BOTTOMLEFT',13,42)
 nav:SetWidth(118)
 local child=CreateFrame('Frame',nil,nav)
 child:SetSize(114,24)
 nav:SetScrollChild(child)
 window.nav,window.navChild=nav,child
 window.emptySearch=label(child,'GameFontHighlightSmall','No matches')
 window.emptySearch:SetPoint('TOPLEFT',4,-8)
 for _,section in ipairs(sections) do
  section.heading=label(child,'GameFontNormalSmall',section.label)
 end
 for _,page in ipairs(pages) do
  page.tab=action(child,page.name,110,function() selectPage(page) end)
 end
 search:SetScript('OnTextChanged',function(self)
  ghost:SetShown(self:GetText()=='')
  layoutNavigation()
 end)
 layoutNavigation()
 hint=label(window,'GameFontHighlightSmall','')
 hint:SetPoint('BOTTOMLEFT',14,14)
 reload=action(window,'Reload UI',91,function() if not InCombatLockdown() then ReloadUI() end end)
 reload:SetPoint('BOTTOMRIGHT',-14,9)
 window:RegisterEvent('PLAYER_REGEN_ENABLED')
 window:RegisterEvent('PLAYER_REGEN_DISABLED')
 window:SetScript('OnEvent',function(self) if self:IsShown() then refresh() end end)
 for _,page in ipairs(pages) do
  if #page.entries>0 then selectPage(page);break end
 end
end

function addon.HideOptions()
 if window then window:Hide() end
end

function addon.InitializeOptions()
 if initialized then return end
 initialized=true
 groupDefault=defaultGroupFrames()
 DakUnitFramesDB=DakUnitFramesDB or {}
 if type(DakUnitFramesDB.options)~='table' then DakUnitFramesDB.options={} end
 for key,entry in pairs(entries) do
  if entry.reload then initial[key]=addon.OptionValue(key) end
 end
 if not Settings or not Settings.RegisterCanvasLayoutCategory then return end
 local canvas=CreateFrame('Frame','DakUFOptionsCanvas')
 canvas:Hide()
 local heading=label(canvas,'GameFontNormalLarge',title)
 heading:SetPoint('TOPLEFT',16,-15)
 local open=action(canvas,'Open Dak UI',125,function()
  if SettingsPanel then HideUIPanel(SettingsPanel) end
  addon.OpenOptions()
 end)
 open:SetPoint('TOPLEFT',16,-50)
 if addon.ShowInstaller then
  local install=action(canvas,'Installer',92,function()
   if SettingsPanel then HideUIPanel(SettingsPanel) end
   addon.ShowInstaller()
  end)
  install:SetPoint('LEFT',open,'RIGHT',8,0)
 end
 local category=Settings.RegisterCanvasLayoutCategory(canvas,title)
 Settings.RegisterAddOnCategory(category)
end

function addon.OpenOptions(pageName)
 if InCombatLockdown() then print('Dak UI: open options after combat.');return end
 if addon.CloseMinimapShortcuts then addon.CloseMinimapShortcuts() end
 if addon.HideProfiles then addon.HideProfiles() end
 if addon.HideInstaller then addon.HideInstaller() end
 addon.InitializeOptions()
 if not window then buildWindow() end
 local width,height=UIParent:GetSize()
 -- Keep room for the fixed navigation column, labels and choice buttons.
 local windowWidth=math.min(680,math.max(620,width-32))
 local windowHeight=math.min(560,math.max(380,height-24))
 window:SetSize(windowWidth,windowHeight)
 window:SetScale(math.max(.1,math.min(1,(width-32)/windowWidth,(height-24)/windowHeight)))
 window:Show()
 if pageName and navigation[pageName] and #navigation[pageName].entries>0 then
  window.search:SetText('')
  local page=navigation[pageName]
  selectPage(page)
  if window.nav.GetVerticalScrollRange and page.navOffset then
   window.nav:SetVerticalScroll(math.min(window.nav:GetVerticalScrollRange(),math.max(0,page.navOffset-38)))
  end
  return
 end
 refresh()
end

function addon.OpenModuleOptions(pageName)
 addon.OpenOptions(pageName)
end
