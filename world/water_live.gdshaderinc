// K1119R8 water «ЖИВАЯ ВОДА» (GameConfig::water_live, НАСТРОЙКИ › ГРАФИКА): the R1 water of the concept
// tools/art/concept_water_k1119r8.py (r1 = v3 bake + v2 surf + v1 ripples at 60 % + caustics), drawn by the terrain
// material (world/season_terrain.gdshader) over the baked cell colour. Display only: TIME of the shader, no link to the
// simulation. Included after season_common / season_water (the frozen / ice-edge flags come from zone B).
//
// Pixel grid: the effects live on a world-anchored grid of one screen pixel at the zoom steps (stp world px: 1 at zoom
// >= 1 = the art pixel, 2 at 0.5, 4 at 0.25), every fragment of a grid pixel takes the same value (no smear); colours are
// terrain19 only (the water ramp w0..w9, sand s0 / s2, ice i1 / i2) — no blending. Night: NightLayer multiplies it as
// the rest of the terrain. Winter: frozen cells get nothing, open water at the ice edge gets slush specks.
// LOD (water_lod, set by TerrainView from the visible zoom): 2 = zoom 1+ (all: caustics, ripples 1-4 px with the dark
// trough, surf fronts with the trail, uprush lace / wet sand); 1 = 0.5 (ripples up to 2 px, surf crest + rim, uprush;
// no caustics, no trough, no trail); 0 = 0.25 (1 px ripples, a 2-frame flicker of the shore foam cells); -1 = off
// (pref off or the strategic range): this function is not called at all.
// Cost per water fragment (lod 2): 1 linear fetch (water_dist) + 2 texelFetch of the 64 x 64 caustic tile (shallows only)
// + 2 hashes (sea / lake ripples; 9 in a river: any flow direction) + 1 texelFetch (river flow) + 1 value noise and 1-2
// hashes (surf, only within 4.5 cells of the shore); land: nothing except the beach ring (one fetch). No loops over
// textures, no derivatives, GLSL ES 3.0 only (uint hash, texelFetch, const arrays) — gl_compatibility and Mobile.

// K1119R19c: season_on / water_lod are declared by world/season_terrain.gdshaderinc (both terrain variants take them); this
// file is included only by the full variant (#ifndef DF_SIMPLE_WATER there).
uniform sampler2D water_dist : filter_linear, repeat_disable; // RG8 w x h: R = 24 + 8 * S (shore distance, cells), G = flow
uniform sampler2D water_caustic : filter_nearest, repeat_enable; // RG8 64 x 64: two periodic value noises

const vec3 WL_W[10] = vec3[10](vec3(0.910, 0.957, 0.933), vec3(0.741, 0.878, 0.925), vec3(0.596, 0.796, 0.902),
		vec3(0.467, 0.702, 0.871), vec3(0.361, 0.612, 0.835), vec3(0.282, 0.525, 0.788), vec3(0.231, 0.447, 0.725),
		vec3(0.188, 0.376, 0.651), vec3(0.157, 0.306, 0.573), vec3(0.129, 0.251, 0.486)); // w0 foam .. w9 abyss
const vec3 WL_S0 = vec3(0.659, 0.580, 0.431); // s0 wet sand under s1
const vec3 WL_S1 = vec3(0.753, 0.667, 0.486); // s1 beach ring 1
const vec3 WL_S2 = vec3(0.824, 0.745, 0.549); // s2 wet sand under s3
const vec3 WL_S3 = vec3(0.878, 0.816, 0.635); // s3 beach ring 2
const vec3 WL_I1 = vec3(0.776, 0.855, 0.910); // i1
const vec3 WL_I2 = vec3(0.624, 0.741, 0.839); // i2 slush
const int WL_LEN[8] = int[8](1, 2, 3, 4, 4, 3, 2, 1); // ripple life (frames 0..7): length share in quarters
const ivec2 WL_D8[8] = ivec2[8](ivec2(1, 0), ivec2(1, 1), ivec2(0, 1), ivec2(-1, 1), ivec2(-1, 0), ivec2(-1, -1),
		ivec2(0, -1), ivec2(1, -1)); // TerrainView flow codes 1..8

// the concept's h2 (32-bit multiply-xorshift); p >= 0
uint wl_hu(ivec2 p, uint s) {
	uint x = uint(p.x) * 374761393u + uint(p.y) * 668265263u + s * 1442695041u;
	x = (x ^ (x >> 13u)) * 1274126177u;
	return x ^ (x >> 16u);
}

float wl_h(ivec2 p, uint s) {
	return float(wl_hu(p, s) & 16777215u) / 16777216.0;
}

// value noise (smoothstep), the concept's vn; q >= 0
float wl_vn(vec2 q, uint s) {
	vec2 i = floor(q);
	vec2 f = q - i;
	f = f * f * (3.0 - 2.0 * f);
	ivec2 c = ivec2(i);
	float a = wl_h(c, s);
	float b = wl_h(c + ivec2(1, 0), s);
	float d = wl_h(c + ivec2(0, 1), s);
	float e = wl_h(c + ivec2(1, 1), s);
	return mix(mix(a, b, f.x), mix(d, e, f.x), f.y);
}

bool wl_is(vec3 a, vec3 b) {
	return all(lessThan(abs(a - b), vec3(0.0025)));
}

// ramp index of a water colour (the red channel falls strictly along w0..w9), -1 = not a ramp colour (rapids specks,
// ice, mud...)
int wl_idx(vec3 c) {
	int i = int(c.r < 0.8255) + int(c.r < 0.6686) + int(c.r < 0.5314) + int(c.r < 0.4137) + int(c.r < 0.3216) +
			int(c.r < 0.2569) + int(c.r < 0.2098) + int(c.r < 0.1725) + int(c.r < 0.1431);
	return wl_is(c, WL_W[i]) ? i : -1;
}

// key = the cell's season key (cls 13 river, 14 lake, 15 sea; 5 * 16 + 1 / 3 = the sea beach rings), uv = UV,
// tsz = the terrain texture size (cells), src = the baked colour, col = after the seasons, frozen / edge from zone B.
vec3 water_live(int key, ivec2 cell, vec2 uv, vec2 tsz, vec3 src, vec3 col, bool frozen, bool edge) {
	int cls = key >> 4;
	bool wat = cls >= 13;
	bool beach = key == 81 || key == 83;
	if ((!wat && !beach) || frozen) {
		return col;
	}
	int stp = water_lod == 2 ? 1 : (water_lod == 1 ? 2 : 4);
	ivec2 g = ivec2(floor(uv * tsz * 4.0 / float(stp))); // the screen-pixel grid, anchored to the world
	vec2 qc = (vec2(g) + 0.5) * float(stp) * 0.25; // its centre in cells
	float S = texture(water_dist, qc / tsz).r * 31.875 - 3.0; // 255 / 8
	int t = int(mod(floor(water_t * 10.0 + 0.5), 12.0)); // 12 frames at 10 fps; BF1203 P1: water_t (TerrainView, the pause-aware view clock, sent in whole frames) - TIME ran on during a pause
	if (beach) {
		// uprush on the sand: the lace runs up to -0.8 cell in frames 0..3, the wet band dries back after
		if (water_lod == 0 || S >= 0.0 || S <= -1.0 || any(notEqual(col, src))) {
			return col; // snow / season colour on the beach: no uprush
		}
		float an = wl_vn(qc / 3.0, 77u);
		vec3 wsand = wl_is(col, WL_S1) ? WL_S0 : WL_S2; // («wet» is the rain uniform)
		float cpx = 4.0 / float(stp);
		if (t <= 3) {
			float front = -0.27 * float(t);
			if (abs(S - front) * cpx < 0.8 && an > 0.45) {
				return WL_W[0];
			}
			return (S > front && an > 0.3) ? wsand : col;
		}
		float lim = -0.8 * max(0.0, 1.0 - float(t - 3) / 8.0);
		if (S > lim && S < lim + 0.3 && wl_h(g, 72u) < 0.25) {
			return WL_W[1];
		}
		return (S > lim && an > 0.3) ? wsand : col;
	}
	int idx = wl_idx(col);
	if (idx < 0) {
		return col;
	}
	bool sea = cls == 15;
	bool riv = cls == 13;
	vec3 o = col;
	// 1. caustics on the shallows (lod 2): a thin light net where two drifting noises meet
	if (water_lod == 2 && idx >= 2 && idx <= 5 && S > 0.8 && S < 7.0) {
		float th = 6.2831853 * float(t) / 12.0;
		ivec2 o1 = ivec2(round(vec2(cos(th), sin(th)) * 8.3)); // 1.3 lattice steps of R (6.4 px)
		ivec2 o2 = ivec2(round(vec2(-sin(th), cos(th)) * 6.9)); // 1.3 lattice steps of G (5.33 px)
		float n1 = texelFetch(water_caustic, ivec2((g.x + o1.x + 64) & 63, (g.y + o1.y + 64) & 63), 0).r;
		float n2 = texelFetch(water_caustic, ivec2((g.x + o2.x + 64) & 63, (g.y + o2.y + 64) & 63), 0).g;
		float fade = clamp((7.0 - S) / 5.0, 0.0, 1.0);
		if (abs(n1 - n2) < 0.035 * fade + 0.005) {
			o = WL_W[idx - 1];
		}
	}
	// 2. ripples (60 % of the v1 density): a short light stroke (+2 tones), a dark trough under it, 8 frames of life,
	// drifting east with the wind; in a river along the flow. One stroke per B x B grid block at most.
	float p = riv ? 0.132 : (S < 1.2 ? 0.0 : (0.10 + 0.32 * clamp((S - 3.0) / 18.0, 0.0, 1.0)) * 0.6);
	if (p > 0.0) {
		int B = water_lod == 0 ? 6 : 7;
		int lmax = water_lod == 0 ? 1 : (water_lod == 1 ? 2 : 4);
		ivec2 dir = ivec2(1, 0);
		if (riv) {
			int fc = int(texelFetch(water_dist, cell, 0).g * 255.0 + 0.5);
			if (fc >= 1 && fc <= 8) {
				dir = WL_D8[fc - 1];
			}
		}
		ivec2 bk = g / ivec2(B);
		int xa = -1;
		int xb = riv ? 1 : 0;
		int ya = riv ? -1 : 0;
		int yb = riv ? 1 : 0;
		for (int dy = ya; dy <= yb; dy++) {
			for (int dx = xa; dx <= xb; dx++) {
				ivec2 b = bk + ivec2(dx, dy);
				if (b.x < 0 || b.y < 0) {
					continue;
				}
				uint h = wl_hu(b, 1u);
				if (float(h & 255u) / 256.0 >= p) {
					continue;
				}
				int f = (t + 12 - int((h >> 24u) % 12u)) % 12;
				if (f >= 8) {
					continue;
				}
				uint h2 = (h ^ (h >> 15u)) * 2246822519u;
				h2 = h2 ^ (h2 >> 13u);
				int sx = int((h >> 8u) & 255u) * (B - 3) / 256;
				int sy = int((h >> 16u) & 255u) * (B - 1) / 256; // rows 0..B-2: the trough stays in the block
				int l = clamp(int(round(float((2 + int(h2 % 3u)) * WL_LEN[f]) / 4.0)), 1, lmax);
				ivec2 rel = g - (b * B + ivec2(sx, sy) + dir * (f / 2));
				int k = dir.x != 0 ? rel.x * dir.x : rel.y * dir.y;
				if (all(equal(rel, dir * k)) && k >= 0 && k < l) {
					bool cap = !riv && S > 12.0 && float((h2 >> 8u) & 255u) / 256.0 < 0.3 && f >= 2 && f <= 4 && water_lod >= 1;
					o = cap ? WL_W[0] : WL_W[max(idx - 2, 0)];
				} else if (water_lod == 2 && l >= 3) {
					ivec2 r2 = rel - ivec2(0, 1);
					int k2 = dir.x != 0 ? r2.x * dir.x : r2.y * dir.y;
					if (all(equal(r2, dir * k2)) && k2 >= 1 && k2 <= l - 2) {
						o = WL_W[min(idx + 1, 9)];
					}
				}
			}
		}
	}
	// 3. surf (sea): foam fronts roll onto the shore every 3 cells / 12 frames, broken into segments by a slow noise
	if (sea) {
		if (water_lod == 0) {
			float Sc = texelFetch(water_dist, cell, 0).r * 31.875 - 3.0;
			if (Sc < 0.6 && wl_h(cell, uint(70 + t / 6)) < 0.5) {
				o = WL_W[0];
			}
		} else if (S > 0.0 && S < 4.5) {
			float spx = fract(S / 3.0 + float(t) / 12.0) * 12.0 / float(stp); // grid px behind the front
			if (S < 1.2 + 3.0 * wl_vn(qc / 3.0, 77u)) {
				if (spx < 1.0) {
					o = WL_W[0];
				} else if (water_lod == 2 && spx < 2.6 && wl_h(g, uint(71 + t)) < 0.55) {
					o = WL_W[max(idx - 2, 0)];
				}
			}
			if (S < (t < 3 ? 0.55 : 0.3)) {
				o = WL_W[0]; // the white rim swells when a front arrives
			}
		}
	}
	// 4. winter: slush specks on the open water at the ice edge
	if (edge) {
		uint ts = uint(t / 3);
		if (wl_h(g, 120u + ts) < 0.3) {
			o = WL_I2;
		}
		if (wl_h(g, 140u + ts) < 0.08) {
			o = WL_I1;
		}
	}
	return o;
}
