shader_type spatial;

// Trunks, rocks and ground finds: keeps the model paint and adds weather and moss.
uniform sampler2D grain_tex : source_color, filter_linear_mipmap;
uniform sampler2D fields : filter_linear_mipmap, repeat_enable;
uniform vec3 paint = vec3(1.0);
uniform float fade = 0.0;
uniform float moss = 0.0;
uniform float snow = 0.0;
uniform float rain = 0.0;
uniform float gloss = 0.0;
uniform float snow_cover = 0.84;

varying float upness;
varying vec3 world_position;

void vertex() {
	upness = normalize(MODEL_NORMAL_MATRIX * NORMAL).y;
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 tone = texture(grain_tex, UV).rgb * COLOR.rgb;
	tone = mix(tone, vec3(dot(tone, vec3(0.30, 0.59, 0.11))), fade) * paint;
	vec4 patches = texture(fields, world_position.xz * 0.31 + world_position.y * 0.23);
	tone *= 0.82 + 0.36 * patches.g;
	float green = moss * smoothstep(0.25, 0.85, upness) * smoothstep(0.45, 0.62, patches.r);
	tone = mix(tone, vec3(0.125, 0.158, 0.075), green);
	tone *= 1.0 - 0.26 * rain;
	float frost = snow * smoothstep(0.12, 0.88, upness + (patches.b - 0.5) * 0.7);
	ALBEDO = mix(tone, vec3(0.68, 0.74, 0.79), snow_cover * frost);
	SPECULAR = 0.28 + 0.2 * gloss;
	ROUGHNESS = mix(0.88 - 0.40 * gloss, 0.52, 0.8 * rain);
}
