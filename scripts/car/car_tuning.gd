class_name CarTuning
extends Resource
## Všechny ladicí parametry jednoho TŘÍDY auta (F3, F1, Retro...).
## Jeden .tres = jedna kategorie se stejnou fyzikou pro všechny hráče (0 % P2W).
## Jednotky: 10 px = 1 m. Rychlost v px/s (×0.36 = km/h).
## Tip: za běhu hry otevři Remote strom → Car → tuning a laď hodnoty živě.

@export_group("Motor a brzdy")
## Teoretická maximální rychlost na asfaltu (800 px/s ≈ 288 km/h).
@export var max_speed := 800.0
## Zrychlení z nuly (px/s²). Klesá k nule u max_speed podle power_curve.
@export var engine_accel := 420.0
## Tvar křivky výkonu: vyšší = déle silné zrychlení, ostřejší strop.
@export_range(0.5, 4.0) var power_curve := 2.0
## Plné brzdění (oba palce, rovně), px/s² (850 ≈ 8,7 g – arkádově ostré).
@export var brake_decel := 850.0
## Valivý / aerodynamický odpor (lineární, 1/s).
@export var rolling_drag := 0.08
## Jak rychle auto ztrácí rychlost nad lokálním limitem (např. vjezd do trávy), 1/s.
@export var overspeed_drag := 2.0

@export_group("Řízení")
## Max. rejd předních kol při nízké rychlosti.
@export_range(5.0, 45.0) var max_steer_angle_deg := 32.0
## Násobek rejdu při max. rychlosti (stabilita na rovinkách).
@export_range(0.1, 1.0) var high_speed_steer_factor := 0.45
## Rozvor (px) – kratší = hbitější auto.
@export var wheelbase := 48.0
## Rychlost natáčení volantu k plnému rejdu (1/s). Digitální vstup -> analogový pocit.
@export var steer_in_rate := 3.8
## Rychlost vracení / přehození volantu (1/s) – rychlejší než natáčení.
@export var steer_out_rate := 6.5
## Násobek rychlosti volantu při max. rychlosti (menší = plynulejší na rovince).
@export_range(0.2, 1.0) var steer_high_speed_rate := 0.6

@export_group("Trakce (KidsCanCode model)")
## Jak rychle se směr pohybu přitahuje ke směru karoserie při NÍZKÉ rychlosti (1/s).
## Vyšší = auto drží jako po kolejích.
@export var traction_slow := 7.0
## Totéž při VYSOKÉ rychlosti. Nižší = víc klouže / podtáčí ve vysoké rychlosti.
@export var traction_fast := 4.0
## Rychlost (px/s), kolem které se trakce mění ze „slow“ na „fast“.
@export var slip_speed := 450.0
## Max. rychlost couvání (px/s).
@export var max_reverse_speed := 100.0
## Boční rychlost (px/s), od které auto „klouže“ (stopy gum, zvuk).
@export var slide_threshold := 50.0

@export_group("Drift (oba palce + zatáčení)")
## Minimální dopředná rychlost pro zahájení driftu.
@export var drift_min_speed := 220.0
## Jak moc musí být natočený volant, aby brzda = drift (jinak čisté brzdění).
@export_range(0.0, 1.0) var drift_steer_threshold := 0.35
## Násobek trakce v driftu (0.25 = pneumatiky drží čtvrtinu); po driftu se vrací.
@export_range(0.05, 1.0) var drift_grip := 0.25
## Rychlost poklesu gripu při vstupu do driftu (1/s).
@export var drift_grip_drop_rate := 4.0
## Rychlost návratu gripu po driftu (1/s) – „chytání“ smyku.
@export var grip_recovery_rate := 2.0
## Kolik plynu zůstává v driftu (0..1).
@export_range(0.0, 1.0) var drift_throttle := 0.6
## Ztráta rychlosti v driftu (px/s²) – výrazně menší než plná brzda.
@export var drift_scrub := 160.0

@export_group("Kolize se zdí")
## Poloměr kolizního kruhu auta (px).
@export var car_radius := 18.0
## Odraz od zdi (0 = lepí se, 1 = pružný míček).
@export_range(0.0, 1.0) var wall_restitution := 0.25
## Kolik tečné rychlosti zůstane po nárazu.
@export_range(0.0, 1.0) var wall_tangent_keep := 0.75
## Jak moc se auto po nárazu srovná podél zdi (anti-frustrace na mobilu).
@export_range(0.0, 1.0) var wall_align := 0.35
## Od jaké normálové rychlosti hlásit náraz (haptika, kamera).
@export var wall_hit_min_speed := 60.0
