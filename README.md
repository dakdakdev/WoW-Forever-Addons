# WoW Forever addons

Install any of the three addons on its own or use them together. Dak Auto List requires Auctionator.

| Player guide | What it does | Version and changes | First command |
| --- | --- | --- | --- |
| [Dak UI](docs/Dak-UI.md) | Choose unit frames with dispel highlights, nameplates with aggro colors, or both. The full layout also restyles bags, chat, the minimap, and Blizzard windows. | [1.0.56 Beta 1](releases/dakui/1.0.56-beta.1.md) | `/dakui install` |
| [BG Info](docs/BG-Info.md) | Share objective timers during battlegrounds, review saved scoreboards, and compare win rates and honor per hour by map. | [0.2.2](releases/bginfo/0.2.2.md) | `/bginfo` |
| [Dak Auto List](DakAutoList/README.md) | Check bag items against live auctions and Auctionator history. Preview prices, keep crafting stock and post each approved auction with a click. | [0.1.0 Beta 2](releases/autolist/0.1.0-beta.2.md) | `/dal` at an auctioneer |

## Install from source

1. [Download the source ZIP](https://github.com/dakdakdev/WoW-Forever-Addons/archive/refs/heads/main.zip), extract it and open the folder inside.
2. Exit WoW. Copy your choice of **DakUnitFrames**, **BGInfo** and **DakAutoList** into `World of Warcraft/_forever_/Interface/AddOns/`. For PTR testing, use the PTR client’s AddOns folder.
3. Check that `DakUnitFrames/DakUnitFrames.toc`, `BGInfo/BGInfo.toc` or `DakAutoList/DakAutoList.toc` sits directly under AddOns. On upgrades, replace only the addon folders and keep your SavedVariables.
4. Enable the addons at character select. Dak UI leaves the Blizzard layout in place until you apply an installer choice. Use `/bginfo demo` to explore sample matches. Run the same command again to exit the demo.

Dak UI works without Auctionator or OpenMap. Some price estimates require you to browse the auction house or visit a vendor. BG Info runs independently of DBM. A tilde marks an estimated timer.

## Build and test

Use Python 3.12 from the repository root. The ZIP builder uses the standard library and writes separate installable archives to `dist/`. Pass `dakui`, `bginfo` or `autolist` to build one addon.

```sh
python3 tools/build.py
python3 tools/test_build.py
```

The [test workflow](.github/workflows/check.yml) runs simulated game events against the source and packages. To reproduce the checks on Linux x86-64 with Python 3.12, use a fresh virtual environment.

```sh
python3 -m venv .venv
. .venv/bin/activate
python -m pip install --only-binary=:all: --require-hashes -r tools/requirements-ci.txt
python qa/dak_verify.py
python qa/dak_verify.py dist/DakUI-*.zip
python test_frames.py
python bgqa/test_bginfo.py dist/BGInfo-*.zip
python autolistqa/test_autolist.py dist/DakAutoList-*.zip
```

These checks run outside WoW. In-game behavior, especially during combat and on the PTR, still needs player testing. For [bug reports](https://github.com/dakdakdev/WoW-Forever-Addons/issues), include the addon version, client build, reproduction steps and first Lua error. Remove account and character details before sharing logs or screenshots.

## License and credits

Dak’s original addon code, tools and tests are available under the [MIT License](LICENSE). Each addon folder includes a copy. Keep third-party notices with the files they cover.

| Component | License and credits |
| --- | --- |
| Recipe and item data | [MIT notices for LibForeverRecipes, Recipe Registry, AllTheThings and Profit](DakUnitFrames/Media/Data-LICENSES.txt) |
| Biome metadata | [Biome Ahead, MIT](DakUnitFrames/Media/Biomes-LICENSE.txt) |
| Flight estimates | [InFlight, MIT](DakUnitFrames/TaxiRouteTimes.lua) |
| Liberation Sans Bold | [SIL Open Font License 1.1](DakUnitFrames/Media/LiberationSans-LICENSE.txt) |

World of Warcraft and its game content belong to Blizzard Entertainment. This independent project has no affiliation with Blizzard.
