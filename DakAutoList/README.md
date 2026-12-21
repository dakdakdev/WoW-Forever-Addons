# Dak Auto List

**WoW Forever · 0.1.0 Beta 3 · Requires Auctionator**

Back at the auction house with five stacks of ore and a few greens? Choose what to sell, set aside the ore you want to keep, and preview the prices. The addon checks each item against the current market and your Auctionator history. You approve each auction with a click.

## Install and try it

1. Exit WoW. Put the **DakAutoList** folder directly in `World of Warcraft/_forever_/Interface/AddOns/`. Check that `DakAutoList.toc` is inside that folder. Install or update [Auctionator](https://www.curseforge.com/wow/addons/auctionator) and enable both addons.
2. Visit an auctioneer. Run an Auctionator full scan if needed, wait for it to finish, then open **Auto List** or type `/dal`. The addon needs prices from at least three different days in the past 14 days. Running multiple scans today counts as one day.
3. **Right-click** a row to set your cost per unit, protect a quantity of a commodity, or mark the item **Never sell**. Settings persist per character and apply to every copy with the same item ID. Enter money as `2g40s`, `50s`, or plain copper. A cost of zero means farmed loot.
4. Click rows to check them individually. **Select bulk** adds eligible commodities matching your filter, including rows below the visible area. **Selected** shows the queue. Clearing the filter keeps previous selections. **Clear** unchecks everything.
5. Use **Preview** to check the full selection without posting. Teal prices are live buyouts. Gray prices are the last Auctionator scan. Hover for the deposit, basis and estimated proceeds. Held rows show the reason. Use **Rescan** after updating Auctionator or changing your bags. Rescan reads the bags and Auctionator database, it does not trigger a full AH scan.
6. **Auto List** looks up each checked item again. Review the item, quantity, unit price, deposit and estimated gain. Click **Post auction** once for each auction you approve, or **Skip** to move on. A successful post advances to the next lookup. **Stop** cancels pending lookups. It cannot undo a post already sent to the server.

For a first test, choose one inexpensive material and compare Preview with the regular Sell tab. The beta has been tested against simulated game events. Live client behavior still needs verification.

## Reading the list

**Qty** includes eligible stacks in the backpack, ordinary bags and equipped reagent bag, minus your keep count. Hover to see how many are in the reagent bag. Bank stock stays out of the total.

| Column | What to compare |
| --- | --- |
| Vendor | Guaranteed sale value per item. |
| AH Price | The last Auctionator price in gray or the latest live low in teal. The second line shows estimated proceeds per item after the undercut and AH fee, rounded to copper. Hover for exact totals. |
| DE Avg | Expected net value of the materials from disenchanting one item. A dash means the comparison does not apply. A question mark means the estimate is unknown. |
| 14D Median | The median of daily low prices from the past 14 days. |
| Ask Each | The unit buyout once the item passes a live check. |
| Advice | A suggested choice or a reason to hold the item. Preview checks the live market before you decide. |

**Red starts when the vendor pays 95% of estimated AH net** and grows stronger until the vendor matches or beats it. For example, if the auction would pay 1g after fees, the warning starts at 95s. The comparison uses the whole quantity to avoid rounding errors. A red row can still be previewed if it clears the initial checks.

**Disenchant** is an average for eligible gear on characters who know the spell. A single roll can pay much less. The addon uses the Dak UI yield model with Auctionator prices for each possible material, applying the undercut and AH cut to material sales. Some yield brackets rely on Classic estimates. It asks you to review a DE lead of 5% or less. Missing, stale or unusually volatile material prices and uncertain yields hold the item. To compare only vendor and AH for that item ID, right-click it and enable **Skip DE comparison for this item**. This setting persists on the character. The addon never sells to a vendor or disenchants anything.

## What counts as a good price?

**Rules** starts at a 5% undercut, 8 hours, 10% minimum gain over the cost basis, 1 silver minimum gain per auction, 1 gold cash reserve and an 80% history floor. Set a preferred undercut from 5% to 10%. The closest valid price increment within that range wins. Commodities keep copper precision where supported. Individual auctions use whole silver to avoid rejected buyouts. An item with no valid increment stays in your bags.

The basis is the highest of the vendor price, your entered cost and the applicable DE estimate, multiplied by the quantity. **Net** estimates what you receive after the AH cut if the entire listing sells. **Gain** subtracts the basis and one full deposit from net. That buffer covers one failed listing. The deposit on a successful listing is returned. Additional cancellations or expirations can still cost money.

For example, ten items listed at 9s50c each bring in about 90s25c after a 5% fee. With a 5s unit cost and a 2s total deposit, the buffered gain is 38s25c.

Auctionator tracks asking prices. It cannot establish your purchase price, crafting expenses, or whether an item will sell. Enter the full cost for purchases and crafts. Turn on **Require a nonzero unit cost** to hold every item without a cost.

## Ten extra safeguards

| Check | When the addon holds an item |
| --- | --- |
| 1. Item protection | Never-sell rules, enchanted items, legendary quality and above. Bound, locked, quest and unsellable items stay out of the list. |
| 2. Bulk selection | Check equipment, individual items, recipes, rare or better items and lots estimated at 25g or more by hand. |
| 3. Crafting stock | Keeps your chosen number of a commodity across all carried stacks. Individual items can be marked Never sell. |
| 4. History coverage | Needs three distinct scan days in 14 and a scan no more than two days old. |
| 5. Exact match | Requires matching item keys and verified equipment names. Recognized suffixes use their own Auctionator history. |
| 6. Competition | Skips matching auctions flagged as yours or your account's and prevents a second post in the same market during the run. |
| 7. Bait prices | Holds a single low unit more than 25% below the next price level. |
| 8. Sudden changes | Holds a live low above twice the median or a proposed ask more than 25% below the last scan. Both the 14-day median and latest three observed days have price floors. |
| 9. Cash on hand | Requests a deposit quote from WoW for the selected duration. Leaves your cash reserve untouched. Uses a 5% faction fee and a conservative 15% on Blackwater or when uncertain. |
| 10. Final verification | Rejects missing or incomplete results. Rechecks bags, prices, costs and deposit on click. Quotes expire after 12 seconds. Blizzard confirmation prompts pause the queue. Uncertain posts stop it. |

## If something is held

- **No Auctionator price** or **Need 3 scan days** means more history is needed. Switching between Blackwater and faction markets can affect your scan history. Check the appropriate market before listing.
- **Search timed out** or **Too many result pages** means there was no reliable full price list. Finish any other scans, then rescan and try again. Each lookup can request up to eight additional pages.
- **Bags changed** means a selected item moved, its count changed or it became unavailable. Rescan and check the quantity again.
- **WoW blocked** or **AH error** identifies a blocked action or a rejection. Type `/dal last` before reloading to see the last item's quantity, unit price, timing and any error text WoW supplied.
- **No creation event in 15s** means the addon could not verify the result. If the quantity leaves your bags, it checks for a matching auction. Check **Auctions** before retrying. The addon never resubmits a post automatically.
- If Blizzard requests confirmation, use its own **Accept** or **Cancel** button. The queue waits up to 30 seconds for that choice.

The addon reads Auctionator's v1 price API and its internal daily history table. If the history format changes, affected items are held. No external service or file upload is required. The addon does not cancel auctions, vendor items, disenchant gear or accept Blizzard warning dialogs.
