"""Verify the native objective tracker remains responsible for its update lifecycle."""

from pathlib import Path

from lupa.lua51 import LuaRuntime

from test_auction_drag import WINDOW_MOCK


def verify_objective_tracker_safety(typography_source, objective_source, verify_live_fonts=False):
    lua = LuaRuntime()
    lua.globals().verifyLiveFonts = verify_live_fonts
    lua.execute(WINDOW_MOCK)
    lua.execute(r'''
local Frame=getmetatable(UIParent).__index
function Frame:GetFrameLevel() return self.level or 0 end
function Frame:SetFrameLevel(level) self.level=level end
function Frame:SetBackdrop() end
function Frame:SetBackdropColor(...) self.fill={...} end
function Frame:SetBackdropBorderColor(...) self.border={...} end
function Frame:GetVertexColor() return 1,1,1,1 end
function Frame:SetVertexColor(...) self.vertex={...} end
function Frame:GetTextColor() return 1,1,1,1 end
function Frame:SetTextColor(...) self.textColor={...} end
function Frame:Click() self.scripts.OnClick(self) end
function hooksecurefunc(object,key,after)
 local original=object[key]
 object[key]=function(...)
  local result={original(...)}
  after(...)
  return unpack(result)
 end
end
function InCombatLockdown() return combat end
function fire(event)
 for _,frame in ipairs(all) do
  if frame.events[event] and frame.scripts.OnEvent then frame.scripts.OnEvent(frame,event) end
 end
end

local stock='Fonts\\FRIZQT__.TTF'
function label(parent,size)
 local region=widget(parent)
 region.face,region.size,region.flags=stock,size,''
 function region:IsForbidden() return self.forbidden end
 function region:IsProtected() return self.protected end
 function region:GetText() error('a cosmetic hook read the objective content') end
 function region:GetFont()
  assert(not self.forbidden and not self.protected,'a restricted font was inspected')
  return self.face,self.size,self.flags
 end
 function region:SetFont(face,size,flags)
  assert(not self.forbidden and not self.protected,'a restricted font was styled')
  self.face,self.size,self.flags=face,size,flags
  self.fontWrites=(self.fontWrites or 0)+1
 end
 return region
end
local function header(parent)
 local frame=widget(parent)
 frame.Text,frame.Background=label(frame,15),widget(frame)
 return frame
end
function row(parent) return {usedLines={{Text=label(parent,13)}}} end
function isDak(region) return region.face:find('LiberationSans%-Bold') and region.flags=='OUTLINE' end
function isStock(region) return region.face==stock and region.flags=='' end

options={objectives=true,objectivesFont=0,objectivesPanel=true,objectivesHeaders=true}
addon={OptionEnabled=function(key) return options[key] end,OptionValue=function(key) return options[key] end}
local tracker=widget(UIParent)
ObjectiveTrackerFrame=tracker
tracker.NineSlice=widget(tracker)
tracker.NineSlice:SetAlpha(.7)
tracker.Header=header(tracker)
tracker.Header.MinimizeButton=widget(tracker.Header)
local module={Header=header(tracker),blocks={row(tracker)}}
tracker.modules={module}
function module:EnumerateActiveBlocks(callback)
 for _,block in ipairs(self.blocks) do callback(block) end
end
function tracker:IsCollapsed() return self.collapsed==true end
function tracker:SetBackgroundAlpha(alpha) self.NineSlice:SetAlpha(alpha) end
function tracker:MarkDirty() error('Dak invoked the native dirty update from its cosmetic skin') end
function tracker:Update()
 assert(native, 'Dak entered the native update from its cosmetic skin')
 self.updates=(self.updates or 0)+1
end

if verifyLiveFonts then
 module.parentContainer=tracker
 module.blockTemplate='QuestObjectiveBlock'
 module.usedBlocks={[module.blockTemplate]={}}
 function module:GetBlock(id,template)
  assert(native,'Dak called native block allocation')
  template=template or self.blockTemplate
  local used=self.usedBlocks[template] or {}
  self.usedBlocks[template]=used
  if not used[id] then
   local block=widget(tracker)
   used[id]=block
   self.blocks[#self.blocks+1]=block
   block.parentModule,block.usedLines=module,{}
   if template=='AutoQuestPopUpBlockTemplate' then
    block.Contents={QuestName=label(block,14),TopText=label(block,10),BottomText=label(block,10)}
   else
    block.HeaderText=label(block,13)
   end
   function block:GetLine(key)
    assert(native,'Dak called native line allocation')
    self.usedLines[key]=self.nextLine or {Text=label(self,13),Dash=label(self,13)}
    self.nextLine=nil
    return self.usedLines[key]
   end
  end
  return used[id]
 end
end
local function clickNative()
 native=true
 tracker.collapsed=not tracker.collapsed
 tracker:Update()
 native=false
end
tracker.Header.MinimizeButton:SetScript('OnClick',clickNative)
''')
    for source in (typography_source, objective_source):
        lua.execute(source, "DakUnitFrames", lua.globals().addon)
    lua.execute(r'''
local tracker=ObjectiveTrackerFrame
local button=tracker.Header.MinimizeButton
local originalClick=button.scripts.OnClick
local module=tracker.modules[1]
local first=module.blocks[1].usedLines[1].Text
addon.InitializeObjectives()
assert(isDak(tracker.Header.Text) and isDak(first) and first.size==13)
assert(tracker.NineSlice:GetAlpha()==0 and tracker.updates==nil)
assert(button.scripts.OnClick==originalClick)

local nextRow=row(tracker)
module.blocks[2]=nextRow
combat=true
button:Click()
assert(tracker:IsCollapsed() and tracker.updates==1)
if verifyLiveFonts then
 assert(isDak(nextRow.usedLines[1].Text),'newly recycled text reverted to stock during combat')
else
 assert(isStock(nextRow.usedLines[1].Text))
end
combat=false
fire('PLAYER_REGEN_ENABLED')
assert(isDak(nextRow.usedLines[1].Text) and tracker.updates==1)
button:Click()
assert(not tracker:IsCollapsed() and tracker.updates==2)

options.objectivesFont=17
addon.RefreshObjectives()
assert(tracker.Header.Text.size==19 and first.size==17 and tracker.updates==2)

if verifyLiveFonts then
 combat,native=true,true
 local block=module:GetBlock(481)
 assert(isDak(block.HeaderText) and block.HeaderText.size==17,'new quest title missed its first layout')
 local line=block:GetLine(1)
 assert(isDak(line.Text) and isDak(line.Dash) and line.Text.size==17 and line.Dash.size==17,
  'new quest objective did not have Dak typography in time for native wrapping')
 line.Text:SetTextColor(.5,.8,.3,1)
 local previous=line.Text
 line.Text=label(block,13)
 block.nextLine=line
 assert(block:GetLine('NewObjective')==line and isDak(line.Text) and line.Text.size==17,
  'reset font on a pooled row was not restored on reacquire')
 local popup=module:GetBlock(482,'AutoQuestPopUpBlockTemplate')
 assert(isDak(popup.Contents.QuestName) and isDak(popup.Contents.TopText) and isDak(popup.Contents.BottomText),
  'auto-quest popup retained stock typography')
 assert(popup.Contents.QuestName.size==14 and popup.Contents.TopText.size==10,
  'fixed-size popup labels lost their native size')

 local bar=widget(block)
 bar.Bar={Label=label(bar,9)}
 local item=widget(block)
 item.HotKey,item.Count=label(item,8),label(item,9)
 block.addedRegions={[bar]=true,[item]=true}
 local restricted=block:GetLine('Restricted')
 restricted.Text,restricted.Dash=label(block,13),label(block,13)
 restricted.Text.forbidden,restricted.Dash.protected=true,true
 local panelAlpha=tracker.NineSlice:GetAlpha()
 tracker:Update()
 assert(tracker.NineSlice:GetAlpha()==panelAlpha,'font recovery altered panel layout in combat')
 assert(isDak(bar.Bar.Label) and bar.Bar.Label.size==9 and isDak(item.HotKey) and isDak(item.Count),
  'tracker progress or quest item labels were skipped')
 assert(isStock(restricted.Text) and isStock(restricted.Dash),'font recovery touched restricted labels')
 assert(previous.textColor[1]==.5 and previous.textColor[2]==.8 and previous.textColor[3]==.3,
  'font recovery replaced the native progress color')
 assert(line.Text.fontWrites==1,'restyling repeatedly rewrote an unchanged font')

 combat,native=false,false
 fire('PLAYER_REGEN_ENABLED')
 options.objectives=false
 addon.RefreshObjectives()
 assert(isStock(block.HeaderText) and isStock(line.Text) and isStock(previous) and previous.size==13)
 assert(isStock(popup.Contents.QuestName) and isStock(bar.Bar.Label) and isStock(item.Count))
 local writes=line.Text.fontWrites
 native=true
 block.nextLine=line
 block:GetLine(2)
 tracker:Update()
 native=false
 assert(isStock(line.Text) and line.Text.fontWrites==writes,'disabled tracker still edits native updates')
 assert(tracker.updates==4)
else
 options.objectives=false
 addon.RefreshObjectives()
 assert(tracker.updates==2)
end
assert(isStock(tracker.Header.Text) and isStock(first) and first.size==13)
assert(tracker.NineSlice:GetAlpha()==.7)
assert(button.scripts.OnClick==originalClick)
''')
    print("PASS: Objective Tracker skin leaves collapse and native scenario updates to Blizzard")
    if verify_live_fonts:
        print("PASS: Tracker typography covers combat, pooled lines before layout, popup and progress labels, and native restoration")


if __name__ == "__main__":
    root = Path(__file__).resolve().parents[1] / "DakUnitFrames"
    verify_objective_tracker_safety(*(root.joinpath(name).read_text() for name in ("Typography.lua", "Objectives.lua")),
                                    verify_live_fonts=True)
