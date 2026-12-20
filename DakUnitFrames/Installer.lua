local _,addon=...
local sessionPlan, firstLoginEvent
local layoutRevision=4
local buckets={'positions','sizes','groupPositions','castPositions','nativeLayout','options'}
local individual={'minimapPosition','nameplateLayout','tooltipLayout','goldTrackerLayout'}

function addon.UsesBlizzardLayout()
 return type(DakUnitFramesDB)=='table' and (DakUnitFramesDB.installerStock==true or DakUnitFramesDB.installerPending==true)
end

local function classToken()
 if not UnitClass then return end
 local _,class=UnitClass('player')
 return class
end

local unitMarkers={player=true,target=true,targettarget=true,cast=true,playerCast=true,
 targetCast=true,targettargetCast=true,party=true,raid=true}

-- Filter both sides of a resolution migration just like the original preview.
-- An omitted module must never acquire a saved anchor on the next resize.
local function buildPlan(scope,...)
 local plan=addon.BuildInstallerLayout(...)
 if not plan or not scope or scope=='all' then return plan end
 local units=addon.IncludesComponent('units',scope)
 local previous=plan.profile
 local scoped={installerScope=scope,options={}}
 for key,value in pairs(previous.options) do
  if addon.IsInstallOption(key,scope) then scoped.options[key]=value end
 end
 local preview={}
 if units then
  for _,field in ipairs({'positions','sizes','groupPositions','castPositions'}) do scoped[field]=previous[field] end
  for _,rect in ipairs(plan.preview) do
   if unitMarkers[rect.id] then preview[#preview+1]=rect end
  end
 end
 plan.profile,plan.preview,plan.minimap=scoped,preview,nil
 return plan
end

function addon.GetInstallerPreviewPlan(id,seed,scope)
 local width,height=UIParent:GetSize()
 if scope and not addon.GetInstallScopeLabel(scope) then return nil,'Choose what to install.' end
 if addon.BuildInstallerLayout then
  local plan=buildPlan(scope,id,width,height,classToken(),seed)
  if plan and scope and addon.IncludesComponent('plates',scope) then
   -- Sample only. The game positions real plates above their units.
   local w,h=plan.profile.options.nameplateWidth,plan.profile.options.nameplateHeight
   plan.preview[#plan.preview+1]={id='nameplates',label='Enemy',x=(width-w)/2,y=height*.35-h/2,
    w=w,h=h,color={.93,.31,.27}}
  end
  return plan
 end
end

local function sameValue(a,b)
 if a==b then return true end
 if type(a)~='table' or type(b)~='table' then return false end
 for key,value in pairs(a) do if not sameValue(value,b[key]) then return false end end
 for key in pairs(b) do if a[key]==nil then return false end end
 return true
end

local function adoptMinimapSize(options,before,after)
 if not options or options.minimapSize~=nil or not before.minimapWidth then return end
 if options.minimapWidth==before.minimapWidth and options.minimapHeight==before.minimapHeight then
  options.minimapSize=after.minimapSize
  options.minimapWidth,options.minimapHeight=nil,nil
 end
end

local function adaptSavedLayout()
 local db=DakUnitFramesDB
 local previous=db and db.installerLayout
 if not previous or addon.UsesBlizzardLayout() or not addon.BuildInstallerLayout then return end
 local width,height=UIParent:GetSize()
 local scope=addon.GetInstallScope()
 local plan=buildPlan(scope,previous.preset,width,height,previous.class,previous.seed)
 if not plan then return end
 sessionPlan=plan
 local savedRevision=previous.revision or 0
 if previous.width==plan.width and previous.height==plan.height and savedRevision==layoutRevision then return end
 local baseline=buildPlan(scope,previous.preset,previous.width,previous.height,previous.class,previous.seed,savedRevision)
 if not baseline then return end
 adoptMinimapSize(db.options,baseline.profile.options,plan.profile.options)
 -- Retain entry-level edits since the installer, including widgets that the
 -- player reset to native positions, when updating or resizing a preset.
 for _,field in ipairs(buckets) do
  local before,after=baseline.profile[field],plan.profile[field]
  if type(before)=='table' and type(after)=='table' and type(db[field])=='table' then
   for key,value in pairs(before) do
    -- Old width and height must be migrated together, including when only one was edited.
    local legacyMinimap=field=='options' and (key=='minimapWidth' or key=='minimapHeight')
    if not legacyMinimap and sameValue(db[field][key],value) then db[field][key]=after[key] end
   end
  end
 end
 for _,field in ipairs(individual) do
  if sameValue(db[field],baseline.profile[field]) then db[field]=plan.profile[field] end
 end
 previous.width,previous.height=plan.width,plan.height
 previous.revision=layoutRevision
end

function addon.ApplyInstalledMinimapLayout()
 local plan=sessionPlan
 if not plan or not plan.minimap or not addon.PositionInstallerMinimap
  or not sameValue(DakUnitFramesDB.minimapPosition,plan.profile.minimapPosition) then return end
 local map=plan.minimap
 addon.PositionInstallerMinimap(map.x-plan.width/2,plan.height/2-map.y)
end

function addon.ClearInstallerLayout()
 if not DakUnitFramesDB or not DakUnitFramesDB.installerLayout then return end
 DakUnitFramesDB.installerLayout=nil
 sessionPlan=nil
end

function addon.ShowInstaller()
 if not addon.OpenInstaller then return false end
 if addon.OpenInstaller()==false then return false end
 if DakUnitFramesDB then DakUnitFramesDB.installerSeen=true end
 return true
end

local function firstLogin()
 if not DakUnitFramesDB or DakUnitFramesDB.installerSeen then return end
 if not InCombatLockdown() then addon.ShowInstaller();return end
 if firstLoginEvent then return end
 firstLoginEvent=CreateFrame('Frame')
 firstLoginEvent:RegisterEvent('PLAYER_REGEN_ENABLED')
 firstLoginEvent:SetScript('OnEvent',function(self)
  self:UnregisterEvent('PLAYER_REGEN_ENABLED')
  firstLoginEvent=nil
  firstLogin()
 end)
end

function addon.InitializeInstaller()
 adaptSavedLayout()
 if not DakUnitFramesDB or DakUnitFramesDB.installerSeen then return end
 if C_Timer and C_Timer.After then C_Timer.After(0,firstLogin)
 else firstLogin() end
end

function addon.ApplyInstallerPlan(plan,healthStyle,scope)
 if InCombatLockdown() then return false,'Wait until combat ends.' end
 if type(plan)~='table' or type(plan.id)~='string' then return false,'Choose a layout to apply.' end
 scope=scope or (plan.profile and plan.profile.installerScope) or 'all'
 if not addon.GetInstallScopeLabel(scope) then return false,'Choose what to install.' end
 local current=addon.GetInstallerPreviewPlan(plan.id,plan.seed,scope)
 if not current then return false,'Dak UI could not build this layout for the current screen.' end
 local settings=current.profile
 settings.options=settings.options or {}
 if addon.IncludesComponent('units',scope) then
  settings.options.unitFrameHealthStyle=healthStyle=='class' and 'class' or 'green'
 end
 settings.installerLayout={preset=current.id,seed=current.seed,width=current.width,height=current.height,
  class=classToken(),revision=layoutRevision}
 local label=current.name
 if scope~='all' then label=label..' - '..addon.GetInstallScopeLabel(scope) end
 local name,reason=addon.SelectInstallerProfile(label,settings)
 if not name then return false,reason end
 DakUnitFramesDB.installerSeen=true
 ReloadUI()
 return true
end

function addon.ResetInstallerLayout()
 if InCombatLockdown() then return false,'Wait until combat ends.' end
 local wasStock=DakUnitFramesDB and DakUnitFramesDB.installerStock==true
 local settings={installerStock=true,showBlizzard=true,options={floatingCombatTextFont=false}}
 local name,reason=addon.SelectInstallerProfile('Blizzard Layout',settings)
 if not name then return false,reason end
 DakUnitFramesDB.installerSeen=true
 if not wasStock then
  ReloadUI()
 elseif addon.HideInstaller then
  addon.HideInstaller()
 end
 return true
end
