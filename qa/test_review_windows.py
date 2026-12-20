"""Regression checks for live window settings and rounded native color values."""
from pathlib import Path

from lupa.lua51 import LuaRuntime

from test_auction_drag import WINDOW_MOCK
from test_chat_sidebar import SETUP as CHAT
from test_tooltip_native_mouseover import SETUP as TIPS


def verify_review_windows(chrome, bags, chat, tips):
    lua = LuaRuntime()
    lua.execute(WINDOW_MOCK)
    lua.execute("""
    options={}
    addon={OptionEnabled=function(k) return options[k]==true end,OptionValue=function() return nil end}
    function InCombatLockdown() return combat end
    function fire(event,name)
      for _,f in ipairs(all) do
        if f.events[event] then f.scripts.OnEvent(f,event,name) end
      end
    end
    function panel()
      local f=widget(UIParent)
      function f:IsForbidden() return false end
      f.Bg=widget(f)
      f:Hide()
      return f
    end
    """)
    for source in (chrome, bags):
        lua.execute(source, 'DakUnitFrames', lua.globals().addon)
    lua.execute("""
    -- A reload in combat needs an event listener before any native bank hooks.
    options.bankWindow,combat=true,true
    BankFrame=panel()
    addon.InitializeBankWindow()
    assert(not BankFrame.scripts.OnShow)
    combat=false
    fire('PLAYER_REGEN_ENABLED')
    BankFrame:Show()
    assert(BankFrame.Bg.alpha==0,'bank listener missing after combat reload')
    options.bankWindow=false
    addon.RefreshBankWindow()
    assert(BankFrame.Bg.alpha==1)
    -- Disabled at login, then enabled before the native panels load.
    options.auction,options.mailbox=true,true
    addon.RefreshAuction()
    addon.RefreshMailbox()
    AuctionHouseFrame,MailFrame=panel(),panel()
    fire('ADDON_LOADED','Blizzard_AuctionHouseUI')
    combat=true
    fire('ADDON_LOADED','Blizzard_MailFrame')
    AuctionHouseFrame:Show()
    MailFrame:Show()
    assert(MailFrame.Bg.alpha==1)
    combat=false
    fire('PLAYER_REGEN_ENABLED')
    assert(AuctionHouseFrame.Bg.alpha<1 and MailFrame.Bg.alpha<1,'late-loaded panels missed enabled skins')
    options.auction,options.mailbox=false,false
    addon.RefreshAuction()
    addon.RefreshMailbox()
    assert(AuctionHouseFrame.Bg.alpha==1 and MailFrame.Bg.alpha==1)
    ContainerFrameCombinedBags,ContainerFrame1=panel(),panel()
    options.bagWindow=true
    addon.RefreshBagWindow()
    local hook=ContainerFrame1.scripts.OnShow
    addon.RefreshBagWindow()
    assert(ContainerFrame1.scripts.OnShow==hook)
    ContainerFrameCombinedBags:Show()
    ContainerFrame1:Show()
    assert(ContainerFrameCombinedBags.Bg.alpha==0 and ContainerFrame1.Bg.alpha==0,'late bag enable missed frames')
    options.bagWindow=false
    addon.RefreshBagWindow()
    assert(ContainerFrameCombinedBags.Bg.alpha==1 and ContainerFrame1.Bg.alpha==1)
    """)
    lua = LuaRuntime()
    lua.execute(WINDOW_MOCK)
    lua.execute(CHAT)
    lua.execute(chat, 'DakUnitFrames', lua.globals().addon)
    lua.execute("""
    local parent=ChatFrameMenuButton:GetParent()
    addon.InitializeChat()
    flush()
    assert(sidebar)
    combat=true
    setOption('chat',false)
    assert(sidebar)
    combat=false
    fire('PLAYER_REGEN_ENABLED')
    assert(not sidebar and ChatFrameMenuButton:GetParent()==parent,'deferred disable left chat styled')
    """)
    lua = LuaRuntime()
    lua.execute(TIPS)
    lua.execute(tips, 'DakUnitFrames', lua.globals().addon)
    lua.execute("""
    local s=ItemRefTooltip.NineSlice
    function s:SetCenterColor(r,g,b,a)
      self.center={math.floor(r*10000+.5)/10000,g,b,a}
    end
    addon.InitializeTooltips()
    addon.RefreshTooltips()
    assert(s.center[1]~=.1)
    s.border={.4,.3,.2,1}
    enabled=false
    addon.RefreshTooltips()
    assert(s.center[1]==.1 and s.center[4]==.9,'rounded item tooltip colors failed to restore')
    assert(s.border[1]==.4,'external border color was overwritten')
    assert(#nativeInterference==0)
    """)
    print('PASS: bank combat reload, live bag/mail/auction enabling, deferred chat disable, item-link color restoration')


if __name__ == '__main__':
    root = Path(__file__).resolve().parents[1] / 'DakUnitFrames'
    verify_review_windows(*((root / (name + '.lua')).read_text()
                            for name in ('WindowChrome', 'BagWindow', 'Chat', 'Tooltips')))
