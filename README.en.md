# Battlegrounds Open · S15 development branch

[简体中文](README.md) | **English**

An unofficial battlegrounds gameplay implementation built with Godot 4.7. This repository contains a runnable source project: game code, functional data, resource interfaces, and project-authored placeholder images, UI artwork, and effects.

The maintainer shares this project free of charge. It is not affiliated with, partnered with, or endorsed by Blizzard Entertainment. The repository does not include original game artwork, original card descriptions, private resource packs, or download links to those materials. Compatibility IDs connect functional data and do not grant rights to third-party assets or trademarks. Resource packs are supplied separately; users must prepare local files they have the appropriate rights to use.

## Season 15 (37.2)

This branch builds on [ctyyytc's v15.0.0](https://github.com/ctyyytc/battlegrounds-open/tree/v15.0.0). Use the `S15` branch and run it from source. The upstream Windows download is not a build of this branch.

### December 16, 2026 update

- **Combat order.** Losing the front minion during the opponent's attack no longer skips the next attacker. Windfury strikes share one regular turn. Immediate attacks resolve separately.
- **Timewarped Evolution.** When transforming a Beast would remove an occupied board slot, only options that immediately free space through a triple are available. If none fit, the spell stays in hand. Loading a blocked save returns invalid offers to the pool and keeps the original warband if the choice must close.
- **Magnetic.** Selling a minion with a tripled Magnetic attachment now returns the purchased components from every layer to the pool exactly once. Copies from echoes add no extra stock.
- **Trinkets and minions.** Fixed Battlecry bonuses, Dragon shields and buffs, and Whelp rewards. Repeated Battlecries count as one card played. Corrected Blood Gem and Rally triggers, including Heroic Underdog's interactions with friendly Rally effects. All-Purpose Kibble now grants 4, 8, then 12 Attack. Lurking Leviathan starts at 2 Attack, or 4 when golden, and carries accumulated growth through triples.
- **Recruitment.** Fixed a Spellcraft generation error for `BG35_MagicItem_755`. AI opponents now check board capacity before using `BG30_804` on a Beast that grants an extra slot.
- **Replay and wheel.** In solo combat, press Space to pause or resume. While paused, use the left and right arrows to step through the results. Switch between 1× and 2× speed, or review wheel outcomes, multipliers and individual stat transfers from the Tavern. This update also revises 58 Chinese gameplay summaries.
- **Opponents.** In new solo matches with the matching 37.2 numeric profile, all seven opponents use an updated recruitment strategy that considers triples and team synergy. Default values, text-only packs, older matches and spectator mode use the previous strategy.

To resume a save from the previous `S15` branch, use the same numeric resource profile. Older golden Leviathans stored only a total trigger count, which is treated as golden growth on load. New triples track growth before and after the merge separately.

The development project passed 84 regression suites with 21,690 checks on Godot 4.7.2. Separate checks on the public source covered save migration, both Timewarped Tavern visits, replay controls and wheel history.

### Other season changes

After combat replay ends or is skipped, return to recruitment immediately or wait for the five-second countdown. Pausing stops the countdown. Post-combat choices and start-of-round cards resolve in the order their sources were acquired.

Manually casting a Tavern spell updates spell memory. Hover over a related minion or trinket to see the remembered spell. The targeted transformation spell requires a manual cast. This version also adds a greater trinket that discovers a Tier 6 minion and adjusts several spells, minions, and regular Dark Gift offerings from turn 7.

## Run from source

1. Install Godot 4.7. The source smoke checks used 4.7.2 stable.
2. Import this directory's `project.godot`, wait for the initial resource import, and run the main scene. No development plugin is required.
3. The main menu supports choosing from all legal heroes or choosing one of three candidates. Install a local resource pack from outside the project through the resource-pack menu, or start with the built-in placeholder content.

You can also run `godot --editor --path . --import`, followed by `godot --path .`. On Windows, use the corresponding Godot console executable.

Without a resource pack, the game displays compatibility IDs, placeholder artwork and Chinese summaries of the mechanics. Base values can differ from those in external packs. The code defines rules, eligibility and effects.

## Resource packs and saves

Keep resource packs outside this project. Extract a separately provided pack, open the main menu's resource-pack screen, choose the install action, and select its `pack.json`. A successful installation takes effect immediately. Uninstalling and restoring defaults removes only the application's managed installation copy; it keeps the source pack and match saves. See [RESOURCE_PACKS.md](RESOURCE_PACKS.md) for the format, path requirements, and offline tools.

This branch uses its own `battlegrounds-open-s15-draft` user-data directory, separate from upstream. Saves and installed packs are written to Godot's user-data location rather than the source directory. The game saves once after all mandatory start-of-round choices finish; manual saving remains available during the round. A pack with different base numeric values prevents loading a mismatched match save. Changes to text and images do not change the numeric profile.

Opening settings does not pause the match automatically: recruitment timers and replays continue according to the current pause state. During recruitment, the last three complete actions can be undone with no usage-count limit; undo does not cross rounds, combat, or loading a save.

## Building and validation scope

A Windows export preset is provided. Building requires matching Godot export templates installed separately. The source tree does not contain the engine, export templates, executables, old Git history, or test artifacts. Development plugins, private packs, real player saves, and internal development records are excluded.

Implementation status is available in the in-game encyclopedia.

See [LICENSE](LICENSE) for the code license, [ASSET_LICENSES.md](ASSET_LICENSES.md) for built-in image licensing, and [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) for external-tool and third-party boundaries. `PUBLIC_FILES.json` lists the size and SHA-256 of every repository file except the manifest itself.

For changes specific to S15, please use this fork rather than contacting the upstream maintainer.
