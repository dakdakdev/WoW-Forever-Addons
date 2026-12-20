"""Exercise editable native hotbar geometry in UI-parent coordinates."""

from pathlib import Path

from lupa.lua51 import LuaRuntime


def verify_action_snap(source, primary=False):
    lua = LuaRuntime()
    lua.execute(r'''
    addon, DakUnitFramesDB, specs = {}, {}, {}
    function InCombatLockdown() return combat == true end
    function addon.OptionEnabled(option) return option == 'buttonBar' end
    function addon.SnapToGrid(x,y)
        return math.floor(x/16+.5)*16, math.floor(y/16+.5)*16
    end
    local widget = {}
    function CreateFrame(_, name)
        local frame = setmetatable({shown=true,w=100,h=100,x=0,y=0,scale=1}, {__index=widget})
        if name then _G[name]=frame end
        return frame
    end
    function widget:Show() self.shown=true end
    function widget:Hide() self.shown=false end
    function widget:IsShown() return self.shown end
    function widget:GetWidth() return self.w end
    function widget:GetHeight() return self.h end
    function widget:GetSize() return self.w,self.h end
    function widget:GetScale() return self.scale end
    function widget:GetEffectiveScale() return self.scale end
    function widget:SetSize(w,h) self.w,self.h=w,h end
    function widget:GetCenter() return self.w/2,self.h/2 end
    function widget:GetLeft() return self.x end
    function widget:GetTop() return self.y end
    function widget:GetNumPoints() return self.point and 1 or 0 end
    function widget:GetPoint() if self.point then return unpack(self.point) end end
    function widget:ClearAllPoints() self.point=nil end
    function widget:SetPoint(anchor,relative,target,x,y)
        self.point={anchor,relative,target,x,y}
        local cx,cy=relative:GetCenter()
        local ratio=self.scale/relative.scale
        self.x,self.y=cx/ratio+x,cy/ratio+y
    end
    function addon.AttachLayoutHandles(spec)
        specs[spec.layerKey]=spec
        return CreateFrame('Frame')
    end
    UIParent=CreateFrame('Frame','UIParent')
    UIParent:SetSize(1600,900)
    UIParent.scale=.75

    local function place(frame, x, y, w, h, ratio)
        frame.scale=ratio*UIParent.scale
        frame:SetSize(w/ratio,h/ratio)
        frame:SetPoint('TOPLEFT',UIParent,'CENTER',x/ratio,y/ratio)
    end
    function mockBar(name,x,y,w,h,ratio,isHorizontal,firstX,firstY,count,buttonWidth,buttonHeight)
        local frame=CreateFrame('Frame',name)
        place(frame,x,y,w,h,ratio)
        frame.isHorizontal=isHorizontal
        frame.actionButtons={}
        for i=1,count do
            local button=CreateFrame('Button')
            place(button,firstX+(i-1)*(buttonWidth+4),firstY,buttonWidth,buttonHeight,ratio)
            frame.actionButtons[i]=button
        end
        return frame
    end
    mockBar('MainActionBar',-149,-100,298,50,1,true,-130,-105,6,40,36)
    local moving=mockBar('MultiBarBottomLeft',-92,-210,184,42,.8,true,-80,-214,4,37,32)
    local hidden=CreateFrame('Button')
    place(hidden,500,300,50,35,1)
    hidden:Hide()
    moving.actionButtons[5]=hidden
    mockBar('MultiBarBottomRight',216,-225,168,45,1,true,220,-233,4,37,36)
    mockBar('MultiBarRight',650,-50,46,120,1,false,650,-50,1,41,36)
    ''')
    lua.execute(source, 'DakUnitFrames', lua.globals().addon)
    lua.execute(r'''
    addon.ShowNativeLayout()
    local moving=assert(specs.MultiBarBottomLeft)
    local snap=assert(moving.createDragSnap, 'action bar editing is missing native hotbar snapping')()
    local function near(actual,wanted)
        assert(math.abs(actual-wanted)<.001, tostring(actual)..' should equal '..tostring(wanted))
    end
    local function at(inputX,inputY,x,y)
        local actualX,actualY=snap(inputX,inputY)
        near(actualX,x)
        near(actualY,y)
    end
    at(-86,-135,-92,-141)   -- Four units below the visible peer buttons.
    at(-86,-62,-92,-65)     -- The same gap above differently sized buttons.
    at(214,-265,208,-269)   -- Both axes also align to an off-center peer.
    at(-83,122,-92,116)     -- Grid follows the envelope and keeps the screen center.
    MultiBarBottomRight.point[2]=MultiBarBottomLeft
    snap=moving.createDragSnap()
    at(214,-265,212,-268)   -- A dependent peer moves with this bar, so use the grid instead.
    local vertical=assert(specs.MultiBarRight.createDragSnap)()
    local gridX,gridY=vertical(-86,-135)
    near(gridX,-80)
    near(gridY,-128)
    moving.setPosition(110.375,-225.125)
    local saved=DakUnitFramesDB.nativeLayout.MultiBarBottomLeft
    near(saved.x,110.375)
    near(saved.y,-225.125)
    ''')
    print('PASS: native hotbar drag targets use visible scaled buttons, both axes, equal gaps, grid, and exact manual placement')
    if primary:
        lua.execute(PRIMARY_STACK)
        print('PASS: main hotbar snaps like its peers, chained rows pin on use, optional stack alignment preserves side bars and protected layout')


PRIMARY_STACK = r'''
addon.HideNativeLayout()
DakUnitFramesDB.nativeLayout={}
local cx,cy=UIParent:GetCenter()
local function ratio(frame) return frame.scale/UIParent.scale end
local function frameX(frame) return frame:GetLeft()*ratio(frame)-cx end
local function frameY(frame) return frame:GetTop()*ratio(frame)-cy end
local function withButtons(name,x,y,w,h,scale,firstX,firstY,count,column)
    local frame=mockBar(name,x,y,w,h,scale,true,firstX,firstY,count,32,34)
    function frame:GetLeft()
        if self.point and self.point[2]~=UIParent then
            local relative=self.point[2]
            return relative:GetLeft()*relative.scale/self.scale+self.point[4]
        end
        return self.x
    end
    function frame:GetTop()
        if self.point and self.point[2]~=UIParent then
            local relative=self.point[2]
            return relative:GetTop()*relative.scale/self.scale+self.point[5]
        end
        return self.y
    end
    for i,button in ipairs(frame.actionButtons) do
        local dx=firstX-x+(column and 0 or (i-1)*36)
        local dy=firstY-y-(column and (i-1)*36 or 0)
        function button:GetLeft() return (frame:GetLeft()*ratio(frame)+dx)/ratio(self) end
        function button:GetTop() return (frame:GetTop()*ratio(frame)+dy)/ratio(self) end
    end
    return frame
end
local function setFollower(frame,parent)
    local dx,dy=frameX(frame)-frameX(parent),frameY(frame)-frameY(parent)
    frame.point={'TOPLEFT',parent,'TOPLEFT',dx/ratio(frame),dy/ratio(frame)}
end
local function near(actual,wanted)
    assert(math.abs(actual-wanted)<.001, tostring(actual)..' should equal '..tostring(wanted))
end
local main=withButtons('MainActionBar',-236,-280,472,46,1,-216,-282,12)
main.EndCaps=CreateFrame('Frame')
main.ActionBarPageNumber=CreateFrame('Frame')
local second=withButtons('MultiBarBottomLeft',-213,-230,456,42,.85,-203,-233,12)
local third=withButtons('MultiBarBottomRight',-90,-190,220,42,1.2,-98,-196,6)
local fourth=withButtons('MultiBar6',-207,-145,444,42,1,-204,-146,12)
local side=withButtons('MultiBarRight',230,-165,42,145,.8,233,-169,4,true)
local distant=withButtons('MultiBar5',-200,100,422,42,1,-201,99,12)
local stance=withButtons('StanceBar',-112,-92,235,40,1,-111,-94,6)
local normalOption=addon.OptionEnabled
function addon.OptionEnabled(option) return option=='buttonBarPetStance' or normalOption(option) end
InputUtil={IsGamepadUIEnabled=function() return gamepad==true end}
local function setUp()
    addon.ShowNativeLayout()
    assert(not next(DakUnitFramesDB.nativeLayout),'opening layout must leave stock positions untouched')
    return assert(specs.MainActionBar)
end
local spec=setUp()
local snap=spec.createDragSnap()
local x,y=snap(-226,-271)
near(x,-223);near(y,-269)

setFollower(second,main)
setFollower(third,second)
setFollower(distant,main)
setFollower(stance,main)
local getPoint=third.GetPoint
third.GetPoint=function() error('unreadable native anchor') end
spec.prepareDrag()
assert(second.point[2]==UIParent and not DakUnitFramesDB.nativeLayout.MultiBarBottomRight,
    'pin readable stack followers only')
assert(stance.point[2]==main and distant.point[2]==main and side.point[2]==UIParent,
    'nearby auxiliary and distant rows must keep their anchors')
third.GetPoint=getPoint
setFollower(third,main)
spec.prepareDrag()
assert(third.point[2]==UIParent)
near(frameX(second),-213);near(frameY(second),-230)
near(frameX(third),-90);near(frameY(third),-190)
snap=spec.createDragSnap()
x,y=snap(-226,-271)
near(x,-223);near(y,-269)
spec.setPosition(x,y)
near(frameX(main),-223);near(frameY(main),-269)
near(frameX(second),-213);near(frameY(second),-230)
near(frameX(third),-90);near(frameY(third),-190)

local function visibleBounds(frame)
    local one,last=frame.actionButtons[1],frame.actionButtons[#frame.actionButtons]
    local left=frameX(one)
    local right=frameX(last)+last:GetWidth()*ratio(last)
    local top=frameY(one)
    return (left+right)/2,top,top-one:GetHeight()*ratio(one)
end
local center,top,bottom=visibleBounds(main)
assert(spec.alignRows,'main action bar gets the Align rows action')()
for _,row in ipairs({second,third,fourth}) do
    local rowCenter,rowTop,rowBottom=visibleBounds(row)
    near(rowCenter,center);near(rowBottom-top,4)
    top=rowTop
end
near(frameX(main),-223);near(frameY(main),-269)
near(frameX(side),230);near(frameY(side),-165)
assert(not DakUnitFramesDB.nativeLayout.MultiBarRight and not DakUnitFramesDB.nativeLayout.MultiBar5
    and not DakUnitFramesDB.nativeLayout.StanceBar)
assert(not specs.MultiBarRight.alignRows,'a visible column is not a horizontal row')
gamepad=true
spec.setPosition(0,0)
near(frameX(main),-223);near(frameY(main),-269)
near(DakUnitFramesDB.nativeLayout.MainActionBar.x,-223)
gamepad=false
main.attachedFrame=CreateFrame('Frame')
spec.alignRows()
spec.setPosition(0,0)
near(frameX(main),-223);near(frameY(main),-269)
near(DakUnitFramesDB.nativeLayout.MainActionBar.y,-269)
'''


if __name__ == '__main__':
    root = Path(__file__).resolve().parents[1]
    verify_action_snap((root / 'DakUnitFrames' / 'NativeLayout.lua').read_text(), primary=True)
