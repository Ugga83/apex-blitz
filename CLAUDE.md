# Apex Blitz (projekt Formule)

Arkádová závodní hra (formule) v **Godotu 4.7**, renderer GL Compatibility, GDScript. Komunikace s uživatelem česky.
Hlavní scéna: `res://scenes/menu/main_menu.tscn`, závod: `scenes/sandbox/physics_sandbox.tscn`.

## Architektura
- **Fyzika je 2D** (`scripts/car/`, `scripts/track/`), 10 px = 1 m. Auto (`Car`) se pohybuje v rovině, trať je spline (`SplineTrack`); zeď tratě je analytická (`CarPhysics.resolve_wall`), bez fyzikálního enginu.
- **Vykreslení je 3D** (`scripts/view3d/`): `WorldView3D` staví mesh trati, kaňon, město; `Scenery3D` jsou stavěče geometrie (obox, skály, kaktusy, textury). 2D grafika se skrývá.
- **Pevné překážky**: `WorldView3D._add_obstacle()` registruje kruhy (sloupy portálů a startovní brány) do `Car.obstacle_pos/obstacle_radius`; kolizi řeší `CarPhysics.resolve_obstacles`, signál `Car.obstacle_hit`. Nový pevný objekt = přidat `_add_obstacle` u jeho stavby.
- **Online tabulka časů**: `server/` = Cloudflare Worker (`worker.js`, D1 databáze `apex-blitz`, `schema.sql`) na `https://apex-blitz.vladimir-madar.workers.dev`; API `GET/POST /api/times`. Klient: `RaceDb.fetch_online()` / `_push_online()` (lokální `race_db.json` zůstává jako záloha); nasazení `cd server && npx wrangler deploy`. **Hra je jen pro Android** (webový export se nepoužívá; Worker je čisté API bez webu). **Účty přes Google**: autoload `Account` (`scripts/autoload/account.gd`) otevře `/auth/login?state=…`, Worker (OAuth code flow, secrety `GOOGLE_CLIENT_ID`, `GOOGLE_CLIENT_SECRET` přes `wrangler secret put`) vytvoří uživatele v D1 (`users`, `sessions`, `login_codes`) a hra token vyzvedne přes `/api/auth/poll`; časy se pak ukládají pod jménem účtu. Ovládání v Nastavení.
- **Autoloady** (`scripts/autoload/`): `GameSettings` (nastavení, ukládá se do ConfigFile), `AudioManager`, `RaceDb`, `Haptics`, `InputBootstrap`, `UpdateChecker`.
- **UI** (`scripts/ui/`): menu, garáž, nastavení, pauza, HUD, síň slávy; `UiKit` = pomocné stavěče.

## Grafika
- Styl převzatý z projektu Hvězdný Odkaz (`C:\Users\vladi\hra`, komiks ve stylu XIII): **toon světlo + inkoustová linka** (inverted hull, `resources/outline.gdshader`, stavěč `scripts/view3d/comic_3d.gd` → `Comic3D.toon(mat, outline)`) na autě a skalách, plus post-process `resources/comic_post.gdshader` (tiskový raster / šrafování jen ve stínech, volitelné odbarvení noir; obloha zůstává čistá).
- Nový pevný materiál ve 3D: obalit `Comic3D.toon()`. Linka u sloučených meshů je po normálách (`smooth_k = 0`), proto ji nedávat na velké meshe (trať, věže).
- Předvolby (Starý bulvár s obrysy / s rastrem, Neon noc, Arkáda, Akvarel, Noir se šrafy, Plakát, Risograf, Synthwave, Blueprint, Miniatura, Film) v `GameSettings.COMIC_STYLES` (každá přepisuje parametry `comic_post.gdshader`, výchozí viz `_apply_comic_style`), přepínání klávesou **F6** za jízdy nebo v Nastavení; styl s klíčem `"shader": "grade"` použije `resources/grade_post.gdshader` (jas → 5barevná paleta `ramp`, posterizace, rastr, obrysy, nesouosost, scanlines, tilt-shift, zrno; linka na autě vypnuta `outline_px: 0`); použití v `physics_sandbox._apply_comic_style()` (vybírá shader podle `<shader>_post.gdshader`) (vypnutí komiksu vypne i linku).

## Zvuk
- Žádné externí vzorky: vše generuje `python tools/gen_audio.py` (numpy) do `audio/*.wav`.
- Nové zvuky přidávej **na konec** `main()` v generátoru (sdílený `rng` – jinak se změní ostatní zvuky) a do seznamu v `AudioManager._ready()`.
- Motor/smyk/náraz/řazení/vítr jsou realistické (ne syntezátorové): motor = V6 pulzy výfuku s rezonancemi + nasávání (240 zážehů/s, smyčka 1 s), smyk = pásmový šum s úzkými rezonancemi, nárazy = šum + tupá rána + úlomky; filtry přes `fft_filter` (kruhový, smyčky bezešvé).
- Zvuky: hudba menu/závod, motor (smyčka, výška podle otáček), smyk, vítr (smyčka), náraz do zdi, kovový náraz do sloupu, obrubník, řazení, odpočet, nitro, cíl, jásot davu, klik.
- Nové `.wav` se naimportují až po otevření projektu v editoru Godotu.

## Pravidla práce
- Odsazení tabulátory, soubory mají CRLF (git varuje u LF) – při úpravách skriptem zachovat konce řádků.
- Godot není v PATH (zip je v Downloads); úpravy zatím nešlo spustit – po změnách ověřit v editoru.
- **Tento soubor aktualizuj po každé změně architektury, zvuků, grafiky nebo pravidel.**

## Stav / nápady
- Komiksový styl zatím neověřen v editoru Godotu (linka na sloučené karoserii může mít mezery na hranách kvádrů).
- Rozhodnout, která předvolba komiksového stylu zůstane (ostatní smazat).
- Možné další zvuky: checkpoint/sektor, nové nejlepší kolo.
