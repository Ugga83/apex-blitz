extends Node
## Centrální haptika. Hra volá jen Haptics.curb()/wall()/drs(), nikdy
## Input.vibrate_handheld přímo – jedno místo pro vypínač v nastavení a cooldown.
## Android: v exportu zapni oprávnění VIBRATE.

var enabled := true
var _next_allowed_ms := 0


func pulse(duration_ms: int, amplitude: float = -1.0, cooldown_ms: int = 40) -> void:
	if not enabled or not OS.has_feature("mobile"):
		return
	var now := Time.get_ticks_msec()
	if now < _next_allowed_ms:
		return
	_next_allowed_ms = now + duration_ms + cooldown_ms
	Input.vibrate_handheld(duration_ms, clampf(amplitude, -1.0, 1.0))


## Jemné „drnčení“ obrubníku; intenzita 0..1 podle rychlosti.
func curb(intensity: float) -> void:
	pulse(18, lerpf(0.15, 0.45, intensity))


## Náraz do zdi; impact_speed v px/s.
func wall(impact_speed: float) -> void:
	pulse(int(lerpf(30.0, 90.0, clampf(impact_speed / 600.0, 0.0, 1.0))), clampf(impact_speed / 500.0, 0.3, 1.0), 120)


func drs() -> void:
	pulse(35, 0.35)
