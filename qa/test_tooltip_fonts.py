"""Verify tooltip typography through native item and comparison rebuilds."""

from pathlib import Path

from lupa.lua51 import LuaRuntime


def check_tooltip_fonts(typography, tooltips, native_processor):
    lua = LuaRuntime()
    lua.globals().nativeProcessor = native_processor
    lua.execute(r'''
    local methods={}
    local frameType={__index=methods}
    function CreateFrame(kind,name)
     local frame=setmetatable({kind=kind,name=name,count=0,hooks={},scale=1},frameType)
     if name then _G[name]=frame end
     return frame
    end
    function methods:CreateFontString() return CreateFrame('FontString') end
    function methods:SetFont(face,size,flags) self.face,self.size,self.flags=face,size,flags; return true end
    function methods:GetFont() return self.face,self.size,self.flags end
    function methods:SetShadowColor(...) self.shadow={...} end
    function methods:GetShadowColor() return unpack(self.shadow) end
    function methods:SetShadowOffset(...) self.offset={...} end
    function methods:GetShadowOffset() return unpack(self.offset) end
    function methods:GetName() return self.name end
    function methods:NumLines() return self.count end
    function methods:SetScale(scale) self.scale=scale end
    function methods:GetScale() return self.scale end
    function methods:RegisterEvent() end
    function methods:SetScript(key,callback) self[key]=callback end
    function methods:HookScript(key,callback) self.hooks[key]=callback end
    function methods:IsForbidden() return self.forbidden end
    function methods:IsProtected() return self.protected end
    function methods:Show()
     if self.shown then return end
     self.shown=true
     if self.hooks.OnShow then self.hooks.OnShow(self) end
    end
    function methods:Hide() self.shown=false end
    function methods:NativeLine(left,right)
     self.count=self.count+1
     for column,content in pairs({Left=left,Right=right}) do
      local key=self.name..'Text'..column..self.count
      local region=_G[key] or CreateFrame('FontString',key)
      region.text=content
      region.color=column=='Left' and 'yellow' or 'money'
      region.justify=column=='Left' and 'LEFT' or 'RIGHT'
      region:SetFont('Fonts/FRIZQT__.TTF',self.count==1 and 15 or 12,'')
      region:SetShadowColor(0,0,0,.4)
      region:SetShadowOffset(0,0)
     end
    end
    function methods:AddLine(text) self:NativeLine(text) end
    function methods:AddDoubleLine(left,right) self:NativeLine(left,right) end
    function methods:ProcessInfo(title, vendor)
     self.count=0
     self:NativeLine(title)
     self:NativeLine('Binds when equipped')
     if nativeProcessor and TooltipDataProcessor.post then TooltipDataProcessor.post(self) end
     if vendor then self:AddDoubleLine('Vendor','93s 71c') end
     self:Show()
    end
    function hooksecurefunc(object,method,callback)
     local original=object[method]
     object[method]=function(...)
      original(...)
      callback(...)
     end
    end
    function InCombatLockdown() return combat==true end
    if nativeProcessor then
     TooltipDataProcessor={AllTypes='ALL'}
     function TooltipDataProcessor.AddTooltipPostCall(kind,callback)
      assert(kind=='ALL' and not TooltipDataProcessor.post)
      TooltipDataProcessor.post=callback
     end
    end
    addon={OptionEnabled=function() return enabled end}
    enabled=true
    GameTooltip=CreateFrame('GameTooltip','GameTooltip')
    ShoppingTooltip1=CreateFrame('GameTooltip','ShoppingTooltip1')
    ShoppingTooltip2=CreateFrame('GameTooltip','ShoppingTooltip2')
    ShoppingTooltip2.protected=true
    ShoppingTooltip1.CompareHeader={Label=CreateFrame('FontString')}
    local header=ShoppingTooltip1.CompareHeader.Label
    header:SetFont('Fonts/FRIZQT__.TTF',14,'')
    header:SetShadowColor(0,0,0,.4)
    header:SetShadowOffset(0,0)
    ''')
    addon = lua.globals().addon
    lua.execute(typography, "DakUnitFrames", addon)
    lua.execute(tooltips, "DakUnitFrames", addon)
    lua.execute(r'''
    addon.InitializeTooltips()
    local dak='Interface\\AddOns\\DakUnitFrames\\Media\\LiberationSans-Bold.ttf'
    local stock='Fonts/FRIZQT__.TTF'
    local header=ShoppingTooltip1.CompareHeader.Label
    GameTooltip:ProcessInfo("Master's Bracers",true)
    GameTooltip:AddDoubleLine('Auction','149g')
    assert(GameTooltipTextLeft1.face==dak and GameTooltipTextLeft1.size==15)
    assert(GameTooltipTextLeft2.face==dak and GameTooltipTextLeft2.size==12)
    assert(GameTooltipTextLeft3.face==dak and GameTooltipTextRight3.face==dak)
    assert(GameTooltipTextLeft4.face==dak and GameTooltipTextRight4.face==dak)
    assert(GameTooltipTextRight4.text=='149g' and GameTooltipTextRight4.color=='money' and GameTooltipTextRight4.justify=='RIGHT')

    ShoppingTooltip1:ProcessInfo('Dreadmist Bracers')
    ShoppingTooltip1:AddLine('If you replace this item')
    ShoppingTooltip1:AddLine('+21 Shadow Damage')
    assert(ShoppingTooltip1TextLeft4.face==dak and ShoppingTooltip1TextLeft4.text=='+21 Shadow Damage')
    assert(header.face==dak and header.size==14)

    -- ProcessInfo on the visible main tooltip does not fire OnShow again.
    GameTooltip:ProcessInfo('Another hover')
    assert(GameTooltipTextLeft1.face==dak and GameTooltipTextLeft2.face==dak)
    GameTooltip:AddDoubleLine('Auction','new')
    assert(GameTooltipTextRight3.face==dak and GameTooltipTextRight3.text=='new')
    ShoppingTooltip2:ProcessInfo('Protected')
    ShoppingTooltip2:AddLine('Protected extra')
    assert(ShoppingTooltip2TextLeft3.face==stock)

    combat=true
    GameTooltip:AddLine('Locked')
    assert(GameTooltipTextLeft4.face==stock)
    combat=false
    addon.RefreshTooltips()
    assert(GameTooltipTextLeft4.face==dak)
    enabled=false
    addon.RefreshTooltips()
    assert(GameTooltipTextLeft1.face==stock and GameTooltipTextRight3.face==stock and header.face==stock)
    assert(GameTooltipTextLeft1.size==15 and GameTooltipTextLeft1.shadow[4]==.4)
    GameTooltip:AddDoubleLine('More','7g')
    assert(GameTooltipTextRight5.face==stock)
    enabled=true
    addon.RefreshTooltips()
    assert(GameTooltipTextRight5.face==dak)
    ''')


def verify_tooltip_fonts(typography, tooltips):
    for native_processor in (True, False):
        check_tooltip_fonts(typography, tooltips, native_processor)
    print("PASS: item tooltip rebuilds, native comparison deltas, late price columns, and live font restoration")


if __name__ == "__main__":
    addon = Path(__file__).resolve().parents[1] / "DakUnitFrames"
    verify_tooltip_fonts((addon / "Typography.lua").read_text(), (addon / "Tooltips.lua").read_text())
