// R436 CATA v4: screen-space warp of what is drawn under this item (render/cata_layer.cpp CataWarp). Display only.
// The rect is drawn in world px (VERTEX = world px: the node sits at the world origin); every pixel is copied from the
// screen texture displaced by a whole number of map pixels:
//   tornado: the town near the funnel leans / slides 1-3 px towards it with a swirl and a springy sway (t_k eases in/out);
//   quake: 2-3 ring waves run out from the epicentre through the ground (radial push, 2-3 px near the epicentre, a lit
//   crest and a darker trough so the front reads on a still frame), every building / tree shakes with its own phase and
//   amplitude (a low-frequency phase field), stronger near the epicentre; one side of each fault slides 1-2 px along it.
shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, filter_nearest;
uniform vec2 t_pos = vec2(0.0);
uniform float t_k = 0.0;
uniform float t_r = 120.0;
uniform vec2 q_pos = vec2(0.0);
uniform float q_amp = 0.0;
uniform float q_ts = 0.0; // s since the latest shock (the wave front)
uniform float q_r = 60.0;
uniform float zoom = 1.0; // world px -> screen texture px (camera zoom x the window stretch)
uniform float tt = 0.0;
uniform sampler2D fault_tex : filter_nearest; // 64 x 2: row 0 = a.xy b.xy (px from f_pos), row 1 = width, delay
uniform int f_n = 0;
uniform vec2 f_pos = vec2(0.0);
uniform vec4 f_bb = vec4(0.0);
uniform float f_age = 0.0;
uniform float f_shift = 0.0;

varying vec2 wpos;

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

void vertex() {
	wpos = VERTEX;
}

void fragment() {
	vec2 w = floor(wpos) + 0.5;
	vec2 d = vec2(0.0);
	float shade = 0.0;
	if (t_k > 0.0) {
		vec2 v = t_pos - w;
		float r = length(v);
		if (r < t_r && r > 2.0) {
			float f = 1.0 - r / t_r;
			f = f * f;
			vec2 dir = v / r;
			vec2 tg = vec2(-dir.y, dir.x);
			float sway = 0.75 + 0.35 * sin(tt * 5.0 + r * 0.12 + vn(w * 0.04) * 6.0);
			d += (dir * 2.4 + tg * 1.3) * f * t_k * sway;
		}
	}
	if (q_amp > 0.0) {
		vec2 v = w - q_pos;
		float r = length(v);
		float reach = 1.0 - smoothstep(q_r * 1.2, q_r * 3.2, r);
		if (reach > 0.0) {
			// ring waves: the front runs out at 80 px/s, 3 crests behind it, fading
			float front = q_ts * 80.0;
			float behind = front - r;
			float env = behind > 0.0 ? (1.0 - smoothstep(0.0, 130.0, behind)) * smoothstep(0.0, 6.0, behind) : 0.0;
			float wave = sin(behind * 0.16) * env;
			float near_w = 1.0 - smoothstep(0.0, q_r * 1.6, r);
			d += (v / max(r, 1.0)) * wave * mix(1.6, 3.0, near_w) * q_amp * reach;
			// the crest catches the light, the trough darkens (the slope seen from the upper left)
			float slope = cos(behind * 0.16) * env;
			float lead = 1.0 - smoothstep(20.0, 60.0, behind); // the first crest / trough reads strongest
			shade += (wave * mix(0.14, 0.30, lead) + slope * dot(v / max(r, 1.0), vec2(-0.7071, -0.7071)) * 0.08) * q_amp * reach;
			// each building / tree shakes with its own phase (a phase field ~ one per 12 px), stronger near the centre
			float ph = vn(w * 0.085) * 6.2832;
			float near = 1.0 - smoothstep(0.0, q_r * 1.3, r);
			d += vec2(sin(tt * 37.0 + ph), cos(tt * 29.0 + ph * 1.7) * 0.6) * 1.4 * q_amp * (0.35 + 0.65 * near) * reach;
		}
	}
	if (f_n > 0 && f_shift > 0.0) {
		vec2 rel = w - f_pos;
		if (rel.x > f_bb.x && rel.y > f_bb.y && rel.x < f_bb.z && rel.y < f_bb.w) {
			float best = 7.0;
			vec2 sd = vec2(0.0);
			for (int k = 0; k < 64; k++) {
				if (k >= f_n) {
					break;
				}
				vec4 sg = texelFetch(fault_tex, ivec2(k, 0), 0);
				vec4 s2 = texelFetch(fault_tex, ivec2(k, 1), 0);
				if (f_age < s2.y) {
					continue;
				}
				vec2 ab = sg.zw - sg.xy;
				float l2 = max(dot(ab, ab), 0.001);
				float t = dot(rel - sg.xy, ab) / l2;
				if (t < 0.0 || t > 1.0) {
					continue;
				}
				vec2 u = ab * inversesqrt(l2);
				float sdist = dot(rel - sg.xy, vec2(-u.y, u.x));
				if (sdist > 0.0 && sdist < best) {
					best = sdist;
					sd = u * (s2.x >= 2.5 ? 2.0 : 1.0) * (1.0 - smoothstep(4.0, 7.0, sdist));
				}
			}
			d += sd * f_shift;
		}
	}
	d = floor(d + 0.5);
	shade = floor(shade / 0.06 + 0.5) * 0.06; // banded (pixel art), not a soft gradient
	vec2 uv = SCREEN_UV - d * zoom * SCREEN_PIXEL_SIZE;
	COLOR = vec4(texture(screen_tex, uv).rgb * (1.0 + shade), 1.0);
}
