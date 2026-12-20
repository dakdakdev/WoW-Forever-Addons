"""Read-only independent offline QA. Run from the workspace root."""
from pathlib import Path, PurePosixPath
from zipfile import ZipFile
import re
import sys
from lupa.lua51 import LuaRuntime
from test_optional_layers import verify_optional_layers
from test_context_views import verify_context_views
from test_layers_visual import verify_layers_visual
from test_layers_cast import verify_layers_cast
from test_dungeon_goals import verify_dungeon_goals
from test_dungeon_receipts import verify_dungeon_receipts
from test_priest_cues import verify_priest_cues
from test_review_windows import verify_review_windows
from test_review_layout import verify_review_layout
from test_review_combat import verify_review_combat
from test_action_bar_controls import verify_action_bar_controls
from test_action_bar_taint import verify_action_bar_taint
from test_action_snap import verify_action_snap
from test_auction_drag import verify_auction_drag
from test_aura_cooldown import verify_aura_cooldown, verify_group_auras, verify_group_controls
from test_bag_bar_skin import verify_bag_bar_skin
from test_bank_mail_drag import verify_bank_mail_drag
from test_character_scrollbox import verify_character_scrollbox
from test_chat_sidebar import verify_chat_sidebar
from test_combat_font import verify_combat_font
from test_damage_meter import verify_damage_meter
from test_damage_meter_taint import verify_damage_meter_taint
from test_gold_tracker import verify_gold_tracker, verify_partial_inventory
from test_gph import verify_gph, verify_gph_restrictions
from test_auction_fees import verify_auction_fees
from test_dec15_priest import verify_dec15_priest
from test_group_chrome import verify_group_chrome
from test_group_aura_transitions import verify_group_aura_transitions
from test_group_leader import verify_group_leader
from test_arathi_basin import verify_arathi_basin
from test_minimap_biomes import verify_minimap_biomes
from test_group_layout_profiles import verify_group_layout_profiles
from test_group_range import verify_group_range
from test_group_roles import verify_group_roles
from test_group_status import verify_group_status
from test_group_target_glow import verify_group_target_glow
from test_collections_skin import verify_collections_skin
from test_hotbar_layout_integration import verify_hotbar_layout_integration
from test_installer import verify_installer_layouts, verify_installer_runtime, verify_installer_window
from test_install_boot import verify_install_boot
from test_install_choices import verify_install_choices
from test_installer_action import verify_installer_action_bars
from test_loot_lifecycle import verify_loot_lifecycle
from test_mail_reader import verify_mail_reader
from test_public_install import verify_public_install
from test_optional_market import verify_optional_market
from test_optional_map import verify_optional_map
from test_profile_resilience import verify_profile_resilience
from test_live_recipes import verify_live_recipes
from test_micro_menu_trim import verify_micro_menu_trim
from test_minimap_header import verify_minimap_footer, verify_minimap_header, verify_minimap_projection
from test_mooncloth_reminder import verify_mooncloth_footer, verify_mooncloth_reminder
from test_nameplate_health_flow import verify_nameplate_health_flow
from test_nameplate_threat import verify_nameplate_threat
from test_nameplate_native_boundaries import verify_native_boundaries
from test_objective_tracker_safety import verify_objective_tracker_safety
from test_objective_bag_compaction import verify_objective_bag_compaction
from test_options_button_fit import verify_options_button_fit
from test_player_surnames import verify_player_surnames
from test_priority_auras import verify_priority_auras
from test_quest_timer_skin import verify_quest_timer_skin
from test_social_windows import verify_social_windows
from test_spellbook_skin import verify_spellbook_skin
from test_talents_skin import verify_talents_skin
from test_taxi_timer import verify_taxi_timer
from test_target_range import verify_target_range
from test_tooltip_fonts import verify_tooltip_fonts
from test_tooltip_native_mouseover import verify_tooltip_native_mouseover
from test_trainer_skin import verify_trainer_skin
from test_unit_tooltip_padding import verify_unit_tooltip_padding
from test_utility_windows import verify_utility_windows
from test_world_map_quest_text import verify_world_map_quest_text
from test_group_cleanse import verify_group_cleanse
from test_target_priority import verify_target_priority
from test_bg_tracker import verify_bg_tracker
from test_quest_turnin import verify_quest_turnin
from test_disenchant import verify_disenchant
from test_item_advice import verify_item_advice
from test_recipe_costs import verify_recipe_costs
from test_friendly_players import verify_friendly_players
from test_ptr_profiles import verify_ptr_profiles
from test_ptr_bank import verify_ptr_bank
from test_ptr_lookup import verify_ptr_lookup

lua = LuaRuntime(unpack_returned_tuples=True)
compile_lua = lua.eval("function(source) return loadstring(source) end")

def verify_toc(toc_path, files):
    toc = files[toc_path].decode("utf-8-sig")
    assert re.search(r"(?m)^## Interface: .*\b16001\b", toc), toc_path
    for line in toc.splitlines():
        entry = line.strip().replace("\\", "/")
        if entry and not entry.startswith("#"):
            path = str(PurePosixPath(toc_path).parent / entry)
            assert path in files, path

def verify_files(files):
    tocs = [path for path in files if path.lower().endswith(".toc")]
    assert tocs, "No TOCs"
    for path in tocs:
        verify_toc(path, files)
    for path, content in files.items():
        if path.lower().endswith(".lua"):
            result = compile_lua(content.decode("utf-8-sig"))
            assert not isinstance(result, tuple), (path, result)
    print(f"PASS: {len(tocs)} Forever TOCs; all loaded paths present; all Lua compiles under Lua 5.1")
    dak_toc = files.get("DakUnitFrames/DakUnitFrames.toc", b"")
    version = re.search(rb"(?m)^## Version:\s*(\d+)\.(\d+)\.(\d+)", dak_toc)
    assert version, "Missing Dak release version would skip version-specific tests"
    release_version = tuple(map(int, version.groups()))
    if release_version >= (1, 0, 37):
        entries = [line.strip() for line in dak_toc.decode("utf-8-sig").splitlines()
                   if line.strip().lower().endswith(".lua")]
        sources = {path.removeprefix("DakUnitFrames/"): data.decode("utf-8-sig")
                   for path, data in files.items() if path.startswith("DakUnitFrames/") and path.endswith(".lua")}
        assert sorted(entries) == sorted(sources), "Each shipped Lua module must load exactly once"
        def modules(*names):
            return [sources[name+".lua"] for name in names]
        if release_version >= (1, 0, 56):
            verify_public_install(sources, entries)
            verify_optional_market(sources)
            verify_optional_map(sources)
            verify_profile_resilience(sources)
            verify_live_recipes(sources)
        if release_version >= (1, 0, 55):
            verify_mail_reader(*modules("WindowChrome", "NativeLayout"))
        if release_version >= (1, 0, 54):
            verify_nameplate_threat(sources["Nameplates.lua"])
        if release_version >= (1, 0, 52):
            verify_install_boot(sources)
            verify_install_choices(sources)
        if release_version >= (1, 0, 51):
            assert entries.index("RecipeData.lua") < entries.index("RecipeCosts.lua") < entries.index("ItemAdvice.lua")
            verify_recipe_costs(sources,public=release_version >= (1, 0, 56))
        if release_version >= (1, 0, 50):
            fee_modules=["Options","Disenchant","ItemAdvice","GoldTracker"]
            if release_version >= (1, 0, 56): fee_modules.insert(2,"RecipeData")
            verify_auction_fees(*modules(*fee_modules))
        if release_version >= (1, 0, 48):
            assert b"## Interface: 16001, 16002" in dak_toc
            verify_friendly_players(sources, release_version >= (1, 0, 49))
            verify_ptr_profiles(*modules("Profiles"))
            verify_ptr_bank(*modules("BagWindow"))
            verify_ptr_lookup(*modules("LFGMemberLookup"))
        if release_version >= (1, 0, 47):
            assert entries.index("Biomes.lua") < entries.index("Minimap.lua")
            assert b"Lahume-wow" in files["DakUnitFrames/Media/Biomes-LICENSE.txt"]
            verify_minimap_biomes(sources, row_details=release_version >= (1, 0, 53))
        if release_version >= (1, 0, 46):
            verify_arathi_basin(sources)
        if release_version >= (1, 0, 45):
            verify_dec15_priest(sources)
            verify_gph_restrictions(*modules("Options","Disenchant","ItemAdvice","GoldTracker"))
        if release_version >= (1, 0, 44):
            verify_gph(*modules("Options","Disenchant","ItemAdvice","GoldTracker"))
        if release_version >= (1, 0, 43):
            assert entries.index("Disenchant.lua") < entries.index("ItemAdvice.lua") < entries.index("Core.lua")
            assert entries.index("GoldTracker.lua") < entries.index("Core.lua")
            for name in ("ItemAdvice", "QuestTurnIn"):
                assert entries.index(name+".lua") < entries.index("Core.lua")
                assert "addon.Initialize"+name in sources["Core.lua"]
            verify_quest_turnin(*modules("QuestTurnIn"))
            verify_disenchant(*modules("Disenchant"),extended=release_version >= (1,0,56))
            verify_item_advice(*modules("Options","GoldTracker","Disenchant","ItemAdvice"))
            verify_target_priority(*modules("PriorityAuras","Core","Options"))
            verify_group_cleanse(*modules("GroupRaid","AuraCooldown","BarChrome","IncomingResurrection"))
            verify_bg_tracker(*modules("ContextViews","Objectives"))
        if release_version >= (1, 0, 38):
            assert b"## SavedVariablesPerCharacter: DakDungeonGoalsDB" in dak_toc
            verify_optional_layers(sources)
            verify_layers_visual(*modules("Chat","Typography","Objectives"))
            verify_layers_cast(*modules("Nameplates","CastBar"))
            verify_priest_cues(*modules("GroupRaid","BarChrome","PriestCues"))
            print("PASS: optional Priest indicators, eligibility, recycling and restricted target identity")
            verify_dungeon_goals(sources,extended=release_version >= (1,0,56))
            verify_dungeon_receipts(*modules("DungeonReceipts","GoldTracker"))
            verify_context_views(*modules("ContextViews","GoldTracker","Objectives"))
        verify_review_windows(*modules("WindowChrome", "BagWindow", "Chat", "Tooltips"))
        verify_review_layout(*modules("Options", "Profiles", "Core"))
        verify_review_combat(*modules("Nameplates", "GroupRaid", "BarChrome", "Options"))
    checked_drawer_and_timers = release_version >= (0, 8, 10)
    check_layout_and_aura_updates = release_version >= (0, 8, 11)
    check_primary_bar_and_tooltips = release_version >= (0, 8, 12)
    check_updated_installer = release_version >= (1, 0, 1)
    check_hotbar_controls = release_version >= (1, 0, 2)
    check_native_mailbox = release_version >= (1, 0, 3)
    check_minimap_header = release_version >= (1, 0, 4)
    check_square_minimap = release_version >= (1, 0, 5)
    check_flight_footer = release_version >= (1, 0, 6)
    check_flight_countdown = release_version >= (1, 0, 7)
    check_updated_window_styles = release_version >= (1, 0, 8)
    check_additional_windows = release_version >= (1, 0, 9)
    check_chat_and_quest_timers = release_version >= (1, 0, 10)
    check_combat_display_fixes = release_version >= (1, 0, 11)
    check_group_chrome = release_version >= (1, 0, 12)
    check_nameplate_cast_font = release_version >= (1, 0, 13)
    check_deferred_tooltip_sizing = release_version >= (1, 0, 14)
    check_vendor_session_net = release_version >= (1, 0, 15)
    check_unit_tooltip_bounds = release_version >= (1, 0, 16)
    check_mooncloth_reminder = release_version >= (1, 0, 17)
    check_minimap_mail_corner = release_version >= (1, 0, 18)
    check_minimap_queue_corner = release_version >= (1, 0, 24)
    check_compact_hud = release_version >= (1, 0, 25)
    check_combat_tooltip_compaction = release_version >= (1, 0, 26)
    native_action_bars = release_version >= (1, 0, 27)
    check_saved_gold_details = release_version >= (1, 0, 27)
    check_combat_tooltip_transition = release_version >= (1, 0, 28)
    check_group_layout_profiles = release_version >= (1, 0, 28)
    check_target_range = release_version >= (1, 0, 29)
    check_priority_and_group_auras = release_version >= (1, 0, 31)
    check_group_target_glow = release_version >= (1, 0, 32)
    check_stalled_combat_tooltip = release_version >= (1, 0, 32)
    native_mouseover_tooltip = release_version >= (1, 0, 33)
    check_live_objective_fonts = release_version >= (1, 0, 33)
    early_combat_font = release_version >= (1, 0, 33)
    check_nameplate_health_flow = release_version >= (1, 0, 34)
    check_player_surnames = release_version >= (1, 0, 35)
    check_remote_group_auras = release_version >= (1, 0, 36)
    check_damage_meter_bars = release_version >= (1, 0, 19)
    check_damage_meter_taint = release_version >= (1, 0, 20)
    check_action_bar_isolation = release_version >= (1, 0, 20)
    check_group_range = release_version >= (1, 0, 21)
    check_raid_aura_roles = release_version >= (1, 0, 22)
    check_group_status = release_version >= (1, 0, 23)
    nameplates = files.get("DakUnitFrames/Nameplates.lua")
    priority_source = (files["DakUnitFrames/PriorityAuras.lua"].decode("utf-8-sig")
                       if check_priority_and_group_auras else None)
    if checked_drawer_and_timers:
        assert nameplates is not None, "release is missing Nameplates.lua"
    if nameplates is not None:
        cast_typography = files["DakUnitFrames/Typography.lua"].decode("utf-8-sig") if check_nameplate_cast_font else None
        verify_native_boundaries(nameplates.decode("utf-8-sig"), checked_drawer_and_timers, check_layout_and_aura_updates,
                                 verify_interrupt_attribution=check_combat_display_fixes,
                                 cast_typography_source=cast_typography, priority_aura_source=priority_source)
        if check_nameplate_health_flow:
            verify_nameplate_health_flow(nameplates.decode("utf-8-sig"))
        if check_player_surnames:
            verify_player_surnames(files["DakUnitFrames/UnitNames.lua"].decode("utf-8-sig"),
                                   nameplates.decode("utf-8-sig"))
    if check_priority_and_group_auras:
        verify_priority_auras(priority_source, *(files[f"DakUnitFrames/{name}.lua"].decode("utf-8-sig")
                                                for name in ("Nameplates", "Core", "Options")))
    aura_cooldown = files.get("DakUnitFrames/AuraCooldown.lua")
    group_frames = files.get("DakUnitFrames/GroupRaid.lua")
    bar_chrome = files.get("DakUnitFrames/BarChrome.lua")
    group_source = group_frames.decode("utf-8-sig") if group_frames else None
    bar_chrome_source = bar_chrome.decode("utf-8-sig") if bar_chrome else None
    if aura_cooldown is not None:
        cooldown_source = aura_cooldown.decode("utf-8-sig")
        verify_aura_cooldown(cooldown_source)
        if group_source is not None:
            verify_group_auras(group_source, cooldown_source, check_layout_and_aura_updates, bar_chrome_source,
                               priority_clip=check_raid_aura_roles)
            if check_priority_and_group_auras:
                verify_group_aura_transitions(group_source, cooldown_source, bar_chrome_source,
                                              verify_remote_aura_updates=check_remote_group_auras)
    if checked_drawer_and_timers:
        assert group_source is not None, "release is missing GroupRaid.lua"
        verify_group_controls(group_source, bar_chrome_source)
    if check_group_chrome:
        assert bar_chrome_source is not None, "release is missing BarChrome.lua"
        verify_group_chrome(group_source, bar_chrome_source, files["DakUnitFrames/LayoutTools.lua"].decode("utf-8-sig"))
    if check_group_layout_profiles:
        verify_group_layout_profiles(group_source, bar_chrome_source,
                                     *(files[f"DakUnitFrames/{name}.lua"].decode("utf-8-sig")
                                       for name in ("LayoutTools", "Profiles", "Options")))
    if check_target_range:
        verify_target_range(*(files[f"DakUnitFrames/{name}.lua"].decode("utf-8-sig")
                              for name in ("TargetRange", "Core", "Options")),
                            opacity_factor=0.7 if release_version >= (1, 0, 30) else 0.9,
                            check_lockdown=release_version >= (1, 0, 43))
    if check_group_range:
        verify_group_range(group_source, bar_chrome_source)
    if check_group_target_glow:
        verify_group_target_glow(group_source, bar_chrome_source)
    if check_raid_aura_roles:
        verify_group_roles(group_source, bar_chrome_source, files["DakUnitFrames/Options.lua"].decode("utf-8-sig"))
    if check_group_status:
        verify_group_status(group_source, bar_chrome_source,
                            files["DakUnitFrames/IncomingResurrection.lua"].decode("utf-8-sig"))
        verify_group_leader(group_source, bar_chrome_source,
                            files["DakUnitFrames/LeaderIndicator.lua"].decode("utf-8-sig"))
    loot_windows = files.get("DakUnitFrames/LootWindows.lua")
    if check_layout_and_aura_updates:
        assert loot_windows is not None and b"GroupLootContainer_Update" in loot_windows, "release is missing the loot roll integration"
    if loot_windows is not None and b"GroupLootContainer_Update" in loot_windows:
        verify_loot_lifecycle(loot_windows.decode("utf-8-sig"), check_layout_and_aura_updates)
    if check_layout_and_aura_updates and not native_action_bars:
        verify_action_snap(files["DakUnitFrames/NativeLayout.lua"].decode("utf-8-sig"),
                           primary=check_primary_bar_and_tooltips)
    if check_primary_bar_and_tooltips:
        verify_tooltips = verify_tooltip_native_mouseover if native_mouseover_tooltip else verify_tooltip_fonts
        verify_tooltips(files["DakUnitFrames/Typography.lua"].decode("utf-8-sig"),
                        files["DakUnitFrames/Tooltips.lua"].decode("utf-8-sig"))
    if check_minimap_header:
        verify_minimap_header(files["DakUnitFrames/Minimap.lua"].decode("utf-8-sig"),
                              files["DakUnitFrames/Typography.lua"].decode("utf-8-sig"),
                              status_in_header=check_updated_window_styles,
                              zone_status_removed=check_minimap_mail_corner)
    if check_square_minimap:
        verify_minimap_projection(files["DakUnitFrames/Minimap.lua"].decode("utf-8-sig"),
                                  files["DakUnitFrames/Typography.lua"].decode("utf-8-sig"),
                                  files["DakUnitFrames/InstallerLayouts.lua"].decode("utf-8-sig"),
                                  mail_in_corner=check_minimap_mail_corner, queue_in_corner=check_minimap_queue_corner)
    if check_flight_footer:
        taxi_timer = files["DakUnitFrames/TaxiTimer.lua"].decode("utf-8-sig")
        verify_taxi_timer(taxi_timer, remaining=check_flight_countdown)
        verify_minimap_footer(files["DakUnitFrames/Minimap.lua"].decode("utf-8-sig"),
                              files["DakUnitFrames/Typography.lua"].decode("utf-8-sig"), taxi_timer,
                              remaining=check_flight_countdown, status_in_header=check_updated_window_styles,
                              zone_status_removed=check_minimap_mail_corner)
        if check_flight_countdown:
            taxi_data = lua.table()
            lua.execute(files["DakUnitFrames/TaxiRouteTimes.lua"].decode("utf-8-sig"), "DakUnitFrames", taxi_data)
            assert sum(1 for routes in taxi_data.ForeverTaxiRouteTimes.values()
                       for legs in routes.values() for _ in legs) == 71
            assert sum(1 for routes in taxi_data.ClassicTaxiRouteTimes.values()
                       for legs in routes.values() for _ in legs) == 856
        verify_micro_menu_trim(files["DakUnitFrames/ButtonBar.lua"].decode("utf-8-sig"))
    if check_mooncloth_reminder:
        reminder = files["DakUnitFrames/MoonclothReminder.lua"].decode("utf-8-sig")
        verify_mooncloth_reminder(reminder)
        verify_mooncloth_footer(files["DakUnitFrames/Minimap.lua"].decode("utf-8-sig"),
                                files["DakUnitFrames/Typography.lua"].decode("utf-8-sig"), reminder, recover_clock=release_version >= (1, 0, 37))
    if check_updated_window_styles:
        verify_talents_skin(*(files[f"DakUnitFrames/{name}.lua"].decode("utf-8-sig")
                              for name in ("Typography", "WindowChrome", "Talents")))
        verify_world_map_quest_text(*(files[f"DakUnitFrames/{name}.lua"].decode("utf-8-sig")
                                     for name in ("Typography", "WorldMap")))
        verify_bag_bar_skin(*(files[f"DakUnitFrames/{name}.lua"].decode("utf-8-sig")
                             for name in ("BagBar", "ButtonBar")))
    if check_additional_windows:
        typography = files["DakUnitFrames/Typography.lua"].decode("utf-8-sig")
        chrome = files["DakUnitFrames/WindowChrome.lua"].decode("utf-8-sig")
        for name, verify in (("Trainer", verify_trainer_skin), ("Collections", verify_collections_skin),
                             ("UtilityWindows", verify_utility_windows), ("Talents", verify_spellbook_skin)):
            verify(typography, chrome, files[f"DakUnitFrames/{name}.lua"].decode("utf-8-sig"))
        verify_social_windows(files["DakUnitFrames/SocialWindows.lua"].decode("utf-8-sig"), chrome, typography)
        verify_options_button_fit(files["DakUnitFrames/Options.lua"].decode("utf-8-sig"))
    if check_chat_and_quest_timers:
        verify_chat_sidebar(files["DakUnitFrames/Chat.lua"].decode("utf-8-sig"), quiet_chat=check_compact_hud)
        verify_character_scrollbox(files["DakUnitFrames/CharacterWindows.lua"].decode("utf-8-sig"))
        verify_quest_timer_skin(typography, chrome, files["DakUnitFrames/QuestTimers.lua"].decode("utf-8-sig"))
    if check_combat_display_fixes:
        if not native_mouseover_tooltip:
            verify_unit_tooltip_padding(files["DakUnitFrames/Tooltips.lua"].decode("utf-8-sig"),
                                        verify_deferred=check_deferred_tooltip_sizing,
                                        verify_minimum_width=check_deferred_tooltip_sizing,
                                        verify_unit_bounds=check_unit_tooltip_bounds,
                                        verify_combat_compaction=check_combat_tooltip_compaction,
                                        verify_combat_transition=check_combat_tooltip_transition,
                                        verify_stalled_combat_recovery=check_stalled_combat_tooltip)
        objectives = files["DakUnitFrames/Objectives.lua"].decode("utf-8-sig")
        verify_objective_tracker_safety(typography, objectives, verify_live_fonts=check_live_objective_fonts)
        if check_compact_hud:
            verify_objective_bag_compaction(typography, objectives)
    if release_version >= (1, 0, 37):
        verify_partial_inventory(files["DakUnitFrames/GoldTracker.lua"].decode("utf-8-sig"))
    if check_vendor_session_net:
        verify_gold_tracker(files["DakUnitFrames/GoldTracker.lua"].decode("utf-8-sig"),
                            compact_view=check_compact_hud, stored_details=check_saved_gold_details,
                            resale=modules("Disenchant","ItemAdvice") if release_version >= (1, 0, 44) else ())
    if check_damage_meter_taint:
        verify_damage_meter_taint(*(files[f"DakUnitFrames/{name}.lua"].decode("utf-8-sig")
                                    for name in ("DamageMeter", "Options", "NativeLayout")),
                                  compact_idle=check_compact_hud, isolated_chrome=native_action_bars)
    elif check_damage_meter_bars:
        verify_damage_meter(files["DakUnitFrames/DamageMeter.lua"].decode("utf-8-sig"),
                            files["DakUnitFrames/Options.lua"].decode("utf-8-sig"))
    if release_version >= (1, 0, 0):
        installer_sources = {
            name: files[f"DakUnitFrames/{name}.lua"].decode("utf-8-sig")
            for name in (
                "InstallerLayouts", "Installer", "InstallerWindow", "Profiles", "Options",
                "FloatingCombatText", "Core", "ButtonBar",
            )
        }
        verify_installer_layouts(installer_sources["InstallerLayouts"], dak_raid_above_chat=check_updated_installer,
                                 native_meter=check_damage_meter_taint, native_action_bars=native_action_bars)
        verify_installer_runtime(installer_sources, dak_raid_above_chat=check_updated_installer,
                                 native_mailbox=check_native_mailbox, square_minimap=check_square_minimap,
                                 group_roles=check_raid_aura_roles, native_action_bars=native_action_bars)
        verify_installer_window(installer_sources, target_of_target_health=check_updated_installer,
                                native_action_bars=native_action_bars)
        if native_action_bars:
            verify_action_bar_taint(installer_sources["ButtonBar"],
                                    files["DakUnitFrames/NativeLayout.lua"].decode("utf-8-sig"),
                                    installer_sources["Profiles"])
        else:
            verify_installer_action_bars(installer_sources["ButtonBar"], custom_layouts=check_hotbar_controls,
                                         secure_layout=check_combat_display_fixes, isolated_layout=check_action_bar_isolation)
        crafting = files["DakUnitFrames/Crafting.lua"].decode("utf-8-sig") if check_updated_installer else None
        verify_auction_drag(files["DakUnitFrames/WindowChrome.lua"].decode("utf-8-sig"),
                            files["DakUnitFrames/NativeLayout.lua"].decode("utf-8-sig"), crafting)
        if check_hotbar_controls:
            verify_action_bar_controls(files["DakUnitFrames/LayoutInspector.lua"].decode("utf-8-sig"),
                                       secure_layout=check_combat_display_fixes, native_action_bars=native_action_bars)
            if not native_action_bars:
                verify_hotbar_layout_integration(installer_sources["ButtonBar"],
                                                 files["DakUnitFrames/NativeLayout.lua"].decode("utf-8-sig"),
                                                 installer_sources["Profiles"], secure_layout=check_combat_display_fixes,
                                                 isolated_layout=check_action_bar_isolation)
        if check_native_mailbox:
            verify_bank_mail_drag(*(files[f"DakUnitFrames/{name}.lua"].decode("utf-8-sig")
                                    for name in ("WindowChrome", "NativeLayout", "BagWindow")))
    combat_font = files.get("DakUnitFrames/FloatingCombatText.lua")
    if early_combat_font:
        assert re.search(rb"(?m)^## LoadSavedVariablesFirst: 1\r?$", dak_toc), "combat font must read saved options before login"
        assert dak_toc.index(b"\nProfiles.lua") < dak_toc.index(b"\nFloatingCombatText.lua"), "combat font must load after profile resolver"
        sources = [files[f"DakUnitFrames/{name}.lua"].decode("utf-8-sig")
                   for name in ("Typography", "Profiles", "FloatingCombatText")]
        verify_combat_font(sources, early_saved_values=True, install_choices=release_version >= (1, 0, 52))
    elif combat_font is not None and b"warmDigits" in combat_font:
        sources = [files[f"DakUnitFrames/{name}.lua"].decode("utf-8-sig")
                   for name in ("Typography", "FloatingCombatText", "Profiles")]
        verify_combat_font(sources)

def verify_zip(path):
    with ZipFile(path) as archive:
        assert archive.testzip() is None
        members = [i.filename for i in archive.infolist() if not i.is_dir()]
        assert len(members) == len(set(name.lower() for name in members))
        for member in members:
            posix = PurePosixPath(member)
            assert not posix.is_absolute() and ".." not in posix.parts, member
        verify_files({name:archive.read(name) for name in members})
        print(f"PASS: ZIP integrity and path checks for {path}")

def verify_layout():
    path=Path("DakUnitFrames/DefaultLayout.lua")
    if not path.exists():
        return
    addon=lua.table()
    lua.execute("UIParent={ GetSize=function() return testWidth,testHeight end }")
    lua.execute(path.read_text(),"DakUnitFrames",addon)
    for width,height in ((800,450),(800,600),(1024,600),(1280,720),(1366,768),(1920,1080),(2560,1080),(3840,2160)):
        lua.globals().testWidth=width
        lua.globals().testHeight=height
        prior=None
        for unit in ["player","target","targettarget"]:
            size,position=addon.GetDefaultLayout(unit)
            left,top=width/2+position[1],height/2+position[2]
            right=left+size[1]
            bottom=top-size[2]-(size[3] or 0)-19
            assert 0 <= left < right <= width, (unit,width,height,left,right)
            assert 0 <= bottom < top <= height, (unit,width,height,bottom,top)
            assert prior is None or right > left >= prior, (unit,width,height,left,prior)
            prior=right
    print("PASS: Clean-install unit-frame defaults fit eight UI coordinate sizes, 800x450 through 3840x2160, without overlap")


def verify_execute_rules():
    path = Path("DakUnitFrames/ExecuteRules.lua")
    if not path.exists():
        return
    test_lua = LuaRuntime(unpack_returned_tuples=True)
    addon = test_lua.table()
    test_lua.execute("""
class='PRIEST'; committed=false; staged=true; configGroup=1; learned={}; traitSpell=1310076
CreateFrame=function() return {
 RegisterEvent=function() end,
 SetScript=function(_,_,callback) onTalentEvent=callback end,
} end
UnitClass=function() return class,class end
C_SpellBook={IsSpellKnown=function(id) return learned[id] or false end}
C_SpecializationInfo={
 GetActiveSpecGroup=function() return configGroup end,
 GetCombatConfigIDForSpecGroup=function(group) return 10+group end,
}
C_Traits={
 GetConfigInfo=function(cfg) return {treeIDs={cfg+10}} end,
 GetTreeNodes=function(tree) return {tree+10} end,
 GetNodeInfo=function(cfg,node)
  assert(node==cfg+20)
  return {
   entryIDsWithCommittedRanks=(committed and cfg==11) and {41} or {},
   activeEntry=staged and {entryID=41,rank=1} or nil,
   activeRank=(staged or committed) and 1 or 0,
  }
 end,
 GetEntryInfo=function(cfg,entry) return {definitionID=entry+10} end,
 GetDefinitionInfo=function(def) assert(def==51);return {spellID=traitSpell} end,
}
""")
    test_lua.execute(path.read_text(),"DakUnitFrames",addon)
    test_lua.globals().testAddon = addon
    test_lua.execute("""
assert(not testAddon.GetExecuteRule(), 'no execute spell learned')
learned[1309595]=true;onTalentEvent()
assert(not testAddon.GetExecuteRule(), 'staged Early Demise wrongly enables 20%')
committed=true;onTalentEvent()
assert(testAddon.GetExecuteRule().threshold==.20)
learned[1309636]=true;onTalentEvent()
assert(testAddon.GetExecuteRule().spellID==1309636)
configGroup=2;onTalentEvent()
assert(not testAddon.GetExecuteRule(), 'inactive spec leaks Early Demise')
class='WARRIOR';learned={[5308]=true};onTalentEvent()
assert(testAddon.GetExecuteRule().threshold==.20)
class='PALADIN';learned={[24239]=true};onTalentEvent()
assert(testAddon.GetExecuteRule().threshold==.20)
class='WARLOCK';learned={[6353]=true};configGroup=1;traitSpell=440870;onTalentEvent()
assert(testAddon.GetExecuteRule().threshold==.35 and testAddon.GetExecuteRule().strict)
class='MAGE';onTalentEvent()
assert(not testAddon.GetExecuteRule(), 'no cross-class threshold')
""")
    print("PASS: Execute gating checks learned rank, committed vs staged talents, spec switching and unsupported classes")


if __name__ == "__main__":
    if len(sys.argv)>1:
        for path in sys.argv[1:]:
            verify_zip(path)
    else:
        files={}
        for root in ("DakUnitFrames","DakNameplates"):
            files.update({path.as_posix():path.read_bytes() for path in Path(root).rglob("*") if path.is_file()})
        verify_files(files)
        verify_layout()
        verify_execute_rules()
