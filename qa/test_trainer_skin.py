"""Verify the on-demand WoW Forever trainer skin and native trainer actions."""

from pathlib import Path

from lupa.lua51 import LuaRuntime

from test_auction_drag import WINDOW_MOCK


MOCK = r'''
local Frame=getmetatable(UIParent).__index
function Frame:CreateTexture(_,layer,_,sublevel)
 local texture=widget(self)
 texture.layer,texture.sublevel=layer,sublevel
 return texture
end
function Frame:SetColorTexture(...) self.color={...} end
function Frame:IsForbidden() return self.forbidden==true end
function Frame:GetFontString() return self.Label end
function Frame:GetNormalTexture() return self.Normal end
function Frame:Click() if self.scripts.OnClick then self.scripts.OnClick(self,'LeftButton') end end

local nativeFace='Fonts\\FRIZQT__.TTF'
local function font(parent,caption,flags)
 local result=widget(parent)
 result.face,result.size,result.flags=nativeFace,14,flags or ''
 result.text=caption
 function result:SetFont(face,size,flags) self.face,self.size,self.flags=face,size,flags;return true end
 function result:GetFont() return self.face,self.size,self.flags end
 return result
end

enabled,combat,aurora=true,false,false
addon={OptionEnabled=function(key) return key=='trainer' and enabled end}
function InCombatLockdown() return combat end
C_AddOns={
 IsAddOnLoaded=function(name) return name=='Aurora' and aurora end,
 LoadAddOn=function() error('the skin must not force-load the trainer UI') end,
}
function hooksecurefunc(name,callback)
 local original=_G[name]
 assert(type(original)=='function')
 _G[name]=function(...)
  original(...)
  callback(...)
 end
end
function fire(event,...)
 for _,frame in ipairs(all) do
  if frame.events[event] and frame.scripts.OnEvent then frame.scripts.OnEvent(frame,event,...) end
 end
end

function makeTrainer()
 local host=widget(UIParent)
 host:Hide()
 host:SetPoint('TOPLEFT',UIParent,'TOPLEFT',16,-45)
 host.BG=widget(host)
 host.BG:SetAlpha(.85)
 host.NineSlice=widget(host)
 host.TitleContainer=widget(host)
 host.TitleContainer.TitleText=font(host.TitleContainer,'Trainer','OUTLINE')
 host.TrainButton=widget(host)
 host.TrainButton.Label=font(host.TrainButton,'Train')
 host.TrainButton:SetScript('OnClick',function() host.purchased=host.selected end)
 host.FilterDropdown=widget(host)
 host.FilterDropdown.Text=font(host.FilterDropdown,'Filter')
 host.FilterDropdown:SetScript('OnClick',function() host.filterOpened=true end)
 host.ScrollBox=widget(host)
 host.ScrollBox.rows={}
 function host.ScrollBox:ForEachFrame(callback)
  for _,row in ipairs(self.rows) do callback(row) end
 end
 ClassTrainerFrame=host

 function ClassTrainerFrame_InitServiceButton(row,data)
  row.name.text=data.name
  row.requirements=data.requirements
  row.cost=data.cost
  row.selectedTex:SetShown(data.selected==true)
  row:UpdateNameWidth()
 end
 function ClassTrainerFrame_InitCategoryButton(row,data)
  row.Label.text=data.category
  row:SetScript('OnClick',function() row.collapsed=not row.collapsed end)
 end
 function ClassTrainerFrame_SetTrainButtonEnabled(active)
  host.TrainButton.enabled=active
  host.TrainButton.Label:SetFont(nativeFace,14,'')
 end

 function host:NewSkill(parent)
  local row=widget(parent or self.ScrollBox)
  row.buttonContext='ButtonContext_TrainerUISkill'
  row.name=font(row,'')
  row.nameSubText=font(row,'(Rank 3)')
  row.subText=font(row,'Requires level 30')
  row.alternateCost=font(row,'3 pt')
  row.Normal=widget(row)
  row.selectedTex=widget(row)
  row.icon=widget(row)
  row.money=widget(row)
  function row:UpdateNameWidth() self.measuredFace=self.name.face end
  row:SetScript('OnClick',function() host.selected=row.name.text end)
  return row
 end

 host.skillStepButton=host:NewSkill(host)
 host.trainingPoints=widget(host)
 host.trainingPoints.text=font(host.trainingPoints,'Training points')
 host.category=widget(host.ScrollBox)
 host.category.buttonContext='ButtonContext_TrainerUICategory'
 host.category.Label=font(host.category,'')
 host.category.LeftPiece=widget(host.category)
 host.firstSkill=host:NewSkill()
 host.ScrollBox.rows={host.category,host.firstSkill}
 host:SetScript('OnShow',function()
  ClassTrainerFrame_InitCategoryButton(host.category,{category='Alchemy'})
  ClassTrainerFrame_InitServiceButton(host.firstSkill,{name='Cure Disease',cost=100,selected=true})
  ClassTrainerFrame_InitServiceButton(host.skillStepButton,{name='Journeyman Alchemy',cost=200})
 end)
 return host
end

function isDak(region)
 return region.face and region.face:find('LiberationSans-Bold.ttf',1,true)~=nil
end
function isNative(region) return region.face==nativeFace end
function chrome(host)
 local pieces={}
 for _,frame in ipairs(all) do
  if frame.parent==host and frame.color then pieces[#pieces+1]=frame end
 end
 return pieces
end
'''


def verify_trainer_skin(typography_source, window_chrome_source, trainer_source):
    lua = LuaRuntime()
    lua.execute(WINDOW_MOCK)
    lua.execute(MOCK)
    addon = lua.globals().addon
    for source in (typography_source, window_chrome_source, trainer_source):
        lua.execute(source, "DakUnitFrames", addon)
    lua.execute(r'''
addon.InitializeTrainer()
assert(not ClassTrainerFrame)
local host=makeTrainer()
fire('ADDON_LOADED','Blizzard_TrainerUI')
assert(#chrome(host)==0,'skin should be created when the native panel opens')
local train,filter=host.TrainButton.scripts.OnClick,host.FilterDropdown.scripts.OnClick
host:Show()
assert(#chrome(host)==5 and #chrome(host.firstSkill)==1)
assert(host.BG.alpha<.2 and host.NineSlice.alpha==0)
assert(isDak(host.TitleContainer.TitleText) and host.TitleContainer.TitleText.flags=='OUTLINE')
assert(isDak(host.TrainButton.Label) and isDak(host.FilterDropdown.Text))
assert(isDak(host.firstSkill.name) and host.firstSkill.measuredFace==host.firstSkill.name.face)
assert(isDak(host.category.Label) and isDak(host.skillStepButton.name))
assert(host.skillStepButton.name.text=='Journeyman Alchemy' and host.skillStepButton.cost==200)
assert(host.firstSkill.icon.alpha==1 and host.firstSkill.selectedTex:IsShown() and host.firstSkill.cost==100)
assert(host.TrainButton.scripts.OnClick==train and host.FilterDropdown.scripts.OnClick==filter)
host.firstSkill:Click();host.TrainButton:Click();host.FilterDropdown:Click();host.category:Click()
assert(host.purchased=='Cure Disease' and host.filterOpened and host.category.collapsed)
ClassTrainerFrame_SetTrainButtonEnabled(false)
assert(isDak(host.TrainButton.Label) and host.TrainButton.enabled==false)

local recycled=host:NewSkill()
host.ScrollBox.rows[3]=recycled
ClassTrainerFrame_InitServiceButton(recycled,{name='Growl',cost=3,requirements='Requires training points'})
assert(isDak(recycled.name) and isDak(recycled.alternateCost) and recycled.cost==3)
local external=host:NewSkill(UIParent)
ClassTrainerFrame_InitServiceButton(external,{name='Some other row',cost=20})
assert(isNative(external.name) and #chrome(external)==0)

combat=true
local later=host:NewSkill()
host.ScrollBox.rows[4]=later
ClassTrainerFrame_InitServiceButton(later,{name='Freeze',cost=70})
assert(isNative(later.name))
combat=false;fire('PLAYER_REGEN_ENABLED')
assert(isDak(later.name))

combat=true;enabled=false;addon.RefreshTrainer()
assert(isDak(host.firstSkill.name))
combat=false;fire('PLAYER_REGEN_ENABLED')
assert(host.BG.alpha==.85 and host.NineSlice.alpha==1)
assert(isNative(host.firstSkill.name) and host.firstSkill.Normal.alpha==1)
assert(host.firstSkill.measuredFace==host.firstSkill.name.face)
assert(isNative(recycled.name) and isNative(host.FilterDropdown.Text))
for _,texture in ipairs(chrome(host)) do assert(not texture:IsShown()) end
for _,texture in ipairs(chrome(host.firstSkill)) do assert(not texture:IsShown()) end
assert(host:GetNumPoints()==1 and host:GetPoint(1)=='TOPLEFT')

enabled=true;addon.RefreshTrainer()
host:Hide();host:Show()
assert(#chrome(host)==5 and #chrome(host.firstSkill)==1 and isDak(host.firstSkill.name))
aurora=true;fire('ADDON_LOADED','Aurora')
assert(isNative(host.TitleContainer.TitleText) and host.NineSlice.alpha==1)
''')
    print("PASS: class, profession, and pet trainer styling, pooled rows, native controls, and live restoration")


if __name__ == "__main__":
    addon_dir = Path(__file__).resolve().parents[1] / "DakUnitFrames"
    verify_trainer_skin(*(addon_dir.joinpath(name + ".lua").read_text()
                          for name in ("Typography", "WindowChrome", "Trainer")))
