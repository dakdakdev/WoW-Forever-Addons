# Dak UI 1.0.57 for WoW Forever

Updating from 1.0.56 keeps your layout and profiles. After updating, type `/dakui status` in chat and look for **Dak UI 1.0.57** on the first line. The separate data line shows the build used for the recipe catalog. You can skip the installer.

Fully exit WoW. Replace the **DakUnitFrames** folder in `World of Warcraft/_forever_/Interface/AddOns/` with the folder from the install ZIP. Keep your SavedVariables. For PTR use that client's own AddOns folder. Log in and select **Dak UI** in the addon list. No other community addon is required.

- **/dakui install** opens the installer. New accounts keep Blizzard's interface until you apply a choice.
- **/dakui options** opens settings. Use **/dakui** to arrange your layout and **/dakui profiles** to change profiles.
- **/dakui status** prints client and catalog builds, active scope, Auctionator availability, usable browse quote count and map status in your local chat window. A build difference means some fallback data may be older than the client.
- Before disabling Dak, select **Blizzard** under **Nameplates → Nameplate arrangement** if you want Dak to restore the previous stacking setting. **Reset to Default** in the installer returns the character to the native layout.

This release targets Forever 1.60.1 and 1.60.2 PTR. The interface text is English. Chinese and Korean clients retain their native fonts. If you run into an issue, include your client build, install choice, other UI addons, steps to reproduce and first Lua error. Omit personal information.

## Installation choices

Choose what to install in the top row of **/dakui install**, select a layout and click **Apply & Reload**. **Everything** is the initial selection. Updating the addon leaves existing profiles intact.

| Choice | Active features |
| --- | --- |
| Unit Frames only | Player, target, target of target, party, raid and cast bars |
| Unit Frames + Nameplates | All of those frames plus enemy nameplates and friendly player health bars |
| Nameplates only | Enemy nameplates and friendly player health bars. Blizzard or another addon handles unit frames and the player cast bar. |
| Everything | The full suite with the usual defaults, optional features and compatibility checks |

One **DakUnitFrames** folder contains all four choices. Partial installs skip unrelated modules at login and show only the relevant settings and layout controls. The installer, profiles and **/dakui options** remain accessible. Use **/dakui** to move components when the minimap shortcut is absent. Existing nameplate conflict checks remain in effect.

The first time you install Dak UI, Blizzard controls the interface until you apply a choice. Closing the installer cancels the preview. Reopen it with **/dakui install**. Applying a choice creates a new profile for this character. Use **/dakui profiles** to load your previous profile. Layout resets keep the module selection. **Reset to Default** in the installer switches to Blizzard's layout.

On a new account the first install choice seeds the Shared profile for new characters. Existing customized Shared profiles retain their own settings. Imported profiles cannot opt you into automatic quest turn-ins. Existing local choices remain yours.

## Optional addons

**OpenMap** can manage the map. Dak respects an occupied window and falls back to Blizzard's map controls when OpenMap is absent. If another addon controls the map and the two disagree, turn off Dak's map layout.

**Auctionator** adds market coverage. Without it, visit the auction house and browse common trade goods first. Dak reads complete results the client already received. It never sends its own searches. To avoid mixing markets, Dak checks a commodity deposit against the selected auction house. It skips unverified markets, partial results, ambiguous variants, equipment and pets for these saved browse quotes. Up to 512 quotes stay in memory for at most an hour and clear on another visit or reload. A matching auction tooltip can still use the exact displayed row.

Unpriced items still have vendor value where the game provides one. Unknown quotes do not create free materials, guaranteed sales or a market history. Your Auctionator scan can age independently. Refresh that scan when using it.

## Selling and gold per hour

**Item advice and GPH share the same fee settings.** Hold Shift as you hover over an item for the available vendor, estimated disenchant and auction values. The recommendation uses net proceeds per item. The cut and deposit lines show amounts for the whole stack when its quantity is available. A standalone link assumes one item.

Under **/dakui options → Tooltips**, adjust the following settings. They also apply to Gold Tracker when item advice is hidden.

- **Auction cut** starts at 5% for Alliance or Horde. Use 15% for Blackwater. Use the appropriate Auctionator market for your selected house.
- **Auction duration** defaults to Auto. It reads Auctionator’s configured duration, then Blizzard’s last selection, then 8 hours. Choose 2, 8 or 24 hours to override it. Auctionator 360 stores 12, 24 and 48 for the three Forever choices.
- **Failed listings before sale** starts at one. Use zero to value a first-try sale or choose up to three failures. This is an assumption about future postings. The game returns the successful listing’s deposit. An expiration or cancellation loses a deposit. Dak deducts the sale cut once, plus one deposit per assumed failure.
- **Include crafted green gear in AH estimates** starts off. For recognized craftable green armor and weapons, including Runecloth Shoulders, the recommendation and **Coin + items** use the better available vendor or disenchant return. Holding Shift still shows a hypothetical AH return. The filter checks item quality, 1,371 crafted equipment IDs and readable creator labels. Some gear can have multiple sources and new recipes may be missed. Enable this option if you have demand for these items.

**Details → Bag AH net** sums positive net quotes for eligible auction stacks. Coverage flags missing or skipped stacks. It does not add the same gear’s disenchant or vendor value on top. **Coin + items** compares all eligible routes for the inventory change since your session started. A stack is one posting, and changed quantities above the stack limit are split into full stacks and a remainder. Disenchant value uses the estimated material output with each material’s own fees. Missing prices or vendor data needed for a deposit make the estimate provisional. **Coin** tracks actual cash, including deposits paid and returned. Posted items and uncollected mail are outside your bags and cash until returned or collected.

For 2, 8 and 24 hours, the estimated deposit is 5%, 20% or 60% of the stack’s vendor value on a faction house, or 25%, 100% or 300% on Blackwater. Cut and deposit round down per posting, with a minimum deposit of 1 copper. Auction prices are asking prices. Dak cannot verify how many buyers will purchase a particular item.

## Recipe costs

**Recipe AH net** values the pattern itself. **Craft cost** values one craft of the product. A 65g pattern with a 1g 50s sell price nets 61g 75s after a 5% cut, or 61g 45s after one failed 8-hour listing. Eight available auctions still represent a 65g unit quote.

Hold **Shift** as you hover for quantities, sources and extended costs. The craft estimate includes materials you already own. It excludes the pattern purchase, reusable tools, optional materials and selling fees. For a fixed batch, Shift shows the cost per output. Missing materials give a partial estimate. Soulbound ritual materials stay unpriced.

For 38 common supplies, visiting a merchant can update the unit cost for an hour. Dak accepts only unlimited, gold-only supplies and accounts for bundle size. It falls back to Auctionator's vendor price and then the base price before discounts. A cheaper available AH quote takes precedence. Change **Tooltips → Show recipe material cost with item advice** to hide the cost.

## Maps, flights and combat

Hover over the minimap zone name or its **+N** label to see a count and a separate row for every biome. For example, **Cave+2** in Ironforge expands to **Cavernous or Underground**, **Stronghold or City** and **Volcanic**. The list updates as you move between areas. Clicking the zone name still opens the world map.

The biome list covers 93 areas and 26 named subzones, including Battle Ring and The Maul. Unknown locations stay blank. A label describes terrain and cannot confirm a particular gear bonus. Flight estimates favor measured Forever routes. Missing routes can use Classic estimates. Channel ticks, execute cues and disenchant yields are estimates when the client lacks exact data.

Opening a message now uses the inbox scale by default. Dak caps oversized message windows from older layouts at the inbox scale and keeps smaller custom sizes and saved positions. No profile reset is needed.

To set a different size, type `/dakui test`, click **Show window previews** and resize **Open mail message**. Reset that component to follow the inbox again.

Orange and the thin aggro stripe now clear together when you lose aggro. High threat alone no longer turns the health bar amber. The gold outline still marks your selected target.

Dak checks the selected enemy’s target of target first, then the individual nameplate’s target when available. If the enemy visibly switches to someone else, the bar returns to its normal color even if the previous threat status is still high or a cast bar is visible. A temporary spell target can therefore briefly clear the orange fill. Dak also checks the client’s tanking flag when available and rechecks high threat every 0.12 seconds.

## Friendly player plates

Friendly player health bars default to **50% of Blizzard’s width** and **80% of its height**. Adjust **Friendly width** under **/dakui options → Nameplates**. Set it to 100% to restore full width. Narrow bars tighten the spacing and scale the inline text as needed. Long names may be shortened. The level badge, click area and enemy plates keep their previous sizes.

Under **/dakui options → Nameplates**, **Style friendly player health bars** starts on. Blizzard controls which plates exist. In Blizzard’s **Nameplates** settings, enable **Friendly Player Nameplates** and leave **Only Show Names** off to see bars. A known nameplate replacement such as Plater takes priority.

- Each visible, accessible friendly player bar keeps Blizzard’s center. The **Friendly height** slider defaults to 80% of the native health bar height. A medium Block bar becomes 16 UI units instead of 20. The click area stays with Blizzard.
- The rounded class-colored bar has an outlined name, a right-aligned HP percentage and a separate level badge. The badge has its own toggle. Percentage, surname, smoothing, opacity and target glow follow the shared controls. Targeting an ally keeps the bar compact.
- Friendly NPCs, pets, your own personal bar and protected plates retain the Blizzard presentation. Native cast bars, auras and raid markers remain available. Only enemies use Dak’s threat, execute, cast and aura modules.

## Quest turn-ins

**Objectives → Instantly turn in completed quests and Scourgestones** starts off. Turn it on to advance a completed quest when talking to its NPC out of combat. It can consume required quest items. Hold **Shift** throughout the interaction to take over manually. Quests requiring payment or a choice between rewards wait for you.

The three Scourgestone exchanges also work when marked with a yellow exclamation point. Dak checks your carried items for 20 Minion’s, 10 Invader’s or 1 Corruptor’s Scourgestone. It handles one eligible exchange per NPC menu. If the dialog closes, talk to the NPC again. Other available quests stay manual.

## Installer

The installer opens on first login for new installs. Reopen it from the **Installer** button in Dak options or with `/dakui install`.

- **Dak Mode** places matching player and target frames near the bottom center. The raid grid sits above chat on the left. Existing Dak Mode profiles receive the new raid position on login when the grid still uses its previous preset position.
- **AI Configure Mode** starts with a random layout from five named presets. Pick a preset or shuffle through its variations in the preview. Each layout fits the current screen and UI scale, with class-aware cast and group frame choices.
- When installing unit frames, choose **Blizzard Green** or **Class Colors** for player, target, and Target of Target health. The installer starts with Blizzard Green unless you have already chosen a style. Change it later in **Unit Frames**.
- **Apply & Reload** saves the arrangement in a new profile for the current character. On a later login at a different UI size, installer positions and sizes reflow for components you have left at their preset settings.
- **Reset to Default** switches the current character to Blizzard's layout. Your native Edit Mode positions and keybindings and your saved Dak profiles are available after the reset. Open the Installer again to apply a new layout, or choose a saved profile.

## Find a setting or move a module

Open **Settings → AddOns → Dak UI** or type `/dakui options`. Browse **Frames**, **Windows**, and **Interface**, or use **Find a setting** to filter by a module or an option name. Clear **Use Dak …** to use Blizzard's appearance for a module. Use **Reload UI** when the panel asks for it.

Click **Move / Resize**, or type `/dakui test`, to arrange the enabled UI modules in one session.

- Drag an overlay to move it. Drag its corner to resize it. Shift bypasses grid snapping.
- **Left-click** a component to highlight it and open its inspector. Enter X, Y, Width or Height, or drag the sliders. Positions are measured in UI pixels from the center of the screen. Click **Reset layout** to restore that component's starting geometry.
- Use **Keep on top**, **Forward**, or **Back** in the inspector to change which HUD component sits above another. **Reset layer** restores that component's original stacking. Layer choices are part of your profile. Escape and Blizzard Settings take precedence while open.
- **Right-click** a component to open its options page. Use **Components** to select any visible layout preview from a list, including when previews overlap. Closed-window previews leave the real windows closed.
- Click **Show window previews** on the layout toolbar to edit inventory, bank, chat, tooltips, map, crafting, Auction House and mailbox. These previews start hidden every session. Objectives are directly available in Move / Resize.
- Use **Party 5**, **Raid 10**, **Raid 20**, or **Raid 40** to preview and edit that layout, even while solo. Click **Lock** or **Lock + Options** when finished. Combat closes the layout previews.
- `/dakui reset` clears saved positions, sizes, and layers for the active profile.

## Geometry and styles

- **Minimap** uses a square map so the native player arrow and terrain stay aligned. Resize it with **Size** in Minimap options or the corner grip in Move / Resize. The header shows the zone name on one line. The mail icon and the Group Finder eye follow the map’s top-left and bottom-left corners. The footer shows the game clock and counts down the estimated time remaining on flight paths. Dak includes measured Forever times from InFlight, learns from completed flights, and marks fallback Classic estimates with `~`. `Flight --:--` means the estimate is unavailable or has expired. If RestedXP is installed, Dak can also use its flight estimate. **Show coordinates** controls the coordinate readout.
- Enable **Show Mooncloth cooldown reminder** in Minimap options to track the current character’s Mooncloth cooldown in the footer. The timer uses the remaining time reported by the game and turns green when the cooldown ends. Flight time takes priority during taxi rides.
- **Party & Raid** saves separate positions and cell sizes for party and the 10-, 20-, and 40-player raid layouts. Raids and battlegrounds select a layout by instance capacity when available. Alterac Valley uses Raid 40 from the start. Outside instances, the raid roster selects the layout. Cells and occupied columns stay within the screen. Combat defers protected geometry changes.
- **Party & Raid** uses the same thin, rounded outlines as player and target frames on each health bar and resource strip. A soft gold glow surrounds the group member you are targeting. **Gold health bar border** changes the health outline. The **Group** button beside the active Dak frames opens Blizzard’s group tools, including ready checks and markers when available. Enable **Keep Blizzard’s group controls at the screen edge** to restore the original drawer. The gamepad interface uses Blizzard’s group controls and bindings.
- Out-of-range party and raid members fade and show gray health and resource bars. Their usual colors and dispel highlights return when they come back into range.
- Pending summons and incoming resurrections appear in the center of party and raid frames. The group leader’s crown appears in the upper-left corner of their party or raid frame and on your player frame when you lead.
- **Group health fill brightness** starts at 72%. Adjust it in **Party & Raid**. Mana, energy, rage and other resources use a 4-unit strip. Debuffs have their own row. Your buffs fill the buff row first, and combat-relevant buffs from other players fill any remaining slots. Remote members use one native helpful-buff list when both buff categories are enabled, so an aura returned by both filters appears once. Overflow is clipped at the row edge. Timed icons use a dark radial sweep. Dispellable Magic uses bright translucent pink and Disease uses green. If several eligible effects are active, Blizzard determines which one supplies the overlay. Assigned tank, healer, and damage role icons appear in the upper-right corner by default.
- Group aura containers refresh when you zone into or out of a battleground, even if you return to the same party with the same members.
- **Unit Frames** uses bold player and target names, with health amount in the lower-left corner and percentage in the lower-right. Each health and power bar has a thin rounded outline. Player, target, and Target of Target health follow the same color setting. Incoming heals appear when Forever supplies a prediction. Target aura timers use compact labels such as `3m` and `9s`, with the native radial countdown shade.
- Major defenses such as Ice Block, Divine Shield, and Blessing of Protection get priority on nameplates and the target frame. When exact enemy aura identification is restricted, nameplates make room for short-duration buffs and the target frame sorts its regular buffs by soonest expiry.
- **Dim target frame outside spell range** fades the target frame by 30% when the client confirms the target is beyond the reach of your learned targeted spells. It uses your active spellbook and the game's range checks, including talent modifiers. Scouting and pre-pull pacify spells are excluded. Unknown range keeps the normal opacity.
- **Player and target** show remaining absorbs with a thicker violet strip and a **Shield** amount in the upper-right when the client makes the number available. The strip also appears at full health. **Party and raid** show absorbs in a compact strip. Incoming resurrection appears on target, party and raid frames. Both indicators have switches in **Unit Frames**.
- **Cast Bars** can show the player-frame cast and a separate movable player cast at the same time. Both player bars center the spell name. The standalone icon sits outside the left edge by default. The attached cast bar follows the player frame's full width and sits directly below it. The standalone toggle is under **Cast Bars**. Known channels mark their intermediate ticks. Other channels use dimmer progress guides. Cast bars use a soft rounded outline by default. Choose **Slate**, **Gold**, or **None** under **Cast Styling**. Previously detached player bars migrate to the standalone slot.
- **Objectives** styles the tracker and the Quest Timers panel. When bags overlap the tracker, its header stays visible and its details return once they clear. Compaction applies out of combat and can be turned off in **Objectives**. When moved, the tracker detaches from Blizzard’s managed frame stack and retains a separate height budget. Reset restores Blizzard's anchor.
- **Damage Meter** adds decorative window trim. Blizzard renders the meter text, bar fills, and rows. Set the meter’s position, size, and **Bar Height** in Blizzard Edit Mode.
- **Bags** opens inventory above the bag bar. The bag buttons share the menu buttons’ square outlines and follow the border color and opacity in **Action Bars**. Split bags stack upward and form a new column when they run out of room. Disable **Snap the bag window above the bag bar** to move inventory independently. **Use the bag skin on the bank** applies the same chrome and typography to the native bank and keeps its native controls.
- **Action Bars** holds the settings for Dak’s menu buttons and their shared border styling. Move and scale the menu buttons in Dak **Move / Resize**. Use Blizzard Edit Mode for gameplay bars, including button size, rows, count, and visibility.
- **Nameplates**, **Plate Auras**, and **Plate Combat** control target size, the selection rim, threat colors, timed auras and Blackout, casts, forecasts, and class-aware execute cues. Player nameplates use the same Blizzard class colors as unit frames. Toggle **Show major enemy defenses first** under **Plate Auras**. Dak centers the regular-weight countdown over each aura icon and puts stacks in the lower-right corner. The icons use the native dark radial countdown. When Blizzard supplies the aura row, Dak leaves room for it above the title. Selection scales the whole enemy plate proportionally. An explicit selected height also scales its width to keep the shape. Layout mode adjusts the base health bar size and its offset relative to each enemy.
- **Smooth health bar updates** keeps the nameplate fill moving through damage, healing and maximum health changes. Health numbers update as soon as WoW reports them. Target changes and heal or shield preview updates leave the current animation running.
- Dak player nameplates and the player and target frames show players’ first names and surnames. Turn off **Show player surnames on nameplates and unit frames** in **Nameplates** to show first names only.
- **Idle hostile mobs** use a muted red and start at 80% scale. Adjust the scale or disable idle styling in **Nameplates**. Combat restores their usual sizing and colors.
- **Plate Combat** can briefly flash the border red on aggro gain and use a muted fade on aggro loss. The health fill tracks current threat. Incoming healing and absorbs appear when the client supplies those amounts for a nameplate. Enemy cast bars stay within the health bar width and use the standalone player cast bar’s bold font for the spell, timer, and interrupt text. An interrupted cast shows the interrupter’s name when the client supplies it. The result defaults to 1.5 seconds. Dak draws the elite badge beside the health bar when it can safely take over from Blizzard.
- **Buffs & Debuffs** exposes separate movable and scalable native aura groups. The square icons stay the same. Opacity and optional gold outlines are independent.
- **Tooltips** style the windows opened from item links, including their comparison cards. Blizzard owns the shared mouseover tooltip and its positioning for units, bags and hover comparisons. Opacity, scale and border settings apply to link windows. Resize the layout preview to adjust their scale.
- **Auction House, Professions, Mailbox, and Bank** open at Blizzard's default left-side position. Hold Shift and left-drag the title in normal play to save a new opening position. Blizzard still arranges open windows when you open or close other panels. Existing presets return the mailbox and message reader to Blizzard's layout when they still use their original preset positions. The message reader follows the mailbox by default.
- **Chat** highlights the selected tab and softens routine roster and friend-status notices. Visible channel, voice, accessibility, and social controls stack beside the left edge below the tabs. The tray narrows when space is short and stays visible if chat is flush against the screen edge. The typing box follows its native placement. World chat bubbles use the same font. Turn off **Stack chat controls along the left edge** to return the controls to Blizzard placement.
- **Combat Text** applies Dak’s bold face to damage numbers above units and Blizzard’s scrolling combat messages. Fully quit and reopen WoW after installing or changing the damage number font so the client reloads it.
- **System Menu** styles Escape and Blizzard Settings, including their text and native controls.
- **Character** styles the character sheet, reputation, skills, currency, and statistics tabs. **Honor** controls styling for the Honor tab separately.
- **Talents & Spellbook** styles the class talent window, spellbook, and Legacy window. Each has a separate switch. The class artwork, light spellbook pages, and native talent and spell controls remain in place.
- **Trainers** styles class skills, profession training, and pet trainers. The training lists, costs, filters, and purchase controls stay native.
- **Collections** styles Mounts, Pets, Toys, Heirlooms, and Appearances when their native tabs are available. Collection models, cooldowns, and status indicators retain their native appearance.
- **Social & Guild** styles Friends, Guild, Guild Bank, and Calendar. **Other Windows** controls skins for vendors, NPC dialogue and quest windows, flight maps, the hunter stable, player trade, Inspect, Dressing Room, and Macros.
- **Looking For Group** styles Blizzard's Browse and Listing panels. Select a listing and click **Check group** to copy member names or Armory links. Copy a link into a browser to check gear. Forever's listing supplies the roster and each member's character level and role. Public boss-kill counters are lifetime totals, with no level recorded for each kill.
- **Loot** keeps active rolls together as individual rolls close. Drag **Loot Rolls** in Move mode. Use **Show window previews** to position it without active rolls. If WoW blocks moving the roll cards, each active item gets its own card until the panel can regroup. Use the **History** button, **Windows → Loot → Open Loot History**, or `/dakui loot` to see Forever’s recorded rolls and winners.
- **Gold Tracker** is off by default. Enable it under **/dakui options → Gold Tracker**. The session starts when the tracker first reads your bags after you enable it or click **Details → Reset rate**. Selling newly looted gear replaces its estimate with cash. Disenchanting replaces the gear with the materials received. Banking, mailing, equipping or consuming items also changes carried value.

Dak’s wider outlined Liberation Sans Bold covers friendly player plates, player and target names, menus, chat, and the world map controls. Quest details on the map use Blizzard’s parchment typography. Unit-frame health readouts, party and raid frames, and enemy nameplate labels use Arial Narrow.

## Profiles and compatibility

Open **Profiles** from the settings window or type `/dakui profiles`. **Shared** is account-wide for characters using it. Copy the current setup to a named profile to assign it separately. Export a profile as text to share it, or import a code to add a saved profile. Loading another profile applies it on reload.

Bag bar, bag window, menu buttons, Blizzard damage meter, chat, objectives, world map, crafting, tooltips, Auction House and Mailbox have separate settings. The Auction House skin targets the native Forever window around Auctionator, including when Auctionator is enabled. The mailbox skin covers the inbox, send panel and open message window. The map skin and layout leave the OpenMap canvas and pins in place. The crafting skin preserves Forever's native profession, reagent and workbench controls.

If Dak detects a known replacement for a surface, the replacement keeps ownership. Disable the conflicting module in that addon before switching to Dak. Existing standalone Dak Nameplates and Plater are treated as nameplate replacements.

## Optional layers

Open **/dakui layers**. All additions are opt-in. Turn on just the parts you want under **Optional layers**. The underlying Dak module must be active for its enhancements to appear.

### Readability

- Chat contrast keeps inactive chat tabs legible, with a gold underline on the selected tab. Outdoor NPC speech can be softened separately outside combat.
- Frame readability offers larger health numbers, softer mana blue and bottom alignment for target of target. Alignment applies when layout editing is locked. Turning it off restores your saved position.
- Objective styling adds contrast and space for objective badges. Smaller quest titles are a separate switch. Long titles can still wrap.

### Spell Cues

- Spell range cues add independent range checks below the target for up to three learned hostile spells. The starting list is Mind Flay, Shadow Word: Pain and Silence. Crossed icons mean out of range. The expanded display also shows in-range spells and marks unknown range with a question mark. Your existing target fade stays independent.
- Dispel cues add a pink Magic diamond and green Disease cross near the group role. Very narrow cells can omit cues. Violet marks Weakened Soul on friendly frames. Gold flags a possible enemy Magic dispel. It cannot guarantee removal.
- Cast alerts add a chevron to watched enemy casts. Sound is optional and limited to your selected enemy. Edit either spell list using comma-separated IDs or localized names. Press Enter to save.
- The channel cue highlights the next Mind Flay tick. The separate latency band uses estimated world latency. Both are timing guides.

Cues depend on information available to the client. Restricted or unknown spells, auras and timing can leave a cue blank.

### Dungeon Goals

- Dungeon Goals opens a per-character checklist in matching dungeons. Use **/dakui goals** to edit upgrades, attunements and class set goals, choose a route and mark progress manually. Starter suggestions are editable. Position the panel in Move / Resize.
- Dungeon Receipts records dungeon runs independently of the checklist. Enable Gold Tracker and the run switch, then open **Gold Tracker → Details → Dungeon runs**. The last ten finished runs are saved per character. Time pauses outside the dungeon. Use **Finish** then **Start** when resetting the same dungeon. Net combines cash change with the change in carried bag vendor value. Selling an item at vendor price converts that value to cash once. Equipping, consuming or transferring items also changes the estimate.

### Activity Views

- Activity Views gives town, dungeon and battleground play separate visibility choices for Gold Tracker and tracked quests. Automatic mode recognizes outdoor rest areas, party instances and battlegrounds. Normal restores your ordinary view. Protected visibility changes wait until lockdown ends.
- Once enabled, the initial BG view hides both panels. Gold tracking continues. Quest hiding works with either tracker style. The meter, scenario objectives and BG History stay independent.

## Live and PTR

- When character identity is restricted and saved assignments exist, Dak opens a temporary Shared layout and protects your saved profiles. If the warning appears, use `/reload` after your name is available before editing the layout.
- Bank quantity fonts follow the PTR’s paged container grid and the live client’s existing slot pool. **Check group** follows the new gamepad layout when Blizzard hides **Send Message**.
- A denied coordinate read clears the minimap position until it becomes available again. Dak does not use the restricted navigation functions to derive positions or calculate spell range.

## Data and credits

The game provides live unit state, available spell and item information, auction results, merchant offers and complete profession schematics when available. The fallback catalog for build 1.60.1.71542 was checked on December 20, 2026. It covers 2,209 recipes and 1,769 teaching items. The addon makes no external web requests. Catalog updates ship with new builds.

- Recipe and item data use [LibForeverRecipes](https://github.com/Spotnick2/LibForeverRecipes), [Recipe Registry](https://github.com/colettamattia91-cloud/Recipe-Registry), [All The Things](https://github.com/ATTWoWAddon/AllTheThings) and [Profit](https://github.com/ExcEssIv3/profit). See `Media/Data-LICENSES.txt` for revisions and MIT notices. [Serrated Strap](https://www.wowhead.com/forever/spell=1308182/serrated-strap) was also checked separately.
- The [measured Forever fees](https://wowfah.com/reports/wow-forever-auction-house-fees-measured) and [minimum deposit](https://www.wowhead.com/forever/news/auction-house-minimum-deposit-reduced-to-1-copper-in-wow-forever-383917) inform the fee estimates.
- [Biome Ahead](https://www.curseforge.com/wow/addons/biome-ahead-tracker-and-gear-swap/files/10386199) supplies area data. [InFlight](https://github.com/LudiusMaximus/InFlight) supplies route times. MIT notices are in `Media/Biomes-LICENSE.txt` and `TaxiRouteTimes.lua`.
- The bundled Liberation Sans Bold font has its notice in `Media/LiberationSans-LICENSE.txt`.

## Verification

Offline simulations exercise installation, profiles, pricing, layout, combat restrictions and missing optional addons. Rendering, protected actions during combat and compatibility with other addons still need in-game checks.
