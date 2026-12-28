shader_type spatial;
render_mode cull_disabled, depth_draw_never;

// The water that a dam lets loose, and the pond that gathers behind it.
// UV: the way the water runs. UV2: x is the length of the way from the dam in cells, y is how high the water rises here.

#include "res://art/nature/landscape.gdshaderinc"

uniform sampler2D waves : filter_linear_mipmap, repeat_enable;
// Seconds since the lever was pulled. A pond has no front and keeps the level of `pond`.
uniform float age = 0.0;
uniform float pond = -1.0;
uniform float front_speed = 7.0;
uniform float high_seconds = 9.0;

varying vec2 tile;
varying float swell;
varying float crest;

void vertex() {
	float since = age - UV2.x / front_speed;
	float fall = 1.0 - smoothstep(high_seconds - 2.5, high_seconds, since);
	crest = exp(-pow((since - 0.25) / 0.34, 2.0));
	swell = smoothstep(-0.15, 0.35, since) * fall;
	if (pond >= 0.0) {
		crest = 0.0;
		swell = pond;
	}
	VERTEX.y += UV2.y * (swell + 0.75 * crest);
	tile = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

// The waves ride with the water for a moment and start again, and two such rides cover for each other.
vec4 drift(vec2 at, vec2 flow, float pace, float shift) {
	float ride = fract(TIME * pace + shift);
	float other = fract(ride + 0.5);
	vec4 first = texture(waves, at - flow * ride + shift);
	vec4 second = texture(waves, at - flow * other + shift + 0.43);
	return mix(first, second, abs(2.0 * ride - 1.0));
}

void fragment() {
	vec2 fog = fog_at(tile);
	float light_level = max(fog.r * 0.48, fog.g);
	bool calm = pond >= 0.0;
	vec2 flow = length(UV) > 0.01 && !calm ? normalize(UV) : vec2(0.02, 0.01);
	vec4 fast = drift(tile * 0.17, flow * 0.34, 1.9, 0.0);
	vec4 slow = drift(tile * 0.071, flow * 0.20, 1.1, 0.37);
	vec4 fine = drift(tile * 0.43, flow * 0.42, 2.3, 0.11);
	vec2 tilt = (fast.rg - 0.5) * 1.1 + (slow.rg - 0.5) * 0.9 + (fine.rg - 0.5) * 0.7;
	float torn = 0.45 * fast.a + 0.25 * slow.a + 0.30 * fine.b;
	float foam = calm ? 0.0 : smoothstep(0.56, 0.78, torn + 0.22 * crest);
	vec3 silt = calm ? vec3(0.022, 0.044, 0.046) : mix(vec3(0.040, 0.054, 0.046), vec3(0.092, 0.100, 0.078), smoothstep(0.3, 0.7, 0.5 * slow.r + 0.5 * fast.g));
	vec3 tone = mix(silt, vec3(0.34, 0.375, 0.36), foam * 0.85);
	vec3 normal = normalize(vec3(-tilt.x * 0.30, 1.0, -tilt.y * 0.30));
	ALBEDO = pigment(tone) * light_level * cloud_light(tile, TIME);
	EMISSION = vec3(0.018, 0.023, 0.034) * (1.0 - fog.r);
	NORMAL = normalize((VIEW_MATRIX * vec4(normal, 0.0)).xyz);
	ROUGHNESS = mix(0.18, 0.8, foam);
	SPECULAR = 0.5 * light_level;
	float shown = calm ? 0.55 * smoothstep(0.02, 0.20, UV2.y * swell) : smoothstep(0.03, 0.25, swell + crest) * mix(0.82, 0.96, foam);
	ALPHA = shown * fog.r;
}
