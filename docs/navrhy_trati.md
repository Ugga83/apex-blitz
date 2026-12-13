# Návrhy dalších tratí (Apex Blitz)

Podklad: koncept s 10 prostředími (TRACK 01–10). Čísla z konceptu se v UI nepoužívají, trať se pozná podle jména a `id`.
Všechny tratě jsou zatím OTEVŘENÉ (start → cíl). Pro tebe: co je hotové, co je nové, v jakém pořadí to dělat.

## Přehled

| Koncept | Jméno | `id` | `theme` | Stav | Náročnost |
|---|---|---|---|---|---|
| 02 | Canyon Run | `canyon_run` | `sunset` | HOTOVO | – |
| 06 | Undersea Run | `undersea_run` | `sea` | HOTOVO | – |
| 01 | Neon Night City | `neon_city_run` | `night` | nové (téma `night` už je v plánu) | nízká |
| 03 | Arctic Aurora | `arctic_run` | `arctic` | nové | střední |
| 09 | Sky Bridge | `skybridge_run` | `sky` | nové | nízká |
| 08 | Volcano Forge | `volcano_run` | `lava` | nové | střední |
| 07 | Jungle Falls | `jungle_run` | `jungle` | nové | střední–vysoká |
| 05 | Grid Tunnel | `grid_run` | `grid` | nové | nízká |
| 10 | Industrial Core | `industrial_run` | `industrial` | nové | střední |
| 04 | Orbital Loop | `orbital_run` | `space` | nové | vysoká |

Doporučené pořadí: **01 → 09 → 05 → 03 → 08 → 10 → 07 → 04** (od nejlevnějších, těch co skoro nepotřebují nové stavěče geometrie).

## Detail jednotlivých tratí

### 01 Neon Night City (`night`)
- **Nálada:** noční velkoměsto, fialová a azurová neonová záře, mokrý asfalt.
- **Nebe/mlha:** `sky_top` téměř černá modrá (0.02, 0.02, 0.1), `sky_horizon` purpurová (0.35, 0.1, 0.5), mlha fialová.
- **Prostředí:** mrakodrapy z `obox` s emisivními okny (textura oken už v `Scenery3D` je z města v Canyon Run), velké neonové billboardy (emisivní quady), zábradlí s azurovým neonovým pruhem.
- **Specialita:** pruhy neonu podél trati svítí podle rychlosti; odrazy v mokré vozovce (jen levný trik: lesklý materiál + světlé pruhy, bez SSR).
- **Hratelnost:** široké rychlé úseky, ostré šikany mezi budovami.
- **Zvuk:** ozvěna motoru mezi budovami (stejný motor, jen dohrávka reverbu přes `AudioServer` bus).
- **Poznámka:** využije téma `night`, které je v `WorldView3D.THEMES` zmíněné v dokumentaci.

### 09 Sky Bridge (`sky`)
- **Nálada:** dálnice vysoko nad mraky, zlatý východ slunce, klid a rychlost.
- **Nebe:** světle modrá → zlatá, žádná mlha, měkké světlo.
- **Prostředí:** moře mraků (rovina s průhlednou texturou + pár koulí/plátů), betonové pilíře mostu mizející dolů do mraků (využít `_build_pillars`), dálné mosty na horizontu.
- **Specialita:** trať je most bez okolních zdí; „zeď" je jen zábradlí, mimo trať = pád/respawn nebo prostě silné zpomalení (jednoduché: zeď z `resolve_wall`).
- **Hratelnost:** dlouhé obloukové zatáčky, drift na vysoké rychlosti.
- **Zvuk:** silnější vítr, tichá hudba.

### 05 Grid Tunnel (`grid`)
- **Nálada:** retro synthwave, tunel z modro-oranžové mřížky.
- **Prostředí:** žádné město ani ground, jen „tunelová" geometrie: série prstenců (`ArrayMesh` z kruhů), neonové čáry podél trati, hvězdný/černý pozadí.
- **Specialita:** barva mřížky se mění po sektorech (modrá ↔ oranžová); velmi levné na GPU (žádné textury, jen emisivní čáry).
- **Hratelnost:** čistá rychlostní trať, krátké šikany.
- **Poznámka:** nejrychlejší trať na výrobu, dobrý test dalšího „abstraktního" tématu.

### 03 Arctic Aurora (`arctic`)
- **Nálada:** led, sníh, polární záře, ledové oblouky nad tratí.
- **Nebe:** tmavě modrá s polární září (poloprůhledný zvlněný pás, animovaný v shaderu: zelená → tyrkysová).
- **Prostředí:** ledovce (`rock_c` s bílo-modrým materiálem), sněžná textura místo písku, svítící ledové oblouky (torus/oblouky přes trať, vzor je portál/brána).
- **Specialita:** kluzký povrch – nižší přilnavost (`CarPhysics` parametr `grip` pro úsek/trať), driftování.
- **Pevné překážky:** sloupy oblouků přes `_add_obstacle`.
- **Zvuk:** hvízdání větru, tlumený smyk.

### 08 Volcano Forge (`lava`)
- **Nálada:** sopka v pozadí, řeky lávy podél trati, zrezlé průmyslové stavby.
- **Nebe:** temně rudá/oranžová, kouř, žhavé jiskry.
- **Prostředí:** černé skály (`rock_*` tmavý materiál), láva = animovaná emisivní plocha (posun UV), sopka na horizontu (kužel + oranžový kráter, světlo).
- **Specialita:** pulzující světlo lávy; občasné jiskry (MultiMesh jako bubliny u `SeaLife3D`, jen místo bublin stoupají jiskry).
- **Hratelnost:** úzké pasáže nad lávou, ostré zatáčky.
- **Zvuk:** hluboké dunění v pozadí.

### 10 Industrial Core (`industrial`)
- **Nálada:** obří tovární tunel, potrubí, kovové oblouky, oranžové výstražné světlo.
- **Prostředí:** tunelové žebra (prstence jako u Grid, ale kovové), trubky podél stěn, reflektory, pára.
- **Specialita:** uzavřený prostor = silná ozvěna; v sektorech blikající světla.
- **Hratelnost:** těsný tunel, bez volného prostoru mimo trať.
- **Poznámka:** sdílí generátor prstenců s Grid Tunnel.

### 07 Jungle Falls (`jungle`)
- **Nálada:** deštný prales, vodopády, mech, ranní mlha.
- **Prostředí:** obří stromy (válec + koruna z koulí/kuželů, v MultiMesh), vodopády (svislé průhledné pruhy s posunem UV), liány, zelená mlha.
- **Specialita:** vodopády a řeka podél trati, občasné závoje mlhy.
- **Hratelnost:** klikatá lesní cesta, střídání stínu a světla.
- **Poznámka:** nejvíc objektů → hlídat výkon na mobilu (nízká kvalita, hodně instancování přes MultiMesh).

### 04 Orbital Loop (`space`)
- **Nálada:** průhledná trať u vesmírné stanice, nad Zemí.
- **Prostředí:** hvězdné nebe (už procedurální nebo cubemap), Země jako velká koule, stanice z `obox` a prstenců, skleněná trubice kolem trati.
- **Specialita:** nulová/nízká gravitace vizuálně (lehké houpání kamery), svítící hrany trati.
- **Hratelnost:** dlouhé smyčky a esíčka.
- **Poznámka:** v rovinné 2D fyzice nejde o skutečné smyčky, vizuální „vzlet" je jen kamera/náklon. Nejvíc práce, dělat až nakonec.

## Společný postup pro každou novou trať

1. **Půdorys:** přidat položku do `TrackLayouts.OPEN_ARCS` (tvar oblouků) a do `TrackLayouts.CATALOG` (`id`, `name`, `desc`, `length`, `theme`).
2. **Téma:** přidat klíč do `WorldView3D.THEMES` (`sky_top`, `sky_horizon`, `ground_horizon`, `ground_bottom`, `ambient`, `ambient_energy`, `lamp`…).
3. **Prostředí:** nová `_build_<téma>()` vedle `_build_canyon_and_city()` / `_build_sea()`; v `_ready` větvit podle `theme`. Nové stavěče do `Scenery3D`.
4. **Materiály:** vždy obalit `Comic3D.toon()`, ať sedí Film teal & orange.
5. **Překážky:** pevné objekty registrovat přes `_add_obstacle()`.
6. **Server:** přidat `id` do `TRACKS` v `server/worker.js` a nasadit (`cd server && npx wrangler deploy`), jinak server odmítne časy kódem 400.
7. **Zvuk (volitelně):** nový ambient na konec `main()` v `tools/gen_audio.py` + do seznamu v `AudioManager._ready()`.
8. **Výkon:** držet se nízké kvality (škála 3D 0.6 na mobilu, bez glow), hodně objektů přes MultiMesh.
9. **Dokumentace:** doplnit `CLAUDE.md` (Tratě).

## Omezení
- Uzavřený okruh závodní logika neumí; všechno jsou start → cíl.
- Fyzika je 2D; „smyčky" a výškové rozdíly jsou jen vizuální.
- Grip na ledu a podobné specifika vyžadují malou úpravu `CarPhysics` (parametr per trať).
- Godot jde spustit jen v editoru, každou trať je třeba ověřit vizuálně a na telefonu.
