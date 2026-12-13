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
const CROSSING := ["canyon_city"]

## Otevřené tratě start → cíl: prvních `count` bodů z uzavřeného půdorysu `src`
## (zbytek smyčky chybí, takže start a cíl jsou daleko od sebe).
const OPEN_ARCS := {
	"canyon_run": {"src": "canyon", "count": 40},
	"undersea_run": {"src": "undersea", "count": 40},
	# Noční trať: tentýž půdorys od opačné strany smyčky (`from` = index prvního bodu).
	"neon_run": {"src": "canyon", "from": 20, "count": 40},
}

## Katalog závodních tratí (výběr v menu, Hall of Fame, HUD). `length` = délka v px
## (10 px = 1 m), `theme` = vzhled prostředí (viz WorldView3D._build_environment).
## Nová trať: přidat sem + do TRACKS v server/worker.js (a nasadit Worker).
const CATALOG := [
	{"id": "canyon_run", "name": "Canyon Run", "desc": "Západ slunce, kaňon a město", "length": 22000.0, "theme": "sunset"},
	{"id": "undersea_run", "name": "Undersea Run", "desc": "Korálový útes pod hladinou", "length": 26000.0, "theme": "sea"},
	{"id": "neon_run", "name": "Neon Run", "desc": "Noční město plné neonů", "length": 24000.0, "theme": "night"},
]
const DEFAULT_TRACK := "canyon_run"


static func catalog() -> Array:
	return CATALOG


static func info(id: String) -> Dictionary:
	for t: Dictionary in CATALOG:
		if t["id"] == id:
			return t
	return CATALOG[0]


static func ids() -> PackedStringArray:
	var out := PackedStringArray(LAYOUTS.keys())
	out.append_array(PackedStringArray(CROSSING))
	out.append_array(PackedStringArray(OPEN_ARCS.keys()))
	return out


static func has_layout(id: String) -> bool:
	return LAYOUTS.has(id) or id in CROSSING or OPEN_ARCS.has(id)


static func allows_crossing(id: String) -> bool:
	return id in CROSSING


## Otevřená trať (start → cíl), ne smyčka.
static func is_open(id: String) -> bool:
	return OPEN_ARCS.has(id)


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


## Body půdorysu vycentrované na těžiště (stále v pixelech obrázku, bez škálování).
static func get_points(id: String) -> PackedVector2Array:
	if id == "canyon_city":
		return _center(_canyon_city())
	if OPEN_ARCS.has(id):
		var arc: Dictionary = OPEN_ARCS[id]
		var all: Array = LAYOUTS[arc["src"]]
		var from: int = arc.get("from", 0)
		var part: Array = []
		for i in int(arc["count"]):
			part.append(all[(from + i) % all.size()])
		return _center(PackedVector2Array(part))
	return _center(PackedVector2Array(LAYOUTS[id]))


static func _center(pts: PackedVector2Array) -> PackedVector2Array:
	var sum := Vector2.ZERO
	for p in pts:
		sum += p
	var c := sum / pts.size()
	var out := PackedVector2Array()
	for p in pts:
		out.append(p - c)
	return out
