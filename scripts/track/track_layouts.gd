class_name TrackLayouts
extends RefCounted
## Půdorysy tratí z obrázku (Canyon, Undersea) jako kontrolní body
## uzavřené smyčky (48 vyhlazených bodů) v pixelech zdrojového obrázku (osa y dolů).
## SplineTrack je vycentruje a přeškáluje na layout_length.
##
## Ostatní půdorysy z obrázku se kříží samy se sebou
## nebo mají křižovatky/mosty. SplineTrack počítá povrch jako nejbližší bod středové
## čáry, takže by se na křížení poznal špatný úsek – proto tu nejsou.

const LAYOUTS := {
	"canyon": [Vector2(500.4, 123.0), Vector2(504.1, 142.1), Vector2(515.0, 158.9), Vector2(529.6, 172.4), Vector2(548.9, 180.3), Vector2(568.8, 181.9), Vector2(588.8, 181.2), Vector2(609.2, 176.5), Vector2(624.8, 164.2), Vector2(639.5, 150.8), Vector2(656.8, 140.8), Vector2(677.3, 136.4), Vector2(697.2, 135.9), Vector2(717.2, 136.7), Vector2(737.8, 140.8), Vector2(754.6, 151.1), Vector2(763.4, 168.9), Vector2(773.9, 185.7), Vector2(791.2, 197.5), Vector2(810.0, 204.2), Vector2(828.2, 212.5), Vector2(848.6, 214.7), Vector2(863.2, 201.9), Vector2(867.2, 182.4), Vector2(872.5, 162.1), Vector2(878.5, 143.0), Vector2(879.6, 123.2), Vector2(874.8, 103.8), Vector2(863.3, 86.5), Vector2(845.0, 79.3), Vector2(825.1, 78.1), Vector2(805.5, 71.2), Vector2(791.4, 57.1), Vector2(776.6, 43.9), Vector2(757.0, 41.6), Vector2(736.5, 46.1), Vector2(719.0, 55.5), Vector2(704.1, 68.8), Vector2(685.7, 78.8), Vector2(666.5, 84.4), Vector2(646.7, 86.9), Vector2(626.7, 88.0), Vector2(607.5, 95.7), Vector2(592.5, 109.0), Vector2(576.2, 120.4), Vector2(555.6, 121.8), Vector2(536.5, 115.8), Vector2(516.8, 113.3)],
	"undersea": [Vector2(963.8, 401.1), Vector2(969.1, 421.1), Vector2(984.6, 436.5), Vector2(1004.5, 441.6), Vector2(1025.1, 434.0), Vector2(1044.7, 424.2), Vector2(1062.5, 413.1), Vector2(1079.6, 399.2), Vector2(1095.8, 384.4), Vector2(1111.7, 370.6), Vector2(1130.2, 358.8), Vector2(1149.4, 350.3), Vector2(1171.0, 346.5), Vector2(1192.0, 352.0), Vector2(1209.4, 363.8), Vector2(1225.2, 379.0), Vector2(1233.9, 398.7), Vector2(1227.8, 418.6), Vector2(1222.3, 439.7), Vector2(1227.4, 459.8), Vector2(1244.3, 472.9), Vector2(1266.1, 472.9), Vector2(1286.6, 468.1), Vector2(1306.9, 460.0), Vector2(1320.9, 443.4), Vector2(1326.3, 423.2), Vector2(1320.2, 402.3), Vector2(1315.1, 382.1), Vector2(1313.1, 360.2), Vector2(1305.5, 339.6), Vector2(1295.4, 321.2), Vector2(1282.6, 303.4), Vector2(1264.3, 291.6), Vector2(1243.6, 291.5), Vector2(1223.8, 301.0), Vector2(1205.3, 310.8), Vector2(1184.1, 316.1), Vector2(1162.2, 314.2), Vector2(1141.5, 311.0), Vector2(1119.5, 311.0), Vector2(1098.0, 315.6), Vector2(1080.0, 326.1), Vector2(1065.0, 342.2), Vector2(1047.9, 354.2), Vector2(1026.6, 359.2), Vector2(1004.6, 359.8), Vector2(984.4, 364.5), Vector2(969.6, 380.4)],
}


## Půdorysy, které se kříží samy se sebou (osmička s nadjezdem). Povrch se u nich
## hledá okolo posledního známého úseku (viz SplineTrack.sample) a generátor
## nehlídá minimální odstup částí trati.
const CROSSING := ["canyon_city", "frost_run"]

## Otevřené tratě start → cíl: prvních `count` bodů z uzavřeného půdorysu `src`
## (zbytek smyčky chybí, takže start a cíl jsou daleko od sebe).
const OPEN_ARCS := {
	"canyon_run": {"src": "canyon", "count": 40},
	"undersea_run": {"src": "undersea", "count": 40},
	# Noční trať: tentýž půdorys od opačné strany smyčky (`from` = index prvního bodu).
	"neon_run": {"src": "canyon", "from": 20, "count": 40, "fix": "neon"},
	# Zasněžený průsmyk: vygenerovaná smyčka s křížením (trať přejíždí sama sebe po nadjezdu).
	"frost_run": {"gen": "frost"},
	# Procedurální sprinty: seed je napevno => všichni hráči mají stejnou trať.
	"skybridge_run": {"gen": "sprint", "seed": 5},
	"jungle_run": {"gen": "sprint", "seed": 19},
	"orbital_run": {"gen": "sprint", "seed": 50},
	"grid_run": {"gen": "sprint", "seed": 2},
	# Nová: sem {"gen": "sprint", "seed": N} + záznam v CATALOG (length z tools/sprint_browser) + TRACKS/TRACK_LEN ve worker.js.
}

## Katalog závodních tratí (výběr v menu, Hall of Fame, HUD). `length` = délka v px
## (10 px = 1 m), `theme` = vzhled prostředí (viz WorldView3D._build_environment).
## Nová trať: přidat sem + do TRACKS v server/worker.js (a nasadit Worker).
const CATALOG := [
	{"id": "canyon_run", "name": "Canyon Run", "desc": "Západ slunce, kaňon a město", "length": 22000.0, "theme": "sunset"},
	{"id": "undersea_run", "name": "Undersea Run", "desc": "Korálový útes pod hladinou", "length": 26000.0, "theme": "sea"},
	{"id": "neon_run", "name": "Neon Run", "desc": "Noční město plné neonů", "length": 24000.0, "theme": "night"},
	{"id": "frost_run", "name": "Frost Run", "desc": "Zasněžený průsmyk s nadjezdem", "length": 24000.0, "theme": "snow"},
	{"id": "skybridge_run", "name": "Sky Bridge", "desc": "Dálnice nad mraky", "length": 28881.0, "theme": "sky"},
	{"id": "jungle_run", "name": "Jungle Falls", "desc": "Prales, vodopády a mlha", "length": 30181.0, "theme": "jungle"},
	{"id": "orbital_run", "name": "Orbital Loop", "desc": "Trať u vesmírné stanice", "length": 27220.0, "theme": "space"},
	{"id": "grid_run", "name": "Grid Tunnel", "desc": "Synthwave mřížka", "length": 30601.0, "theme": "grid"},
]
const DEFAULT_TRACK := "canyon_run"

## Délky týdenních tratí (px), počítají se z generátoru při prvním použití.
static var _len_cache := {}


## Tratě aktuální sezóny (7 ks) – to, co se hraje a vybírá v menu.
static func weekly(n := -1) -> Array:
	var s := Season.number() if n < 0 else n
	var out: Array = []
	for i in Season.TRACKS:
		out.append(_weekly_info(s, i))
	return out


static func _weekly_info(n: int, i: int) -> Dictionary:
	return {"id": Season.track_id(n, i), "name": Season.name_of(n, i), "desc": "", "length": 0.0,
		"theme": Season.theme_of(n, i), "weekly": true, "season": n, "index": i}


## Tratě, které se hrají v menu (aktuální týdenní sada).
static func catalog() -> Array:
	return weekly()


## Ručně vydané tratě (denní výzva, turnaje, Hall of Fame).
static func classic() -> Array:
	return CATALOG


## Hall of Fame: týdenní tratě a za nimi klasické.
static func hof_list() -> Array:
	var out := weekly()
	out.append_array(CATALOG)
	return out


static func is_weekly(id: String) -> bool:
	return not Season.parse(id).is_empty()


## První trať aktuální sezóny.
static func default_track() -> String:
	return Season.track_id(Season.number(), 0)


## Vybraná trať se hraje jen z aktuální sezóny: trať z minulého týdne se nahradí tratí téhož pořadí z té současné,
## klasická (nebo neznámá) trať první týdenní. Klasické tratě zůstávají jen pro denní výzvu, turnaje a Hall of Fame.
static func sanitize(id: String) -> String:
	var w := Season.parse(id)
	if w.is_empty():
		return default_track()
	return id if int(w["season"]) == Season.number() else Season.track_id(Season.number(), int(w["index"]))


static func info(id: String) -> Dictionary:
	var w := Season.parse(id)
	if not w.is_empty():
		return _weekly_info(int(w["season"]), int(w["index"]))
	for t: Dictionary in CATALOG:
		if t["id"] == id:
			return t
	return CATALOG[0]


## Délka tratě v px (týdenní se vygeneruje a zapamatuje).
static func length_of(id: String) -> float:
	var w := Season.parse(id)
	if w.is_empty():
		return float(info(id)["length"])
	if not _len_cache.has(id):
		var g := SprintTrackGen.generate(Season.seed_of(int(w["season"]), int(w["index"])), gen_opts(id))
		_len_cache[id] = float(g["length"]) if g["ok"] else 28000.0
	return _len_cache[id]


static func ids() -> PackedStringArray:
	var out := PackedStringArray(LAYOUTS.keys())
	out.append_array(PackedStringArray(CROSSING))
	out.append_array(PackedStringArray(OPEN_ARCS.keys()))
	return out


static func has_layout(id: String) -> bool:
	return LAYOUTS.has(id) or id in CROSSING or OPEN_ARCS.has(id) or is_weekly(id)


static func allows_crossing(id: String) -> bool:
	return id in CROSSING


## Seed procedurálního sprintu pro dané id, jinak -1.
static func sprint_seed(id: String) -> int:
	var w := Season.parse(id)
	if not w.is_empty():
		return Season.seed_of(int(w["season"]), int(w["index"]))
	if OPEN_ARCS.has(id) and OPEN_ARCS[id].get("gen", "") == "sprint":
		return int(OPEN_ARCS[id]["seed"])
	return -1


## Volby generátoru sprintu pro id tratě (týdenní trať dostane archetyp podle poměru typů v týdnu).
static func gen_opts(id: String) -> Dictionary:
	var w := Season.parse(id)
	return Season.gen_opts(int(w["season"]), int(w["index"])) if not w.is_empty() else {}


## Otevřená trať (start → cíl), ne smyčka.
static func is_open(id: String) -> bool:
	return OPEN_ARCS.has(id) or is_weekly(id)


## Osmička (Bernoulliho lemniskáta) s lehkým vlněním, aby nebyla příliš pravidelná.
static func _canyon_city() -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := 48
	for i in n:
		var t := TAU * i / n
		var d := 1.0 + sin(t) * sin(t)
		var x := cos(t) / d
		var y := sin(t) * cos(t) / d * 1.5
		x += 0.10 * sin(3.0 * t + 0.6)
		y += 0.10 * cos(2.0 * t)
		out.append(Vector2(x, y) * 1000.0)
	return out


## Půdorys Frost Run: prodloužená cykloida (trochoida) s jednou smyčkou uprostřed, ramena k startu a cíli
## jsou navíc zvlněná (S-zatáčky). Trať se zhruba ve 33 % a 67 % délky kříží; první průjezd je nadjezd,
## druhý podjezd (viz SplineTrack._detect_crossing). Zvlnění nesmí vést ramena k sobě ani ke smyčce.
static func _frost() -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := 110
	var d := 3.0
	var span := 3.8
	var amp := 0.7
	var k := 3.0
	var t0 := 1.6
	for i in n:
		var t := -span + 2.0 * span * float(i) / float(n - 1)
		var u := clampf((absf(t) - t0) / 1.2, 0.0, 1.0)
		var w := u * u * (3.0 - 2.0 * u)
		var wave := amp * w * sin(k * (absf(t) - t0))
		out.append(Vector2(t - d * sin(t), -(1.0 - d * cos(t)) + wave) * 1000.0)
	return out


## Body půdorysu vycentrované na těžiště (stále v pixelech obrázku, bez škálování).
static func get_points(id: String) -> PackedVector2Array:
	if id == "canyon_city":
		return _center(_canyon_city())
	if OPEN_ARCS.has(id):
		var arc: Dictionary = OPEN_ARCS[id]
		if arc.get("gen", "") == "frost":
			return _center(_frost())
		var all: Array = LAYOUTS[arc["src"]]
		var from: int = arc.get("from", 0)
		var part: Array = []
		for i in int(arc["count"]):
			part.append(all[(from + i) % all.size()])
		var pts := _center(PackedVector2Array(part))
		return _neon_fix(pts) if arc.get("fix", "") == "neon" else pts
	return _center(PackedVector2Array(LAYOUTS[id]))


## Neon Run: ostré obrátky (R ~ 37 m) na ~72 % trati nahradí půlkruh o R ~ 100 m a vracející rameno
## odsune o ~30 jednotek dál, aby se do něj vešel. Body (po vycentrování) 27–31 = půlkruh, 32–39 plynule dosunuté.
static func _neon_fix(pts: PackedVector2Array) -> PackedVector2Array:
	var out := pts.duplicate()
	var c := Vector2(-150.0, 40.0)
	var r := 47.0
	var k := 27
	for deg in [30.0, 60.0, 90.0, 120.0, 150.0]:
		var a := deg_to_rad(deg)
		out[k] = c + Vector2(-sin(a), -cos(a)) * r
		k += 1
	# Start: pravý úhel (R ~ 25 jednotek) nahrazen pozvolným obloukem.
	var st := [Vector2(105.0, 92.0), Vector2(140.0, 92.0), Vector2(172.0, 84.0), Vector2(190.0, 58.0), Vector2(190.0, 36.0)]
	for i in st.size():
		out[i] = st[i]
	out[22] = Vector2(-87.0, -29.0)
	out[23] = Vector2(-104.0, -17.0)
	out[24] = Vector2(-122.0, -9.0)
	out[25] = Vector2(-140.0, -7.0)
	out[26] = Vector2(-158.0, -8.0)
	var dys := [30.0, 30.0, 28.0, 24.0, 18.0, 12.0, 6.0, 0.0]
	for i in dys.size():
		out[32 + i] = pts[32 + i] + Vector2(0.0, dys[i])
	return out


static func _center(pts: PackedVector2Array) -> PackedVector2Array:
	var sum := Vector2.ZERO
	for p in pts:
		sum += p
	var c := sum / pts.size()
	var out := PackedVector2Array()
	for p in pts:
		out.append(p - c)
	return out
