class_name TrackSurfaceProvider
extends Node2D
## Abstraktní „rozhraní“ trati pro auto. Auto se ptá jen přes sample(),
## takže ručně kreslená testovací trať i procedurální trať z Fáze 3 jsou
## pro fyziku zaměnitelné.


## Vyplní `out` informacemi o povrchu v bodě world_pos.
func sample(_world_pos: Vector2, _out: TrackSample) -> void:
	push_error("TrackSurfaceProvider.sample() není implementováno")


## Startovní pozice a natočení auta.
func get_start_transform() -> Transform2D:
	return Transform2D.IDENTITY


## Délka kola po středové čáře (px).
func get_length() -> float:
	return 0.0
