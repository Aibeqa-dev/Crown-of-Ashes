shader_type canvas_item;
render_mode unshaded;

uniform vec2 board_origin;
uniform vec2 board_size = vec2(1.0);
uniform vec2 fog_origin;
uniform vec2 fog_size = vec2(1.0);

void fragment() {
	vec2 mask_uv = (board_origin + UV * board_size - fog_origin) / fog_size;
	vec2 inside = step(vec2(0.0), mask_uv) * (vec2(1.0) - step(vec2(1.0), mask_uv));
	vec2 fog = texture(TEXTURE, mask_uv).rg * inside.x * inside.y;
	float alpha = (1.0 - fog.g) * mix(1.0, 0.50, fog.r);
	COLOR = vec4(0.055, 0.069, 0.086, alpha);
}
