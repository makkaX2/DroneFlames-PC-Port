// K1119R19c simple water: the body of the terrain material, shared by two shader files (TerrainView picks one,
// GameConfig::simple_water): world/season_terrain.gdshader (the full one, with the live water) and
// world/season_terrain_simple.gdshader (#define DF_SIMPLE_WATER: the live water code is compiled out by the preprocessor,
// the GPU driver never sees it - PowerVR Rogue GE8320 died compiling it on the first frame of the menu world). The simple
// variant = the terrain shader of 0.41.10 (seasons zone A / B) + the cheap CONCEPT1121 looks (no uint hashes, no const
// array tables, no variable-bound loops beyond the 0.41.10 ones).
// SEASONS385 zone A (docs/SEASONS385.md §3.3, §4.3): the season colour of the terrain sprite (TerrainView, 1 texel = 1 cell).
// The baked summer image is never re-baked: a per-cell key (R8: class * 16 + tone, 0 = unchanged) picks a LUT row pair by
// the cell temperature T (climate texture + phase) and dithers between them (Bayer by CELL + low noise G: the 4x4-px cell
// never splits). Snow cover on top (row 7), shadows whiten first in autumn, sunny tones melt first in spring.
// Water classes (>= 12) go to season_water() (zone B). The material is only set while the seasons are on (TerrainView).
// K1119R8 water: ... or while «ЖИВАЯ ВОДА» is on (water_live.gdshaderinc, water_lod >= 0); season_on = 0 skips zone A / B
// then (the baked colour), so seasons off + live water = only the water effects.

#include "res://world/season_common.gdshaderinc"
#include "res://world/season_water.gdshaderinc"
// K1119R19c: declared before water_live (it reads them) - after it the live variant failed to compile
uniform int season_on = 1; // 0: the seasons are off (zone A / B skipped; the material is on for the water / mod looks only)
uniform int water_lod = -1; // the live water LOD (water_live.gdshaderinc); unused by the simple variant
uniform float water_t = 0.0; // BF1203 P1: the live water clock (TerrainView: ViewClock - stands still while the game is paused; was TIME)
#ifndef DF_SIMPLE_WATER
#include "res://world/water_live.gdshaderinc"
#endif

// K1119R19c: the two flags live here (were in water_live.gdshaderinc) so both variants take the same uniforms

uniform sampler2D key_tex : filter_nearest, repeat_disable; // R8 w x h
uniform sampler2D lut : filter_nearest, repeat_disable; // 256 x 8 RGBA, alpha 0 = keep the baked colour
uniform float wet = 0.0; // rain: land 6 % darker at 1 (zone C sets it)
// CONCEPT1121 r2 (a mod world, TerrainView::_season_tick): climate «frozen» = full snow on the natural land with the relief
// read from the cell tone (sunny lighter, shade bluish) and rock outcrops; water «ice» = every water at the coldest point;
// visual.roads «trails» = trodden tracks instead of asphalt (CONCEPT1121: earth, snow under snow; «none» is baked)
uniform float cpt_snow_look = 0.0;
uniform float cpt_ice = 0.0;
uniform float cpt_trails = 0.0;

vec4 lut_at(int key, int row) {
	return texelFetch(lut, ivec2(key, row), 0);
}

float snow_k(int cls, int tone) {
	if (cls == 3) {
		return 0.7; // PINE: snow in patches under the canopy
	}
	if (cls == 11) {
		if (tone < 6) {
			return 0.5; // roads, streets: dark slush
		}
		if (tone >= 9) {
			return 0.6; // craters, burnt
		}
	}
	return 1.0;
}

float tones_of(int cls) {
	if (cls == 4 || cls == 7 || cls == 9) {
		return 6.0;
	}
	if (cls == 10) {
		return 9.0;
	}
	if (cls == 11) {
		return 15.0;
	}
	return 5.0;
}

// CONCEPT1121: visual.roads «none» is baked on the CPU now (TerrainView::_shade: a road / street cell = the ground under
// it, with its natural key), so it takes the season / snow / frozen look of the land around here; «trails» bakes a narrow
// track of dark trodden earth (key URBAN_HARD 0..2) — below it turns to trodden snow wherever snow lies.

vec3 season_land(int key, ivec2 cell, float T, bool warm, vec2 clim, float phi, vec3 src) {
	int cls = key >> 4;
	int tone = key & 15;
	// 1. row pair by T (§3.3) + dither
	int ra = 0;
	int rb = 0;
	float f = 0.0;
	if (!warm) {
		if (T >= 0.80) { ra = 0; rb = 0; }
		else if (T >= 0.68) { ra = 0; rb = 1; f = (0.80 - T) / 0.12; }
		else if (T >= 0.58) { ra = 1; rb = 2; f = (0.68 - T) / 0.10; }
		else if (T >= 0.46) { ra = 2; rb = 3; f = (0.58 - T) / 0.12; }
		else if (T >= 0.34) { ra = 3; rb = 4; f = (0.46 - T) / 0.12; }
		else { ra = 4; rb = 4; }
	} else {
		if (T <= 0.22) { ra = 4; rb = 4; }
		else if (T <= 0.32) { ra = 4; rb = 5; f = (T - 0.22) / 0.10; }
		else if (T <= 0.48) { ra = 5; rb = 6; f = (T - 0.32) / 0.16; }
		else if (T <= 0.62) { ra = 6; rb = 0; f = (T - 0.48) / 0.14; }
		else { ra = 0; rb = 0; }
	}
	// patches by multi-octave noise (no regular dither): a whole cell takes one row; edges ragged by the fine octave
	int row = (season_row_q(cell, clim.y) >= f) ? ra : rb;
	vec3 col = src;
	if (row != 0) {
		vec4 l = lut_at(key, row);
		if (l.a > 0.5) {
			col = l.rgb;
		}
	}
	if (cpt_snow_look > 0.5 && cls != 11) {
		float nt = tones_of(cls);
		float tl = float(tone) / max(nt - 1.0, 1.0);
		float rq = season_row_q(cell, clim.y);
		if (cls == 7 && rq > 0.62) {
			return col * vec3(0.74, 0.79, 0.90); // rock outcrops on the slopes (cold grey-blue)
		}
		vec4 sn = lut_at(key, 7);
		vec3 snow = sn.a > 0.5 ? sn.rgb : vec3(0.93, 0.95, 0.98);
		vec3 c2 = snow * (0.80 + 0.28 * tl); // sunny tones lighter
		c2 = mix(c2, c2 * vec3(0.80, 0.87, 1.04), clamp((0.6 - tl) * 1.4, 0.0, 1.0)); // the shade side bluish
		c2 *= 0.97 + 0.06 * rq; // drifts
		return c2;
	}
	if (cpt_trails > 0.5 && cpt_trails < 1.5 && cls == 11 && tone < 6) {
		// CONCEPT1121 trails (CONCEPT1121 r3 tones): dark trodden earth (the baked colour) while the ground is bare, trodden snow
		// with grey / brown ruts wherever snow lies (the frozen look, the accumulated snow); only the look
		float rq2 = season_row_q(cell, clim.y);
		if (cpt_snow_look > 0.5 || season_snow_at(cell) > 0.35) {
			return mix(vec3(0.74, 0.72, 0.68), vec3(0.56, 0.48, 0.40), rq2 * 0.6);
		}
		return src;
	}
	// 2. snow cover (row 7)
	float cover = season_snow_at(cell) * snow_k(cls, tone); // R386: accumulated snow
	if (cover > 0.0) {
		float n = tones_of(cls);
		float tb = float(tone) / (n - 1.0);
		tb = tb + (1.0 - 2.0 * tb) * season_flip_g(phi); // cross-faded at the turning points (= Seasons::snow_at)
		float q = season_snow_q(cell, clim.y, tb); // = Seasons::snow_at
		if (q < cover) {
			vec4 s = lut_at(key, 7);
			if (s.a > 0.5) {
				col = s.rgb;
			}
		}
	}
	return col;
}

// CONCEPT1121 r5 (kiwy: «всё ещё вижу воду при −40»): worldgen.water "ice" = every water cell is ice, always — seas (the deep
// sea never froze in zone B), river fairways, lakes, the shore foam, the key-0 rapids / pools / quays — whatever the
// season, the season setting (season_on 0) or the zoom. Clear ice i1, snow drifts n3 (elongated patches), thin cracks i2.
vec3 cpt_ice_col(ivec2 cell) {
	float p = sw_patch(cell, 0.5);
	vec3 c = p > 0.58 ? SW_N3 : SW_I1;
	if ((cell.x + 2 * cell.y) % 13 == 0 && cell_hash(cell) > 0.45) {
		c = SW_I2;
	}
	return c;
}

void fragment() {
	vec4 src = texture(TEXTURE, UV);
	ivec2 cell = ivec2(floor(UV * vec2(textureSize(TEXTURE, 0))));
	int key = int(texelFetch(key_tex, cell, 0).r * 255.0 + 0.5);
	vec3 col = src.rgb;
	bool frozen = false; // K1119R8 water: zone B froze / covered this water cell (no live water on it)
	bool edge = false; // K1119R8 water: open water at the ice edge (slush specks)
	if (key != 0 && season_on != 0) {
		int cls = key >> 4;
		vec2 clim = season_clim_at(cell);
		float phi = season_phi;
		float T = season_T(phi, clim.x);
		bool warm = season_warm_at(cell, phi); // R386: per-cell cross-fade at the turning points (no whole-map jump)
		if (cls < 12) {
			col = season_land(key, cell, T, warm, clim, phi, src.rgb);
			if (warm && T > 0.26 && T < 0.50 && cls != 7 && cls != 8 && cls != 10 && cls != 11) {
				// spring flood: the 2nd ring of a low bank (a neighbour is a BANK cell) floods near the peak
				int nk = 0;
				ivec2 off[4] = ivec2[4](ivec2(1, 0), ivec2(-1, 0), ivec2(0, 1), ivec2(0, -1));
				for (int i = 0; i < 4; i++) {
					int k2 = int(texelFetch(key_tex, clamp(cell + off[i], ivec2(0), textureSize(key_tex, 0) - 1), 0).r * 255.0 + 0.5);
					if ((k2 >> 4) == 12) {
						nk = k2;
						break;
					}
				}
				if (nk != 0) {
					col = season_flood2(nk & 15, cell, T, warm, clim, col);
				}
			}
			col *= 1.0 - wet * 0.06;
		} else {
			vec3 base = src.rgb;
			if (cls == 12) {
				// fresh-water bank: the land season first (g4 -> GRASS tone 0, s1 -> SAND tone 1), then zone B's flood
				int lk = ((key & 4) != 0) ? (5 * 16 + 1) : (1 * 16 + 0);
				base = season_land(lk, cell, T, warm, clim, phi, src.rgb);
			}
			float T_lag = season_T(phi - SEASON_LAG_ICE, clim.x);
			if (cpt_ice > 0.5) { // CONCEPT1121 r2: every water at the coldest point (the fairway polynyas stay as the game draws them)
				T = 0.0;
				T_lag = 0.0;
				warm = false;
			}
			col = season_water(cls, key & 15, cell, T, T_lag, warm, clim, base);
#ifndef DF_SIMPLE_WATER
			if (cls >= 13) {
				// K1119R8 water: any zone B colour but the dark open water w6 (polynya, leads) = ice / slush / flood
				frozen = any(notEqual(col, src.rgb)) && !wl_is(col, SW_W6);
				edge = !frozen && season_water_edge(cls, key & 15, T_lag, clim);
			}
#endif
		}
	}
	if (cpt_ice > 0.5) {
		int fcls = key >> 4;
		// key-0 water (rapids / pools / quays): the baked colour is clearly blue (the terrain texture has no roofs)
		bool blue0 = key == 0 && src.b > src.r + 0.15 && src.b > src.g + 0.04;
		if (fcls >= 13 || blue0) {
			col = cpt_ice_col(cell);
			frozen = true;
			edge = false;
		}
	}
#ifndef DF_SIMPLE_WATER
	if (water_lod >= 0 && key != 0) {
		col = water_live(key, cell, UV, vec2(textureSize(TEXTURE, 0)), src.rgb, col, frozen, edge); // K1119R8 water
	}
#endif
	COLOR = vec4(col, src.a);
}
