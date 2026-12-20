BG INFO  /  v0.2.2  /  WoW Forever 1.60.1 and 1.60.2 PTR
===========================================================
A standalone, REFlex-inspired battleground historian, written from scratch.
No external libraries, no modification of Blizzard's leave button, and no
combat-log dependence. The only player-directed chat is a deliberate Shift-click
on an objective timer; there is no background addon communication.

INSTALL
1. Exit WoW Forever (not just /reload for a newly installed addon).
2. Extract the BGInfo folder into:
   World of Warcraft\_forever_\Interface\AddOns\
   For PTR testing, use the PTR client's own Interface\AddOns folder.
   When upgrading, replace BGInfo only. Keep your SavedVariables.
3. Ensure BGInfo\BGInfo.toc exists in that location.
4. Launch Forever and enable BG Info in the AddOns menu.
5. Type /bginfo. Use /bginfo demo to explore sample matches without saving them.
   Type /bginfo demo again to return to real history.

WHAT CHANGED IN 0.2.2  /  20 DEC 2026
* A Darkspear base assault now defaults to about 60 seconds. A captured
  Darkspear flag returns in about 24 seconds and a Warsong flag in about 12.
  The ~ marker travels with estimated times in chat and on the timer.
* Darkspear uses public objective icons and map names when available. The
  score change near a carrier loss helps distinguish a capture from a drop.
  A likely drop shows an estimated 12-second return. A score change alone
  never starts a timer. Rapid changes or missing widget updates may leave
  the estimate unavailable. Picking up the flag clears its return timer.
* Live map seconds take priority over assault estimates. A contested point
  first seen mid-match shows -- until a trustworthy time becomes available.
  No DBM installation is required. The new paths have offline tests only.

WHAT CHANGED IN 0.2.1  /  19 DEC 2026
* The same folder supports interface 16001 and 16002. Settings displays the
  interface reported by your client. History and preferences use the same
  BGInfoDB format.
* If WoW hides part of your name, timers keep running in memory. BG Info
  waits for a readable name before saving active timers or honor snapshots
  under your character. A match finished during this time can appear under
  Unknown. It is relabeled if the name becomes available in the same login.
  Earlier Unknown records are never reassigned.
* Personal scores use a public player GUID when possible. If unavailable,
  name matching requires a unique, readable full name. Conflicting GUIDs
  and ambiguous names cannot claim another player's score.
* Shift-click uses the current ChatFrameUtil functions to prepare a draft
  when direct chat is restricted. An open chat draft is left alone. The
  timer can still be copied from local chat if a draft cannot be prepared.

PTR COMPATIBILITY CHECK
Compared published UI sources for 1.60.1.71542 and 1.60.2.71567. The generated
PvP and area POI API files match. Score reads remain restricted during active
matches. The extra GetInstanceInfo return follows the eight values BG Info
uses. The ChatType change retains the explicit INSTANCE_CHAT and RAID choices.
Timer announcements use ordinary player chat. BG Info sends no addon messages.

UnitFullName now follows UnitName restrictions. The recorder follows Forever's
own name formatter and checks each component before joining the two strings.
BG Info uses neither dungeon navigation nor supertracking for objective timers.

Eleven Lua 5.1 simulations passed, including secret names, score retries, timer
visibility and Shift-click. These are offline tests. On PTR, check /bginfo
debug for interface 16002, validate a timer and its draft, then compare one
finished game against Blizzard's scoreboard. The game client was not run here.

Versioned source trees
https://github.com/Gethe/wow-ui-source/tree/d3c9f5a2632e742b0314bd01ac547abf30d4b8f5/Interface/AddOns
https://github.com/Gethe/wow-ui-source/tree/3b81db7609867165b32032d9bc852a4ef6add27d/Interface/AddOns

FEATURES
Overview: win rate, match count, scoreboard honor, KB/deaths, recent form,
          win-rate bars by map, and personal records.
History: recorded match results, duration, KB, HK, deaths, honor, damage,
         healing; click a match to inspect its scoreboard.
Match report: personal scoreboard numbers, team ranks, objective counters,
              sortable paginated class-colored roster, team/enemy filter.
Maps: map-specific record, win rate, average duration, damage/healing,
      scoreboard honor per match hour. Select a map to filter history.
Honor: scoreboard honor aggregates plus client-reported currency/rank
       snapshots. Rank Points and Honor are separate. English currency names
       are used for Rank Points discovery in this initial build.
Filters: cycle character, time range, result by clicking the buttons; search
         map, character or result. Session means the current UI login/reload.
Settings: chat recap, minimap toggle, sample mode, diagnostics, filtered CSV,
          objective timer auto-show, position lock and reset.
Minimap: left click opens; right click opens Settings; drag to reposition.
Timers: standalone compact native-style window, faction-colored shrinking bars,
        soonest objective first. The window opens inside BGs and hides on exit
        or match completion. Drag its title; X hides for the current match.
        Shift-click a bar to announce its current remaining time.

COMMANDS
/bginfo or /bgi     Toggle main window.
/bginfo demo        Toggle sample mode. Samples are never persisted.
/bginfo export      Copy the filtered match history as CSV.
/bginfo debug       Copy client details and last 100 recorder events.
/bginfo recover     Reattempt capture while a completed scoreboard is open.
/bgtimers           Toggle timer window for this battleground.
/bgtimers show      Reopen it (only while in a battleground).
/bgtimers hide      Hide for this match; tracking continues.
/bgtimers on|off    Enable or disable automatic visibility.
/bgtimers lock      Lock saved window position.
/bgtimers unlock    Allow title-bar dragging.
/bgtimers reset     Restore default position.
/bginfo timers ...  Alias for /bgtimers and its subcommands.

FIRST LIVE TEST
Finish a real battleground. Remain on the final scoreboard for several seconds
on the first run, then open BG Info. Verify result, damage, healing, HK, KB,
objective counters, and roster against Blizzard's scoreboard. /reload and
verify that the record survives. If data is missing, use /bginfo debug and send
its text, along with a screenshot of the final scoreboard if available.

DATA NOTES
* Records completed matches only. Early departure, disconnect, missing event,
  or immediate exit can prevent full capture. No historical backfill.
* Final scoreboard API may provide restricted or unavailable fields. A dash
  means missing, not zero. Retries improve the same record rather than adding
  duplicates. A match with no personal score is still recorded if its finish
  event was received. Roster counts indicate data received, not a promise that
  all players who ever participated are listed.
* Honor/hour uses scoreboard honor and duration for matches with both values.
  This may differ from actual earned spendable Honor and excludes queues.
* Rank/currency snapshots are optional and depend on the live APIs. Currency
  balance is not total honor earned. No seasonal rank cap is inferred.
* SavedVariables are written by WoW at logout or /reload; unexpected client
  crashes may lose unsaved records. Back up WTF/.../SavedVariables/BGInfo.lua.
* Match records are account-wide, filtered by full Forever character name.
* This is a BG-focused first release. Retail rated-arena composition analysis,
  REFlex database migration, LDB plugins and world PvP/duels are not included.

REFERENCE NOTES
Forever interface 16001, modern API and secret-value behavior:
https://wowforeveraddons.com/articles/wow-forever-addon-api
https://github.com/ericosg/wow-forever-addons
Final-scoreboard event and score schema:
https://warcraft.wiki.gg/wiki/PVP_MATCH_COMPLETE
https://warcraft.wiki.gg/wiki/Struct_PVPScoreInfo
https://warcraft.wiki.gg/wiki/API_GetBattlefieldWinner
https://github.com/Gethe/wow-ui-source/blob/live/Interface/AddOns/Blizzard_PVPMatch/PVPMatchResults.lua
Forever surname behavior:
https://github.com/ATTWoWAddon/AllTheThings/issues/2630
Inspiration: REFlex by AcidWeb, https://www.wowinterface.com/downloads/info19190-REFlex-ArenaBattlegroundHistorian.html

CHANGELOG v0.1.1
* Aligned stock minimap ring, icon and background; use actual minimap size
  for placement and recalculate when it changes. Existing saved angle and
  match history remain intact.

OBJECTIVE TIMERS
* Arathi Basin: all five bases; Darkspear Islands: all four capture points
  plus estimated flag respawn; Alterac Valley: assault timers for towers,
  bunkers and graveyards; Warsong Gulch: estimated post-capture flag respawn.
  Starting gates timer on all BGs when the client supplies its start event.
* Native C_AreaPoiInfo.GetAreaPOISecondsLeft is preferred. Observed transitions
  may use ~61s in AB, ~60s in DI and ~301s in AV when seconds aren't available.
  A ~ marks an estimate and -- means no trustworthy countdown. A late join
  does not start a full timer for an objective already under assault.
  Flag return estimates use ~12s in Warsong and ~24s after a Darkspear capture.
  A Darkspear drop can show ~12s when both flag and score data are available.
  English announcements remain a fallback. Some objectives may be missing
  on non-English clients. BG Info does not predict wins.
* Shift-click posts e.g. Blacksmith - Alliance captures in 0:42 to the
  battleground instance group (RAID when appropriate). When Blizzard's chat
  lockdown is active or in combat, it prepares a normal chat draft; press Enter.
  If the chat edit box is unavailable or already in use, a local copyable
  message is printed instead. No automatic posting and no protected-chat bypass.
* Timer position and enabled/locked settings persist. Same-match reload restores
  known deadlines when match identity can be validated. Match history untouched.
* No polling outside battlegrounds, no external dependencies, no combat-log use.
* Live Forever verification is still needed for map seconds, Darkspear
  widget availability, timing and chat restrictions.
  If something is missing, use /bginfo debug while in the battleground and
  send the copied report with the map and objective that was missing.

TIMER REFERENCES  /  20 DEC 2026
Blizzard's Darkspear overview and the community timing reference used to
check the estimates. These are observations and may change with hotfixes.
https://worldofwarcraft.blizzard.com/en-us/news/24307308/
https://github.com/DeadlyBossMods/DBM-PvP/blob/9d8c3e4f7f991a88a12617763f86d03092f5ee0d/DBM-PvP/Battlegrounds/DarkspearIslands.lua
https://github.com/DeadlyBossMods/DBM-PvP/blob/9d8c3e4f7f991a88a12617763f86d03092f5ee0d/DBM-PvP/PvPGeneral.lua

EARLIER TIMER REFERENCES  /  30 NOV 2026
https://warcraft.wiki.gg/wiki/API_C_AreaPoiInfo.GetAreaPOISecondsLeft
https://warcraft.wiki.gg/wiki/API_C_AreaPoiInfo.GetAreaPOIInfo
https://github.com/DeadlyBossMods/DBM-PvP/blob/master/DBM-PvP/PvPGeneral.lua
https://daybreakforever.com/discoveries/pvp
https://www.curseforge.com/wow/addons/battleground-map-forever/files/9823012
https://www.curseforge.com/wow/addons/highground/files/9827320
https://warcraft.wiki.gg/wiki/API_C_ChatInfo.InChatMessagingLockdown
https://www.curseforge.com/wow/addons/battleground-map-forever
