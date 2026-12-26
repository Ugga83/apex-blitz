class_name Season
extends RefCounted
## Týdenní sezóny: každé pondělí o půlnoci (Praha) začíná nová sezóna se 7 novými procedurálními tratěmi.
## Číslo sezóny, trati, seedy i vzhledy se počítají jen z čísla týdne => klient i server (worker.js, stejné
## konstanty EPOCH_DAY a SEASON_DAYS) se shodnou bez další komunikace a fungují i offline.
## Trať sezóny má id "w<sezóna>_<index>" (index 0–6), např. "w12_3" = 4. trať 12. sezóny.

## Číslo dne (dny od 1. 1. 1970, kalendář v Praze) pondělí, kdy začala 1. sezóna (14. 12. 2026; 7. 12. byl zkušební týden, vynulováno).
const EPOCH_DAY := 20801
const DAYS := 7
const TRACKS := 7
## Seedy procedurálních sprintů (SprintTrackGen) začínají tady, ať se nekryjí s ručně vydanými tratěmi.
const SEED_BASE := 1000
## Registr vzhledů prostředí (klíče WorldView3D.THEMES). `since` = první sezóna, od které se téma losuje; starší
## sezóny se tím nemění. Nové téma přidává `python tools/add_theme.py <id> "<Název>"` (nastaví `since` na sezónu
## o dvě dopředu, tedy takovou, kterou nikdo ještě nevidí). Pořadí v seznamu určuje rotaci, nové patří na konec.
const THEMES := [
	{"id": "sunset", "name": "Canyon", "since": 1},
	{"id": "sea", "name": "Undersea", "since": 1},
	{"id": "night", "name": "Neon", "since": 1},
	{"id": "snow", "name": "Frost", "since": 1},
	{"id": "sky", "name": "Sky", "since": 1},
	{"id": "jungle", "name": "Jungle", "since": 1},
	{"id": "space", "name": "Orbital", "since": 1},
	{"id": "grid", "name": "Grid", "since": 1},
	{"id": "volcano", "name": "Volcano", "since": 3},
	{"id": "sakura", "name": "Sakura", "since": 3},
	{"id": "aurora", "name": "Aurora", "since": 3},
]
## Poměr typů tratí v týdnu (archetypy SprintTrackGen): 2× flow, 2× technical, 2× sweep, 1× smyčka s křížením.
## Od sezóny MIX_FROM dostává trať archetyp z tohoto seznamu (posunutého podle sezóny, ať smyčka není pořád na
## stejném místě); starší sezóny mají archetyp ze seedu jako dřív, takže se jejich tratě nezměnily.
const MIX_FROM := 2
const MIX := ["flow", "technical", "sweep", "loop", "technical", "flow", "sweep"]
## Od sezóny TECH_FROM generátor skládá jen technické tratě (opts "tech"): 4× technical a 3× smyčka s nadjezdem
## a podjezdem, bez dlouhých rovinek. Starší sezóny se nemění. Po změně přegenerovat server/track_len.js (tools/len_table.gd) a nasadit Worker.
const TECH_FROM := 3
const MIX_TECH := ["loop", "technical", "loop", "technical", "technical", "loop", "technical"]


## Poslední neděle měsíce v 01:00 UTC (okamžik přechodu času v EU).
static func _last_sunday_unix(year: int, month: int) -> int:
	for d in range(31, 24, -1):
		var ts := Time.get_unix_time_from_datetime_dict({"year": year, "month": month, "day": d, "hour": 1, "minute": 0, "second": 0})
		var dt := Time.get_datetime_dict_from_unix_time(ts)
		if int(dt["weekday"]) == 0 and int(dt["month"]) == month:
			return ts
	return 0


## Posun českého času proti UTC v sekundách (letní/zimní čas).
static func prague_offset(unix: int) -> int:
	var y := int(Time.get_datetime_dict_from_unix_time(unix)["year"])
	return 7200 if unix >= _last_sunday_unix(y, 3) and unix < _last_sunday_unix(y, 10) else 3600


## Číslo dne (dny od 1. 1. 1970 podle kalendáře v Praze).
static func day_number(unix := -1) -> int:
	var u := int(Time.get_unix_time_from_system()) if unix < 0 else unix
	return floori((u + prague_offset(u)) / 86400.0)


## Číslo sezóny pro číslo dne (výchozí dnešek); před začátkem 1. sezóny vrací 1.
static func number(day := -1) -> int:
	var d := day_number() if day < 0 else day
	return maxi(floori((d - EPOCH_DAY) / float(DAYS)) + 1, 1)


## Klíč sezóny na serveru (řetězec se dá řadit): "W0012".
static func key(n: int) -> String:
	return "W%04d" % n


## Unix čas konce sezóny `n` (půlnoc v Praze po jejím posledním dnu).
static func end_unix(n: int) -> int:
	var day := EPOCH_DAY + DAYS * n
	return day * 86400 - prague_offset(day * 86400 - 3600)


static func start_unix(n: int) -> int:
	var day := EPOCH_DAY + DAYS * (n - 1)
	return day * 86400 - prague_offset(day * 86400 + 3600)


static func seconds_left() -> int:
	return maxi(end_unix(number()) - int(Time.get_unix_time_from_system()), 0)


## „3 d 4 h“, „5 h 12 min“, „12 min“.
static func left_text() -> String:
	var s := seconds_left()
	var d := s / 86400
	var h := (s % 86400) / 3600
	var m := (s % 3600) / 60
	if d > 0:
		return "%d d %d h" % [d, h]
	if h > 0:
		return "%d h %02d min" % [h, m]
	return "%d min" % maxi(m, 1)


static func track_id(n: int, i: int) -> String:
	return "w%d_%d" % [n, i]


static func track_ids(n := -1) -> PackedStringArray:
	var s := number() if n < 0 else n
	var out := PackedStringArray()
	for i in TRACKS:
		out.append(track_id(s, i))
	return out


## {"season": n, "index": i} pro id tratě sezóny, jinak prázdný slovník.
static func parse(id: String) -> Dictionary:
	if not id.begins_with("w") or id.length() < 4:
		return {}
	var p := id.substr(1).split("_")
	if p.size() != 2 or not p[0].is_valid_int() or not p[1].is_valid_int():
		return {}
	var n := p[0].to_int()
	var i := p[1].to_int()
	if n < 1 or i < 0 or i >= TRACKS or id != track_id(n, i):
		return {}
	return {"season": n, "index": i}


## Seedy, u kterých generátor nesplní požadovaný typ trati (test `tools/season_test.gd` je vypíše): id → posun seedu.
## Přidej sem řádek ZA ještě nevídanou sezónu, ne zpětně (změnila by se trať).
const RESEED := {"w111_2": 100000, "w266_1": 100000}


static func seed_of(n: int, i: int) -> int:
	return SEED_BASE + n * TRACKS + i + int(RESEED.get(track_id(n, i), 0))


## Témata dostupná v sezóně `n` (ta, jejichž `since` ≤ n), v pořadí registru. Sezóna jich použije 7 různých.
static func themes_for(n: int) -> Array:
	var out: Array = []
	for t: Dictionary in THEMES:
		if int(t["since"]) <= n:
			out.append(t["id"])
	return out


## Téma tratě `i`: sousední tratě týdne mají vždy jiné (indexy za sebou modulo počet témat ≥ 7).
static func theme_of(n: int, i: int) -> String:
	var t := themes_for(n)
	return t[(n * 3 + i) % t.size()]


static func theme_name(id: String) -> String:
	for t: Dictionary in THEMES:
		if t["id"] == id:
			return String(t["name"])
	return id.capitalize()


## Archetyp tratě (typ: flow / technical / sweep / loop); prázdný = ze seedu (sezóny před MIX_FROM).
static func archetype_of(n: int, i: int) -> String:
	if n < MIX_FROM:
		return ""
	return String((MIX_TECH if n >= TECH_FROM else MIX)[(i + n) % TRACKS])


## Volby pro SprintTrackGen.generate týdenní tratě.
static func gen_opts(n: int, i: int) -> Dictionary:
	var a := archetype_of(n, i)
	var out := {"archetype": a} if a != "" else {}
	if n >= TECH_FROM:
		out["tech"] = true
	return out


## Název tratě: vzhled + číslo sezóny a trati, např. „Neon 12·3“ (každá trať je tak jedinečná).
static func name_of(n: int, i: int) -> String:
	return "%s %d·%d" % [theme_name(theme_of(n, i)), n, i + 1]
