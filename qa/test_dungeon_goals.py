"""Exercise dungeon entry, manual route selection, editing and profile geometry."""
from pathlib import Path

from lupa.lua51 import LuaRuntime


def verify_dungeon_goals(files,extended=True):
    source = files["DungeonGoals.lua"]
    lua = LuaRuntime()
    lua.globals().extended=extended
    lua.execute(r"""
        function UnitClass() return 'Priest','PRIEST' end
        addon={}
        DakUnitFramesDB={}
        enabled,combat=false,false
        zone,kind='Ironforge','none'
        secret={}
        function issecretvalue(v) return v==secret end
        function GetInstanceInfo() return zone,kind end
        function InCombatLockdown() return combat end
        local methods={}
        local function noop() end
        for name in ('SetFrameStrata SetClampedToScreen SetBackdrop SetBackdropColor SetBackdropBorderColor SetJustifyH SetJustifyV SetWordWrap SetNonSpaceWrap SetMaxLetters SetAutoFocus ClearFocus SetFocus EnableMouse SetMovable RegisterForDrag ClearAllPoints Raise'):gmatch('%S+') do methods[name]=noop end
        function methods:SetPoint(...) self.point={...} end
        function methods:SetSize(w,h) self.w=w;self.h=h end
        function methods:GetWidth() return self.w end
        function methods:SetScript(k,v) self.scripts[k]=v end
        function methods:Show() self.shown=true end
        function methods:Hide() self.shown=false end
        function methods:SetShown(v) self.shown=v end
        function methods:IsShown() return self.shown end
        function methods:SetText(v) self.value=v end
        function methods:GetText() return self.value end
        function methods:GetFontString() return self end
        function methods:SetChecked(v) self.checked=v end
        function methods:SetEnabled(v) self.enabled=v end
        function methods:RegisterEvent(k) self.events[k]=true end
        function methods:UnregisterAllEvents() self.events={} end
        function methods:click() assert(self.shown and self.enabled~=false); self.scripts.OnClick(self) end
        function CreateFrame(_,name)
            local f=setmetatable({scripts={},events={},shown=true},{__index=methods})
            if name then _G[name]=f end
            return f
        end
        UIParent=CreateFrame()
        UIParent:SetSize(1920,1080)
        addon.OptionValue=function(k) assert(k=='dungeonGoals');return enabled end
        addon.SetUIFont=noop
        addon.NewUIFontString=function() return CreateFrame() end
        addon.BindLayoutLayer=noop
        addon.ClearLayoutSelection=noop
        addon.AttachLayoutHandles=function(s) spec=s;return CreateFrame() end
    """)
    lua.execute("loadstring(... )('DakUnitFrames',addon)", source)
    lua.execute(r"""
        addon.InitializeDungeonGoals()
        assert(not DakUIDungeonGoals and not DakDungeonGoalsDB)
        addon.OpenDungeonGoals()
        local e=DakUIDungeonGoalEditor
        local function open(name)
            e.name:SetText(name)
            e.name.scripts.OnEnterPressed(e.name)
        end
        local function add(text)
            e.text:SetText(text)
            e.save:click()
        end
        open(' BRD ')
        e.starter:click()
        assert(#DakDungeonGoalsDB.lists['Blackrock Depths']==2 and not e.starter.shown)
        open('Strat Live')
        add('  |cffaabbcc|Hitem:123|h[Upgrade]|h|r  ')
        assert(e.rows[1].caption.value:find('%[Upgrade%]') and not e.rows[1].caption.value:find('item:'))
        e.category:click()
        e.category:click()
        add('Set quest')
        assert(e.rows[2].caption.value:find('Virtuous'))
        open('Strat UD')
        add('Timed run')
        enabled=true
        addon.RefreshDungeonGoals()
        local p=DakUIDungeonGoals
        assert(not p.shown and p.events.PLAYER_ENTERING_WORLD)
        local function enter(name,t)
            zone,kind=name,t or 'party'
            p.scripts.OnEvent(p,'PLAYER_ENTERING_WORLD')
        end
        enter('Stratholme')
        assert(p.shown and p.route.shown and p.rows[1].goal.text=='Timed run')
        p.route:click()
        assert(p.rows[1].goal.text=='[Upgrade]' and p.rows[2].goal.text=='Set quest')
        p.rows[1]:click()
        assert(p.rows[1].goal.text=='Set quest' and not p.rows[2].shown)
        p.edit:click()
        assert(e.rows[1].checked)
        e.rows[1].edit:click()
        add('Better upgrade')
        assert(e.rows[1].checked)
        e.reset:click()
        assert(e.rows[1].checked)
        e.reset:click()
        assert(not e.rows[1].checked and p.rows[1].goal.text=='Better upgrade')
        for i=1,4 do add('Goal '..i) end
        assert(e.page==2 and p.next.shown)
        p.next:click()
        assert(p.rows[1].goal.text=='Goal 3')
        e.rows[2].delete:click()
        assert(p.rows[2].shown)
        e.rows[2].delete:click()
        assert(not p.rows[2].shown)
        enter('Stratholme','pvp')
        assert(not p.shown)
        enter('Stratholme')
        assert(p.shown and p.current=='Stratholme (Live)')
        enter('Blackrock Depths')
        assert(p.shown and not p.route.shown and not p.next.shown)
        enter(secret)
        assert(not p.shown)
        enter('Blackrock Depths',secret)
        assert(not p.shown)
        open('La nouvelle instance')
        add('Custom goal')
        enter('La nouvelle instance')
        assert(p.shown and p.rows[1].goal.text=='Custom goal')
        enter('Unknown')
        assert(not p.shown)
        addon.ShowDungeonGoalsLayout()
        assert(p.shown)
        spec.setPosition(101,202)
        assert(DakUnitFramesDB.dungeonGoalsLayout.x==101)
        combat=true
        spec.setPosition(0,0)
        assert(DakUnitFramesDB.dungeonGoalsLayout.x==101)
        combat=false
        addon.ResetDungeonGoalsLayout()
        assert(not DakUnitFramesDB.dungeonGoalsLayout)
        addon.HideDungeonGoalsLayout()
        assert(not p.shown)
        enter('Stratholme')
        enabled=false
        addon.RefreshDungeonGoals()
        assert(not p.shown and not next(p.events))
        assert(DakDungeonGoalsDB.lists['Stratholme (Undead)'][1].text=='Timed run')
        if extended then
            function UnitClass() return 'Warrior','WARRIOR' end
            DakDungeonGoalsDB={last=true,lists={broken=3,[1]=true,Test={42,{kind=3,text='My helm'},{kind=99,text='New boots'}}}}
            open('Test')
            assert(e.rows[1].caption.value:find('Class set') and e.rows[2].caption.value:find('Upgrade'))
            assert(not DakDungeonGoalsDB.lists.broken and not DakDungeonGoalsDB.lists[1])
        end
    """)
    print("PASS: character dungeon goals, shared routes, manual checks, paging and layout")


if __name__ == "__main__":
    verify_dungeon_goals({"DungeonGoals.lua": Path("DakUnitFrames/DungeonGoals.lua").read_text()})
