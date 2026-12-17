# Battlegrounds Open · Season 15

[简体中文](README.md) | **English** · [Download S15 source ZIP](https://github.com/lingfengguo70-jpg/battlegrounds-open/archive/refs/heads/S15.zip) · [Godot 4.7.2](https://godotengine.org/download/archive/4.7.2-stable/)

Play offline against seven AI opponents or watch an eight-player AI match. This unofficial adaptation of [Season 15, patch 37.2](https://hs.blizzard.cn/news/24316976/index.html) builds on [ctyyytc’s Battlegrounds Open v15.0.0](https://github.com/ctyyytc/battlegrounds-open/tree/v15.0.0). Thanks to the original maintainer for sharing the source.

## Run from source

1. Extract the S15 source ZIP into a new folder, or select the `S15` branch in your Git clone.
2. Import [project.godot](project.godot) in Godot 4.7.2. Wait for the first import to finish, then press **F5**.
3. Select **开始游戏** (Start Game). Pick a hero from the full roster or choose one of three. Select **AI 对战** to watch a match.

The built-in content uses card IDs, placeholder artwork and Chinese gameplay summaries. Hover over a card in the Tavern or encyclopedia for its effects. You can start playing immediately.

## December 17, 2026 update

- **Future Fighter** now stacks. Two regular copies reduce the next Battlecry minion's cost by 2 Gold. One golden copy reduces each of the next two by 1 Gold. Discounted minions show the payable price.
- **Twice as Nice** now lets you thaw all individual offers by freezing and unfreezing the Tavern. Keeping the entire row without a refresh no longer creates an extra copy. Tier 6 and 7 refills leave room for a copy, and copies from Chillmere Mosaic also cost 1 Gold.
- **Shop discounts** from multiple Hostile Hagglers stack. The Battlecry trinket recognizes crafted Undead with Battlecry. Buying a Tavern spell with Health preserves the next spell's Gold discount.
- **Cunning Chameleon** now activates directly for 2 Gold once per turn. It discovers a Deathrattle minion and copies its Deathrattle until the next turn. The golden version offers two successive picks. You can save between picks. An empty pool costs no Gold.
- **Evolution** now uses the actual Tier of a crafted Undead and preserves its stats. Loading a save clears obsolete components that could block the new minion’s ability.
- **Trinkets** from random replacements now follow the seasonal rotation. Saved Mystery Cube offers skip retired options.
- **Turn completion and standings** now account for pending wheel results and AI Hero Power choices. Combat self-damage from a repeated Battlecry now counts toward placement, including when the final two players die in the same round.
- **Card descriptions** include 77 revised Chinese entries covering activation costs, golden effects, chest timers and attack triggers.

[Previous update](https://github.com/lingfengguo70-jpg/battlegrounds-open/blob/35156bad47a6b16fbc2fdaef88a1c769f7c2c6b1/README.en.md)

## Match controls

| Action | How it works |
| --- | --- |
| Timewarped Tavern | Visit on turns 6 and 9 with 2 Chronum per visit. |
| Combat replay | Press Space to pause or resume. While paused, use ← / → to step through events. Click the speed control for 1× or 2×. |
| Wheel history | Select 转盘 in the Tavern to inspect results, multipliers and stat transfers. |
| Saves | The game saves after mandatory start-of-turn choices resolve. You can also save manually during recruitment. |

New solo matches using a matching 37.2 numeric profile use an updated recruitment strategy for all seven opponents. It weighs triples and team synergy. Default values, text-only packs, older saves and spectator mode use the previous strategy.

## Resource packs and saves

Keep your own licensed resource pack outside the project. Under **资源包** (Resource Packs), select **安装资源包…** (Install) and open its `pack.json`. Only one pack can be active at a time. [Resource pack format](RESOURCE_PACKS.md)

This branch stores saves and installed packs in its own `battlegrounds-open-s15-draft` user directory. On Windows, open `%APPDATA%\battlegrounds-open-s15-draft` in File Explorer. **Keep the same numeric profile when resuming an earlier save.** Changing text or images alone preserves the numeric profile.

## Verification and licensing

The development project passed 84 regression suites with 22,340 checks in Godot 4.7.2. Separate checks covered quotes, charges and undo for 257 minions and 73 spells with two Future Fighters, plus public build import, startup and loading previous saves. Some trigger interactions are inferred from published rules and simulators.

This free, unofficial project uses artwork from the upstream public manifest. Players supply their own external resources. Blizzard Entertainment has no affiliation with this project. Third-party rights remain with their owners. Redistribution of new implementations and data is still under review. Please direct S15 issues to this fork.

[File checksums](PUBLIC_FILES.json) · [MIT license](LICENSE) · [Artwork](ASSET_LICENSES.md) · [Third-party notices](THIRD_PARTY_NOTICES.md)
