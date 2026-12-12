// R436 CATA: flood water over the flood window (render/cata_layer.cpp CataWater). Display only.
// tex_a (RGBA8, one texel per cell, linear): R depth now, G depth of the previous sim step, B wet mud, A rising front.
// tex_v (RGBA8, one texel per cell): R/G flow vector (0.5 = still), B river 1 / sea 0.5 / land 0, A built-up 1 / tree 0.5.
// Depth is interpolated between the 0.2 s sim steps (alpha_t), sampled bilinear (a soft shape inside a cell) and snapped
// to the world pixel grid: every detail is a whole map pixel (the size of a tree's / a house's pixel), no sub-pixel noise.
// Look (lead v2): see-through at the edge (the grass shows under it), opaque in the deep; light ochre-green at the edge ->
// dark turquoise-brown in the deep; a light-blue sky sheen; 1-2 px ripple dashes crawling with the current; a bright
// 1-2 px foam crest on the advancing edge with twigs / planks on it, wet dark ground just ahead of it; the river first
// turns murky and swells, the flood grows out of it without a seam; a light waterline round the walls and the trees
// standing in it; after the water: dark matte silt and puddles in the low spots drying out; at night the lights of the
// town lie on the water as warm broken streaks. GLES3 / Metal: texelFetch, no derivatives, one bounded loop of 3.
shader_type canvas_item;

uniform sampler2D tex_a : filter_linear, repeat_disable;
uniform sampler2D tex_v : filter_nearest, repeat_disable;
uniform float alpha_t = 1.0;
uniform float npx = 384.0; // world px across the window
uniform float ncell = 96.0;
uniform float t_game = 0.0;
uniform float simple = 0.0; // perf mode: plain water (no ripples / foam / debris)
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

float border_k(vec2 px) {
	vec2 bd = min(px, vec2(npx) - px - 1.0);
	return clamp(min(bd.x, bd.y) / 10.0, 0.0, 1.0);
}

float depth_at(vec2 px) {
	vec4 a = texture(tex_a, (px + 0.5) / npx);
	return mix(a.g, a.r, clamp(alpha_t, 0.0, 1.0)) * border_k(px);
}

vec4 cell_v(vec2 px) {
	ivec2 c = clamp(ivec2(floor(px / 4.0)), ivec2(0), ivec2(int(ncell) - 1));
	return texelFetch(tex_v, c, 0);
}

// the flow vector, bilinear between the cell centres (the ripples turn smoothly, no 4 px seams)
vec2 flow_at(vec2 px) {
	vec2 f = (px + 0.5) / 4.0 - 0.5;
	vec2 i = floor(f);
	vec2 t = f - i;
	int m = int(ncell) - 1;
	ivec2 c0 = clamp(ivec2(i), ivec2(0), ivec2(m));
	ivec2 c1 = clamp(ivec2(i) + ivec2(1, 0), ivec2(0), ivec2(m));
	ivec2 c2 = clamp(ivec2(i) + ivec2(0, 1), ivec2(0), ivec2(m));
	ivec2 c3 = clamp(ivec2(i) + ivec2(1, 1), ivec2(0), ivec2(m));
	vec2 a = mix(texelFetch(tex_v, c0, 0).rg, texelFetch(tex_v, c1, 0).rg, t.x);
	vec2 b = mix(texelFetch(tex_v, c2, 0).rg, texelFetch(tex_v, c3, 0).rg, t.x);
	return (mix(a, b, t.y) - vec2(0.5)) * 2.0;
}

void fragment() {
	vec2 px = floor(UV * npx);
	vec4 a = texture(tex_a, (px + 0.5) / npx);
	float d = mix(a.g, a.r, clamp(alpha_t, 0.0, 1.0)) * border_k(px);
	float mud = a.b;
	vec4 cv = cell_v(px);
	vec2 v = flow_at(px);
	float sp = length(v);
	float river = step(0.75, cv.b);
	float units = d * 12.0; // height units of water
	float edge = 0.010; // ~0.12 units: the waterline
	float rising = clamp(a.a * 3.0, 0.0, 1.0);
	vec4 col = vec4(0.0);
	if (d <= edge) {
		// just ahead of a coming front: the ground darkens (wet)
		float wet_ahead = (d > edge * 0.2 ? 1.0 : 0.0) * rising;
		if (wet_ahead > 0.0) {
			col = vec4(0.17, 0.14, 0.09, 0.16); // damp ground only (not to be read as water: the cars drive on it)
		} else if (mud > 0.02) {
			// after the water: wet brown earth in patches over the low ground (grass between), drying from the patch edges
			// inwards (mud = the deeper the water stood, the longer), puddles in the lowest spots last longest
			float m = vn(floor(px / 2.0) * 0.21);
			float m2 = vn(floor(px / 2.0) * 0.33 + 7.0);
			vec3 mc = vec3(0.54, 0.45, 0.32);
			float ma = 0.0;
			float grass = step(mud * 1.7, h21(px * 0.37 + 11.0)); // grass blades come back through the drying mud
			if (m2 > 1.0 - mud * 0.58 && grass < 0.5) {
				mc = m2 > 1.0 - mud * 0.30 ? vec3(0.45, 0.37, 0.26) : vec3(0.55, 0.46, 0.33);
				ma = 0.60;
			}
			if (m < 0.04 + 0.14 * sqrt(mud) && mud > 0.15) {
				mc = vec3(0.36, 0.42, 0.43); // a puddle
				mc = mix(mc, vec3(0.70, 0.78, 0.84), step(0.93, vn(floor(px / 2.0) * 0.45 + 3.0)) * (1.0 - night));
				ma = 0.80;
			}
			col = vec4(mc, ma);
		}
	} else {
		// colour and opacity by depth: see-through over the fields at the edge, opaque in the deep
		float dep = clamp(units / 3.0, 0.0, 1.0);
		vec3 edge_c = vec3(0.40, 0.45, 0.42); // murky blue-brown (owner 01:40: the shallow water must read as water)
		vec3 mid_c = vec3(0.45, 0.47, 0.34);
		vec3 deep_c = vec3(0.21, 0.31, 0.29); // dark turquoise-brown
		vec3 c = dep < 0.4 ? mix(edge_c, mid_c, dep / 0.4) : mix(mid_c, deep_c, (dep - 0.4) / 0.6);
		float al = mix(0.58, 0.93, smoothstep(0.05, 1.0, dep)); // >= 58 % where the traffic reacts (depth >= 40)
		if (river > 0.5) {
			// the river swells and turns murky: blue showing through at first, the flood colour as it rises (no seam)
			float rk = smoothstep(0.0, 1.0, units / 2.0);
			c = mix(vec3(0.36, 0.55, 0.55), c, rk);
			al = mix(0.35, al, rk);
		}
		// sky sheen: large slow bands of light blue (the sky reflected), stronger in the open deep water
		float band = vn(px * 0.035 + vec2(t_game * 0.05, t_game * 0.02));
		c = mix(c, vec3(0.62, 0.74, 0.80), 0.10 + 0.10 * step(0.62, band) * dep);
		// the waterline: neighbours (1 px) dry -> the edge pixel
		float dl = depth_at(px - vec2(1.0, 0.0));
		float dr = depth_at(px + vec2(1.0, 0.0));
		float du = depth_at(px - vec2(0.0, 1.0));
		float dd = depth_at(px + vec2(0.0, 1.0));
		float dl2 = depth_at(px - vec2(2.0, 0.0));
		float dr2 = depth_at(px + vec2(2.0, 0.0));
		float du2 = depth_at(px - vec2(0.0, 2.0));
		float dd2 = depth_at(px + vec2(0.0, 2.0));
		// the waterline only against dry ground at least 2 px wide (no light rings round 1 px specks of land)
		bool rim = (dl <= edge && dl2 <= edge) || (dr <= edge && dr2 <= edge) || (du <= edge && du2 <= edge) || (dd <= edge && dd2 <= edge);
		bool rim2 = !rim && min(min(dl2, dr2), min(du2, dd2)) <= edge && min(min(dl, dr), min(du, dd)) > edge;
		// walls / trees standing in the water: a light waterline round them (the water pixels next to a built cell)
		vec4 cl = cell_v(px - vec2(1.0, 0.0));
		vec4 cr = cell_v(px + vec2(1.0, 0.0));
		vec4 cu = cell_v(px - vec2(0.0, 1.0));
		vec4 cd = cell_v(px + vec2(0.0, 1.0));
		float built_here = step(0.75, cv.a);
		float built_nb = max(max(step(0.75, cl.a), step(0.75, cr.a)), max(step(0.75, cu.a), step(0.75, cd.a)));
		vec2 dir = sp > 0.02 ? v / sp : vec2(0.7071, 0.7071);
		vec2 q = vec2(dot(px, dir), dot(px, vec2(-dir.y, dir.x)));
		if (rim || (rim2 && rising > 0.3)) {
			if (rising > 0.3 && simple < 0.5) {
				// the foam crest of the coming water, with twigs / planks riding it
				float bit = h21(floor(px / 2.0) + floor(t_game * 3.0) * vec2(1.7, 0.3));
				c = bit > 0.86 ? (bit > 0.95 ? vec3(0.62, 0.50, 0.30) : vec3(0.27, 0.19, 0.11)) : vec3(0.93, 0.92, 0.86);
				al = 0.97;
			} else if (rim) {
				c = mix(c, vec3(0.88, 0.88, 0.82), 0.70); // a calm waterline: a light 1 px edge (the cars stop at it)
				al = max(al, 0.92);
			}
		} else if (built_nb > 0.5 && built_here < 0.5 && units > 0.25) {
			c = mix(c, vec3(0.86, 0.85, 0.76), 0.70);
			al = max(al, 0.85);
		} else if (simple < 0.5 && night < 0.3) {
			// ripple dashes: rows across the current every 3 px, 2 px dashes crawling downstream (whole map pixels)
			float row = floor(q.y / 3.0);
			float inrow = step(fract(q.y / 3.0), 0.34);
			float period = 46.0 + floor(h21(vec2(row, 1.3)) * 30.0);
			float off = floor(h21(vec2(row, 3.7)) * period);
			float pos = floor(q.x + off - t_game * (2.0 + 14.0 * sp));
			float dash = step(mod(pos, period), 2.0 + step(0.3, sp)) * inrow * step(0.12, units) * step(0.06, sp) * step(0.45, vn(px * 0.05 + vec2(-t_game * 0.2, 0.0)));
			c = mix(c, c + vec3(0.07, 0.08, 0.08) + vec3(0.06) * (1.0 - smoothstep(0.12, 0.9, units)), dash); // lighter on the shallow
			// foam rafts riding fast water (2 px blocks)
			vec2 fq = floor(vec2(q.x - t_game * 8.0 * sp, q.y) / 2.0);
			float fo = step(0.99, h21(fq * vec2(0.37, 1.1))) * step(0.6, sp) * step(1.5, units);
			c = mix(c, vec3(0.88, 0.88, 0.82), fo);
			// debris drifting in the deeper water (2 px bits)
			vec2 dp = floor((px - v * t_game * 9.0) / 2.0);
			float dh = h21(dp * 1.37 + 7.0);
			float deb = step(0.9975, dh) * smoothstep(0.7, 1.6, units);
			c = mix(c, dh > 0.9988 ? vec3(0.62, 0.52, 0.30) : vec3(0.25, 0.18, 0.10), deb);
			al = max(al, deb * 0.95);
		}
		// night: the lights of the town on the water — warm broken vertical streaks under built-up cells (1 px wide)
		if (night > 0.3 && simple < 0.5) {
			float lit = 0.0;
			for (int k = 1; k <= 3; k++) { // (bounded: 3 lookups)
				vec4 up = cell_v(px - vec2(0.0, 4.0 * float(k)));
				lit = max(lit, step(0.75, up.a) * (1.0 - 0.25 * float(k)));
			}
			float colx = step(0.55, h21(vec2(floor(px.x / 2.0), 9.1)));
			float wob = step(0.4, vn(vec2(px.x * 0.7, px.y * 0.35 - t_game * 1.5)));
			float streak = lit * colx * wob;
			c = mix(c * 0.55, vec3(1.0, 0.82, 0.45), streak * 0.85 * night);
		}
		col = vec4(c, al);
	}
	col.rgb = floor(col.rgb * 48.0 + 0.5) / 48.0;
	col.rgb *= mix(1.0, 0.85, night);
	COLOR = col;
}
