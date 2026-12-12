// R436 CATA v4: the tornado's storm cloud seen from above and its funnel (render/cata_layer.cpp CataSky). Display only.
// Owner 21:52: the smooth storm cloud of v2 (a big irregular shield stretched downwind, slow mesocyclone turn by two
// cross-fading phases, dark centre, semi-transparent and capped at 65 % so towns / units stay readable), the first phase
// of v3 (small cumulus with their own shadows merging into the shield), and a new funnel in the cloud's own colours:
// slate / blue-grey with light rims like the cloud, dense under the cloud base, thinner and dust-murky towards the ground;
// tilted (pseudo-3D): its top under the cloud centre, its foot downwind and lower on the screen, an S-bend that sways,
// wide at the top and narrowing down; turning bands run round its axis; a perspective dust / debris ellipse at the foot;
// debris from the town (boards, slate, crates, fence bits) and torn leaves spiral round it at different heights.
// Local px (relative to the funnel's foot on the ground) = UV * size + org. GLES3 / Metal safe (bounded loops).
shader_type canvas_item;

uniform vec2 size = vec2(760.0, 830.0);
uniform vec2 org = vec2(-380.0, -450.0);
uniform float hgt = 72.0;
uniform float R = 180.0;
uniform vec2 wind = vec2(1.0, 0.0);
uniform float form = 0.0;
uniform float funnel = 0.0;
uniform float ground = 0.0;
uniform float fade = 1.0;
uniform float tt = 0.0;
uniform float seed = 0.0;
uniform float simple = 0.0;
uniform float water = 0.0; // 1 = waterspout (spray instead of dust)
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

float fbm3(vec2 p) {
	return vn(p) * 0.55 + vn(p * 2.07 + 17.1) * 0.28 + vn(p * 4.13 + 41.7) * 0.17;
}

float bayer4(vec2 p) {
	ivec2 i = ivec2(mod(p, 4.0));
	int idx = i.x + i.y * 4;
	float m[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
	return (m[idx] + 0.5) / 16.0;
}

vec2 rot(vec2 v, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec2(c * v.x - s * v.y, s * v.x + c * v.y);
}

// small cumulus (the first phase): cellular discs, height 0 edge .. 1 centre, nrm = direction from the puff centre
float puffs(vec2 q, float cs, out vec2 nrm) {
	vec2 g = floor(q / cs);
	vec2 f = q / cs - g;
	float best = 0.0;
	nrm = vec2(0.0);
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 o = vec2(float(i), float(j));
			vec2 hc = vec2(h21(g + o + seed), h21(g + o + seed + 17.3));
			vec2 c = o + 0.15 + 0.7 * hc;
			float hr = h21(g + o + seed + 5.1);
			float rad = 0.22 + 0.55 * hr * hr;
			vec2 dv = f - c;
			float v = 1.0 - length(dv) / rad;
			if (v > best) {
				best = v;
				nrm = dv / rad;
			}
		}
	}
	return best;
}

// the shield's density at qd (px from the rotation centre, at the cloud base); lit: upper-rim light; er: shape radius
float shield(vec2 qd, bool cheap, out float lit, out float er) {
	vec2 wd = normalize(wind);
	vec2 wp = vec2(-wd.y, wd.x);
	float r = length(qd);
	float grow = 0.30 + 0.70 * smoothstep(0.15, 1.0, form);
	float Re = R * grow * (1.0 + 0.25 * (1.0 - fade));
	vec2 qw = vec2(dot(qd, wd), dot(qd, wp));
	vec2 e = vec2((qw.x - 0.30 * Re) / (1.55 * Re), qw.y / Re);
	er = length(e);
	float wrot = exp(-r / (0.30 * Re)) * (0.25 + 0.75 * form);
	const float T = 3.0;
	float ph = fract(tt / T);
	float ph2 = fract(tt / T + 0.5);
	float k = abs(ph * 2.0 - 1.0);
	vec2 drift = wd * tt * 2.2;
	vec2 qa = rot(qd, -0.30 * ph * T * wrot) - drift * (1.0 - wrot);
	float nB = cheap ? vn(qa * 0.020 + seed) : fbm3(qa * 0.020 + seed);
	if (simple < 0.5 && !cheap) {
		vec2 qb = rot(qd, -0.30 * ph2 * T * wrot) - drift * (1.0 - wrot);
		nB = mix(nB, fbm3(qb * 0.020 + seed), k);
	}
	float nC = vn((qd - wd * tt * 0.8) * 0.010 + seed * 0.7);
	float shapeB = 1.0 - smoothstep(0.50, 1.0, er + (nB - 0.5) * 0.55);
	float shapeC = (1.0 - smoothstep(0.65, 1.15, er + (nC - 0.5) * 0.4)) * smoothstep(-0.2, 0.6, e.x);
	float dens = max(shapeB * (0.45 + 0.70 * nB), shapeC * 0.45 * nC);
	dens *= smoothstep(0.30, 0.75, form); // the shield comes after the small cumulus
	dens *= fade * 0.85 + 0.15;
	dens *= smoothstep(0.0, 0.5, fade);
	lit = cheap ? 0.0 : nB - vn(qa * 0.020 * 2.07 + seed + 17.1 + vec2(0.06, 0.06));
	return dens;
}

// the small cumulus of the forming storm (and their shadows): coverage 0/1, tone
float cumulus(vec2 qd, out float tone) {
	tone = 0.0;
	if (form >= 0.8) {
		return 0.0;
	}
	vec2 wd = normalize(wind);
	vec2 q = qd - wd * tt * 3.0;
	vec2 n;
	float pz = puffs(q, 26.0, n) + (fbm3(q * 0.11 + seed) - 0.5) * 0.40; // lumpy cauliflower edges, not discs
	float r = length(qd);
	float spread = R * (0.5 + 0.4 * form);
	float thr = 0.55 - 0.35 * form + smoothstep(0.3 * spread, spread, r) * 0.6;
	float cov = step(thr + (bayer4(qd) - 0.5) * 0.08, pz) * (1.0 - smoothstep(0.35, 0.55, form));
	vec2 L = normalize(vec2(-1.0, -1.0));
	tone = 0.70 + dot(n, L) * (1.0 - pz) * 0.6;
	return cov;
}

// the funnel's axis at height s (0 = the cloud base, 1 = the ground): tilted downwind / down the screen, S-bent, swaying
vec2 axis(float s) {
	vec2 wd = normalize(wind);
	vec2 top = vec2(0.0, -hgt) - wd * 16.0 - vec2(0.0, 6.0);
	vec2 foot = vec2(0.0, 0.0);
	vec2 a = mix(top, foot, s);
	vec2 dir = normalize(foot - top);
	vec2 nrm = vec2(-dir.y, dir.x);
	float bend = sin(s * 3.1416 * 1.5 + tt * 0.9) * 5.0 * s * (1.0 - s) * 4.0 + sin(tt * 0.37 + seed) * 2.0 * s;
	return a + nrm * bend;
}

void fragment() {
	vec2 p = floor(UV * size + org) + 0.5; // world px from the funnel's foot
	vec4 col = vec4(0.0);
	float dark = mix(1.0, 0.5, night);
	vec2 wd = normalize(wind);
	vec2 cloud_c = vec2(0.0, -hgt) - wd * 16.0 - vec2(0.0, 6.0); // the rotation centre above the funnel's top
	vec2 qd = p - cloud_c;
	// 1) shadows on the ground (the shield and the small cumulus seen from the sun: shifted right-down)
	{
		vec2 qs = p - cloud_c - vec2(hgt * 0.40, hgt * 0.15) - vec2(0.0, hgt);
		float l0;
		float er0;
		float ds = shield(qs, true, l0, er0);
		float tc;
		float cs = cumulus(qs, tc);
		col = vec4(0.03, 0.04, 0.05, max(clamp(ds, 0.0, 1.0) * 0.36 * smoothstep(0.3, 0.9, form), cs * 0.30));
	}
	// 2) the small cumulus (first phase)
	{
		float tc;
		float cc = cumulus(qd, tc);
		if (cc > 0.0) {
			float tq = clamp(floor(tc * 4.0 + bayer4(p) - 0.3), 0.0, 3.0);
			vec3 c = tq < 0.5 ? vec3(0.40, 0.43, 0.46) : (tq < 1.5 ? vec3(0.52, 0.55, 0.58) : (tq < 2.5 ? vec3(0.63, 0.65, 0.68) : vec3(0.74, 0.75, 0.77)));
			col = mix(col, vec4(c, 1.0), 0.72);
			col.a = max(col.a, 0.72);
		}
	}
	// 3) the shield (smooth storm cloud), capped at 65 %
	float lit;
	float er;
	float dens = shield(qd, false, lit, er);
	if (dens > 0.02) {
		float r = length(qd);
		vec3 slate = vec3(0.24, 0.27, 0.31);
		vec3 steel = vec3(0.40, 0.43, 0.48);
		vec3 graph = vec3(0.16, 0.18, 0.21);
		vec3 c = mix(graph, steel, smoothstep(0.30, 0.80, dens + lit * 2.5));
		c = mix(c, slate, 0.35);
		c = mix(c, vec3(0.62, 0.64, 0.66), step(0.06, lit) * smoothstep(0.35, 0.9, er + 0.3) * 0.8);
		c = mix(c, vec3(0.13, 0.17, 0.15), (1.0 - smoothstep(0.0, 0.33 * R, r)) * smoothstep(0.3, 1.0, form) * fade);
		float eye = mix(2.0, 10.0, form) * fade;
		float ang = atan(qd.y, qd.x) - tt * 0.9;
		float curl = 1.0 + 0.35 * sin(ang * 2.0 + r * 0.22);
		float ek = 1.0 - smoothstep(eye * 0.7, eye * 1.5 * curl, r);
		c = mix(c, vec3(0.08, 0.10, 0.09), ek * 0.9);
		c = mix(c, vec3(0.60, 0.62, 0.64), (1.0 - fade) * 0.6);
		c = floor(c * 24.0 + 0.5) / 24.0;
		float a = clamp(dens * 1.2, 0.0, 1.0) * mix(0.56, 0.76, 1.0 - smoothstep(0.25, 0.85, er));
		a = max(a, ek * 0.75 * form);
		float aq = floor(a * 16.0 + 0.5) / 16.0; // (owner 00:57 at x3: the 4x4 dither read as a dark mesh) smooth steps
		col = mix(col, vec4(c, 1.0), aq);
		col.a = max(col.a, aq);
	}
	// 4) rain curtains: light slanted strokes on the forward flank, inside the shield
	if (simple < 0.5 && form > 0.4) {
		float fwd = dot(qd, wd);
		float band = smoothstep(0.10 * R, 0.35 * R, fwd) * (1.0 - smoothstep(0.45 * R, 0.75 * R, length(qd))) * form * fade * step(er, 0.85);
		float drop = step(0.965, h21(vec2(floor(p.x + p.y * 0.45), floor((p.y - tt * 80.0) / 3.0))));
		col = mix(col, vec4(0.66, 0.69, 0.72, 1.0), drop * band * 0.40);
		col.a = max(col.a, drop * band * 0.40);
	}
	// 5) the funnel's long shadow on the ground (away from the light, right-down)
	if (funnel > 0.3 && ground > 0.0) {
		vec2 sd = normalize(vec2(1.0, 0.32));
		float along = dot(p, sd);
		float across = abs(dot(p, vec2(-sd.y, sd.x)));
		float sh = step(0.0, along) * (1.0 - step(hgt * 0.95 * funnel, along)) * step(across, mix(2.0, 6.0, along / (hgt * 0.95)));
		col = mix(col, vec4(0.02, 0.02, 0.03, 1.0), sh * 0.30 * ground);
		col.a = max(col.a, sh * 0.30 * ground);
	}
	// 6) the dust / spray ellipse at the foot (perspective)
	if (ground > 0.01) {
		vec2 e = vec2(p.x, p.y * 2.0);
		float rr = length(e);
		float a2 = atan(e.y, e.x) + tt * 4.5;
		float dn = vn(vec2(a2 * 2.5, rr * 0.28 - tt * 2.2) + seed);
		float rad = mix(6.0, 20.0, ground);
		float rk = rr / rad;
		float ringk = 0.35 + 0.65 * smoothstep(0.25, 0.65, rk); // a ring of dust round the foot, thinner inside
		ringk *= 1.0 - smoothstep(0.80, 1.05, rk);
		float dust = step(0.55 + (bayer4(p) - 0.5) * 0.35, dn * ringk * 1.35) * ground; // broken dithered clumps
		float sleeve = (1.0 - smoothstep(0.0, 10.0 * ground, abs(p.x))) * (1.0 - smoothstep(0.0, 20.0, -p.y)) * step(0.0, -p.y + 2.0);
		sleeve *= step(0.45 + (bayer4(p) - 0.5) * 0.3, vn(vec2(p.x * 0.4 + tt * 3.0, p.y * 0.2 - tt * 4.0))) * ground;
		vec3 dc = water > 0.5 ? vec3(0.82, 0.86, 0.88) : mix(vec3(0.30, 0.27, 0.23), vec3(0.42, 0.38, 0.32), dn);
		float da = max(dust * 0.70, sleeve * 0.58);
		col = mix(col, vec4(dc, 1.0), da);
		col.a = max(col.a, da);
		if (water > 0.5) {
			float ring = abs(fract(rr / 9.0 - tt * 0.8) - 0.5);
			float rw = step(ring, 0.06) * (1.0 - smoothstep(10.0, 36.0, rr)) * ground;
			col = mix(col, vec4(0.88, 0.92, 0.94, 0.8), rw);
			col.a = max(col.a, rw * 0.8);
		}
	}
	// 7) the funnel: tilted S-bent column, cloud colours, turning bands, wide at the top, thin and dusty at the foot
	bool near_f = p.y < 16.0 && p.y > -hgt - 44.0 && abs(p.x + wd.x * 8.0) < 56.0; // the funnel's box (the loops run only here)
	if (funnel > 0.0 && near_f) {
		float bs = 0.0;
		float bd = 1e9;
		for (int k = 0; k <= 24; k++) {
			float s = float(k) / 24.0;
			float d = length(p - axis(s));
			if (d < bd) {
				bd = d;
				bs = s;
			}
		}
		float s0 = clamp(bs - 1.0 / 24.0, 0.0, 1.0);
		for (int k = 0; k <= 8; k++) {
			float s = clamp(s0 + float(k) / 96.0, 0.0, 1.0);
			float d = length(p - axis(s));
			if (d < bd) {
				bd = d;
				bs = s;
			}
		}
		float s = bs;
		if (s <= funnel && bd < 26.0) {
			float tip = clamp((funnel - s) / 0.18, 0.0, 1.0);
			float w = mix(15.0, 4.5, pow(s, 0.70)) * (0.90 + 0.10 * sin(s * 17.0 - tt * 6.0)) * mix(0.35, 1.0, tip);
			w *= mix(1.0, 1.35, ground * smoothstep(0.82, 1.0, s));
			vec2 a0 = axis(clamp(s - 0.02, 0.0, 1.0));
			vec2 a1 = axis(clamp(s + 0.02, 0.0, 1.0));
			vec2 dir = normalize(a1 - a0 + vec2(1e-4));
			vec2 nrm = vec2(-dir.y, dir.x);
			float u = dot(p - axis(s), nrm) / w;
			if (abs(u) < 1.0) {
				float cyl = sqrt(1.0 - u * u);
				float st = fract(asin(u) * 0.95 + s * 5.0 - tt * 3.4);
				float band = step(0.55, st + (vn(vec2(s * 14.0, asin(u) * 3.0 - tt * 2.0)) - 0.5) * 0.45);
				vec3 c0 = water > 0.5 ? vec3(0.55, 0.61, 0.65) : vec3(0.37, 0.39, 0.42); // steel (the game's grade lifts these)
				vec3 c1 = water > 0.5 ? vec3(0.38, 0.45, 0.50) : vec3(0.24, 0.26, 0.29); // slate
				vec3 fc = mix(c0, c1, band * 0.8) * (0.70 + 0.30 * cyl);
				if (u < -0.50) {
					fc = mix(fc, vec3(0.60, 0.62, 0.65), 0.55); // light rim (the cloud's)
				}
				if (u > 0.62) {
					fc *= 0.72; // the shadow side
				}
				if (water < 0.5) {
					fc = mix(fc, vec3(0.30, 0.27, 0.23), smoothstep(0.60, 1.0, s) * 0.55); // dust-murky towards the ground
				}
				fc = floor(fc * 24.0 + 0.5) / 24.0;
				float dens_f = mix(1.0, 0.86, smoothstep(0.4, 1.0, s)); // dense under the cloud base, thinner below
				float fa = (abs(u) < 0.8 ? dens_f : dens_f * 0.65) * mix(0.55, 1.0, tip) * fade * smoothstep(0.0, 0.10, s); // out of the cloud base
				col = mix(col, vec4(fc, 1.0), fa);
				col.a = max(col.a, fa);
			}
		}
		// 8) debris and torn leaves spiralling round the funnel at different heights (perspective ellipses)
		if (simple < 0.5 && ground > 0.4) {
			for (int k = 0; k < 28; k++) {
				float fk = float(k);
				float hs = fract(fk * 0.137 + tt * (0.05 + 0.02 * mod(fk, 3.0)));
				vec2 ax = axis(1.0 - hs * 0.85);
				float an = tt * (2.0 + 0.15 * fk) + fk * 2.39996 + seed;
				float rd = (6.0 + mod(fk * 3.7, 9.0) + (1.0 - hs) * 8.0) * ground;
				vec2 dp = floor(ax + vec2(cos(an) * rd, sin(an) * rd * 0.45));
				vec2 dd = floor(p) - dp;
				float kind = mod(fk, 4.0);
				vec2 sz = kind < 1.0 ? vec2(2.0, 1.0) : (kind < 2.0 ? vec2(1.0, 2.0) : (kind < 3.0 ? vec2(2.0, 2.0) : vec2(1.0, 1.0)));
				if (dd.x >= 0.0 && dd.y >= 0.0 && dd.x < sz.x && dd.y < sz.y) {
					vec3 dcol = kind < 1.0 ? vec3(0.45, 0.33, 0.20) : (kind < 2.0 ? vec3(0.42, 0.44, 0.46) : (kind < 3.0 ? vec3(0.55, 0.42, 0.26) : vec3(0.30, 0.48, 0.18)));
					if (water > 0.5) {
						dcol = vec3(0.80, 0.86, 0.90);
					}
					col = vec4(dcol, 1.0);
				}
			}
		}
	}
	col.rgb *= dark;
	COLOR = col;
}
