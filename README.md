# Companion Jobs · 友军干活

**Project Zomboid Build 42 mod — 让 Bandits 2 的友军 NPC 自己找活干。**
Your friendly NPCs (Bandits 2) now work around your base on their own: chop trees, water crops, fish, forage, clean blood, refuel generators, haul loot home and guard posts.

[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)
![PZ](https://img.shields.io/badge/Project%20Zomboid-B42-blue)
![Bandits](https://img.shields.io/badge/Requires-Bandits%202-orange)

![poster](poster.png)

---

## Features

- **Right-click a recruited companion → 工作设置 (Job Settings)** and pick a job. The companion keeps working until you change it.
- **Work area**: the job is assigned where *you* stand; the NPC searches jobs within 30 tiles and walks back if it strays.
- **Auto mode** (`自动找活`): generator → farm → fertilize → cleaning → chopping → hauling → fishing → foraging → campfire watch, falling back to patrolling the work area.
- **Tool logistics**: when you assign a job while standing nearby, the needed tool is moved from your inventory to the NPC's (and `取回工具` gives it back). Missing tools are announced in chat.
- **Hauling**: the NPC loots nearby containers, walks back to a storage container inside the work area and stores the loot.
- **No grudges**: player friendly-fire no longer turns companions (or witnesses) hostile — see below.
- **Status panel**: right-click a companion → **查看伤势与当前状态** shows health, endurance, fatigue, weapons, every injured body part (bleeding/bandaged) and the job it is currently doing.
- **Night campfire watch**: from 20:00 to 04:00 the NPC tops up and lights every campfire, fireplace and barbecue within 30 tiles of the base — once per night, by lighting existing fires only (never spawning new ones).
- **Unattended servers**: dedicated servers keep running companion jobs with zero players online (as long as the world does not pause).
- Combat still takes priority: hostile zombies/nearby enemies are handled by the native Bandits AI before any job.

### Jobs / 工作

| Job | 工作 | Needs | What it does |
|---|---|---|---|
| `auto` | 自动找活 | — | Picks any available job (generator → farm → fertilize → clean → chop → haul → fish → forage → campfire watch), otherwise patrols the work area |
| `chop` | 伐木 | axe / any `CHOP_TREE` tool | Walks to a tree, chops it down (drops logs) |
| `farm` | 种田浇水 | watering can | Waters crops below 100% (refills at a water source) |
| `fertilize` | 给地施肥 | fertilizer (`Base.Fertilizer`) | Fertilizes crops with fewer than 2 doses (fetches fertilizer from a nearby container) |
| `fish` | 钓鱼 | — | Finds water within range, fishes (chance of a catch) |
| `forage` | 觅食 | — | Forages berries/mushrooms/twigs in forest/grass/farm zones |
| `clean` | 打扫血迹 | broom + bleach | Cleans blood in the work area |
| `generator` | 维护发电机 | gas can (+ scrap for repairs) | Refuels, repairs, starts a generator |
| `haul` | 拾荒搬运 | a container in the work area | Loots nearby containers, stores loot at base |
| `guard` | 巡逻守卫 | — | Patrols / holds the work area (or a guard post in single player) |
| `follow` | 跟随我 | — | Back to vanilla companion behaviour |

## Requirements

- Project Zomboid **Build 42.22+** (single-player).
- [Bandits 2](https://steamcommunity.com/sharedfiles/filedetails/?id=3268487204) (workshop id `3268487204`) — the NPC framework. Also works with Bandits Creator.
- No other dependencies; no changes to vanilla files.

## Installation

1. Download `CompanionJobs.zip` from the [latest release](../../releases/latest) (or clone this repo).
2. Extract the `CompanionJobs` folder into your local mods directory:
   - Windows: `C:\Users\<you>\Zomboid\mods\`
   - Linux: `~/.zomboid/mods/`
   - macOS: `~/Zomboid/mods/`
3. Check the result — Build 42 only scans **versioned** local mod folders, so the path must be:
   `...\Zomboid\mods\CompanionJobs\42.22\mod.info` (plus the empty `common\` folder next to `42.22\`).
   A plain `CompanionJobs\mod.info` (Build 41 layout) is silently ignored by B42.
4. Start the game → **Mods** → enable **Companion Jobs (友军干活)**. Bandits 2 must also be enabled.
5. Load a save (existing saves work; the mod only hooks Bandits' Lua). Newly copied mods only appear after a game restart.

## Publishing to Steam Workshop (in-game)

Build 42 publishes whatever sits under `%UserProfile%\Zomboid\Workshop\<ItemFolder>\`, in the same layout the bundled `ModTemplate` uses:

```
Zomboid/Workshop/CompanionJobs/
├── workshop.txt                    # Steam item metadata (version/title/description/tags/visibility)
├── preview.png                     # workshop preview image
└── Contents/mods/CompanionJobs/
    ├── 42.22/mod.info               # + poster.png + media/lua/...
    ├── 42.22/poster.png
    ├── common/                      # required sibling of the version folder
    └── poster.png                   # mod-list icon fallback
```

`workshop.txt` follows the template format (`version=1`, one `description=` line per paragraph, `tags=`, `visibility=public`). Launch the game → main menu **Workshop** → select `CompanionJobs` → publish/update. Subscribers receive `workshop/content/108600/<id>/mods/CompanionJobs/42.22/mod.info`, which matches the folder layout Bandits 2 itself uses.

## Usage

1. Recruit a companion first — e.g. right-click a friendly wanderer with Bandits and choose **Join Me!**, or spawn one with Bandits Creator.
2. Right-click the companion → **工作设置** → pick a job.
3. Optional: walk to the spot you want as the work area and use **在此设置工作区** (assigning a job already does this).
4. Want your tools back? **取回工具**. Want it to stop? Choose **跟随我**.

## Vehicle follow

Vanilla Bandits 42.x has the "enter the car with the player" code commented out, so companions are left behind when you drive off. This mod re-implements it for companions that are in **跟随我** mode:

- Player gets into a vehicle → the companion walks to it and takes a free seat (`enterVehicle`), preferring the passenger seats.
- Player gets out → the companion gets out too.
- Companions that have a job (chop/farm/auto/...) stay at their work area and do **not** follow into the car.
- Toggle per companion: right-click → **工作设置** → **上车跟随：开/关** (also `FJ.SetVehicleFollow(bandit, false)`). Default is on; disable globally with `FJ.VehicleFollow = false` in [`42.22/media/lua/shared/FJ_Defs.lua`](42.22/media/lua/shared/FJ_Defs.lua).

## Fighting from the car

Vanilla Bandits skips all AI for seated companions, so a passenger would just sit there while zombies chew on the car. This mod runs its own light combat loop for **friendly companions riding as passengers**:

- Any zombie within ~20 tiles → the companion **opens the window** of their seat.
- With a loaded firearm it fires at the nearest target, reusing Bandits' own muzzle flash, projectile and line-of-fire handling; the gunshot sound and ammo count are updated exactly as on foot.
- Empty magazine → the companion reloads automatically (magazine / loose-ammo bookkeeping mirrors `ZALoad`/`ZAUnload`), then racks and keeps firing.
- No gun or no ammo → a line of dialogue every ~15 s instead of silence.
- Window closes again once the area is clear; it is also closed when the companion leaves the vehicle.
- The driver seat (seat 0) never shoots, so a companion in the driver seat won't spray past the player.

Disable with `FJ.Vehicle.Combat.ENABLED = false` in [`42.22/media/lua/client/FJ_VehicleCombat.lua`](42.22/media/lua/client/FJ_VehicleCombat.lua).

## Giving items and weapons

Bandits' AI never looks at the NPC's actual inventory when fighting: it reads `brain.weapons` (primary / secondary / melee slots, each with `name`, `bulletsLeft`, `magCount`, ...). That is why a companion given a gun by hand still swings its fists. This mod adds a full hand-over flow:

- Right-click a companion → **给予物品/武器** → **武器** lists every weapon in your inventory; **其他物品** lists everything else.
- Giving a firearm registers it in the right slot (**HANDGUN → secondary**, rifles/shotguns → primary) with a real magazine loaded, and transfers up to 5 matching magazines and 3 ammo boxes into the NPC's backpack.
- Giving a melee weapon writes it to the **melee** slot. The AI keeps a loaded gun in hand and falls back to the melee weapon when the gun runs dry (`Bandit.GetBestWeapon` order: loaded primary → loaded secondary → melee).
- **补给弹药/弹匣（自动）** tops up any gun the companion already owns: matching magazines go straight into the slot's `magCount`, loose ammo boxes into `ammoCount`.
- Ammo that does not fit the gun (wrong calibre) stays with you.

Practical consequence: give a companion a pistol + a couple of magazines and it will shoot hostile bandits and zombies on its own, on foot and from a car window.

## No grudges on friendly fire

Vanilla `BanditPlayer.CheckFriendlyFire` marks every friendly NPC that sees you hit a companion as `hostileP` and switches them to the hostile program. This mod wraps that function: when the attacker is a real player, the call returns immediately — no hostility, no witnesses turning on you, while NPC-vs-NPC and hostile-bandit logic stay untouched.

Disable it by setting `FJ.NoHate = false` in [`42.22/media/lua/client/FJ_NoHate.lua`](42.22/media/lua/client/FJ_NoHate.lua).

## No panic from friendly NPCs

Bandits NPCs are `IsoZombie` subclasses, so the vanilla "zombies nearby = panic" rule treats your own companions as a threat — standing next to a recruited NPC used to fill the panic bar. Bandits ships a `PanicHandler` for this, but it is disabled (`BanditPlayer.lua:146` returns immediately and its registration at `:223` is commented out).

This mod enables an equivalent handler in `FJ_Calm.lua`: while the only characters within your panic radius are friendly bandits, the panic increase rate is set to 0 and current panic is cleared. A real zombie or a hostile bandit restores normal panic immediately. Disable with `FJ.NoFriendlyFear = false`.

## Status panel

Right-click a companion → **查看伤势与当前状态** opens a panel with its name, current job and action (plus target coordinates), work area, health/endurance/fatigue, weapons and ammunition, and a per-body-part injury list (bleeding in red, bandaged in green). In multiplayer the numbers come from the server (`Status` → `StatusData`), in single player the panel reads the NPC directly.

## Night campfire watch (20:00 → 04:00)

Between 20:00 and 04:00 every companion first checks for fires around the base (30 tiles): B42 campfires (`SCampfireSystem`), fireplaces (`IsoFireplace`) and barbecues (`IsoBarbecue`). If a fire has less than ~240 fuel or is unlit, the NPC walks over, tops it up to 360 and lights it — **existing objects only**, so it cannot burn the base down by spawning fire on a random tile. Each fire is serviced at most once per in-game night. During the day the same companions patrol the work area instead.

## Unattended servers

With `server.NoPauseWhenEmpty` (or any server that keeps ticking with zero players), the server brain keeps running: companions patrol, guard the base, fertilize crops, service campfires and fix generators even when nobody is connected. The server only skips the "Hello" handshake broadcast while no player is online.

## Multiplayer and dedicated servers

Bandits' stock AI lives entirely in client Lua (`BanditUpdate.lua`), so on a dedicated server nobody runs companion logic — and the client that happens to be nearest would otherwise drive NPCs it may not even see. This mod moves job decisions and resource calculation to the **server**.

- Install this mod on **both** the server and the clients (same version).
- The server sends `CompanionJobs: Hello` on join; when a client sees it, the client stops planning locally and the vanilla bandit brain is frozen.
- The server scans the work area, picks a job, walks the NPC with server-side pathfinding and applies the result authoritatively: watering plants through `SFarmingSystem`, fertilizing crops, refuelling generators, chopping trees with `WeaponHit`, cleaning blood, looting/storing items, fishing/foraging rolls, patrolling the work area and servicing campfires/fireplaces at night.
- The server keeps working with no players online (unattended servers) — NPCs patrol, guard, fertilize and tend fires by themselves.
- In multiplayer the job menu, recruit/dismiss, give item/weapon, ammo supply, work-area move and the status panel are sent as commands (`SetJob` / `SetHome` / `Recruit` / `Dismiss` / `Give` / `GiveAmmo` / `Status`). Vehicle-follow and tool-reclaim stay single-player only.
- If the server does **not** have the mod installed, clients fall back to vanilla behaviour (single-player logic still works when hosting a local world).

## Troubleshooting

- **Nothing happens after assigning a job** — make sure the NPC is an actual recruited companion (vanilla Bandits menu shows *Leave Me!* for it), and check `%UserProfile%\Zomboid\console.txt` for lines starting with `[CompanionJobs]`.
- **"缺少斧头" keeps appearing** — the NPC has no chopping tool: put an axe in your inventory, stand within ~12 tiles and re-assign the job, or use *取回工具* then re-assign.
- **No water / no crops** — the work area is too far from water or farmland; move there and use **在此设置工作区**.
- **Menu missing** — check `console.txt` for `[CompanionJobs] 右键菜单 hook 已触发`. If it never prints, another mod is swallowing the context menu; if it prints but no submenu appears, the clicked NPC is not a friendly bandit.
- **Multiplayer: NPC does nothing** — the server must have this mod installed too (look for `[CompanionJobs] server brain loaded` in the server console) and the player must have assigned a job after recruiting.

## Known limitations

- Single-player and dedicated-server play: the server runs job logic in MP, single-player keeps the local planner. Client-side vehicle follow, in-car combat and tool reclaim are SP-only.
- Job animations are approximate — zombie animation sets have no dedicated chop/fish/forage states, so the NPC may look idle while working; the logic still runs. On a dedicated server NPCs are walked by server pathfinding, so the client sees normal walking only.
- Loot/haul excludes the storage container itself and keeps tools/consumables in the NPC's inventory.
- Campfire watch only services fires that already exist near the base; it never creates a new fire on the ground.
- UI text is localized through the game's own translation loader (`media/lua/shared/Translate/{EN,CN,CH}/CompanionJobs.json` + `getText`), so it follows the game language: English UI for `EN`, Simplified for `CN`, Traditional for `CH` and any other language code (falls back to Traditional). Hard-coded CJK text in Lua files does not render in B42 — it shows up as random glyphs — which is why the mod ships JSON translation files instead of literal strings.

## Repository layout

```
CompanionJobs/
├── 42.22/                       # B42 version folder (required by the B42 mod loader)
│   ├── mod.info                 # mod metadata (requires Bandits2)
│   ├── poster.png               # workshop poster
│   └── media/lua/
│       ├── shared/
│       │   ├── FJ_00_Lang.lua   # getText wrapper + English fallback strings
│       │   ├── FJ_Defs.lua      # state, job registry, inventory helpers
│       │   ├── FJ_Sensors.lua   # work-area scan + cache (trees/crops/water/...)
│       │   ├── FJ_Jobs.lua      # job planner (auto priority, cooldowns)
│       │   ├── FJ_Actions.lua   # custom ZombieActions (chop/fill/water/fertilize/clean/store)
│       │   └── Translate/
│       │       ├── EN/CompanionJobs.json   # English UI strings
│       │       ├── CN/CompanionJobs.json   # Simplified Chinese
│       │       └── CH/CompanionJobs.json   # Traditional Chinese (game default fallback)
│       ├── client/
│       │   ├── FJ_Hooks.lua     # wraps ZombiePrograms.Companion[.Guard].Main
│       │   ├── FJ_Menu.lua      # right-click job menu (SP local, MP server commands)
│       │   ├── FJ_Net.lua       # server→client notifications + status data
│       │   ├── FJ_NoHate.lua    # friendly-fire forgiveness patch
│       │   ├── FJ_Vehicle.lua   # follow companions into/out of vehicles
│       │   ├── FJ_VehicleCombat.lua # in-car windows + shooting for passengers
│       │   ├── FJ_Give.lua      # hand weapons/items to a companion, ammo supply
│       │   ├── FJ_Status.lua    # "injuries and current state" panel
│       │   └── FJ_Calm.lua      # no panic from friendly NPCs
│       └── server/
│           └── FJ_ServerJobs.lua # dedicated-server brain: scan, plan, walk, act, status
├── common/                      # B42 sibling folder (kept empty)
└── dev/                         # dev-only: poster generator + headless stub tests
```

## Development

The whole mod is Lua; no build step. Validate syntax and run the headless stub tests:

```bat
for %f in (42.22\media\lua\shared\*.lua 42.22\media\lua\client\*.lua 42.22\media\lua\server\*.lua) do luac -p %f
lua dev\test_stub.lua
```

`dev/test_stub.lua` stubs the Bandits API (programs, tasks, actions) and asserts the planner's output for follow/farm/auto/guard/chop/water, the vehicle follow (walk to car / board free seat / exit), in-car combat (open window → fire → close window), handing over a pistol (secondary slot + mags transferred), handing over a melee weapon, the ammo-supply path and the friendly-fire patch. The dedicated-server brain (`FJ_ServerJobs.lua`) talks to Java classes that the stub does not emulate; it is syntax-checked only.

## Changelog

### v1.8.2
- **Job names and hints are translated when they are drawn, not when the mod loads** (`FJ.JobName(job)` / `FJ.JobHint(job)`). Building the label table at load time is a race with the translation files, and losing that race would print raw keys such as `UI_CJ_cq092` in the job menu.
- `dev/test_stub.lua` also asserts that a job label resolves through `getText` (16 checks, all passing).

### v1.8.1
- **Menu labels now really render (root cause fixed)**: the previous release only re-encoded the strings, but B42 does not render CJK characters written directly in Lua source — vanilla `media/lua` contains zero CJK string literals and every Chinese workshop mod keeps Chinese in comments only. All in-game text is now fetched with `getText("UI_CJ_...")` from `media/lua/shared/Translate/{EN,CN,CH}/CompanionJobs.json` (141 strings each), which is the same pipeline the vanilla UI uses. Result: correct Traditional Chinese under `CH`, Simplified under `CN`, English under `EN`, Traditional as the fallback for other languages.
- **Companions no longer loop the "shrug" animation**: when a companion had no master (or the server brain had not greeted the client yet), vanilla `ZombiePrograms.Companion.Main` returned a `Time`/`Shrug` task every tick, so the NPC raised and lowered its arms forever. The wrapper now detects a plan that consists only of shrug tasks and replaces it with a normal idle task; the multiplayer path likewise returns an idle task instead of an empty task list.
- **Panic clearing is throttled**: the panic stat is only written when the value is actually above zero.
- `dev/test_stub.lua` gains a `getText` stub, loads `FJ_00_Lang.lua`, and asserts the no-master path returns an idle task (15 checks, all passing).

### v1.8.0
- **Traditional Chinese UI text (fixes garbled menu labels)**: all in-game strings were converted to 繁體中文 (`s2twp`). Hard-coded Simplified strings rendered as random glyphs / `?` under the game's `CH` (Traditional) font set, because the B42 Simplified font lacks many glyphs — the right-click menu showed `i?/fh`-style garbage. Menus, job names, hints, chat lines and the status panel now display correctly when the game language is 繁體中文.
- **Panic patch also clears accumulated panic** (not just the increase rate), matching Bandits' disabled `PanicHandler`: standing next to a friendly companion no longer keeps the panic meter rising or stuck.
- `dev/test_stub.lua` updated for the 6-frame panic tick (15 checks, all passing).

### v1.7.1
- **Fix console error spam in multiplayer**: `FJ_Calm.lua` called `IsoPlayer:getSeeNearbyCharacterDistance()`, which does not exist in Build 42 (it was a B41 method). The failing per-frame `pcall` threw `Object tried to call nil in pcall` on every player update, flooding `console.txt` with stack traces. The panic radius is now a fixed 12 tiles, the patch runs every 6th frame, and every optional engine call is existence-checked before use.

### v1.7.0
- **Unattended servers**: the server brain no longer skips work when nobody is online — companions keep patrolling, guarding, fertilizing and maintaining the base (only the `Hello` handshake is limited to online players).
- **Fertilizing job** (`fertilize` / 给地施肥): crops with fewer than 2 fertilizer doses get fed, and the NPC walks to a nearby container to fetch `Base.Fertilizer` when its backpack is empty. Uses `SFarmingSystemCommands.fertilize` on servers and `CFarmingSystem` in single player.
- **Patrol guard**: the `guard` job now patrols the work area (random waypoints, short pauses) instead of standing still; an offline master also makes a `follow` companion patrol instead of idling.
- **Night campfire watch**: 20:00–04:00 the NPC tops up and lights every campfire / fireplace / barbecue within 30 tiles (max once per night, existing objects only).
- **Status panel**: right-click → **查看伤势与当前状态** shows health, endurance, fatigue, weapons, per-part injuries and the current action (server-provided in MP).
- Mod author metadata is now **tankaochaiyu** (mod.info / README / LICENSE / workshop.txt).

### v1.6.0
- **Server-authoritative multiplayer**: jobs, resource checks and NPC movement now run on the dedicated server (`FJ_ServerJobs.lua`): the server scans the work area, picks the job, pathfinds the NPC and applies effects (watering via `SFarmingSystem`, generators, chopping, cleaning, looting/storing, fishing/foraging, guarding). Clients stop planning locally when the server announces itself (`CompanionJobs: Hello`) and the right-click menu sends commands instead of running logic.
- Multiplayer menu now supports recruit/dismiss, job assignment, work-area placement, giving items/weapons and ammo supply through server commands (`SetJob`/`SetHome`/`Recruit`/`Dismiss`/`Give`/`GiveAmmo`).
- Single-player behaviour is unchanged (local planner, vehicle follow, in-car combat, tool reclaim).

### v1.5.1
- Hardening for the workshop release: panic patch and menu logging are now pcall-guarded (a bad frame logs once instead of spamming the console), panic radius falls back to 12 tiles if the engine call is unavailable, and item names in the diagnostic log are nil-safe.

### v1.5.0
- **No panic from friendly NPCs**: Bandits NPCs inherit from `IsoZombie`, so vanilla panic treated companions as zombies. `FJ_Calm.lua` now zeroes the panic increase rate and clears panic while only friendly bandits are nearby (real zombies / hostile bandits restore normal panic).
- Right-click menu now works on **any friendly bandit** — non-recruited ones get *招募为同伴*, recruited ones get the full job menu. Added a one-time diagnostic log.

### v1.4.0
- **Give items and weapons** by right-clicking a companion: firearms are registered in the primary/secondary slot with magazines/ammo boxes, melee weapons go to the melee slot, and *补给弹药/弹匣（自动）* refills guns the companion already owns. Companions can now actually shoot (on foot and from a car), not just swing melee weapons.

### v1.3.0
- In-car combat for passengers: opens the seat window when enemies are near, shoots with the companion's firearm (muzzle flash, projectile, line of fire, ammo bookkeeping, auto reload), complains when out of ammo, closes the window when clear. Driver seat excluded.

### v1.2.0
- Vehicle follow for companions in *跟随我* mode: they walk to the player's car, take a free seat, and get out when the player does. Per-companion toggle in the job menu.

### v1.1.0
- First public release: 9 jobs, work-area anchoring, tool supply/reclaim, haul-to-storage loop, guard posts, friendly-fire forgiveness.

## Credits

- [Bandits 2](https://steamcommunity.com/sharedfiles/filedetails/?id=3268487204) by **Slayer** — the NPC framework this mod extends.
- Bandits Creator — companion/clan editor used for testing.
- Inspired by [WorldItemsManager](https://github.com/ra1nyxin/WorldItemsManager) for B42 mod structure conventions.
- Companion Jobs is maintained by **tankaochaiyu**.

## License

MIT — see [LICENSE](LICENSE).
