shader_type spatial;
// Cloth redyed in the color of a clan. The paint of the model only sets how dark each fold is,
// and undyed linen stays light.

uniform vec3 dye : source_color = vec3(1.0);
uniform sampler2D grain : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float relief_depth = 0.35;
// Models with wood and flag on one surface: only the crimson of the flag is dyed.
uniform bool crimson_only = false;
// Models whose texture holds the paint itself. Their vertex color is only the shade between the layers.
uniform bool painted_sheet = false;

void fragment() {
	float light = dot(COLOR.rgb, vec3(0.2126, 0.7152, 0.0722));
	float top = max(COLOR.r, max(COLOR.g, COLOR.b));
	float hue = top > 0.0 ? 1.0 - min(COLOR.r, min(COLOR.g, COLOR.b)) / top : 0.0;
	float linen = smoothstep(0.35, 0.6, light) * (1.0 - smoothstep(0.25, 0.5, hue));
	vec3 dyed = dye * clamp(0.2 + 1.3 * sqrt(light), 0.2, 0.75);
	if (crimson_only) {
		linen = smoothstep(0.2, 0.3, COLOR.g / max(COLOR.r, 0.001));
		dyed = dye * 0.8;
	}
	ALBEDO = mix(dyed, COLOR.rgb, linen) * texture(grain, UV).rgb;
	if (painted_sheet) {
		float cloth = dot(texture(grain, UV).rgb, vec3(0.2126, 0.7152, 0.0722));
		// Worn wool: the dye has faded, but the clans still differ from afar.
		vec3 faded = mix(vec3(dot(dye, vec3(0.2126, 0.7152, 0.0722))), dye, 0.72);
		ALBEDO = faded * clamp(0.1 + 1.2 * sqrt(cloth), 0.12, 0.6) * COLOR.rgb;
	}
	ROUGHNESS = 0.92;
	NORMAL_MAP = texture(relief, UV).rgb;
	NORMAL_MAP_DEPTH = relief_depth;
}
