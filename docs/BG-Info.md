# BG Info player guide

**Dak BG Info** tracks base captures and flag respawns during WoW Forever battlegrounds. Open **`/bginfo`** to revisit saved scoreboards or compare win rates and honor per hour across maps and characters. You don’t need Dak UI, DBM, or combat logging.

[Installation](../README.md#install-from-source) · [First match](#first-match) · [Objective timers](#during-a-battleground) · [Dashboard](#review-your-performance) · [Troubleshooting and exports](#missing-data-and-exports)

<!-- release:start -->

**0.2.2** · WoW Forever 1.60.1 and 1.60.2 PTR · [Full release notes](../releases/bginfo/0.2.2.md)

- Darkspear Islands uses readable objective icons and map names, including localized names when available. It checks carrier transitions alongside scoring changes to distinguish likely drops from captures.
- Revised estimated flag return times for Darkspear Islands and Warsong Gulch. A live map countdown takes priority over an estimate.
- A tilde marks approximate times in the panel and in shared messages. Joining during an assault with no known start leaves the countdown unknown.

<!-- release:end -->

## First match

1. Type `/bginfo` or `/bgi` to open or close the dashboard. On the minimap button, left-click to toggle the dashboard, right-click for **Settings** or drag to reposition.
2. Try `/bginfo demo` to explore sample matches. Repeat the command to return to your history. Samples are never saved.
3. Finish a battleground and stay on the final scoreboard for about **10 seconds**. BG Info retries missing scores for up to nine seconds. Open **History** and click the newest match.

## During a battleground

The timer window opens automatically and closes when the match ends or you leave. The soonest objective appears first. Blue bars indicate Alliance, red indicates Horde and gold indicates a neutral or unidentified side. Hover over a bar to see the announcement and timing source.

<!-- features:start -->

| Battleground | Tracked objectives | Fallback estimates |
| --- | --- | --- |
| Alterac Valley | Stormpike Aid Station, Stormpike Graveyard, Stonehearth Graveyard, Snowfall Graveyard, Iceblood Graveyard, Frostwolf Graveyard, Frostwolf Relief Hut, Dun Baldar North Bunker, Dun Baldar South Bunker, Icewing Bunker, Stonehearth Bunker, Iceblood Tower, Tower Point, East Frostwolf Tower, West Frostwolf Tower | 301 seconds per assault |
| Arathi Basin | Blacksmith, Stables, Farm, Lumber Mill, Gold Mine | 61 seconds per assault |
| Darkspear Islands | Abandoned Tower, Camp, Ruins, Shipwreck Cove, Flag | 60 seconds per assault<br>24 seconds after a flag capture<br>12 seconds after a likely flag drop |
| Warsong Gulch | Flag | 12 seconds after a flag capture |

<!-- features:end -->

The starting gate countdown works on any battleground when the client supplies a start timer. Live map times take priority. A `~` marks an estimate, including in chat. A `--` means timing is unknown, often because you joined mid-assault. **Due** means the countdown has elapsed and the objective update is pending.

**Shift-left-click** a bar to share its current time in instance or raid chat. In combat or when chat is restricted, press **Enter** to send the prepared draft. If the chat box is busy or unavailable, BG Info prints the message locally for you to copy. Allow one second between shares.

| Command | Effect |
| --- | --- |
| `/bgtimers` or `/bgtimers toggle` | Toggle the window during a match. |
| `/bgtimers hide` or the window’s **X** | Hide it for this match. Tracking continues. |
| `/bgtimers show` | Reopen it and enable automatic display for future matches. |
| `/bgtimers on` or `/bgtimers off` | Enable or disable automatic display. |
| `/bgtimers unlock` or `/bgtimers lock` | Allow or prevent dragging the title bar. |
| `/bgtimers reset` | Restore the default position. |

You can also use `/bginfo timers` with any of these options. Position and lock settings persist. After a reload, BG Info can restore known timers if it recognizes the same match.

## Review your performance

Click the top buttons to cycle through characters, time ranges and results. Search by map, character or result. **Session** begins at login or UI reload. Other ranges include **Today**, **Last 7 days**, **Last 30 days** and **All time**.

| View | What to look for |
| --- | --- |
| **Overview** | Match count, win rate, scoreboard honor, killing blows, deaths and map breakdown. Click one of your last 24 results or a personal record’s map name to reopen that match. Win rate counts draws in the denominator and excludes unknown results. |
| **History** | Compare results, duration, killing blows (KB), honorable kills (HK), deaths, honor, damage and healing. Click a row for the match report. |
| **Match report** | Check your team ranks and objective counters. Filter the class-colored roster by team, click column headers to sort and use **Previous** or **Next** to page through players. Hover over a player or the personal objective line for full counters. |
| **Maps** | Compare wins, losses, win rate, average duration, damage, healing and honor per hour. Click a map to filter History. Clear the search box to see other maps again. |
| **Honor** | Review scoreboard honor and HK totals. Honor per hour uses only matches with both honor and duration available and excludes queue time. The character filter also controls the separate snapshots of currency balances, rank points, lifetime HK and rank. |
| **Settings** | Toggle the local post-match recap and minimap button, manage timers, preview samples, export history, retry a scoreboard or copy diagnostics. Check the addon version, client interface and saved match count here. |

## Missing data and exports

- **Missing match** — Clear filters and exit demo mode. While the completed scoreboard is still available, run `/bginfo recover`. Leaving early or disconnecting can prevent recording. Earlier matches cannot be imported.
- **Partial results** — A dash means the client withheld a value or it was unavailable. Team ranks use readable rows only. A match saved under **Unknown** can be reassigned if your full character name becomes readable during the same login.
- **Missing timer or balance** — Some objectives depend on English announcements or readable map data. Honor and Rank Points use English currency names. In the battleground, run `/bginfo debug` for timer details, client information and up to 100 recent events.
- **Export** — Run `/bginfo export` and press **Ctrl+C** to copy every match matching your filters as CSV. Each row contains your results and scoreboard row counts. Remove identifying details before sharing exports, diagnostics or screenshots.

WoW saves account-wide history locally at logout or `/reload`. Back up `WTF/.../SavedVariables/BGInfo.lua` before reinstalling.

[Repository overview](../README.md) · [Detailed notes and commands](../BGInfo/README.txt) · [MIT license](../BGInfo/LICENSE)
