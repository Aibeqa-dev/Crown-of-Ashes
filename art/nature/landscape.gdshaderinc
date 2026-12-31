// Shared by the ground, grass and water so they agree on fog of war, weather and color.
#include "res://art/nature/wind.gdshaderinc"
#include "res://art/nature/fog.gdshaderinc"
uniform sampler2D fields : filter_linear_mipmap, repeat_enable;
uniform float rain = 0.0;
uniform float snow = 0.0;
uniform float wind = 1.0;
uniform float autumn = 0.0;
// 1 by day and 0 at night, when moonlight leaves no green in the grass. Set by lighting_overhaul.gd.
global uniform float greenery;
uniform bool detail = true;
// Bare ground of the villages, drawn by scripts/village_ground.gd. The size is 0 while there is none.
uniform sampler2D trodden_mask : filter_linear, repeat_disable;
uniform vec2 trodden_origin;
uniform float trodden_size = 0.0;

const mat2 MEDIUM_TURN = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));

// How bare feet have worn the ground, from 0 to 1.
float trodden_at(vec2 tile) {
	if (trodden_size <= 0.0) {
		return 0.0;
	}
	vec2 mask_uv = (tile + vec2(0.5) - trodden_origin) / trodden_size;
	vec2 inside = step(vec2(0.0), mask_uv) * (vec2(1.0) - step(vec2(1.0), mask_uv));
	return textureLod(trodden_mask, mask_uv, 0.0).r * inside.x * inside.y;
}

// How far a point lies from the middle of both cart tracks. They run along every 22nd cell and wind a little.
vec2 off_track(vec2 p, vec4 broad, vec4 medium) {
	vec2 center = mod(p + vec2(11.0), vec2(22.0)) - vec2(11.0);
	center += (broad.r - 0.5) * 0.61 + (medium.r - 0.5) * 0.094;
	return abs(center.yx);
}

// How strongly each track shows here. road: the two shares that the land keeps for its cells.
vec2 track_weights(vec2 road) {
	return smoothstep(vec2(0.03), vec2(0.68), road);
}

// Drifting cloud shadows. An overcast sky has none.
float cloud_light(vec2 tile, float time) {
	if (!detail || max(rain, snow) == 1.0) {
		return 1.0;
	}
	float cover = textureLod(fields, tile * 0.0115 - 0.12 * wind_flow.zw * wind, 2.0).r;
	return 1.0 - 0.24 * smoothstep(0.50, 0.66, cover) * (1.0 - max(rain, snow));
}

float straw_at(vec4 broad, vec4 medium, float fine, float forest, float upland) {
	return smoothstep(0.245, 0.825,
		0.48 * broad.r + 0.30 * medium.r + 0.22 * fine + 0.24 * upland - 0.23 * forest);
}

float soil_at(vec4 broad, vec4 medium, float fine, float upland) {
	return smoothstep(0.61, 0.79, medium.r * 0.52 + broad.g * 0.32 + fine * 0.16 + upland * 0.17);
}

vec3 turf_color(float straw, float forest) {
	vec3 turf = mix(vec3(0.062, 0.076, 0.044), vec3(0.158, 0.142, 0.092), straw);
	turf = mix(turf, vec3(0.042, 0.051, 0.034), clamp(forest * 1.2, 0.0, 1.0));
	// Living grass keeps a muted green that is gone by autumn.
	turf *= mix(vec3(1.0), vec3(0.97, 1.13, 0.68), greenery * (1.0 - autumn));
	// Grass fades to straw in autumn, and fallen leaves redden it under the trees.
	vec3 faded = mix(vec3(0.118, 0.098, 0.058), vec3(0.190, 0.158, 0.100), straw);
	return mix(turf, mix(faded, vec3(0.104, 0.062, 0.032), clamp(forest * 1.2, 0.0, 1.0)), autumn * 0.72);
}

const vec3 SNOW_TONE = vec3(0.60, 0.66, 0.72);

// Share of the ground covered by snow. Bare spots, such as ruts and wet banks, stay open longer.
float frost_at(vec4 broad, vec4 medium, float fine, float bare) {
	return snow * smoothstep(0.07, 0.55, broad.r * 0.25 + medium.r * 0.4 + fine * 0.32 + snow * 0.13 - bare);
}

// The world paints are mixed for Forward+. The Compatibility renderer needs a paler pigment.
vec3 pigment(vec3 paint) {
#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
	return max(paint, vec3(0.0));
#else
	return pow(max(paint, vec3(0.0)) / 1.22, vec3(0.66));
#endif
}
