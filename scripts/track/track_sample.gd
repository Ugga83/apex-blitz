class_name TrackSample
extends RefCounted
## Výsledek dotazu „kde na trati jsem?“ pro jeden bod. Recykluje se (bez alokací).

var surface: SurfaceParams
## Vzdálenost od středové čáry (px, vždy >= 0).
var lateral_distance := 0.0
## +1 vpravo od středové čáry (ve směru jízdy), -1 vlevo.
var side := 1.0
## Jednotkový vektor od středové čáry k bodu (směr „ven“, do zdi).
var outward := Vector2.UP
## Směr jízdy v nejbližším bodě středové čáry.
var tangent := Vector2.RIGHT
## Ujetá vzdálenost podél středové čáry (px) – pro sektory a kola.
var progress := 0.0
## Polovina šířky asfaltu včetně obrubníku.
var half_width := 0.0
## Vzdálenost zdi od středové čáry.
var wall_distance := INF
