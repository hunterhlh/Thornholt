# Thornholt: Chronicles of the Colonies

![Thornholt in 3D: village, villagers close up, autumn, winter and the trader's ship](docs/preview-3d.png)

<p align="center"><img src="docs/shop.gif" width="300" alt="The Royal Treasury shop opening"></p>

A medieval colony builder for phones, made in Godot 4.6, shown in 3D from a fixed Keflings-style camera angle. You are the King's hand, sent to settle wild lands beyond the sea. Raise a castle in each land to claim it for the Crown, then sail on to the next. Every land is harsher than the last.

iOS bundle ID: `com.hunterhlh.hearthvale` (kept from the game's working title).

## Run it

1. Open Godot 4.6.1 or newer, choose **Import**, and pick this folder's `project.godot`.
2. Press **F5**. On desktop, the mouse acts as a finger and the scroll wheel zooms.
3. To get it on your phone, see "TestFlight" below. The project is portrait, touch-first, and uses the Compatibility renderer.

## TestFlight (iOS, no Mac needed)

`.github/workflows/testflight.yml` builds the game on a GitHub-hosted Mac and uploads it to TestFlight on every push to `main`. You can also start it by hand from the Actions tab.

One-time setup:
1. In App Store Connect, create the app with bundle ID `com.hunterhlh.hearthvale`.
2. Add 3 repository secrets under Settings → Secrets and variables → Actions:
   - `ASC_KEY_ID`: your App Store Connect API key ID. Use an Admin key, so Xcode can manage signing in the cloud.
   - `ASC_ISSUER_ID`: shown above your keys in App Store Connect → Users and Access → Integrations.
   - `ASC_KEY_P8`: the full text of the `.p8` key file, including the BEGIN and END lines.
3. Push. The build number is the workflow run number, so every build is unique. After Apple finishes processing (about 5–30 minutes), the build appears in TestFlight.

The iOS export settings live in `export_presets.cfg`: Team G2FB4HUCCR, iPhone, portrait, with the app icon taken from `assets/icon_1024.png`.

## How to play

- **Tap a villager** to open their info bar: name, age, job, what they're doing right now with a progress bar, what they're carrying, and any request. Tapping never interrupts their work. Tap anywhere else to close it. Use < > to flip through villagers, or Follow to keep the camera on them.
- Every villager has a **job badge** over their head, with a green ring that fills as they finish the current task.
- **Camera:** drag (with a little momentum) and pinch to zoom, from close-up all the way out to the whole island.
- **Drag a villager** onto something to give them work. A tree makes them a woodcutter, a rock a quarryman, a bramble a forager, the water a fisher. A blueprint makes them a builder. The sawmill or mason's yard makes them a craftsman. A wheat field makes them a farmer. A deer makes them a hunter. A watchtower makes them a knight. A body makes them a gravedigger.
- **Build**: tap Build, pick a building, drag the blueprint into place, tap **Place**, then drag villagers onto it.
- **Food**: everyone eats 2 food at dawn. If the larder runs dry they fall back on raw venison and grain. After a second hungry dawn, villagers start dying.
  - **Bread**: wheat fields grow wheat, not food. A miller at the stone mill (a windmill whose sails spin faster while it works) grinds 2 wheat into 2 flour, and the bakery bakes 1 flour into 2 loaves.
  - **Hunting**: red deer and stags graze in the wilds. Drag a villager onto a deer to make them a hunter. Hunters stalk close, draw the bow and bring home 3 venison (and sometimes miss, sending the deer bolting). Deer startle if other villagers wander near. The smokehouse turns 1 venison into 2 jerky. Fresh herds wander in from the edge of the map now and then.
  - Fishing and brambles still give food directly.
- **Death and burial**: villagers can die from hunger, wolves, outlaws, raiders, lightning, frost and fever. Bodies stay where they fall. Each dawn, every unburied body hurts everyone's spirits. Drag someone onto a body to bury it. With a graveyard, they carry it there for a proper burial (bigger morale boost). Without one, they dig a grave on the spot.
- **Knights**: post up to 2 knights per watchtower. They make wolves, outlaws and raiders far less deadly.
- **Long days**: an in-game day is about 4 minutes at 1x.
- **Forests don't grow back.** A felled tree is gone for good, so woodcutters have to walk further out as the land is cleared. Every land holds well over the timber needed for its castle, with the outer woods far from the manor.
- **Campaign**: finishing the castle claims the land and founds a colony. Then sail on with 5 settlers. Later lands have fewer trees near the manor, fewer brambles and less stone, slower bramble regrowth, less starting food, more frequent and nastier events, and a pricier castle. The biome cycles through meadow, autumn vale, highland moor and winter march. If every settler dies, you can send new settlers to try that land again.
- **Seasons**: every land cycles spring, summer, autumn and winter (3 days each).
  - Crops grow fastest in summer and not at all in winter, when the ground is frozen.
  - Brambles stop regrowing in winter, and fishing is slower.
  - Each winter dawn, hearth fires burn firewood (more in northern lands). Without it, everyone suffers, and the old and young may freeze.
- **Families**: happy, well-fed villagers marry. Couples with room in a cottage have babies.
  - Children play and can't work until they come of age at 8.
  - Adults age slowly. Elders past 55 work a little slower, and eventually die of old age.
- **Requests**: now and then a villager asks for something, such as a well, a cottage, a full larder, firewood, fish, bread, venison or a knight. Tap a villager with a gold "!" to see it. Grant it before it expires for gold, cheer, and an inspired villager who works faster for a day.
- **Trading**: build a dock on the shore. Every couple of days a trader's cog moors there for about a day. Tap the dock to sell goods for gold, buy what you lack, or buy passage for 2 new settlers. The castle needs gold too, and traders drive a hard bargain: goods sell cheap and buying costs a lot, so gold takes some saving.
- **Speed**: II and 1x are free. 2x and 4x unlock for 30 minutes per rewarded ad, or forever with the Royal Hourglass. The game saves automatically.

## Money and retention

All of this lives in `scripts/monetize.gd`. Purchases and streaks are saved separately from the village, so they survive a new campaign.

| Feature | How it works |
| --- | --- |
| Fast speed | 1x is free. A rewarded ad unlocks 2x and 4x for 30 minutes. The Royal Hourglass ($2.99) unlocks them forever. |
| Royal Treasury (shop) | Founder's Chest $1.99 (one time), Royal Hourglass $2.99, No Ads $3.99, and gold packs at $0.99, $4.99 and $9.99. Open it from Menu, or by tapping the gold counter. Includes Restore Purchases. |
| Rewarded ads (optional) | 30 min fast speed, finish a building instantly (not the castle), signal a trader early, double the daily reward, double the "while you were away" haul. No Ads owners get these free without watching. |
| Interstitial ads | Only at natural breaks (closing an event card, sailing to a new land). At most one every 8 minutes, none in a player's first 10 minutes, never for No Ads owners. |
| Daily tribute | 7-day login calendar (gold, food, a speed boost, settlers on day 7). Missing a day resets the streak. |
| Daily tasks | 3 random goals a day (chop, fish, build, bury, trade, have a baby...) that pay gold. |
| While you were away | Gatherers, fishers and farmers keep working at a quarter of live pace while the app is closed, capped at 3 hours. |

Right now ads and purchases run in **test mode**: a fake 5-second ad screen, and purchases that always succeed. That lets you tune everything before signing up for anything.

## Going live (ads and purchases)

1. **Store accounts**: Apple Developer ($99/yr) and Google Play Console ($25 once). Create in-app products with exactly these ids:
   - `hv_hourglass` and `hv_noads`: non-consumable
   - `hv_starter`: non-consumable
   - `hv_gold_s`, `hv_gold_m` and `hv_gold_l`: consumable
2. **Purchases**: install the official Google Play Billing plugin for Godot 4 (Android) and an iOS StoreKit plugin. Then fill in `_has_real_store`, `_real_purchase` and `_real_restore` in `monetize.gd`. Only call `_grant(id)` after the store confirms the purchase.
3. **Ads**: make an AdMob account with one rewarded unit and one interstitial unit. Install a Godot 4 AdMob plugin, then fill in `_has_real_ads`, `_real_rewarded` and `_real_interstitial`.
4. **Compliance**:
   - Add a privacy policy URL.
   - On iOS, show Apple's App Tracking Transparency prompt before personalized ads.
   - Set the age rating, and don't mark the app as made for kids. Ad-supported kids' apps have much stricter rules.

## Code map

| File | What's in it |
| --- | --- |
| `scripts/defs.gd` | Buildings, costs, lands, names, events, goals (easy to tweak) |
| `scripts/game.gd` | Map generation and difficulty, villager AI, jobs, seasons, families, requests, trading, death and burial, campaign, input, saving |
| `scripts/world3d.gd` | The 3D world: camera, lighting, day/night, seasons, syncing everything to the game state |
| `scripts/w3d/*` | Procedural 3D models (buildings, villagers, nature, terrain, ship) and shaders |
| `scripts/painter.gd` | 2D art for UI icons, event cards and overlays (speech bubbles, hand cursor) |
| `scripts/ui.gd` | HUD, build menu, event cards, campaign screens, title |

Test hooks: `godot --headless --path . -- --autotest` runs a scripted playthrough of the whole campaign and prints results. `-- --shots` saves screenshots to the user data folder (it needs a display).

Fonts: Cinzel and Alegreya (SIL Open Font License, see `assets/*-OFL.txt`).

## Status

Playable prototype. It has been tested in Godot 4.3 on desktop and with scripted headless playthroughs, but not yet on a physical phone. Ads and in-app purchases run in test mode until the store and AdMob plugins are wired up (see "Going live").
