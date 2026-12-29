# Releases – the playable browser version

**Play:** https://wonderpepe.github.io/WinterWar/

The game people play is the released build in the `docs/` folder, served by GitHub Pages
(Settings → Pages → Deploy from a branch → `main`, folder `/docs`). Development goes on in the
rest of the repository; the public game only changes when `docs/` is replaced with a new release.

## How a release works
1. Finish and test a milestone (all tests pass, it plays well).
2. Raise the version in `tools/setup_project.gd` (`application/config/version`, e.g. 0.1.0 → 0.2.0),
   run it, and add a line to the list below.
3. Export the web build: `godot --headless --path . --export-release "Web" export/web/index.html`
   (or in the editor: Project → Export → Web → Export Project).
   Then `python3 tools/web_download_test.py` (the page shown while the game downloads, UX10).
4. Replace the files in `docs/` with the new `export/web/` files (keep `docs/.nojekyll` and
   `docs/.gdignore`). Also keep a zip in `releases/WinterWarSumma-v<version>-web.zip`
   (not in git – it can be uploaded to itch.io too).
5. Commit ("Release v0.2.0"), tag the commit (`v0.2.0`, in GitHub Desktop: History → right-click
   the commit → Create Tag) and **Push origin**. About a minute later the link plays the new version.

Notes:
- `docs/.nojekyll` tells GitHub Pages to serve the files as they are.
- `docs/.gdignore` keeps the Godot editor from importing the exported files.
- The game is exported without threads, so no special web-server headers are needed.
- The 3D models are CC-BY 4.0: their authors are credited in the game (Credits) and in `CREDITS.md`.

## Windows build (co-op with a friend on the same network) – EX1
Co-op needs the desktop version (the browser can't host or join). The Windows build is not a
public release: it is made whenever you want to play, and given straight to the friend (USB
stick, cloud drive). It is not put on GitHub.

**Make a new build (about a minute):**
1. One time only: Editor → Manage Export Templates → Download and Install (Godot 4.7.2).
2. Project → Export → **Windows Desktop** → Export Project → keep the path
   `export/windows/WinterWarSumma.exe` → untick "Export With Debug" → Save.
   (Command line: `godot --headless --path . --export-release "Windows Desktop" export/windows/WinterWarSumma.exe`.)
3. Make a folder `WinterWarSumma` with `WinterWarSumma.exe`, `WinterWarSumma.pck` and
   `tools/windows_readme.txt` renamed to `README.txt`; zip it as
   `releases/WinterWarSumma-windows.zip` (the `releases/` folder is not in git).

Notes:
- The .exe and the .pck must stay together (the .pck holds the whole game, ~18 MB; the .exe is
  the Godot engine, ~110 MB, and only changes with a new Godot version).
- **Both computers must run the same build.** Make a fresh build before each session and give
  the friend the new zip; you can play from the editor or from the same .exe.
- The build is not signed: Windows SmartScreen says "Windows protected your PC" → More info →
  Run anyway. Windows Firewall asks the first time: tick Private networks → Allow.
- Same network: Host Co-op on one computer; the other Join Co-op with the host's IPv4 address
  (Settings → Network & internet). Port 7777 (UDP). Over the internet: forward UDP 7777 on the
  router, or both use a "virtual LAN" app (Tailscale, ZeroTier) – until online co-op comes.

## Versions
| Version | Content |
|---|---|
| 0.18.0 | A real battlefield in front of the trench, built after wartime photos: rows of tank stones with gaps, barbed wire and crossed-pole barriers, shell craters, stumps, shot-off trunks, broken pines and logs, telegraph poles along a snowy road, all in deep snow. Stones and trunks are cover: bullets, grenades and the enemy's eyes stop at them, for you and for the Soviets. The attackers walk round them, and the tanks come through the gaps in the stones. Machine gunners look for a place from which they can see you. Fix: a Soviet who follows you up a ramp out of the trench no longer gets stuck half-way, and he still counts for the "Soviets in the trench" warning. |
| 0.17.0 | The bunker and the trench look like the real thing. The Maxim now stands in a real log bunker, built after a wartime photo: round peeled logs, roof beams on posts, a plank floor and a door with proper posts. The trench looks dug in a hurry: log walls at the bunker, the firing positions and the ammunition place, half-finished walls beside them, bare frozen earth with stones and roots elsewhere, ragged edges and a plank walkway. Bullets that hit bare earth throw up soil. Cover, width and the soldiers' paths are the same as before. |
| 0.16.1 | While the game downloads you now see the main menu's photo and title with a progress bar that counts the megabytes, instead of an empty dark page; when it is ready the menu appears in the same place. On a phone held upright the photo is moved so that the soldiers are in the picture. The New campaign button's text no longer runs out over its border. |
| 0.16.0 | Battle 3 brings the SMK, a Soviet heavy tank with two turrets (only one was ever built, and it was lost at Summa in December 1939). It comes with one T-26, drives slowly and shrugs off bullets; near the trench it runs onto a mine that breaks its left track – but both turrets keep shooting. It takes two Molotov cocktails on the engine deck at the back to stop it: after the first the engine smokes, the second sets it on fire. Fixes: smoke no longer appears again a few seconds after an explosion; shell marks no longer hang over the open trench; the Molotov help text stays inside the screen and names the right keys; the "Soviets in the trench" warning is easier to read; banners no longer show through the pause menu and the end screen; no prompt at ammunition boxes when you are full. |
| 0.15.0 | A battle for phones: open the game on a phone, hold it sideways and defend the bunker with the Maxim – turn the phone (or drag a finger) to aim, five waves until dusk, crouch when the shells come, throw grenades back; five Soviets past you or a hit gunner and the line is broken. The full game still needs a computer. On the computer: a picture of the keyboard and mouse shows the controls when you start a new campaign and under Controls. The bunker's Maxim got its real look – the tripod on a gun table, wooden handgrips and a thumb trigger that both thumbs press, and a cloth belt that runs through the gun and piles up empty. Smoother battles: every effect is prepared while loading, so the first shots, shells and blasts no longer make the picture jerk. On Low and Medium quality the Soviets no longer see farther through the fog than you do. |
| 0.14.0 | The main menu now fits a phone or tablet: the game sees a touch screen with no mouse and lays the menu out for it – centred, bigger text, the difficulty cards one under another, upright or sideways – with a note that the game is made for keyboard and mouse on a computer. On laptops and bigger screens nothing changes. |
| 0.13.0 | A new main menu: three wartime photos (SA-kuva) slowly fade from one to the next behind a menu on the left. Continue names your battle, its date and difficulty; New campaign lets you pick the difficulty on cards and asks before it replaces a saved run; Co-op has its own panel; the benchmark moved into Settings; a Sound on/off button plays the wind. Before each battle the loading screen shows that battle's photo full screen with its date, weather and briefing, and waits until you press START BATTLE (now also on the desktop) – then the battle fades in, and the banner at the top shows the battle and its date while the battle counter, enemies and kills wait. The briefing photos are sharper. Fix: the START click no longer fires your gun. |
| 0.12.0 | Close combat. Press V (or the middle mouse button) to hit a Soviet with your rifle butt – three blows bring him down, and each blow knocks him back. Key 1 now takes out your puukko (the Mosin is 2, the Suomi 3): click to stab – deadly from behind or into a soldier still reeling from a blow. Soviet riflemen in the trench charge you with the bayonet: watch for him pulling the rifle back and shoot him, step away or hit him first – if the bayonet goes in, there is no escape. The enemy got a lot more human: faces, fists, rounder bodies and long greatcoats; they crouch in the trench and keep their spacing; when hit they stumble, reel and bleed, and the dead fall the way the shot pushed them. More of the fallen stay on the field, and up to 24 soldiers attack at once. |
| 0.11.0 | Soviets in the trench no longer break the line at once: when six of them are in the trench (on every difficulty) a 30-second countdown starts – kill enough of them to get below six and it stops, and the next time the trench fills you have the full 30 seconds again. Smoother running: the ground behind you is no longer drawn. |
| 0.10.0 | Hand grenades: Soviet riflemen and officers carry one or two F-1 grenades and throw them at you when they get close to the line – also at the Maxim's firing hole, and round a corner when they are already in the trench. A grenade icon shows where a live one lies; run, take cover behind a wall, or press F to grab it and throw it back before it goes off (the end screen counts the grenades thrown back). Your arms now wear the winter kit: snow-smock sleeves, wool cuffs and trigger-finger mittens, with a moving trigger finger, the bolt worked palm-down and the Suomi's drum held from below. |
| 0.9.1 | Fixes: in Chrome on some computers the sky showed straight lines and blocks over the clouds – the sky is now drawn the same way in every browser (the clouds have a new pattern). The first battle in the browser loads without the long "page not responding" freeze, and at "Click to start the battle" the photo and briefing fade away. |
| 0.9.0 | Where you hit matters: a head shot does four times the damage (and the hit marker gets a ring), a shot in the legs does less. The fallen stay on the field instead of vanishing – the newest are still there the next day, with a little snow on them. Tanks leave tracks in the snow, their tracks run and their wheels turn as they drive – each track at its own speed in a bend – with snow and frozen dirt on the links. The spruces sway and the clouds drift with each battle's wind. |
| 0.8.0 | You can climb out of the trench: press Space in front of a wall that is too high to jump onto and the soldier hauls himself over the edge in about a second (hands busy meanwhile, not with a burning bottle) – so you can get at a tank's engine deck with a Molotov. Tanks and wrecks now stop enemy fire too: Soviet bullets, the tank's machine gun and shell, and the blast of its shell no longer pass through armour, and the enemy can't see you through it – a wreck is real cover. New sandbags: sagging burlap bags pressed into each other, with no daylight between them. |
| 0.7.1 | Softer earthworks: the trenches, firing positions and bunker no longer look like clean boxes. Rounded snow lips along the trench edges, low drifts at the foot of the walls, rounded earth heaps beside the sandbags, a domed snow cap on the bunker roof with snow banked against its sides, and snow over the tops of the exit ramps. Only the look changed – cover, sight lines and movement are as before. |
| 0.7.0 | A lost battle can be retried: "Retry battle" on the end screen starts the same battle again, and "Continue" in the main menu goes on with a saved run from the last battle held (statistics cover the whole run and count the retries). Enemy muzzle flashes are a little bigger and brighter with a brief glow at dusk and at night, so you can see where the fire comes from. Big and high-density screens (1440p, 4K, phones) run smoother: the 3D picture is drawn at most 1080 / 900 / 720 lines high (High / Medium / Low) and scaled up, menus and HUD stay sharp; Settings "3D resolution: Auto / Full". |
| 0.6.0 | Two zigzag communication trenches lead from the line back into the forest; after dying you respawn at their far end. Battle 6 "retake the trench": the Soviets hold the west half of the line, you start at the rear and must clear it before their counterattack, in the dark of the morning. Suomi KP/-31: the cocking handle is pulled back and snaps forward when the gun needs cocking (first time you take it out, and after an empty drum) with a real cocking sound; empty cases fly out to the right when firing. |
| 0.5.0 | The ten battles are rebalanced: more riflemen in every battle, tanks in battles 3, 5 and 7, artillery in battles 5–8 and 10, and the air raid also comes in battle 10 (4, 8 and 10). New briefing for battle 2. Fix: a new tank no longer drives into or on top of a destroyed one; it takes a route without a wreck. Machine-gun bullets hitting sandbags and the bunker have their own sound; dead soldiers' rifles lie flat on the ground. |
| 0.4.0 | Ten battles with real dates (30 Nov 1939 – 15 Feb 1940): a briefing with an SA-kuva photo, date, weather and text before every battle (on the loading screen for battle 1, between battles for the rest). New loading screen with a marching soldier, falling snow and loading phrases. Every battle has its own weather and time of day: moonlit twilight, clear, smoke, overcast, dense fog (clearing during battle 8), low cloud, dusk in the last battle. Fog and snow limit how far the enemy can see. |
| 0.3.0 | New trench line with many short legs and corners, four narrow one-soldier firing positions with sandbag loopholes, and the log bunker turned to face the enemy: trench behind it with a back door, the Maxim behind a narrow firing hole (±21°). The bunker room is a safe zone for artillery, except the gunner on the Maxim. |
| 0.2.6 | Artillery barrages are much more dangerous and dramatic: distant guns are heard 6.5 s before the first shell lands, shells bursting close to you have a loud explosion, bigger blasts and screen shake, shrapnel reaches 35 m (6 m = instant death). Only crouching in the trench is safe, and in the bunker only its two back corners. Also: ricochet sounds for bullets hitting metal and stone, new Suomi gunshot. |
| 0.2.5 | The T-26 turret is now heavy and hand-cranked: it turns slowly (4 / 8 / 12°/s), speeds up and brakes over 1.5 s, the crew needs a moment to react to a new target (more if you get behind the tank), and it can't keep up with a player running close to it – so side and rear Molotov attacks are easier. Gear, hand-crank and metal-clunk sounds. |
| 0.2.4 | DP-27 machine-gun teams follow their riflemen 5–10 m behind, open fire from 80–130 m off the trench and move up in bounds; when all the riflemen are dead they storm the trench too (no more hunting for the last enemy). Loading screen: only the tip and "Click to start the battle" at the end. |
| 0.2.3 | Browser: closing the tab during a battle (Ctrl+W – easy to hit with W + Ctrl) first asks "Leave site?"; in fullscreen (Chrome/Edge) Ctrl+W is blocked and Esc must be held to leave fullscreen (a notice says so). Fixes: soldiers no longer stop far from the trench after a match was left during an artillery barrage; the crew of a burning tank now count as enemies of the battle. |
| 0.2.2 | Controls screen (main menu and pause menu) listing every key; tanks stop 3 m closer to the trench; in the first tank battle a hint shows where the Molotov cocktails are and how to throw them. |
| 0.2.1 | Fix: the Credits list scrolls, so Back (or Esc) closes it again. |
| 0.2.0 | Ten battles with front reports and SA-kuva photos between them; officers, DP-27 machine-gun teams, suppression and artillery barrages; T-26 tanks from battle 4 (two in battles 9–10) and Molotov cocktails to stop them; Suomi drum change, aiming fixes. |
| 0.1.2 | Browser: "Click to start the battle" at the end of loading instead of the pause menu. |
| 0.1.1 | Loading screen with a progress bar and tips between the main menu and the battle. |
| 0.1.0 | First public test: Mosin, Suomi, Maxim with overheating; Soviet waves; hold the trench until dusk (Easy / Normal / Hard); ammo crates, bandages; snow-camo arms. |
