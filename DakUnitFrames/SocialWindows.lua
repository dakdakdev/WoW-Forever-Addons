local _,addon=...

local driver
local states={}
local hooked=setmetatable({}, {__mode='k'})
local commonArt={'Bg','NineSlice','TopTileStreaks','TitleBg'}
local calendarArt={'TopLeftTexture','TopMiddleTexture','TopRightTexture','LeftTopTexture','LeftMiddleTexture',
 'LeftBottomTexture','RightTopTexture','RightMiddleTexture','RightBottomTexture','BottomLeftTexture',
 'BottomMiddleTexture','BottomRightTexture'}
local guildBankArt={'BottomLeftOuter','BottomRightOuter','TopRightOuter','TopLeftOuter',
 'LeftOuter','RightOuter','TopOuter','BottomOuter'}

local function usable(region)
 local kind=type(region)
 return (kind=='table' or kind=='userdata') and not (region.IsForbidden and region:IsForbidden())
end

local function number(value)
 return not (issecretvalue and issecretvalue(value)) and type(value)=='number'
end

local function dim(state,region,factor)
 if not (usable(region) and region.GetAlpha and region.SetAlpha) then return end
 local alpha=region:GetAlpha()
 if not number(alpha) then return end
 local current=state.original[region]
 if not current or math.abs(current.applied-alpha)>.001 then
  local applied=alpha*factor
  state.original[region]={native=alpha,applied=applied}
  region:SetAlpha(applied)
 end
end

local function font(state,region)
 if usable(region) and region.GetFont and region.SetFont then
  addon.ApplyNativeUIFont(region,true,nil,true)
  state.fonts[region]=true
 end
end

local function buttonFont(state,button)
 if usable(button) and button.GetFontString then font(state,button:GetFontString()) end
end

local function friends(state,host)
 font(state,FriendsFrameTitleText)
 local account=host.FriendsTabHeader and host.FriendsTabHeader.BattlenetFrame
 if account then
  font(state,account.Tag)
  font(state,account.UnavailableLabel)
 end
 buttonFont(state,FriendsFrameAddFriendButton)
 buttonFont(state,FriendsFrameSendMessageButton)
 for _,button in pairs({FriendsFrameTab1,FriendsFrameTab3,FriendsFrameTab4}) do buttonFont(state,button) end
end

local function guild(state,host)
 local list=host.CommunitiesList
 if list then
  dim(state,list.Bg,.15)
  dim(state,list.TopFiligree,0)
  dim(state,list.BottomFiligree,0)
  dim(state,list.FilligreeOverlay,0)
 end
end

local function guildBank(state,host)
 for _,name in ipairs(guildBankArt) do dim(state,_G['GuildBankFrame'..name],0) end
 font(state,host.TabTitle)
 font(state,host.LimitLabel)
 font(state,host.ErrorMessage)
 font(state,GuildItemSearchBox)
 buttonFont(state,host.DepositButton)
 buttonFont(state,host.WithdrawButton)
 for index=1,4 do buttonFont(state,_G['GuildBankFrameTab'..index]) end
end

local function calendar(state)
 for _,name in ipairs(calendarArt) do dim(state,_G['CalendarFrame'..name],0) end
 dim(state,CalendarMonthBackground,.2)
 dim(state,CalendarYearBackground,.2)
 font(state,CalendarMonthName)
 font(state,CalendarYearName)
 for day=1,7 do
  dim(state,_G['CalendarWeekday'..day..'Background'],.3)
  font(state,_G['CalendarWeekday'..day..'Name'])
 end
end

local windows={
 {'FriendsFrame','friends',friends},
 {'CommunitiesFrame','communities',guild},
 {'GuildBankFrame','guildbank',guildBank},
 {'CalendarFrame','calendar',calendar},
}

local function apply(state,host,style)
 for _,key in ipairs(commonArt) do dim(state,host[key],0) end
 if host.Inset then
  dim(state,host.Inset.Bg,.15)
  dim(state,host.Inset.NineSlice,.22)
 end
 font(state,host.TitleContainer and host.TitleContainer.TitleText or host.TitleText)
 style(state,host)
 state.background:SetColorTexture(.066667,.094118,.133333,.98)
 state.background:Show()
 for _,edge in ipairs(state.edges) do
  edge:SetColorTexture(.38,.47,.57,.9)
  edge:Show()
 end
 state.active=true
end

local function restore(state)
 if not (state and state.active) then return end
 for region,original in pairs(state.original) do
  if usable(region) then
   local alpha=region:GetAlpha()
   if number(alpha) and math.abs(alpha-original.applied)<=.001 then region:SetAlpha(original.native) end
  end
 end
 for region in pairs(state.fonts) do addon.ApplyNativeUIFont(region,false,nil,true) end
 state.original,state.fonts={},{}
 state.background:Hide()
 for _,edge in ipairs(state.edges) do edge:Hide() end
 state.active=nil
end

function addon.RefreshSocialWindows()
 if InCombatLockdown() then
  if driver then driver:RegisterEvent('PLAYER_REGEN_ENABLED') end
  return
 end
 if driver then driver:UnregisterEvent('PLAYER_REGEN_ENABLED') end
 local loaded=C_AddOns and C_AddOns.IsAddOnLoaded
 local engine=type(ElvUI)=='table' and ElvUI[1]
 local skins=engine and engine.private and engine.private.skins
 local blizzard=skins and skins.blizzard
 local enabled=addon.OptionEnabled('socialWindows') and not (loaded and (loaded('Aurora') or loaded('Skinner')))
 for _,config in ipairs(windows) do
  local name,key,style=unpack(config)
  local host,state=_G[name],states[name]
  if state and host~=state.host then
   restore(state)
   states[name],state=nil,nil
  end
  local competing=blizzard and blizzard.enable and blizzard[key]
  if name=='CommunitiesFrame' and loaded and loaded('ForeverGuildUI') then competing=true end
  if enabled and not competing and usable(host) then
   if not hooked[host] then
    host:HookScript('OnShow',addon.RefreshSocialWindows)
    hooked[host]=true
   end
   if host:IsShown() then
    if not state then
     state=addon.CreateNativeWindowChrome(host)
     state.host=host
     states[name]=state
    end
    apply(state,host,style)
   end
  else
   restore(state)
  end
 end
end

local watchedAddOns={
 Blizzard_FriendsFrame=true,Blizzard_Communities=true,Blizzard_GuildBankUI=true,Blizzard_Calendar=true,
 ElvUI=true,Aurora=true,Skinner=true,ForeverGuildUI=true,
}

function addon.InitializeSocialWindows()
 if not driver then
  driver=CreateFrame('Frame')
  driver:RegisterEvent('ADDON_LOADED')
  driver:SetScript('OnEvent',function(_,event,name)
   if event=='PLAYER_REGEN_ENABLED' or watchedAddOns[name] then addon.RefreshSocialWindows() end
  end)
 end
 addon.RefreshSocialWindows()
end
