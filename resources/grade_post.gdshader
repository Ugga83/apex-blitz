shader_type canvas_item;
// Filmová gradace přes hotový 3D obraz: jas se přemapuje na 5barevnou paletu (c0 tmavé .. c4 světlé),
// pak kontrast, zrno a vinětace. Záměrně levný (1 vzorek, bez mipmap), aby běžel plynule na mobilu.

uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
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
uniform float grain = 0.03;
uniform float vignette = 0.25;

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
	vec3 s = texture(screen_tex, uv).rgb;
	float l0 = dot(s, vec3(0.299, 0.587, 0.114));
	vec3 base = mix(vec3(l0), s, saturation);
	float l = clamp((l0 - l_lo) / max(l_hi - l_lo, 1e-3), 0.0, 1.0);
	l = clamp((l - 0.5) * contrast + 0.5, 0.0, 1.0);
	vec3 c = mix(base, ramp(l), gmix);
	c = clamp((c - 0.5) * (gmix > 0.0 ? 1.0 : contrast) + 0.5, 0.0, 1.0);
	c += (hash21(floor(FRAGCOORD.xy / px_scale)) - 0.5) * grain;
	vec2 q = uv - 0.5;
	c *= 1.0 - dot(q, q) * vignette * 1.6;
	COLOR = vec4(clamp(c, 0.0, 1.0), 1.0);
}
