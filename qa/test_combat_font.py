"""Check the world font startup sequence against the packaged addon code."""

from lupa.lua51 import LuaRuntime


MOCK = r'''
local listeners, pending = {}, {}
function CreateFrame()
    local frame = { events = {} }
    function frame:RegisterEvent(event) self.events[event] = true end
    function frame:UnregisterEvent(event) self.events[event] = nil end
    function frame:SetScript(event, callback) self[event] = callback end
    listeners[#listeners + 1] = frame
    return frame
end
function fire(event, ...)
    for _, frame in ipairs(listeners) do
        if frame.events[event] then frame:OnEvent(event, ...) end
    end
end
function newFont()
    local font = { face = 'Fonts\\ARIALN.TTF', size = 64, flags = 'OUTLINE' }
    function font:GetFont() return self.face, self.size, self.flags end
    function font:SetFont(face, size, flags)
        if self == preload and rejected then return false end
        if self ~= preload and rejectNative and face == dak then error('font missing') end
        self.face, self.size, self.flags = face, size, flags
        if self == preload and probeReturnsFalse then return false end
    end
    function font:SetPoint() end
    function font:SetText(text) self.text = text end
    function font:SetAlpha(alpha) self.alpha = alpha end
    function font:Show() self.shown = true end
    function font:Hide() self.shown = false end
    return font
end
UIParent = { CreateFontString = function()
    assert(not preload, 'expected one preloader')
    preload = newFont()
    return preload
end }
C_Timer = { After = function(_, callback) pending[#pending + 1] = callback end }
function nextFrame()
    local callbacks = pending
    pending = {}
    for _, callback in ipairs(callbacks) do callback() end
end
function UnitFullName() return character, realm end
function UnitName() return character end
function GetNormalizedRealmName() return realm end
addon = { OptionEnabled = function(key) return DakUnitFramesDB.options[key] ~= false end }
stock = 'Fonts/FRIZQT__.TTF'
dak = 'Interface\\AddOns\\DakUnitFrames\\Media\\LiberationSans-Bold.ttf'
DAMAGE_TEXT_FONT = stock
function setProfiles(shared, named)
    DakUnitFramesDB = { profileStore = {
        profiles = { Shared = { options = { floatingCombatTextFont = shared } },
                    Named = { options = { floatingCombatTextFont = named } } },
        characters = { ['Dak-Irp'] = 'Named' },
    } }
end
'''

PHASES = r'''
assert(preload.face == dak and preload.text == '0123456789' and preload.alpha < .01 and preload.shown)
assert(DAMAGE_TEXT_FONT == stock, 'profile choice must run after saved variables are available')
setProfiles(nil, true)
fire('ADDON_LOADED', 'OtherAddon')
assert(DAMAGE_TEXT_FONT == stock)
fire('ADDON_LOADED', 'DakUnitFrames')
assert(DAMAGE_TEXT_FONT == dak and not DakUnitFramesDB.options)
DAMAGE_TEXT_FONT = stock
fire('VARIABLES_LOADED')
assert(DAMAGE_TEXT_FONT == dak)
character, realm = 'Dak', 'Irp'
addon.InitializeProfiles()
addon.InitializeFloatingCombatText()
CombatTextFont = newFont()
fire('ADDON_LOADED', 'Blizzard_CombatText')
assert(CombatTextFont.face == dak and CombatTextFont.size == 64 and CombatTextFont.flags == 'OUTLINE')
DAMAGE_TEXT_FONT = stock
fire('PLAYER_ENTERING_WORLD')
assert(DAMAGE_TEXT_FONT == dak)
nextFrame()
assert(not preload.shown and preload.text == '')
DakUnitFramesDB.options.floatingCombatTextFont = false
addon.RefreshFloatingCombatText()
assert(DAMAGE_TEXT_FONT == stock and CombatTextFont.face == 'Fonts\\ARIALN.TTF')
DAMAGE_TEXT_FONT = 'Interface/AddOns/Other/Combat.ttf'
DakUnitFramesDB.options.floatingCombatTextFont = true
addon.RefreshFloatingCombatText()
assert(DAMAGE_TEXT_FONT == 'Interface/AddOns/Other/Combat.ttf')
'''

MIXED_PROFILES = r'''
setProfiles(false, true)
fire('ADDON_LOADED', 'DakUnitFrames')
assert(DAMAGE_TEXT_FONT == stock)
character, realm = 'Dak', 'Irp'
fire('VARIABLES_LOADED')
assert(DAMAGE_TEXT_FONT == dak)
'''

DISABLED = r'''
setProfiles(false, false)
fire('ADDON_LOADED', 'DakUnitFrames')
fire('VARIABLES_LOADED')
assert(DAMAGE_TEXT_FONT == stock and not DakUnitFramesDB.options)
'''

EARLY_BOOT = r'''
setProfiles(false, true)
character, realm = 'Dak', 'Irp'
CombatTextFont, CombatTextFontOutline = newFont(), newFont()
CombatTextFontOutline.flags = 'THICKOUTLINE'
'''

EARLY_ENABLED = r'''
assert(DAMAGE_TEXT_FONT == dak, 'world font was not present before login events')
assert(CombatTextFont.face == dak and CombatTextFont.size == 64 and CombatTextFont.flags == 'OUTLINE')
assert(CombatTextFontOutline.face == dak and CombatTextFontOutline.flags == 'THICKOUTLINE')
assert(not DakUnitFramesDB.options, 'early font reading applied or changed the user profile')
if probeReturnsFalse then assert(preload.shown, 'the probe result contradicted the applied font') end

fire('ADDON_LOADED', 'DakUnitFrames')
addon.InitializeProfiles()
addon.InitializeFloatingCombatText()
fire('PLAYER_ENTERING_WORLD')
nextFrame()
assert(not preload.shown)

-- The native scroller can load or replace its own font independently of the world renderer.
DAMAGE_TEXT_FONT = stock
CombatTextFont = newFont()
CombatTextFont.size, CombatTextFont.flags = 52, 'SLUG'
fire('ADDON_LOADED', 'Blizzard_CombatText')
assert(DAMAGE_TEXT_FONT == dak and CombatTextFont.face == dak)
assert(CombatTextFont.size == 52 and CombatTextFont.flags == 'SLUG')

-- Entering another map revalidates the native font without compounding its size.
CombatTextFont.face = 'Fonts\\ARIALN.TTF'
fire('PLAYER_ENTERING_WORLD')
assert(CombatTextFont.face == dak and CombatTextFont.size == 52)
DakUnitFramesDB.options.floatingCombatTextFont = false
addon.RefreshFloatingCombatText()
assert(DAMAGE_TEXT_FONT == stock and CombatTextFont.face == 'Fonts\\ARIALN.TTF')
assert(CombatTextFontOutline.face == 'Fonts\\ARIALN.TTF' and CombatTextFontOutline.flags == 'THICKOUTLINE')
'''

EARLY_DISABLED = r'''
assert(DAMAGE_TEXT_FONT == stock)
assert(CombatTextFont.face == 'Fonts\\ARIALN.TTF' and CombatTextFontOutline.face == 'Fonts\\ARIALN.TTF')
fire('ADDON_LOADED', 'DakUnitFrames')
fire('VARIABLES_LOADED')
assert(DAMAGE_TEXT_FONT == stock and not DakUnitFramesDB.options)
'''

EARLY_PROFILE_UNRESOLVED = r'''
assert(DAMAGE_TEXT_FONT == stock and not DakUnitFramesDB.options)
fire('ADDON_LOADED', 'DakUnitFrames')
assert(DAMAGE_TEXT_FONT == stock)
character, realm = 'Dak', 'Irp'
fire('VARIABLES_LOADED')
assert(DAMAGE_TEXT_FONT == dak)
'''

LATE_NATIVE_FONT = r'''
assert(DAMAGE_TEXT_FONT == stock and not preload.shown, 'unchecked asset was published to the world renderer')
fire('ADDON_LOADED', 'DakUnitFrames')
assert(DAMAGE_TEXT_FONT == stock)
CombatTextFont = newFont()
fire('ADDON_LOADED', 'Blizzard_CombatText')
assert(DAMAGE_TEXT_FONT == dak and CombatTextFont.face == dak, 'the real font did not recover from a rejected probe')
'''


def verify_combat_font(sources, early_saved_values=False, install_choices=False):
    if early_saved_values:
        enabled_profile = 'DakUnitFramesDB={installerSeen=true}' if install_choices else ''
        cases = (
            (EARLY_BOOT, EARLY_ENABLED),
            (EARLY_BOOT + '\nrejected = true', EARLY_ENABLED),
            (EARLY_BOOT + '\nprobeReturnsFalse = true', EARLY_ENABLED),
            (EARLY_BOOT + '\nsetProfiles(true, false)', EARLY_DISABLED),
            (EARLY_BOOT + '\nrejected, rejectNative = true, true', EARLY_DISABLED),
            ('setProfiles(false, true)', EARLY_PROFILE_UNRESOLVED),
            (enabled_profile+'\nrejected = true', LATE_NATIVE_FONT),
            (enabled_profile, "assert(DAMAGE_TEXT_FONT == dak, 'full install missed the early default')"),
            (EARLY_BOOT + "\nDAMAGE_TEXT_FONT = 'Interface/AddOns/Other/Combat.ttf'", r'''
assert(DAMAGE_TEXT_FONT == 'Interface/AddOns/Other/Combat.ttf')
assert(CombatTextFont.face == 'Fonts\\ARIALN.TTF')
'''),
        )
    else:
        cases = (
            ('', PHASES),
            ('', MIXED_PROFILES),
            ('', DISABLED),
            ('rejected = true', "fire('ADDON_LOADED', 'DakUnitFrames'); assert(DAMAGE_TEXT_FONT == stock and not preload.shown)"),
        )
    if install_choices:
        cases += tuple((state, """
fire('ADDON_LOADED','DakUnitFrames')
fire('VARIABLES_LOADED')
assert(DAMAGE_TEXT_FONT==stock,'combat text changed before an installation choice')
""") for state in ('', 'DakUnitFramesDB={}', 'DakUnitFramesDB={installerPending=true,installerSeen=true}'))
    for setup, body in cases:
        lua = LuaRuntime()
        lua.execute(MOCK)
        lua.execute(setup)
        for source in sources:
            lua.execute(source, "DakUnitFrames", lua.globals().addon)
        lua.execute(body)
    if early_saved_values:
        print("PASS: combat fonts before login, native font recovery, unresolved profile choice, and font restoration")
    else:
        print("PASS: world combat font preloader, startup profile consensus, opt-out, and native font restoration")
