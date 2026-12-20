shader_type spatial;
render_mode cull_disabled;

uniform sampler2D visibility_mask : filter_linear, repeat_disable;
uniform bool fog_enabled = false;
uniform vec2 fog_origin;
uniform vec2 fog_size = vec2(1.0);
uniform float surface_roughness = 0.94;
varying vec2 world_tile;

void vertex() {
	world_tile = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	float explored = 1.0;
	float visible = 1.0;
	if (fog_enabled) {
		vec2 mask_uv = (world_tile + vec2(0.5) - fog_origin) / fog_size;
		vec2 inside = step(vec2(0.0), mask_uv) * (vec2(1.0) - step(vec2(1.0), mask_uv));
		vec2 fog = texture(visibility_mask, mask_uv).rg * inside.x * inside.y;
		explored = fog.r;
		visible = fog.g;
	}
	float light_level = max(explored * 0.48, visible);
	ALBEDO = COLOR.rgb * light_level;
	EMISSION = vec3(0.018, 0.023, 0.034) * (1.0 - explored);
	SPECULAR = 0.5 * light_level;
	ROUGHNESS = surface_roughness;
}
