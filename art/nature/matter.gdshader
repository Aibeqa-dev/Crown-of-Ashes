shader_type spatial;

// Trunks, rocks and ground finds: keeps the model paint and adds weather and moss.
#include "res://art/nature/wind.gdshaderinc"
#include "res://art/nature/fog.gdshaderinc"

uniform sampler2D grain_tex : source_color, filter_linear_mipmap;
uniform sampler2D fields : filter_linear_mipmap, repeat_enable;
uniform vec3 paint = vec3(1.0);
uniform float fade = 0.0;
uniform float moss = 0.0;
uniform float snow = 0.0;
uniform float rain = 0.0;
uniform float gloss = 0.0;
uniform float snow_cover = 0.84;
uniform sampler2D bump_tex : hint_normal, filter_linear_mipmap;
uniform float bump = 0.0;
// Rust-colored metal veins of an ore deposit.
uniform float ore = 0.0;
// Trunks bend with their crowns.
uniform bool trunk = false;
uniform float wind = 1.0;
// How far a fire has eaten this tree, from 0 to 1.
instance uniform float charred : instance_index(0), hint_range(0.0, 1.0) = 0.0;
// The part of a broken trunk that this piece keeps, as heights in the model. The bark and the leaves share this slot.
instance uniform vec2 kept : instance_index(2) = vec2(-100.0, 100.0);

// 1 for a felled tree, whose trunk ends where the axe went through.
instance uniform float felled : instance_index(1), hint_range(0.0, 1.0) = 0.0;
const float CUT_HEIGHT = 0.17;

varying float upness;
varying float rise;
varying vec3 world_position;
varying float known;
varying float mist;

void vertex() {
	if (felled > 0.5 && VERTEX.y < CUT_HEIGHT) {
		// Everything below the cut closes the end of the log.
		VERTEX = vec3(0.0, CUT_HEIGHT, 0.0);
	}
	rise = VERTEX.y;
	upness = normalize(MODEL_NORMAL_MATRIX * NORMAL).y;
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	known = known_at(MODEL_MATRIX[3].xz);
	// Pale stone and bark shine through the mist longer than leaves, so it thickens sooner for them.
	mist = 1.0 - pow(1.0 - mist_at(MODEL_MATRIX[3].xz, known), 2.5);
	VERTEX *= 1.0 - smoothstep(0.90, 0.98, mist);
	if (trunk && wind > 0.0) {
		VERTEX += into_model(MODEL_MATRIX, tree_bend(world_position, MODEL_MATRIX[3].xyz, TIME));
	}
}

void fragment() {
	if (rise < kept.x || rise > kept.y) {
		discard;
	}
	vec3 tone = texture(grain_tex, UV).rgb * COLOR.rgb;
	tone = mix(tone, vec3(dot(tone, vec3(0.30, 0.59, 0.11))), fade) * paint;
	vec4 patches = texture(fields, world_position.xz * 0.31 + world_position.y * 0.23);
	tone *= 0.82 + 0.36 * patches.g;
	float green = moss * smoothstep(0.25, 0.85, upness) * smoothstep(0.45, 0.62, patches.r);
	tone = mix(tone, vec3(0.070, 0.098, 0.028), green);
	tone *= 1.0 - 0.26 * rain;
	tone *= mix(1.0, 0.10, charred);
	float vein = 0.0;
	if (ore > 0.0) {
		vec4 streak = texture(fields, world_position.xy * 0.62 + world_position.zy * 0.41);
		vein = ore * smoothstep(0.055, 0.02, abs(streak.g - 0.5)) + ore * smoothstep(0.66, 0.74, streak.b);
		vein = clamp(vein, 0.0, 1.0);
		tone = mix(tone, vec3(0.36, 0.125, 0.040) * (0.6 + 0.8 * streak.r), vein);
	}
	if (bump > 0.0) {
		NORMAL_MAP = texture(bump_tex, UV).rgb;
		NORMAL_MAP_DEPTH = bump;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		// Scanned colors are mixed for Forward+, and the older light is much stronger on them.
		tone *= 0.42;
#endif
	}
	float frost = snow * smoothstep(0.12, 0.88, upness + (patches.b - 0.5) * 0.7);
	ALBEDO = mix(tone, vec3(0.68, 0.74, 0.79), snow_cover * frost) * known;
	ALBEDO = mix(ALBEDO, mix(EDGE_MIST, EDGE_MIST_SNOW, snow), mist);
	NORMAL = normalize(mix(NORMAL, (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz, mist));
	NORMAL_MAP_DEPTH *= 1.0 - mist;
	EMISSION = UNKNOWN_LAND * (1.0 - known) * (1.0 - mist);
	SPECULAR = (0.28 + 0.2 * gloss) * known * (1.0 - mist);
	METALLIC = 0.55 * vein * (1.0 - frost);
	ROUGHNESS = mix(0.88 - 0.40 * gloss - 0.35 * vein, 0.52, 0.8 * rain);
}
