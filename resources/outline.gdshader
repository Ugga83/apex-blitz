// Inkoustová linka (inverted hull): druhý průchod materiálu (next_pass) vykreslí zvětšené odvrácené plochy černě.
// Tloušťka se počítá podle vzdálenosti od kamery, takže je na obrazovce stejná blízko i daleko (do max_w metrů),
// a přepočítává se měřítkem uzlu (zploštělé trupy, škálované asteroidy mají linku stejně silnou).
shader_type spatial;
render_mode unshaded, cull_front, depth_draw_opaque, shadows_disabled, ambient_light_disabled;

uniform vec4 ink : source_color = vec4(0.024, 0.04, 0.11, 1.0);
uniform float px = 2.6;          // tloušťka v pixelech při výšce obrazu ref_h
uniform float ref_h = 720.0;
uniform float max_w = 5.0;       // nejvyšší tloušťka v metrech
uniform float smooth_k = 1.0;    // 0 = po normálách, 1 = po směru od středu tvaru (souvislá linka i na hranách krabic)
// pro jednotlivé objekty: prstenec (torus) má díru uprostřed, proto 0 = linka jen po normálách (nastavuje Fx.mesh)
instance uniform float outline_smooth = 1.0;

void vertex() {
	vec3 radial = VERTEX / max(length(VERTEX), 1e-4);
	vec3 dir = normalize(mix(NORMAL, radial, smooth_k * outline_smooth) + NORMAL * 1e-3);
	// vzdálenost od kamery (délka, ne složka z – nezávisí na znaménku os ani na obrácené hloubce)
	float depth = max(length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz), 0.1);
	// výška obrazu v metrech ve vzdálenosti depth je 2 · depth / P[1][1]
	float w = min(px / ref_h * depth * 2.0 / abs(PROJECTION_MATRIX[1][1]), max_w);
	// metry → jednotky modelu: délka směru po transformaci do světa
	float s = max(length((MODEL_MATRIX * vec4(dir, 0.0)).xyz), 1e-4);
	VERTEX += dir * (w / s);
}

void fragment() {
	ALBEDO = ink.rgb;
}
