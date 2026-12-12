# Apex Blitz (projekt Formule)

Arkádová závodní hra (formule) v **Godotu 4.7**, renderer GL Compatibility, GDScript. Komunikace s uživatelem česky.
Hlavní scéna: `res://scenes/menu/main_menu.tscn`, závod: `scenes/sandbox/physics_sandbox.tscn`.

## Architektura
- **Fyzika je 2D** (`scripts/car/`, `scripts/track/`), 10 px = 1 m. Auto (`Car`) se pohybuje v rovině, trať je spline (`SplineTrack`); zeď tratě je analytická (`CarPhysics.resolve_wall`), bez fyzikálního enginu.
- **Vykreslení je 3D** (`scripts/view3d/`): `WorldView3D` staví mesh trati, kaňon, město; `Scenery3D` jsou stavěče geometrie (obox, skály, kaktusy, textury). 2D grafika se skrývá.
- **Pevné překážky**: `WorldView3D._add_obstacle()` registruje kruhy (sloupy portálů a startovní brány) do `Car.obstacle_pos/obstacle_radius`; kolizi řeší `CarPhysics.resolve_obstacles`, signál `Car.obstacle_hit`. Nový pevný objekt = přidat `_add_obstacle` u jeho stavby.
- **Online tabulka časů**: `server/` = Cloudflare Worker (`worker.js`, D1 databáze `apex-blitz`, `schema.sql`) na `https://apex-blitz.vladimir-madar.workers.dev`; API `GET/POST /api/times`. Klient: `RaceDb.fetch_online()` / `_push_online()` (lokální `race_db.json` zůstává jako záloha); neodeslané jízdy mají v lokálním záznamu `sent:false` a posílají se znovu při startu (`_flush_unsent`); nasazení `cd server && npx wrangler deploy`. **Hra je jen pro Android** (webový export se nepoužívá; Worker je čisté API bez webu). **Účty přes Google**: autoload `Account` (`scripts/autoload/account.gd`) otevře `/auth/login?state=…`, Worker (OAuth code flow, secrety `GOOGLE_CLIENT_ID`, `GOOGLE_CLIENT_SECRET` přes `wrangler secret put`) vytvoří uživatele v D1 (`users`, `sessions`, `login_codes`) a hra token vyzvedne přes `/api/auth/poll`; časy se pak ukládají pod jménem účtu. Ovládání v Nastavení. **Profil se přenáší s účtem**: jméno pilota (`users.name`) a lakování formule (`users.profile`, JSON `{p,s,h}`; migrace `server/migrate_002.sql`). `Account._sync_profile()` po přihlášení/startu přepíše místní nastavení profilem ze serveru, jinak nahraje místní; změny v garáži jdou na server přes `Account.queue_push()` (debounce 1 s).
- **Duchové a stupně vítězů**: vlastní duch nejlepší jízdy (`user://ghost_<trať>.dat`, plný takt) + **zlatý duch soupeře** ze serveru (nejrychlejší jízda včerejška, jinak rekord tratě; `RaceDb.fetch_ghost`, HUD řádek `rival_*`). Duch se na server posílá s časem (`GhostCar3D.encode/decode`: `"<krok>:<base64 float32 [x,y,natočení,ujetá vzdálenost]*N>"`, každý 4. tick = 15 Hz, při přehrávání se interpoluje) a jen když je jízda rychlejší než vše za posledních 24 h. Worker: tabulky `daily` (nejlepší čas hráče za závodní den dle času v Praze + duch; maže se po 8 dnech) a `record_ghost` (`server/migrate_003.sql`), API `GET /api/podium?track=` (top 3 včerejška), `GET /api/ghost?track=&kind=yesterday|record`. Úvodní strana: `PodiumView` (`scripts/ui/podium_view.gd`) vpravo nahoře, načítá `RaceDb.fetch_podium`. Čas jízdy klient nijak neověřuje (stejně jako dosud).
- **Autoloady** (`scripts/autoload/`): `GameSettings` (nastavení, ukládá se do ConfigFile), `AudioManager`, `RaceDb`, `Haptics`, `InputBootstrap`, `UpdateChecker` (kontrola GitHub Releases při startu; proužek „Nová verze“ s tlačítkem Aktualizovat otevře stažení APK v prohlížeči a uživatel ho nainstaluje z oznámení; přímá instalace ze hry nefungovala – stahování selhávalo a instalátor Androidu bez FileProvideru stejně nepřečte soubor z privátní složky; oprávnění `request_install_packages` je vypnuté)
- **Mobil**: v závodě se na mobilu snižuje 3D rozlišení (`scaling_3d_scale` 0.7, bez MSAA, `max_fps` 60) a `Input.use_accumulated_input=false` (InputBootstrap) pro plynulejší ovládání. **Kvalita grafiky je napevno nízká** (`GameSettings.quality = 0`, přepínač odstraněn): škála 3D na mobilu 0.6, glow a `adjustment` vypnuté (`WorldView3D.apply_quality`). Duchové jsou velmi průhlední (alfa 0.16).
- **UI** (`scripts/ui/`): menu, garáž, nastavení, pauza, HUD, síň slávy; HUD bez minimapy a tachometru: rychlost vpravo nahoře (mimo palec) s šipkou/barvou trendu + nitro pruh, barevný lem obrazovky (zelený zrychluje, červený brzdí, oranžový mimo trať, fialový nitro) v `RaceHud._draw_state_fx`; `UiKit` = pomocné stavěče.

## Grafika
- Styl: **jediný vzhled = Film teal & orange** (`GameSettings.FILM_STYLE`, post-process `resources/grade_post.gdshader`: jas → 5barevná paleta `ramp`, kontrast, zrno, vinětace; záměrně levný – 1 vzorek `hint_screen_texture` bez mipmap, žádné obrysy/rastr/tilt; použití v `physics_sandbox._apply_comic_style()`). Ostatní předvolby (komiks XIII, noir, neon…), přepínač stylu a klávesa F6 byly odstraněny. Toon/inkoustová linka (`resources/outline.gdshader`, `scripts/view3d/comic_3d.gd` → `Comic3D.toon(mat, outline)`) zůstává v kódu, ale s `outline_px: 0` je vypnutá. Nový pevný materiál ve 3D: obalit `Comic3D.toon()`.

## Ikona a splash
- `python tools/gen_icon.py` (pillow) generuje `icon.png`, `icon_192.png`, `icon_adaptive_fg/bg.png` (Android launcher ikony v `export_presets.cfg`) a `splash.png` (boot splash v `project.godot`, místo loga Godotu).

## Zvuk
- Žádné externí vzorky: vše generuje `python tools/gen_audio.py` (numpy) do `audio/*.wav`.
- Nové zvuky přidávej **na konec** `main()` v generátoru (sdílený `rng` – jinak se změní ostatní zvuky) a do seznamu v `AudioManager._ready()`.
- Motor/smyk/náraz/řazení/vítr jsou realistické (ne syntezátorové): motor = V6 pulzy výfuku s rezonancemi + nasávání (240 zážehů/s, smyčka 1 s), smyk = pásmový šum s úzkými rezonancemi, nárazy = šum + tupá rána + úlomky; filtry přes `fft_filter` (kruhový, smyčky bezešvé).
- Zvuky: hudba menu/závod, motor (smyčka, výška podle otáček), smyk, vítr (smyčka), náraz do zdi, kovový náraz do sloupu, obrubník, řazení, odpočet, nitro, cíl, jásot davu, klik.
- Nové `.wav` se naimportují až po otevření projektu v editoru Godotu.

## Pravidla práce
- **Export APK: `gradle_build/use_gradle_build=false`** (export_presets.cfg) – s gradle buildem se nativní knihovna ukládá nekomprimovaná a APK má 77 MB místo ~27 MB. Export: `Godot_v4.7.2-stable_win64_console.exe --headless --path . --export-release Android build/apex-blitz.apk`.
- Odsazení tabulátory, soubory mají CRLF (git varuje u LF) – při úpravách skriptem zachovat konce řádků.
- Godot není v PATH (zip je v Downloads); úpravy zatím nešlo spustit – po změnách ověřit v editoru.
- **Tento soubor aktualizuj po každé změně architektury, zvuků, grafiky nebo pravidel.**

## Stav / nápady
- Možné další zvuky: checkpoint/sektor, nové nejlepší kolo.
