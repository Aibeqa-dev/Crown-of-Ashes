shader_type spatial;
render_mode cull_disabled;

#include "res://art/nature/fog.gdshaderinc"

uniform sampler2D grain_tex : source_color, filter_linear_mipmap;
uniform float snow = 0.0;
uniform float wind = 1.0;
uniform float rain = 0.0;
uniform float autumn = 0.0;

varying float upness;
varying float rise;
varying float known;

void vertex() {
	upness = abs(normalize(MODEL_NORMAL_MATRIX * NORMAL).y);
	rise = VERTEX.y;
	known = known_at(MODEL_MATRIX[3].xz);
	vec3 world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (wind > 0.0) {
		float gust = sin(world_position.x * 1.7 + world_position.z * 0.72 + TIME * 2.2)
			+ 0.32 * sin(world_position.z * 3.94 + TIME * 4.3);
		VERTEX.x += wind * (0.013 + rain * 0.009) * clamp(VERTEX.y, 0.0, 2.4) * gust;
	}
}

void fragment() {
	vec3 foliage = texture(grain_tex, UV).rgb * COLOR.rgb;
	float luminance = dot(foliage, vec3(0.24, 0.61, 0.15));
	foliage = mix(foliage, luminance * vec3(0.90, 0.95, 0.76), 0.26);
	foliage *= 1.0 - 0.32 * smoothstep(0.31, 0.77, luminance);
	// Reeds and herbs wither, but keep a trace of their color so they can still be found.
	foliage = mix(foliage, dot(foliage, vec3(0.24, 0.61, 0.15)) * vec3(1.62, 1.12, 0.56), autumn * 0.78);
	float frost = snow * smoothstep(0.25, 0.89, upness) * 0.86;
	frost = max(frost, snow * 0.55 * smoothstep(0.10, 0.45, rise));
	ALBEDO = mix(foliage * (1.0 - 0.18 * rain), vec3(0.71, 0.79, 0.86), frost) * known;
#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
	ALBEDO = mix(1.12 * pow(foliage * (1.0 - 0.18 * rain), vec3(1.38)), vec3(0.71, 0.79, 0.86), frost) * known;
	// Sunlight passes through the leaves.
	BACKLIGHT = ALBEDO * vec3(0.62, 0.66, 0.30) * (1.0 - 0.8 * frost);
#endif
	EMISSION = UNKNOWN_LAND * (1.0 - known);
	ROUGHNESS = 0.87 - 0.22 * rain;
	SPECULAR = 0.15 * known;
}
