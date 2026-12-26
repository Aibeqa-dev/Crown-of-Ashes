shader_type spatial;
render_mode cull_disabled;

#include "res://art/nature/wind.gdshaderinc"

// Cloth on a line: it hangs from the rope and swings more toward the hem.
uniform sampler2D grain : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
/// 0 keeps the cloth still for players who asked for less motion.
uniform float pace = 1.0;

const float ROPE = 0.66;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	float free = clamp((ROPE - VERTEX.y) / 0.36, 0.0, 1.0);
	float phase = TIME * 1.7 + root.x * 1.3 + root.z * 0.9;
	float gust = 0.6 + 0.4 * sin(TIME * 0.43 + root.x * 0.4);
	// The cloth flies to the side the wind blows to.
	float push = dot(wind_way(), normalize(MODEL_MATRIX[2].xz)) * wind_power();
	VERTEX.z += pace * free * free * (gust * 0.050 + 0.55 * push);
	VERTEX.z += pace * free * free * gust * ( 0.045 * sin(phase + VERTEX.x * 6.0) + 0.012 * sin(phase * 2.7 + VERTEX.x * 17.0));
	VERTEX.y += pace * free * free * gust * 0.012;
}

void fragment() {
	ALBEDO = texture(grain, UV).rgb * COLOR.rgb;
	NORMAL_MAP = texture(relief, UV).rgb;
	ROUGHNESS = 0.95;
	SPECULAR = 0.2;
	// Sunlight comes through the linen.
	BACKLIGHT = ALBEDO * 0.35;
}
