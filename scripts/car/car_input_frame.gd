class_name CarInputFrame
extends RefCounted
## Vstup pro JEDEN fyzikální tik. Fyzika nikdy nečte Input přímo – jen tenhle
## rámec. Díky tomu půjde později přehrávat vstupy, dělat telemetrii
## plyn/brzda a AI/duchy krmit stejnou cestou.

## Cílový směr volantu: -1 vlevo, 0 rovně, +1 vpravo.
var steer := 0.0
## Brzda (oba palce, nebo klávesa).
var brake := false
## KERS (Fáze 2).
var boost := false
## Automatický plyn 0..1 (do budoucna např. start ze semaforů = 0).
var throttle := 1.0


func clear() -> void:
	steer = 0.0
	brake = false
	boost = false
	throttle = 1.0


## Zabalí rámec do 1 bajtu (záznam vstupů / telemetrie / anti-cheat).
func encode() -> int:
	var s := int(signf(steer)) + 1  # 0,1,2
	return s | (int(brake) << 2) | (int(boost) << 3)


func decode(bits: int) -> void:
	steer = float((bits & 3) - 1)
	brake = (bits & 4) != 0
	boost = (bits & 8) != 0
	throttle = 1.0
