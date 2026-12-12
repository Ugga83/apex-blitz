shader_type canvas_item;
// Grafická gradace přes hotový 3D obraz: tvary zůstávají čitelné, mění se paleta a "tisk".
// Jas se přemapuje na barevnou paletu o 5 odstínech (c0 tmavé .. c4 světlé), volitelně:
// posterizace, rastr (riso), obrysy, nesouosost barev, scanlines, tilt-shift rozostření, zrno, vinětace.
// Styly se skládají v GameSettings.COMIC_STYLES (klíč "shader": "grade", paleta v "ramp").

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float px_scale = 1.0;
uniform float gmix = 0.0;        // 0 = původní barvy, 1 = jen paleta
uniform vec3 c0 : source_color = vec3(0.08, 0.1, 0.25);
uniform vec3 c1 : source_color = vec3(0.12, 0.48, 0.55);
uniform vec3 c2 : source_color = vec3(0.95, 0.42, 0.23);
uniform vec3 c3 : source_color = vec3(0.96, 0.85, 0.66);
uniform vec3 c4 : source_color = vec3(1.0, 0.97, 0.88);
uniform float l_lo = 0.05;       // rozsah jasu, který se roztáhne na celou paletu
uniform float l_hi = 0.95;
uniform float saturation = 1.0;
uniform float contrast = 1.0;
uniform float levels = 0.0;      // posterizace jasu (0 = plynulé)
uniform float levels_mix = 1.0;
uniform float ht_amt = 0.0;      // rastr (riso): síla a velikost buňky
uniform float ht_cell = 5.0;
uniform float edge_strength = 0.0;
uniform float edge_width = 1.0;
uniform vec3 edge_color : source_color = vec3(1.0);
uniform float misreg = 0.0;      // nesouosost barevných vrstev (px)
uniform float scan = 0.0;
uniform float grain = 0.03;
uniform float vignette = 0.25;
uniform float tilt = 0.0;        // tilt-shift: síla rozostření (mip úrovně)
uniform float tilt_focus = 0.55;
uniform float tilt_band = 0.15;

float lum(vec3 c) {
	return dot(c, vec3(0.299, 0.587, 0.114));
}

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

vec3 ramp(float t) {
	t = clamp(t, 0.0, 1.0) * 4.0;
	if (t < 1.0) {
		return mix(c0, c1, t);
	} else if (t < 2.0) {
		return mix(c1, c2, t - 1.0);
	} else if (t < 3.0) {
		return mix(c2, c3, t - 2.0);
	}
	return mix(c3, c4, t - 3.0);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	float tb = smoothstep(tilt_band, tilt_band + 0.3, abs(uv.y - tilt_focus));
	float lod = tilt * tb;
	vec2 mo = vec2(misreg, 0.0) * SCREEN_PIXEL_SIZE * px_scale;
	vec3 s = vec3(
		textureLod(screen_tex, uv + mo, lod).r,
		textureLod(screen_tex, uv, lod).g,
		textureLod(screen_tex, uv - mo, lod).b);
	float l0 = lum(s);
	vec3 base = mix(vec3(l0), s, saturation);

	// jas -> paleta
	float l = clamp((l0 - l_lo) / max(l_hi - l_lo, 1e-3), 0.0, 1.0);
	l = clamp((l - 0.5) * contrast + 0.5, 0.0, 1.0);
	if (ht_amt > 0.0) {
		float a = 0.7854;
		vec2 p = FRAGCOORD.xy / (ht_cell * px_scale);
		p = vec2(cos(a) * p.x - sin(a) * p.y, sin(a) * p.x + cos(a) * p.y);
		float pat = (cos(p.x * 6.2832) + cos(p.y * 6.2832)) * 0.25 + 0.5;
		l = clamp(l + (pat - 0.5) * ht_amt, 0.0, 1.0);
	}
	if (levels > 1.0) {
		l = mix(l, floor(l * (levels - 1.0) + 0.5) / (levels - 1.0), levels_mix);
	}
	vec3 c = mix(base, ramp(l), gmix);
	c = clamp((c - 0.5) * (gmix > 0.0 ? 1.0 : contrast) + 0.5, 0.0, 1.0);

	// obrysy
	if (edge_strength > 0.0) {
		vec2 px = SCREEN_PIXEL_SIZE * edge_width * px_scale;
		float tl = lum(texture(screen_tex, uv + vec2(-px.x, -px.y)).rgb);
		float tc = lum(texture(screen_tex, uv + vec2(0.0, -px.y)).rgb);
		float tr = lum(texture(screen_tex, uv + vec2(px.x, -px.y)).rgb);
		float ml = lum(texture(screen_tex, uv + vec2(-px.x, 0.0)).rgb);
		float mr = lum(texture(screen_tex, uv + vec2(px.x, 0.0)).rgb);
		float bl = lum(texture(screen_tex, uv + vec2(-px.x, px.y)).rgb);
		float bc = lum(texture(screen_tex, uv + vec2(0.0, px.y)).rgb);
		float br = lum(texture(screen_tex, uv + vec2(px.x, px.y)).rgb);
		float gx = -tl - 2.0 * ml - bl + tr + 2.0 * mr + br;
		float gy = -tl - 2.0 * tc - tr + bl + 2.0 * bc + br;
		float e = smoothstep(0.14, 0.4, length(vec2(gx, gy))) * edge_strength * (1.0 - tb);
		c = mix(c, edge_color, e);
	}

	// scanlines, zrno, vinětace
	c *= 1.0 - scan * (0.5 + 0.5 * sin(FRAGCOORD.y * 6.2832 / (3.0 * px_scale)));
	c += (hash21(floor(FRAGCOORD.xy / px_scale)) - 0.5) * grain;
	vec2 q = uv - 0.5;
	c *= 1.0 - dot(q, q) * vignette * 1.6;
	COLOR = vec4(clamp(c, 0.0, 1.0), 1.0);
}
