extends Node2D
## Prohlížeč seedů sprintových tratí: godot --path . tools/sprint_browser.tscn
## Šipky ←/→ = další/předchozí strana (20 seedů), PgUp/PgDn = ±10 stran.
## Spuštění s `-- --page=N --shot=cesta.png` uloží snímek strany a skončí.
## Žlutý kroužek = křížení (nadjezd/podjezd). Zeleně start, červeně cíl, oranžově most, fialově tunel, modře kopec.
const COLS := 5
const ROWS := 4
var page := 0
var cache := {}


func _ready() -> void:
	var shot := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--page="):
			page = int(a.substr(7))
		elif a.begins_with("--shot="):
			shot = a.substr(7)
	get_window().size = Vector2i(1500, 1000)
	if shot != "":
		await RenderingServer.frame_post_draw
		queue_redraw()
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(shot)
		get_tree().quit()


func _unhandled_key_input(e: InputEvent) -> void:
	if not e.pressed:
		return
	match e.keycode:
		KEY_RIGHT: page += 1
		KEY_LEFT: page = maxi(page - 1, 0)
		KEY_PAGEUP: page += 10
		KEY_PAGEDOWN: page = maxi(page - 10, 0)
		_: return
	queue_redraw()


func _gen(seed_value: int) -> Dictionary:
	if not cache.has(seed_value):
		var g := SprintTrackGen.generate(seed_value)
		if g["ok"]:
			g["curve"] = SplineTrack.build_curve(g["points"], 0.18, 8.0, false)
		cache[seed_value] = g
	return cache[seed_value]


func _draw() -> void:
	var size := get_viewport_rect().size
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.08, 0.09, 0.11))
	var font := ThemeDB.fallback_font
	var cw := size.x / COLS
	var ch := (size.y - 24.0) / ROWS
	draw_string(font, Vector2(8, 16), "Strana %d (seedy %d–%d)   ←/→ strana" % [page, page * 20, page * 20 + 19], HORIZONTAL_ALIGNMENT_LEFT, -1, 14)
	for k in COLS * ROWS:
		var s := page * COLS * ROWS + k
		var g := _gen(s)
		var cell := Rect2((k % COLS) * cw, 24.0 + (k / COLS) * ch, cw, ch).grow(-6)
		draw_rect(cell, Color(0.13, 0.14, 0.17))
		if not g["ok"]:
			draw_string(font, cell.position + Vector2(8, 20), "seed %d – selhal" % s)
			continue
		var curve: Curve2D = g["curve"]
		var pts := curve.get_baked_points()
		var mn := Vector2(INF, INF)
		var mx := Vector2(-INF, -INF)
		for p in pts:
			mn = mn.min(p)
			mx = mx.max(p)
		var inner := cell.grow(-14)
		inner.position.y += 22
		inner.size.y -= 22
		var sc := minf(inner.size.x / maxf(mx.x - mn.x, 1.0), inner.size.y / maxf(mx.y - mn.y, 1.0))
		var off := inner.position + (inner.size - (mx - mn) * sc) * 0.5 - mn * sc
		var scr := PackedVector2Array()
		for p in pts:
			scr.append(p * sc + off)
		draw_polyline(scr, Color(0.8, 0.82, 0.85), 2.0)
		var len := curve.get_baked_length()
		for f: Dictionary in g["features"]:
			var col := Color(1, 0.6, 0.1) if f["type"] == "bridge" else Color(0.8, 0.3, 1.0) if f["type"] == "tunnel" else Color(0.3, 0.6, 1.0)
			var seg := PackedVector2Array()
			var o: float = f["from"]
			while o <= minf(f["to"], len):
				seg.append(curve.sample_baked(o) * sc + off)
				o += 40.0
			if seg.size() > 1:
				draw_polyline(seg, col, 5.0)
		if not g["crossing"].is_empty():
			var cx: Vector2 = curve.sample_baked(g["crossing"]["bridge"]) * sc + off
			draw_arc(cx, 9, 0, TAU, 20, Color(1, 0.9, 0.2), 2.0)
		draw_circle(scr[0], 5, Color(0.2, 1, 0.3))
		draw_circle(scr[scr.size() - 1], 5, Color(1, 0.2, 0.2))
		draw_string(font, cell.position + Vector2(8, 18), "seed %d %s %.0f m %.1f s%s" % [s, g["archetype"], len / 10.0, g["time"], "  X" if not g["crossing"].is_empty() else ""], HORIZONTAL_ALIGNMENT_LEFT, -1, 13)
