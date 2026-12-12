shader_type canvas_item;
// Komiksový / kreslený průchod přes hotový 3D obraz. Všechno je volitelné (výchozí hodnoty = vypnuto),
// styly se skládají v GameSettings.COMIC_STYLES:
//  levels (posterizace), saturation, edge_* (tušové obrysy Sobelem), mode (0 tečky, 1 šrafy, 2 tečky + křížové tahy),
//  start/strength/cell (rastr jen v tmavých plochách), cap_bg (rastr kromě oblohy), desat/accent_sat/contrast (noir), tint (papír).

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform int mode = 0;
uniform vec4 dots : source_color = vec4(0.04, 0.07, 0.21, 1.0);
uniform float cell = 6.0;
uniform float px_scale = 1.0;
uniform float angle = 0.7854;
uniform float start = 0.3;
uniform float lo = 0.05;
uniform float strength = 0.75;
uniform vec4 bg : source_color = vec4(1.0, 0.62, 0.36, 1.0);
uniform float bg_eps = 0.035;
uniform bool cap_bg = true;
uniform float contrast = 1.0;
uniform float accent_sat = 0.45;
uniform float desat = 0.0;
uniform float levels = 0.0;
uniform float levels_mix = 0.9;
uniform float saturation = 1.0;
uniform float edge_strength = 0.0;
uniform float edge_width = 1.3;
uniform vec4 edge_color : source_color = vec4(0.02, 0.02, 0.05, 1.0);
uniform vec4 tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float tint_amt = 0.0;

float lum(vec3 c) {
	return dot(c, vec3(0.299, 0.587, 0.114));
}

vec2 rot(vec2 p, float a) {
	float ca = cos(a);
	float sa = sin(a);
	return vec2(ca * p.x - sa * p.y, sa * p.x + ca * p.y);
}

void fragment() {
	vec3 c = texture(screen_tex, SCREEN_UV).rgb;
	vec3 orig = c;
	// sytost + posterizace (ploché plochy jako v kresbě)
	float l0 = lum(c);
	c = mix(vec3(l0), c, saturation);
	if (levels > 1.0) {
		c = mix(c, floor(c * levels + 0.5) / levels, levels_mix);
	}
	// tušové obrysy (Sobel na jasu)
	if (edge_strength > 0.0) {
		vec2 px = SCREEN_PIXEL_SIZE * edge_width * px_scale;
		float tl = lum(texture(screen_tex, SCREEN_UV + vec2(-px.x, -px.y)).rgb);
		float tc = lum(texture(screen_tex, SCREEN_UV + vec2(0.0, -px.y)).rgb);
		float tr = lum(texture(screen_tex, SCREEN_UV + vec2(px.x, -px.y)).rgb);
		float ml = lum(texture(screen_tex, SCREEN_UV + vec2(-px.x, 0.0)).rgb);
		float mr = lum(texture(screen_tex, SCREEN_UV + vec2(px.x, 0.0)).rgb);
		float bl = lum(texture(screen_tex, SCREEN_UV + vec2(-px.x, px.y)).rgb);
		float bc = lum(texture(screen_tex, SCREEN_UV + vec2(0.0, px.y)).rgb);
		float br = lum(texture(screen_tex, SCREEN_UV + vec2(px.x, px.y)).rgb);
		float gx = -tl - 2.0 * ml - bl + tr + 2.0 * mr + br;
		float gy = -tl - 2.0 * tc - tr + bl + 2.0 * bc + br;
		float e = smoothstep(0.16, 0.38, length(vec2(gx, gy)) * edge_strength);
		c = mix(c, edge_color.rgb, e);
	}
	// rastr / šrafy v tmavých plochách
	float l = lum(c);
	float lb = lum(orig);
	float st = start;
	if (cap_bg) {
		st = min(start, lum(bg.rgb) * 0.9);
	}
	float k = clamp((st - l) / max(st - lo, 1e-3), 0.0, 1.0);
	float fade = smoothstep(lo * 0.5, lo, lb) * smoothstep(bg_eps, bg_eps * 2.0, distance(orig, bg.rgb)) * step(1e-3, k);
	if (!cap_bg) {
		fade = smoothstep(lo * 0.5, lo, lb) * step(1e-3, k);
	}
	vec2 p = FRAGCOORD.xy / (cell * px_scale);
	float m = 0.0;
	if (mode == 0 || mode == 2) {
		vec2 q = fract(rot(p, angle)) - 0.5;
		float d = length(q);
		float rad = sqrt(k) * 0.6;
		float aa = fwidth(d) + 1e-4;
		m = 1.0 - smoothstep(rad - aa, rad + aa, d);
		if (mode == 2) {
			float u3 = abs(fract(rot(p * 0.7, -angle).x) - 0.5);
			float w3 = clamp((k - 0.5) / 0.5, 0.0, 1.0) * 0.3;
			float a3 = fwidth(u3) + 1e-4;
			m = max(m, (1.0 - smoothstep(w3 - a3, w3 + a3, u3)) * step(1e-3, w3));
		}
	} else {
		float u = abs(fract(rot(p, angle).x) - 0.5);
		float w = k * 0.38;
		float aa = fwidth(u) + 1e-4;
		m = 1.0 - smoothstep(w - aa, w + aa, u);
		float u2 = abs(fract(rot(p, -angle).x) - 0.5);
		float w2 = clamp((k - 0.55) / 0.45, 0.0, 1.0) * 0.32;
		m = max(m, (1.0 - smoothstep(w2 - aa, w2 + aa, u2)) * step(1e-3, w2));
	}
	vec3 o = mix(c, dots.rgb, m * fade * strength);
	if (desat > 0.0) {
		float mx = max(o.r, max(o.g, o.b));
		float sat = (mx - min(o.r, min(o.g, o.b))) / max(mx, 1e-4);
		float accent = smoothstep(accent_sat, accent_sat + 0.25, sat) * smoothstep(0.3, 0.55, mx);
		float g = dot(o, vec3(0.299, 0.587, 0.114));
		o = mix(o, vec3(g), desat * (1.0 - accent));
	}
	o = mix(o, o * tint.rgb, tint_amt);
	o = clamp((o - 0.45) * contrast + 0.45, 0.0, 1.0);
	COLOR = vec4(o, 1.0);
}
