shader_type canvas_item;
render_mode blend_add, unshaded;
// R429 fog (owner 28.11, shot 19: «белёсые размытые призраки объектов по всей карте» at night): NightLayer's
// FogTownLights - the fogged foreign towns up close (R390). The far chunk texture (1 texel = 1 cell of 4 world px) was
// stretched x4 with the LINEAR filter: every lit cell a soft whitish blob, the town's buildings as blurred ghosts. Now
// each lit cell is ONE crisp world-px point (a distant window / lamp) at a stable spot in the cell's central 2 x 2, at
// the texel's colour: the town stays lit, no blur, no halo. Used with draw_texture_rect_region (UV = the chunk texture).
varying vec4 tint;

void vertex() {
	tint = COLOR;
}

void fragment() {
	vec2 tx = UV / TEXTURE_PIXEL_SIZE;
	vec2 cell = floor(tx);
	vec2 sub = floor(fract(tx) * 4.0);
	vec2 h = fract(sin(vec2(dot(cell, vec2(12.9898, 78.233)), dot(cell, vec2(39.3468, 11.1351)))) * 43758.5453);
	vec2 spot = vec2(1.0) + floor(h * 2.0);
	vec4 t = textureLod(TEXTURE, (cell + 0.5) * TEXTURE_PIXEL_SIZE, 0.0);
	float on = (sub.x == spot.x && sub.y == spot.y) ? 1.0 : 0.0;
	COLOR = vec4(min(t.rgb * 1.6, vec3(1.0)), t.a) * tint * on;
}
