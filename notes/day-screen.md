# Starting a battle (UX7, 2026-12-11)

Plan: project doc `claude/plan-ux7-into-battle.md`; owner-approved mockup (design canvas, row "UX7").
Owner decisions: the march (soldier, flag, percentage) goes – the owner's phrases stay above a thin bar;
START BATTLE n styled like the menu's CONTINUE; plain black-and-white photo like the menu; desktop waits
for the click too; the ten briefing photos at 1920 px; at the battle start no enemy list in the banner and
the top block (battle n / 10, enemies, kills / deaths) waits until the banner is gone.
- `LoadingScreen._build_briefing_layout()` (code; the benchmark keeps the old plain title / status / bar):
  `Background` = the battle's photo (`FrontReports.get_photo`, cover, self_modulate 0.74), `Fade` + `BottomFade`
  gradients, `Left` (Kicker – `kicker_text()`: NEW CAMPAIGN / CONTINUING YOUR RUN / TEST MODE / CO-OP ·
  BATTLE n OF 10 –, Date, Weather (FreeMono), Rule, Briefing (owner's text), RunLine "Your run · n battles
  held · difficulty" when continuing, StartButton), `LoadRow` (Status = phrase, `Line/Fill` = `_shown`,
  Tip), `PhotoCredit`, `FadeBlack`. `Center` / `Title` / `ClickToStart` stay in the scene, hidden.
- Single player ALWAYS waits (`_waiting_for_click`, tree paused, mouse visible); click / Space / Enter →
  `start_now()` → black, fade 0.9 s (`START_FADE`) → removed. Co-op with a locked mouse: starts by itself
  after `ARRIVE_HOLD` (as before). The phrases still take `MIN_MARCH` 4 s to reach 100 %.
- `WaveSpawner`: in single player the WAITING countdown does not tick while a `LoadingScreen` is in the
  tree (else the player arrived with ~1 s of "Battle 1 begins in" left). Co-op: not held (one player's
  loading screen must never hold the battle for everyone – test_coop / test_net3_coop).
- HUD: the banner sits at the top (WaveBanner 60 px, `WaveBannerDate` FreeMono 18 px made in code,
  WaveBannerSub 20 px), soft shadow, no outline (`_style_banner()`). `_announce(n)` shows "BATTLE n" + date
  + the special line ("Hold the line through 10 battles" / "Retake the trench!" / "The last battle – hold
  on!") for `start_banner_time` 5 s as soon as the player is in the trench for battle n (match start after
  the loading screen, or when the between-battles briefing closes) – not when the attack begins. No enemy
  list any more (`WaveData.describe` is no longer used by the HUD). While any banner is up, the top block's
  Wave / Enemies / NextWave / Score / TestTag have modulate 0; TrenchAlert never waits.
- Photos `assets/photos/sa_kuva_*.jpg`: 1920 px (portrait a_8: 1920 tall), 1.5 % cropped at the edges,
  greyscale, lossy WebP 0.85 on import (UX7 had 0.75 for the old 60 MB budget; the owner raised the
  budget on 12 Dec 2026 – README); the day screen uses the same files (still with its old-print shader
  until UX2).
- Tests `test_b1` (rewritten), `test_ux7`; screenshots `shots_ux7.gd`.

## UX9 – the controls picture (2026-12-25)
Plan: project doc `claude/plan-controls-picture.md`; owner-approved mockup (design canvas, row "Controls picture").
Owner decisions: version A (keyboard + mouse, not the slim strip); key 3 = "Suomi-kp"; only for a new campaign; also in the
menu's Controls; a Close button so the photo can be seen.
- `ControlsPicture` (`scripts/ui/controls_picture.gd`, a VBoxContainer made in code, 585 px wide): boxes + texts, no image
  file. `ACTIONS` = action → [short text, text on a wide key]; `KEY_ROWS` = the keys drawn. Which key does what comes from
  the Input Map. **A new action needs a line in `ACTIONS`; a key outside the drawn part needs a place in `KEY_ROWS`**
  (`test_ux9` checks that every key of every listed action is on the picture and that the texts fit their keys).
  The mouse is made of rounded boxes: two corner radii may not add up to the whole width of a see-through box with a border
  (a hairline shows across it at 1280 × 720).
- `LoadingScreen`: `is_new_campaign()` = a run at battle 1 with 0 retries, not Test Mode / co-op / benchmark / mobile battle /
  phone. `Controls` (72 px from the right, top 124) with `CloseButton`; closed → `ShowControlsButton` in the same corner.
  A click on the picture or these buttons never starts the battle (`_on_controls`); Space / Enter always do (the buttons take
  no focus). While the picture exists the mouse is kept free during loading (PlayerInput locks it when the battle is made).
- `ControlsPanel`: computer = the picture (+ a small line of test keys in the editor), title left, Back right, the menu's dark
  frame; phone / mobile battle = the list (`TOUCH_ROWS`) as before. The old key list (`ROWS`) is gone.
- Tests `test_ux9`, `test_controls`; screenshots `shots_ux7.gd` (new campaign, closed), `shots_controls.gd`.

# Main menu (UX5, 2026-12-11)

Plan: project doc `claude/plan-ui-polish.md` (UX5); review `claude/review-ui-2026-12-11.md` (UI6–UI11);
owner-approved mockup (Claude design canvas "Winter War: Summa – main menu (UX5)").
- **Built by `tools/build_main_menu.gd`** (runs alone: `godot --headless --path . --script
  tools/build_main_menu.gd`; `build_scenes.gd` calls its `build()`). Once the owner edits
  `ui/main_menu.tscn` in the editor, edit the .tscn instead. The Credits text is copied from
  CREDITS.md when the menu is built – rebuild after a CREDITS change.
- **UX5c (2026-12-12, owner-approved mockup "version B"):** three photos crossfade – `MainMenu.PHOTOS`:
  dugout a_128 (first, owner), field 144608, bunker 129503 (a_128 / 129503 pre-cropped to 16:9 1920 ×
  1080 around the mockup's focus, contrast/brightness baked like 144608; lossy WebP 0.85). Every
  `PHOTO_INTERVAL` 30 s the next one fades in over `PHOTO_FADE` 5 s on `Backdrop2`, then swaps into
  `Backdrop`; the count only runs while `Left` (the menu itself) is visible. Each menu visit in a session
  starts with the next photo (`static _visits`); the first of the game is the dugout. The others load
  1.5 s after the menu is up. Photos never move (UX5b).
  Choices (Continue, both New campaign buttons, Co-op): no border, no fill; the selected one (mouse
  hover = `grab_focus`, so one at a time) has a 1 px white focus border and `Sweep` (ColorRect,
  `show_behind_parent`, `menu_sweep.gdshader`: white .34 → black .45 → white, 760 px pattern, 8 s per pass,
  `width_px` = the button's width). CONTINUE is white text now (was the cream button).
- **UX5d (2026-12-12, owner's later edits of "version B"):** the mouse on Settings · Controls · Credits ·
  Quit · Test Mode · Sound takes the highlight off the choices (`_set_choice_highlight`, the keyboard
  focus stays). Panel buttons (`_menu_button`: Back, Host, Join; `SettingsMenu.white_button()` for Settings'
  Back / Run benchmark and Controls' Back – also in the pause menu): thin white border (white .35), hover
  white .9 + a light tint. "Go" buttons (`_go_button`: START · BATTLE 1, Test Mode's START): white border
  + `Sweep` always on. Difficulty cards: no shade (white text reads better) – chosen = white .95 border on
  a flat dark ground, others white .18. Still cream: KEEP MY RUN (the safe choice) and Settings' sliders /
  toggles.
- **UX5e (2026-12-12, owner-tested mockup fix):** the highlight stays where the mouse last pointed – every
  menu item (choices, links, Sound) grabs the focus on `mouse_entered`; nothing on `mouse_exited` (the
  UX5d "link hover hides the highlight" flashed the focused choice while the mouse crossed the gaps between
  the links). Selected link = white text + a 1 px white underline (focus StyleBoxFlat, bottom border,
  `expand_margin_bottom` −8); Sound = white frame. All selection frames are white (`_focus_box()` was gold –
  the "sepia border" on Settings after Back).
- **UX8 (2026-12-19, owner-approved mockup): the menu on a phone / tablet.** `PhoneLayout`
  (`scripts/ui/phone_layout.gd`, main menu child "PhoneLayout" made in code ONLY when
  `PhoneLayout.is_phone()`): browser + `matchMedia('(pointer: coarse)')` and no `(any-pointer: fine)` –
  a laptop with a touch screen still has its touchpad = computer. Owner: **no change at all on laptops /
  bigger screens** (not even a narrow desktop window). On a phone: everything centred (owner: left-aligned
  makes no sense on a small screen), bigger text, `Fade` dark from the top, big buttons 560 wide (the
  date line fits), the owner's note under the links in a plain white frame (`PhoneNote`, text in
  `PhoneLayout.NOTE` – don't reword), New campaign 640 wide with the cards one under another
  (`CardColumn`, text centred), Credits / Controls narrower (Controls' descriptions wrap), Settings'
  "3D picture" hint invisible and 0 wide (a grid cell – hiding it shifts the rows). Upright (window taller
  than wide) `root.content_scale_size` = 720 × 1280 (≈ 1.8× bigger on the phone), sideways 1280 × 720 with
  the menu vertically centred and smaller gaps; turning the phone switches (`size_changed` → `fit_to`).
  `_exit_tree` puts 1280 × 720 back – loading screen and battle unchanged. Launch option `--phone` /
  `PhoneLayout.forced` for screenshots / tests (`shots_ux8.gd`, `test_ux8.gd`).
- (UX5) Look: `assets/photos/menu_sa_kuva_144608.jpg` (SA-kuva 144608, cropped, greyscale, contrast 1.1 and
  brightness 0.72 BAKED in – no shader; lossy WebP 0.85 on import), `Fade` (gradient, dark on the left)
  and `Vignette` (radial gradient). The photo stays STILL (UX5b, owner: the slow zoom flickered – a
  sub-pixel move makes the fine detail shimmer in Godot's 2D filtering; don't move it). No sepia, grain, flicker or
  snow (owner). White Open Sans SemiBold (Godot's default font), no outline; FreeMonoBold for the
  typed line under the big button. Cream `#e8dcc0` = the one main button; panels `#101317` with a
  thin cream border; gold `#e6c27a` focus ring / Settings headings.
- Left column (`Left`): title "WINTER WAR" / "SUMMA", rule, subtitle, `Buttons`: `ContinueButton` (big,
  only with a saved run: "Battle n · date · difficulty", date from `front_reports.tres`) +
  `NewCampaignButton`, or `NewCampaignBig` alone without a save; `CoopButton`; `Links`: Settings ·
  Controls · Credits · Quit (not on the web) · Test Mode (editor only). Corners: `Version`,
  `PhotoCredit` "SA-Kuva", `SoundButton`.
- Panels (one at a time over `Dim`, `MainMenu._open()` / `_close_panel()`, Esc closes, focus returns):
  `NewCampaign` (3 toggle cards, ButtonGroup; a card sets `Settings.difficulty`; Start), `ConfirmNew`
  ("RUN WILL BE LOST" – only when `RunSave.peek()` has a run; Keep my run = focus, back to the cards;
  Start anyway), `CoopChoice` (Host / Join → `CoopLobby` as before; disabled in the browser), the
  old `SettingsMenu`, `ControlsPanel`, `Credits`, `TestMode`.
- Settings (also in the pause menu): gold section rows GRAPHICS / CONTROLS / SOUND / GAME (3 grid
  cells each, made in code), `Note` = help of the CHOSEN quality (`QUALITY_HELP`), dark panel style,
  `BottomRow`: **Run benchmark** (only when `show_benchmark`, the main menu sets it →
  `benchmark_requested`) + Back.
- Menu sound: `MenuSound` (Ambience bus, −10 dB) plays `RecordedSounds "menu_music"` if the owner adds
  one, else `wind_loop.wav`; `Settings.menu_sound` (settings.cfg `[audio] menu_sound`) remembered by the
  Sound on/off button. Browsers start it after the first click.
- Theme: the normal Button style is opaque now (was 78 %; review UI3).
- Test `test_ux5.gd`; screenshots `shots_ux5.gd` (both put a saved run of yours back).

## UX10 – the page while the game downloads (2026-12-28, browser only)
- `web/shell_template.html` = our own copy of Godot 4.7.2's download page (EDIT THIS). `python3 tools/make_web_shell.py` (pillow, fonttools,
  brotli) puts the dugout photo (WebP, 121 kB) and the needed letters of Open Sans SemiBold / FreeMono Bold (24 kB) into it →
  `web/shell.html` (one file, 205 kB, nothing to copy beside the export). The "Web" preset's `html/custom_html_shell` points there; the lab
  preset keeps Godot's page. `web/` has a `.gdignore` (not in the pck, not shown in the editor).
- Same photo, fades, title and sizes as the main menu, in the menu's own units (`--u`, `fit()`); phones like `PhoneLayout` (same test for "is a
  phone"). **Move the menu's title / photo / fade → change the template too** (`test_ux10.gd`, `web_download_test.py` notice).
- Upright phone: the dugout photo is moved to 62 % (owner) – `PhoneLayout.UPRIGHT_FOCUS` + `place_photos()` in the menu, `object-position` on
  the page. The other two photos stay centred.
- Bar: "Downloading the game", "42 % · 14 of 33 MB" (Godot only knows the unpacked sizes; the page reads the packed ones from the server's
  answers, `Content-Length`; if one is missing it shows only the percentage). Then "Starting the game…" until `MainMenu._tell_page_ready()` (3 frames
  after the menu opened) calls `window.summaMenuReady()`: the page fades away in 0.6 s. No signal for 20 s after the start → it goes by itself.
- Errors (old browser, failed download): Godot's message in a dark box over the photo.
- New Godot version: compare its `godot.html` (in the web template zip) with ours.
- Tests: `test_ux10.gd`; `python3 tools/web_download_test.py` after a web export (slow download, 8 screens, the menu must lie exactly under the page).

# Battle briefings (B1) and the day screen

**B1 (2026-11-08, owner):** the ten battles have REAL DATES now (30 Nov, 17 Dec, 19 Dec, 22 Dec 1939,
1 Feb, 6 Feb, 11 Feb, 12 Feb, 13 Feb, 15 Feb 1940), weather lines and a briefing text – the owner's
table, no place names, no times (his choice: only date, weather, briefing). Battle 9 (13 Feb) has a
COPY of battle 8's text until the owner writes his own. Data: `MISSIONS` in `tools/build_scenes.gd`
→ `resources/front_reports.tres` (class `FrontReports` kept: `dates`, `texts`, `weathers`,
`photos`; `get_report(n)` / `get_weather(n)` / `get_photo(n)` for BATTLE n). Photos are the old
order (battle n = the old day n's photo). Gameplay/wave lists unchanged.
- Battle 1: the briefing is on the loading screen (`LoadingScreen._add_briefing()`, built in code
  under the title: old-print photo, date, weather, text; also for the Test Mode battle; none for
  the benchmark). Battles 2+: after battle n is cleared the day screen shows the briefing of
  battle n+1 (`DayScreen.open(cleared)` reads n+1; title "B A T T L E n", header "B R I E F I N G",
  weather lines + text typed out, "[Space] Continue", English). The after-battle front reports
  are not shown any more; the victory screen shows only the date of the last battle.
- The owner's ten Finnish front reports (21.12.1939 … 01.01.1940) are kept unchanged as
  `OLD_FRONT_REPORTS` in the builder – NEVER reword them; they can come back, e.g. with new dates.
- Weather/time are TEXT only for now (the scene is the same clear day turning to dusk) – next
  milestone: weather + time of day per battle. Tests: `test_b1.gd`, `test_g2.gd`;
  screenshots `shots_briefing.gd`, `shots_reports.gd`.

**B2 (loading screen march):** everything is built in `loading_screen.gd` (no scene change, no new
class): `_add_march()` adds `Root/Snow` (40 flakes, normalised positions, drawn by the `draw` signal),
`Root/Center/VBox/MarchPath` (96 px tall, soldier drawn in a 50 × 100 box with `Transform2D` helpers
`_soldier_rect` / `_turn_about`, colours from the owner's HTML example) and `Percent`; the old
`ProgressBar` stays (hidden) and counts, `_shown = min(bar.value, elapsed / MIN_MARCH * 100)` is what
the soldier, the percentage and the phrase use. `_step()` no longer writes the status text while
marching. Photo box 520 × 300 so the whole stack (706 px with the click prompt) fits 720.
Tests in `test_b1.gd`, screenshots `shots_briefing.gd` (`march_5/50/100.png`).

# (older) Front reports and the day screen (before B1)

Moved from CLAUDE.md (2026-11-01). Read when working on this area; keep it up to date.

## Front reports / day screen – how it is built
- `FrontReports` resource (`scripts/game/front_reports.gd`, `resources/front_reports.tres`, written
  by the builder from `FRONT_REPORTS` = [date, owner's text, photo file]): `dates`, `texts`,
  `photos` (res paths, `PackedStringArray()` defaults because of the export bug).
  `get_report(wave)` → [date, text] or empty; `get_photo(wave)` loads the photo on demand.
- Photos: `assets/photos/sa_kuva_*.jpg` (SA-kuva, CC BY 4.0, credited in CREDITS.md and on screen
  "Kuva: SA-kuva"), made from the owner's originals in `assets_source/` (≈5000 px) → greyscale,
  1280 px, JPG q86. Import: lossy WebP (`compress/mode=1`, quality 0.85), no mipmaps ≈ 150 kB each.
  Day → photo (owner's order, changed after T2): 21.12 144612 (anti-tank rocks), 22.12 117623
  (frosted wire / spruce), 23.12 a_4 (misty field, fence), 24.12 a_511 (captured tank), 25.12 a_126,
  26.12 a_125 (officers), 27.12 a_8 (trench, upright photo), 28.12 a_123 (dark foxhole),
  31.12 144607, 01.01 a_129. Spares (originals in assets_source/ only): 144608, a_128, 144616,
  144609, a_127, 144604, 2224, 129503. The owner rewrote all ten front-report texts at the same time.
- `DayScreen` (HUD/DayScreen, `scripts/ui/day_screen.gd`, built by `_build_day_screen()`): HUD
  `_update_day_screen()` watches the synced `MatchDirector.waves_cleared` (co-op clients too, no RPC)
  and calls `open(wave, reports)`; not after the last wave (end screen takes over, `close_now()`).
  Timeline: `_t` starts at −`intro_delay` (2.5 s: HUD wave banner "WAVE n COMPLETED", screen still
  clear, countdown already held; static starts at `_t` = 0), black 0–1 s, photo 1–2.2 s, title ~2 s, telegram types from `type_start` 3 s at
  `type_speed` 28/s, then `read_time` 7 s; photo zooms `zoom` 6 % over the screen; Space (jump) /
  Enter after `skip_after` 1.5 s; a new wave starting also closes it. Not paused: SFX + Ambience
  buses are ducked `duck_db` −20 dB (Ambience keeps Settings' formula). Host: `WaveSpawner.hold`
  stops the WAITING countdown while it is open. Static = `RecordedSounds "radio_static"` (silent
  if missing), clatter = `"telegraph"`. `Content` hangs from the screen centre (photo area centred
  at (−300, 30), telegram at (50, −140), 530 px wide).
- `resources/shaders/old_photo.gdshader` (canvas_item): warm grey tone, 18 fps film grain,
  vignette, flicker; writes `COLOR = vec4(g * tone, COLOR.a)`.
- Victory: `EndScreen.open(director, player, reports)` shows the last day's report.
- `tools/shots_reports.gd [days…]` (screenshots, xvfb), checks in `test_g2.gd`, `test_m3.gd`,
  `check_web_pack.gd`.

## The mobile battle's screens (MB3, owner 2026-12-20) – phones only
Plan: project doc `claude/plan-mobile-bunker-battle.md` section 16. The owner's texts are constants in
`MobileBattle` (NAME, WIN_TEXT, LOSE_TEXT, TIP, NOTE_LINE_2) – as written, don't reword.
- Phone menu (`PhoneLayout._battle_menu`): Continue / New campaign / Co-op hidden; `BattleButton` (a copy of
  NewCampaignBig: NAME upper case + "13 February 1940 · 5 waves on the Maxim") → `MainMenu.start_mobile_battle()`
  (`MobileBattle.active`, never the saved run). The note box holds `Lines/Text` (owner's note) + `Lines/Line2`.
  `MainMenu._ready` switches `MobileBattle.active` / `TouchControls.active` off (back in the menu = battle over).
- Controls: `ControlsPanel.TOUCH_ROWS` on a phone / in the battle (touch controls instead of keys).
- Loading screen: when `MobileBattle.active` – kicker "MOBILE BATTLE", the date, the weather line of battle 9,
  the battle name as the briefing, the owner's photo `assets/photos/sa_kuva_144604.jpg` (from
  `assets_source/SA_Kuva_144604.jpg`: film border cropped (60 px left/top, to x 4900 / y 3380), then 1.5 % more,
  greyscale, 1920 px, JPEG 92, import lossy WebP 0.85 like the others), START BATTLE, "Tap to start", the
  owner's tip.
- First-time hints (`TouchControls` child `Buttons/Hints`): 6 s once the loading screen is gone, or until the
  first tap; remembered in `user://mobile.cfg` [hints] seen.
- Pause menu: big buttons (72 px, font 28), no key hint when the battle / touch mode is on.
- End screen (`EndScreen._open_mobile`): WIN_TEXT / LOSE_TEXT, the date or why it was lost, waves held, kills,
  head shots (`WeaponController.head_shots`, new), grenades thrown back, got past, time; best on this phone
  (`user://mobile.cfg` [best]: more waves, then more kills – never the campaign's run); Play again (the battle
  again, switch stays on) / End (main menu); `FullGame` = the owner's note + the address + Share
  (`navigator.share`, else the link to the clipboard). No death screen in this battle.
- Tests `tools/test_mb3.gd`; screenshots `tools/shots_mb3.gd [side|up]`.
