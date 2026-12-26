// Shared by the ground, grass and water so they agree on fog of war, weather and color.
#include "res://art/nature/wind.gdshaderinc"
uniform sampler2D visibility_mask : filter_linear, repeat_disable;
uniform sampler2D fields : filter_linear_mipmap, repeat_enable;
uniform bool fog_enabled = false;
uniform vec2 fog_origin;
uniform vec2 fog_size = vec2(1.0);
uniform float rain = 0.0;
uniform float snow = 0.0;
uniform float wind = 1.0;
uniform float autumn = 0.0;
uniform bool detail = true;
// Bare ground of the villages, drawn by scripts/village_ground.gd. The size is 0 while there is none.
uniform sampler2D trodden_mask : filter_linear, repeat_disable;
uniform vec2 trodden_origin;
uniform float trodden_size = 0.0;

const mat2 MEDIUM_TURN = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));

// x: explored, y: visible now.
vec2 fog_at(vec2 tile) {
	if (!fog_enabled) {
		return vec2(1.0);
	}
	vec2 mask_uv = (tile + vec2(0.5) - fog_origin) / fog_size;
	vec2 inside = step(vec2(0.0), mask_uv) * (vec2(1.0) - step(vec2(1.0), mask_uv));
	return textureLod(visibility_mask, mask_uv, 0.0).rg * inside.x * inside.y;
}

// How bare feet have worn the ground, from 0 to 1.
float trodden_at(vec2 tile) {
	if (trodden_size <= 0.0) {
		return 0.0;
	}
	vec2 mask_uv = (tile + vec2(0.5) - trodden_origin) / trodden_size;
	vec2 inside = step(vec2(0.0), mask_uv) * (vec2(1.0) - step(vec2(1.0), mask_uv));
	return textureLod(trodden_mask, mask_uv, 0.0).r * inside.x * inside.y;
}

// Drifting cloud shadows. An overcast sky has none.
float cloud_light(vec2 tile, float time) {
	if (!detail) {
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
	return smoothstep(0.525, 0.738, medium.r * 0.52 + broad.g * 0.32 + fine * 0.16 + upland * 0.17);
}

vec3 turf_color(float straw, float forest) {
	vec3 turf = mix(vec3(0.074, 0.104, 0.036), vec3(0.196, 0.166, 0.078), straw);
	turf = mix(turf, vec3(0.048, 0.066, 0.030), clamp(forest * 1.2, 0.0, 1.0));
	// Grass fades to straw in autumn, and fallen leaves redden it under the trees.
	vec3 faded = mix(vec3(0.150, 0.116, 0.048), vec3(0.236, 0.180, 0.084), straw);
	return mix(turf, mix(faded, vec3(0.128, 0.070, 0.024), clamp(forest * 1.2, 0.0, 1.0)), autumn * 0.72);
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
