# Dak UI player guide

Run **`/dakui install`** to preview Dak UI in WoW Forever. Choose unit frames for health, casts, and dispel highlights, or nameplates to track debuffs and aggro above each mob. You can use both together or select **Everything** to include bags, maps, chat, quest tools, and item pricing.

[Setup](#setup) · [Layout and profiles](#layout-and-profiles) · [Combat frames](#combat-frames) · [Nameplates](#nameplates) · [Maps and quests](#maps-and-quests) · [Windows](#windows) · [Prices and gold](#prices-and-gold) · [Optional tools](#optional-tools) · [Settings index](#settings-index) · [Troubleshooting](#troubleshooting)

<!-- release:start -->

**1.0.56 Beta 1** · WoW Forever 1.60.1 and 1.60.2 PTR · [Full release notes](../releases/dakui/1.0.56-beta.1.md)

- Fixed partial setups enabling extra modules on the first alt. Imported profiles leave automatic quest turn-in off.
- Friendly player health bars start at half width and 80% height. Enemy threat colors clear when aggro changes.
- Browse auction listings and visit vendors for price estimates even without Auctionator. Hold Shift to compare net auction proceeds, vendor and disenchant values. Recipe tooltips show material costs separately.

<!-- release:end -->

## Setup

1. Install **Dak UI** for WoW Forever. For a manual install, exit WoW and copy the `DakUnitFrames` folder into `World of Warcraft/_forever_/Interface/AddOns/`. Check that `DakUnitFrames.toc` sits directly inside `DakUnitFrames`. Use the PTR client’s own AddOns folder for testing.
2. Enable **Dak UI** at character select. Pick one of the four options across the top of the installer. Closing the first preview leaves Blizzard’s layout in place.
3. Pick **Dak Mode** for a centered layout or **AI Configure Mode** to browse presets and try **Shuffle**. If your choice includes unit frames, pick **Blizzard Green** or **Class Colors**.
4. Click **Apply & Reload**. Dak saves a new profile for this character. You can switch back to a previous profile later.

| Installer choice | What Dak controls |
| --- | --- |
| Unit Frames only | Player, target, target of target, party, raid and cast bars |
| Unit Frames + Nameplates | All of those frames plus enemy plates and friendly player bars |
| Nameplates only | Enemy plates and friendly player bars. Your existing unit frames and player cast bar stay in place. |
| Everything | The full suite, including the windows, minimap and economy tools below. Gold tracking and automatic quest turn-ins start off. |

All four choices use **one addon folder**. Partial installs show only the applicable settings. To switch, reopen `/dakui install`. Auctionator, OpenMap and BG Info are optional.

## Layout and profiles

Open **Settings → AddOns → Dak UI** or type `/dakui options`. Use **Find a setting** to search for a label such as “Friendly width” or “Auction cut”. If prompted, click **Reload UI**. Make layout changes out of combat.

| Task | How to do it |
| --- | --- |
| Move or resize | Type `/dakui` to toggle editing. Drag a highlighted component or its corner. Hold Shift to bypass the grid. Click **Lock** when finished. |
| Set an exact position | Left-click a component for its inspector. Adjust X, Y, width or height where available. Right-click for module options. |
| Reach something underneath | Pick it from **Components**. Use **Forward**, **Back** or **Keep on top** to change the order. **Reset layer** restores the original order. |
| Prepare for a raid while solo | Use **Party 5**, **Raid 10**, **Raid 20** and **Raid 40** to save a separate layout for each size. |
| Arrange a closed window | Type `/dakui test` and select **Show window previews**. You can place the bank, mail reader, loot rolls and other windows without opening them. |
| Undo a layout change | Use **Reset layout** on one component. **`/dakui reset` clears the active profile’s layout**, including saved positions, dimensions and layers. It keeps the installed modules. |

**Profiles.** In `/dakui profiles`, **Shared** affects every character using it. To try changes on one character, enter a name, click **Save as new**, then **Load & Reload** on the copy. Use **Export selected** to copy a setup. To use someone else’s, paste into **Share code**, select **Import code**, then **Load & Reload**. Imported profiles leave automatic quest turn-ins off.

**Return to Blizzard.** Choose **Reset to Default** in the installer to switch this character back while keeping your Dak profiles. Before disabling the addon, set **Nameplates → Nameplate arrangement → Blizzard** if you want the previous stacking setting restored.

## Combat frames

Open **Frames** in `/dakui options`. Each page controls a different part of the screen.

| Page | What to look for |
| --- | --- |
| Unit Frames | Set health colors, numbers, dimensions, target aura priority and the execute marker. Incoming heals, violet absorbs and resurrection icons depend on data from WoW. **Dim target frame outside spell range** fades a confirmed out-of-range target. Unknown range keeps normal brightness. |
| Cast Bars | Move a standalone player cast bar, set target cast sizes and show channel ticks. For a second cast bar under your player frame, turn it on under **Unit Frames**. Dim marks are progress guides when tick timing is unknown. |
| Cast Styling | Pick colors, borders, icon placement, spell text, timer precision and tick marks. Enemy nameplate casts have separate controls under **Plate Combat**. |
| Party & Raid | Set frame sizes, role icons, ready checks, buff and debuff rows, dispel highlights and health brightness. Gray bars indicate an out-of-range member. The crown marks the leader. Summons and resurrections appear in the center. **Group** opens Blizzard’s group controls. |
| Buffs & Debuffs | With **Everything**, move and scale your own buff and debuff groups separately. Set opacity and gold borders independently. |

## Nameplates

**Friendly players.** Enable **Friendly Player Nameplates** in Blizzard’s settings and turn **Only Show Names** off. In **Frames → Nameplates**, enable **Style friendly player health bars**. The default class-colored bar uses **50% of Blizzard’s width and 80% of its height**. Adjust **Friendly width** and **Friendly height** there. Long names can shorten, and the level badge has its own switch. Blizzard keeps the original click area and controls protected plates, friendly NPCs and pets.

**Enemies.** Use **Move / Resize** for the base plate size and offset. Under **Nameplates**, choose stacking, selected target scale, arrow, glow, health text and smoothing. Idle hostile mobs start at 80% scale. With the default colors, a **gold outline** marks your selected target and an **orange fill and stripe** indicate aggro. A mob briefly targeting someone else for a spell can clear the aggro color.

- **Plate Auras** controls personal effects, major defenses, crowd control, Blackout, timers and icon spacing. Select **Use Blizzard aura presentation** to return to the native row.
- **Plate Combat** controls threat colors and flashes, heal and absorb previews, execute cues, enemy casts and interrupt results. An interrupter’s name appears only when WoW provides it.
- **Execute cues** mark the health threshold for supported warrior, paladin, priest and warlock abilities based on your learned spells and talents. Check your action bar for range, stance and cooldown.

## Maps and quests

The remaining interface and window modules require **Everything**. Selected [optional tools](#optional-tools) also work in partial installs.

- **Frames → Minimap** gives you a square map with a server clock, optional coordinates and a biome label. Hover the zone or **+N** to see every known biome. Click the zone to open the world map. A biome describes terrain and cannot confirm a gear bonus.
- Click **Addon shortcuts** on the minimap to see collected addon buttons. Shift-click to edit frames or right-click for settings. **Leave addon icons on the minimap** keeps individual buttons visible.
- **Flight time and Mooncloth** share the minimap footer. Flight times learn from completed routes. A `~` marks a fallback estimate and `Flight --:--` means no current estimate. Enable **Show Mooncloth cooldown reminder** for this character’s cooldown. Flights take priority.
- **Windows → World Map** styles the native map. OpenMap can keep its canvas and pins. If another addon manages positioning, use that addon to move the map.
- **Windows → Objectives** styles tracked quests and quest timers. Overlapping bags can temporarily collapse the tracker to its header. Disable **Compact the tracker when bags overlap it** to keep details visible.

**Automatic turn-ins are optional and can consume quest items.** Enable **Instantly turn in completed quests and Scourgestones** under **Objectives**. Talk to the NPC out of combat. Hold **Shift throughout the interaction** for manual control. You still choose rewards and handle quests requiring payment. Dak handles one eligible exchange per menu for 20 Minion’s, 10 Invader’s or 1 Corruptor’s Scourgestone.

## Windows

Use **Windows** in `/dakui options` to choose which Blizzard panels get Dak styling. Shift-drag the title of the Auction House, profession window, mailbox or bank to save its opening position.

| Page | What it changes |
| --- | --- |
| Bags | Bag buttons, free slots, low-space warning, inventory and optional bank skin. Disable **Snap the bag window above the bag bar** to move inventory independently. |
| Character and Honor | The character sheet, reputation, skills, currency and statistics. Honor has a separate page. |
| Talents & Spellbook | Separate switches for talents, the spellbook and Legacy. |
| Trainers and Collections | Class, profession and pet training windows, plus available journal tabs for mounts, pets, toys, heirlooms and appearances. |
| Looking For Group | Select a listing and click **Check group**. Choose a member and press Ctrl+C to copy a character name or Armory link. Pick US or EU if needed. **Select group names** prepares the full list. |
| Social & Guild | Friends, Guild, Guild Bank and Calendar. |
| Loot | Groups active rolls as items clear. Move **Loot Rolls** in layout mode. Use **History** or `/dakui loot` to see recorded rolls and winners. |
| Auction House and Crafting | Styles the auction and profession windows while preserving their controls. For prices and reagent costs, see [Tooltips](#prices-and-gold). |
| Mailbox | Inbox, send panel and message reader. The reader follows the inbox scale. To change it separately, use **Show window previews → Open mail message**. |
| Other Windows | Vendor, NPC dialogue, quests, flight map, stable, player trade, Inspect, Dressing Room and Macros. |

Under **Interface**, use **Action Bars** for button borders, artwork and movable menu buttons. Use **Blizzard Edit Mode** for gameplay bar rows, sizes and visibility, plus **Damage Meter** placement and row height. Dak controls meter trim and opacity.

**Chat** adjusts tabs, input styling, panel opacity and the left-side controls. **System Menu** styles Escape and Settings. **Combat Text** applies Dak’s font to scrolling combat messages and damage numbers. Fully quit and reopen WoW after changing the damage-number font.

## Prices and gold

**Interface → Tooltips** controls item advice and recipe costs. Hold **Shift while hovering** for the breakdown. The separate item-link skin controls the size and border of windows opened from links. Blizzard positions the shared hover tooltip.

### Compare selling options

Dak compares the known vendor price, estimated disenchant proceeds and auction house (AH) proceeds **per item**. A matching auction row supplies its listed price. The quantity available on the AH is the supply across listings. A stack in your bags determines the posting size for its fee breakdown.

**Example.** A pattern listed at 65g with a vendor value of 1g 50s returns 61g 75s after a 5% cut. One failed 8-hour faction listing costs another 30s, leaving **61g 45s**. Eight copies listed at that price still represent a 65g unit quote.

- **Auction cut**, **Auction duration** and **Failed listings before sale** apply to advice and Gold Tracker. Choose 5% for a faction house or 15% for neutral. Auto checks Auctionator, then Blizzard’s last selection, then falls back to 8 hours.
- The successful deposit comes back. Dak subtracts one lost deposit per assumed failed posting, starting at one. Choose zero for a first-try sale. Disenchant estimates apply fees to the resulting materials.
- Asking prices cannot establish demand. Recognized crafted green armor and weapons, such as Runecloth Shoulders, default to the better known vendor or disenchant value. Shift can show the excluded AH estimate. Enable **Include crafted green gear in AH estimates** if you expect buyers.

### Read a recipe

**Recipe AH net** is what you might receive for selling the pattern. **Craft cost** estimates the required materials for one craft, including those already in your bags. It uses the cheaper known vendor or AH price for each material and excludes buying the recipe, reusable tools, optional materials and selling fees. Shift shows quantities, sources, totals and, for a fully priced fixed batch, cost per output. **Known subtotal** leaves unpriced ingredients outstanding.

Without Auctionator, browse trade goods at the AH and visit suppliers for common reagents. Dak reads complete, eligible browse results and never sends searches. These quotes can last up to an hour and clear on another visit or reload. Partial results, equipment, pets, ambiguous variants and unverified markets can leave gaps. Refresh Auctionator’s prices separately if you use it.

### Track a farming session

Turn on **Interface → Gold Tracker**, then click **Details → Reset rate** at the start of your farm. Allow at least five seconds after the first bag and coin reading for rates to appear.

| Readout | What it counts |
| --- | --- |
| Coin | Actual cash change per hour, including deposits paid and refunded. |
| Coin + items | Cash plus the estimated change in carried inventory per hour, using each item’s best eligible route. |
| Net + vendor and GPH + vendor | Cash plus the change in bag vendor value, for the session and per hour. |
| Bag vendor and Bag AH net | Two separate valuations of current bag contents. The AH total includes positive, eligible net quotes only. Check coverage for skipped or missing prices. |

Selling newly looted gear converts its estimated value to cash. Equipping, banking, mailing or consuming it also removes it from your bags. Posted auctions and uncollected mail sit outside these totals.

## Optional tools

In **`/dakui options` → Optional layers**, enable the tools you want. With unit frames installed, `/dakui layers` opens **Readability**. A partial install shows only controls for its modules.

- **Readability** enlarges health numbers, softens mana blue and aligns target of target. The full install also offers higher-contrast chat tabs, quieter outdoor NPC speech and more compact quest titles.
- **Spell Cues** accepts comma-separated spell names or IDs. Press Enter to save. Track up to three learned hostile spells for range, or mark dangerous enemy casts and optionally hear an alert for the selected enemy. A crossed icon means out of range. Enable **Also show in-range and unknown spells** to see a `?` when range is unknown. Priest options include Magic and Disease markers, Weakened Soul, possible enemy dispels and Mind Flay tick and latency guides.
- **Activity Views** changes Gold Tracker and tracked quest visibility in town, dungeons and battlegrounds. **Automatic** detects the activity. The initial battleground view hides both panels while gold tracking continues. Choose **Normal** to restore ordinary visibility.
- **Dungeon Goals** displays a per-character checklist. Use `/dakui goals` to open an instance or route, add starter goals or enter your own upgrades, attunements and class set goals. Check progress manually.
- **Dungeon runs** works independently of the checklist. Enable Gold Tracker and **Dungeon Goals → Track dungeon runs in Gold Tracker Details**. Open **Details → Dungeon runs**. Time pauses outside the dungeon. Click **Finish** before resetting the same dungeon and **Start** for the next run. The last ten finished runs use cash plus the change in bag vendor value.

## Settings index

<!-- features:start -->

Expand a section below and type part of a label into **Find a setting** in `/dakui options`. Partial installs show fewer controls.

<details>
<summary>Frames</summary>

| Page | Settings |
| --- | --- |
| Unit Frames | Use Dak unit frames • Show cast bar below the player frame • Also show Blizzard player and target frames • Frame opacity (%) • Show levels on player and target frames • Dim target frame outside spell range • Unit frame health colors • Abbreviate health numbers • Hide unit hover tooltips in combat • Hide target aura rows • Prioritize enemy buffs you can dispel • Hide target aura timer shading • Hide incoming heals on unit, party, and raid frames • Hide absorbs on player, target, and group frames • Hide incoming resurrection icons on target and group frames • Hide target execute marker • Gold health bar border • Target aura icon size • Player width (0 = auto) • Player health height (0 = auto) • Player power height (0 = auto) • Target width (0 = auto) • Target health height (0 = auto) • Target power height (0 = auto) • Target of target width (0 = auto) • Target of target height (0 = auto) |
| Cast Bars | Hide Dak cast bars • Show standalone player cast bar • Place standalone spell icon outside the left edge • Show channel ticks and timing guides • Standalone player cast width (0 = auto) • Standalone player cast height (0 = auto) • Target cast width (0 = attached width) • Target cast height (0 = default) • Target of target cast width (0 = attached width) • Target of target cast height (0 = default) |
| Cast Styling | Bar colors • Bar border • Bar opacity (%) • Background opacity (%) • Spell and timer text size (0 = fit bar) • Hide spell icon • Target spell icon side • Spell icon size (0 = auto) • Hide remaining time • Timer decimal places • Show a spark at the fill edge • Channel tick color • Channel tick width |
| Party &amp; Raid | Use Dak party frames • Use Dak raid frames • Keep Blizzard’s group controls at the screen edge • Outline your group frame • Gold health bar border • Show assigned group role icons • Show ready checks on party and raid frames • Hide personal buffs on group frames • Hide other healers’ auras on group frames • Hide group debuff icons • Hide dispel overlays • Enlarge the debuff that triggers a dispel overlay • Group health fill brightness (%) • Group frame opacity (%) • Party frame width (0 = auto) • Party frame height (0 = auto) • Raid 10 frame width (0 = auto) • Raid 10 frame height (0 = auto) • Raid 20 frame width (0 = auto) • Raid 20 frame height (0 = auto) • Raid 40 frame width (0 = auto) • Raid 40 frame height (0 = auto) |
| Nameplates | Use Dak enemy nameplates • Style friendly player health bars • Friendly width (% of Blizzard bar) • Friendly height (% of Blizzard bar) • Show friendly level badge • Show player surnames on nameplates and unit frames • Match enemy player colors to unit frames • Show enemy current and maximum health • Show health percentage • Show enemy level • Smooth health bar updates • Nameplate arrangement • Glow around the selected target • Arrow on the selected target • Keep gold target outline without glow • Dim and shrink idle hostile mobs • Idle hostile nameplate scale (%) • Nameplate opacity (%) • Enemy health bar width • Enemy health bar height • Selected height override (0 = use scale) • Selected target scale (%) • Enemy name size |
| Plate Auras | Use Blizzard aura presentation • Show your class effects • Show major enemy defenses first • Show important enemy buffs • Show crowd control • Show special effects such as Blackout • Show aura timers • Show aura cooldown swipe • Change personal timer colors near expiration • Aura icon size • Special effect icon size • Aura timer text size • Icons per row • Gap above the nameplate |
| Plate Combat | Color enemy threat • Add a stripe when you have aggro • Show border cues when aggro changes • Threat palette • Hide the execute tick and glow • Show incoming heal prediction • Show absorb prediction • Show enemy cast bars • Show cast progress • Show who interrupted enemy casts • Interrupt message duration (seconds) • Cast bar height • Gap below the health bar |
| Buffs &amp; Debuffs | Use Dak player aura layout • Buff opacity (%) • Debuff opacity (%) • Gold border around buffs • Gold border around debuffs |
| Minimap | Use Dak square minimap • Size (0 = auto) • Show biomes after the zone name • Show coordinates • Show Mooncloth cooldown reminder • Hide server clock • Hide day and night icon • Gold minimap border • Hide tracking control • Hide calendar control • Leave addon icons on the minimap |

</details>

<details>
<summary>Optional layers</summary>

| Page | Settings |
| --- | --- |
| Readability | Larger player and target health numbers • Softer blue for player and target mana • Align target of target with the bottom of target mana • Keep inactive chat tabs readable • Soften outdoor NPC speech outside combat • Darken the tracker and extend its badge margin • Use 12 pt quest titles to reduce wrapping |
| Spell Cues | Show crossed icons for spells outside target range • Also show in-range and unknown spells • Range spells (up to three) • Mark Magic and Disease on group frames • Show Weakened Soul on friendly frames • Flag enemy Magic candidates (removal uncertain) • Mark dangerous casts on enemy nameplates • Play a sound for marked casts on the selected enemy • Dangerous casts • Highlight the next Mind Flay tick • Show estimated Mind Flay latency |
| Activity Views | Enable activity views • Active view • Town · Hide Gold Tracker • Town · Hide tracked quests • Dungeon · Hide Gold Tracker • Dungeon · Hide tracked quests • Battleground · Hide Gold Tracker • Battleground · Hide tracked quests |
| Dungeon Goals | Show goals in dungeons • Track dungeon runs in Gold Tracker Details |

</details>

<details>
<summary>Windows</summary>

| Page | Settings |
| --- | --- |
| Bags | Use Dak bag bar • Gold outline on bag bar • Show free bag slots • Bag bar panel opacity (%) • Use Dak bag windows • Use the bag skin on the bank • Snap the bag window above the bag bar • Bag window opacity (%) • Highlight low bag space • Gold bag window title • Gold bag window border |
| Character | Use Dak styling on character tabs • Character window opacity (%) • Gold character window border |
| Honor | Use Dak styling on the Honor tab • Honor tab opacity (%) • Gold Honor tab border |
| Talents &amp; Spellbook | Use Dak talent window skin • Use Dak Spellbook skin • Use Dak Legacy window skin |
| Trainers | Use Dak trainer window skin |
| Collections | Use Dak Collections skin |
| Looking For Group | Use Dak styling in Looking For Group • Show Check group on listings • Group finder opacity (%) • Gold group finder border |
| Social &amp; Guild | Use Dak social and guild window skins |
| Loot | Use Dak loot windows • Loot panel opacity (%) • Gold loot window border |
| Auction House | Use Dak auction window skin • Auction window opacity (%) • Gold auction window border |
| Mailbox | Use Dak mailbox skin • Mailbox opacity (%) • Gold mailbox border |
| Crafting | Use Dak crafting window skin • Crafting window opacity (%) • Gold crafting window border |
| World Map | Use Dak world map skin • Window background • Window border |
| Objectives | Instantly turn in completed quests and Scourgestones • Use Dak objective tracker skin • Compact the tracker when bags overlap it • Show tracker background • Tracker panel opacity (%) • Gold objective section headers • Gold tracker border • Objective text size (0 = default size) |
| Other Windows | Style NPC windows and player trade • Style Inspect and Dressing Room • Style the Macros window |

</details>

<details>
<summary>Interface</summary>

| Page | Settings |
| --- | --- |
| Action Bars | Use Dak button styling • Style and move the menu buttons • Gold button borders • Keep native button artwork • Border opacity |
| Damage Meter | Use Dak damage meter skin • Dak panel opacity (%) • Outline meter panels • Gold meter border |
| Combat Text | Use the Dak font for floating combat text |
| Chat | Use Dak chat skin • Stack chat controls along the left edge • Chat panel opacity (%) • Style the typing box • Gold chat border |
| Tooltips | Show vendor, auction or disenchant advice • Show recipe material cost with item advice • Auction cut (%) • Auction duration • Failed listings before sale • Include crafted green gear in AH estimates • Use Dak item link tooltip skin • Tooltip opacity (%) • Tooltip border • Tooltip scale (%) |
| System Menu | Use Dak styling in the Escape menu and Settings • Gold system menu border |
| Gold Tracker | Enable the gold tracker • Show GPH for coin and coin + items • Show bag totals in Details • Expand Details • Panel opacity (%) |

</details>

<!-- features:end -->

## Troubleshooting

| Symptom | First check |
| --- | --- |
| A page or shortcut is missing | Run `/dakui status` to see the active install choice. Partial installs still support `/dakui options`. Check that a replacement addon such as Plater or a group-frame addon is not managing that feature. |
| Frames will not move or a cue is blank | Leave combat and retry. Protected frames, restricted data or unknown spells can prevent changes and hide cues. If Dak reports temporary character identification, wait for your name to load and use `/reload` before editing. |
| A price or biome is missing | Check the market, browse again or refresh your scan. Unknown terrain stays blank. A catalog build mismatch in `/dakui status` means fallback data may differ from your game build. |
| The mail reader is oversized | In `/dakui test`, choose **Show window previews**, select **Open mail message** and click **Reset layout** to follow the inbox again. |

Automated checks run outside WoW. For a reproducible issue, include the addon and client versions, install choice, other UI addons, exact steps and first Lua error. Remove account and character information from screenshots and logs.

[Repository overview](../README.md) · [Detailed notes and data credits](../DakUnitFrames/README.md) · [MIT license](../LICENSE)
