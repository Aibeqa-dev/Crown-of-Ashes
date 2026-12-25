shader_type spatial;
render_mode blend_mix, depth_draw_never, shadows_disabled;

// Snow lying on roofs, walls and ledges. Drawn over a building as an overlay, so its own materials stay as they are.
uniform sampler2D fields : filter_linear_mipmap, repeat_enable;
uniform float snow = 0.0;

varying float upness;
varying vec3 world_position;

void vertex() {
	upness = normalize(MODEL_NORMAL_MATRIX * NORMAL).y;
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec4 broad = texture(fields, world_position.xz * 0.23 + world_position.y * 0.11);
	vec4 fine = texture(fields, world_position.xz * 1.35 + world_position.y * 0.70);
	// Steep roofs hold snow too, but it slides off in places and shows the tiles.
	float lie = upness + (broad.r - 0.5) * 0.34 + (fine.g - 0.5) * 0.30;
	ALPHA = 0.94 * snow * smoothstep(0.62 - 0.38 * snow, 0.86 - 0.38 * snow, lie);
	ALBEDO = vec3(0.70, 0.76, 0.82) * (0.93 + 0.14 * fine.b);
	ROUGHNESS = 0.82;
	SPECULAR = 0.25;
}
