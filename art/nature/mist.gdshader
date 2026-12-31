shader_type fog;

// Low mist that follows the ground haze: thickest near the water, torn by slow drifting noise.
uniform sampler2D fields : filter_linear_mipmap, repeat_enable;
uniform float amount = 0.0;
uniform vec3 tint : source_color = vec3(1.0);
uniform float drift = 1.0;
// Water and woods around the camera, see damp_ground.gd, and how thick the bank of mist over them is.
uniform sampler2D damp : filter_linear, repeat_disable, hint_default_black;
uniform vec2 damp_corner;
uniform float damp_window = 1.0;
uniform float bank = 0.0;

void fog() {
	vec2 p = WORLD_POSITION.xz;
	float height = max(0.0, WORLD_POSITION.y + 0.3);
	float broad = textureLod(fields, p * 0.017 + vec2(0.0031, 0.0017) * TIME * drift, 0.0).r;
	float torn = textureLod(fields, p * 0.049 - vec2(0.0046, 0.0029) * TIME * drift, 0.0).g;
	float cover = smoothstep(0.36, 0.70, broad * 0.65 + torn * 0.35);
	DENSITY = amount * (exp(-height * 1.15) * (0.10 + 0.90 * cover) + 0.13 * exp(-height * 0.30));
	if (bank > 0.0) {
		float wet = textureLod(damp, (p - damp_corner + 0.5) / damp_window, 0.0).r;
		DENSITY += bank * wet * (0.30 + 0.70 * cover) * exp(-height * 1.0) * 0.7;
	}
	ALBEDO = tint;
}
