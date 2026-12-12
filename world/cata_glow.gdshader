// R436 CATA: the town's lights on the flood water at night (render/cata_layer.cpp CataGlow, drawn after the NightLayer,
// additive). Same textures as cata_water.gdshader. Warm broken vertical streaks (1 px wide, whole map pixels) on the water
// under lit built-up cells, wobbling with the ripples; a faint cool sheen of the sky on deep water. Display only.
shader_type canvas_item;
render_mode blend_add;

uniform sampler2D tex_a : filter_linear, repeat_disable;
uniform sampler2D tex_v : filter_nearest, repeat_disable;
uniform float alpha_t = 1.0;
uniform float npx = 384.0;
uniform float ncell = 96.0;
uniform float t_game = 0.0;
uniform float night = 0.0;

float h21(vec2 p) {
	p = fract(p * vec2(0.1031, 0.1030));
	p += dot(p, p.yx + 33.33);
	return fract((p.x + p.y) * p.x);
}

float vn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x), mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), f.x), f.y);
}

vec4 cell_v(vec2 px) {
	ivec2 c = clamp(ivec2(floor(px / 4.0)), ivec2(0), ivec2(int(ncell) - 1));
	return texelFetch(tex_v, c, 0);
}

void fragment() {
	vec2 px = floor(UV * npx);
	vec4 a = texture(tex_a, (px + 0.5) / npx);
	float d = mix(a.g, a.r, clamp(alpha_t, 0.0, 1.0));
	vec2 bd = min(px, vec2(npx) - px - 1.0);
	d *= clamp(min(bd.x, bd.y) / 10.0, 0.0, 1.0);
	float units = d * 12.0;
	vec3 add = vec3(0.0);
	if (units > 0.25 && step(0.75, cell_v(px).a) < 0.5) {
		float lit = 0.0;
		for (int k = 1; k <= 4; k++) {
			vec4 up = cell_v(px - vec2(0.0, 4.0 * float(k) - 2.0));
			lit = max(lit, step(0.75, up.a) * (1.0 - 0.2 * float(k)));
		}
		float colx = step(0.5, h21(vec2(floor(px.x / 2.0), 9.1)));
		float wob = step(0.42, vn(vec2(px.x * 0.6, px.y * 0.4 - t_game * 1.6)));
		float flick = 0.75 + 0.25 * step(0.5, h21(vec2(floor(px.x / 2.0), floor(t_game * 2.0))));
		add += vec3(0.95, 0.62, 0.25) * lit * colx * wob * flick * 0.55;
		// the night sky on the water: a cool sheen, moonlit ripple glints (whole pixels) — the water reads as water at night
		add += vec3(0.05, 0.07, 0.12) * smoothstep(0.3, 1.5, units);
		vec2 v = (texelFetch(tex_v, clamp(ivec2(floor(px / 4.0)), ivec2(0), ivec2(int(ncell) - 1)), 0).rg - vec2(0.5)) * 2.0;
		float row = floor(px.y / 3.0);
		float per = 60.0 + floor(h21(vec2(row, 5.1)) * 40.0);
		float pos = floor(px.x + h21(vec2(row, 2.3)) * per - t_game * (2.0 + 10.0 * length(v)));
		float glint = step(mod(pos, per), 1.0) * step(fract(px.y / 3.0), 0.34) * step(1.0, units) * step(0.08, length(v));
		add += vec3(0.20, 0.24, 0.32) * glint;
	}
	COLOR = vec4(add * night, 1.0);
}
