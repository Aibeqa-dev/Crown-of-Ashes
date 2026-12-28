// The dark edge of the known land. scripts/fog_of_war_manager.gd blurs the mask, so its outline runs in curves.
uniform sampler2D visibility_mask : filter_linear, repeat_disable;
// The mask shown before this one, and how far the change has come.
uniform sampler2D visibility_before : filter_linear, repeat_disable;
uniform float fog_turn = 1.0;
uniform bool fog_enabled = false;
uniform vec2 fog_origin;
uniform vec2 fog_size = vec2(1.0);

const vec3 UNKNOWN_LAND = vec3(0.018, 0.023, 0.034);

// x: explored, y: visible now.
vec2 fog_at(vec2 tile) {
	if (!fog_enabled) {
		return vec2(1.0);
	}
	vec2 mask_uv = (tile + vec2(0.5) - fog_origin) / fog_size;
	// The hills behind the border are as well known as the last cells before them, and end in the dark.
	float away = length(max(max(-mask_uv, mask_uv - vec2(1.0)), vec2(0.0)) * fog_size);
	vec2 seen = mix(textureLod(visibility_before, mask_uv, 0.0).rg, textureLod(visibility_mask, mask_uv, 0.0).rg, fog_turn);
	// The blurred mask is about one half on the outline, so nearly all of the fade lies on the known side. Same in map_fog.gdshader.
	return smoothstep(vec2(0.35), vec2(0.85), seen) * (1.0 - smoothstep(8.0, 19.0, away));
}

// Light of a tree or rock at this place. They stand out of the dark a little sooner than the ground.
float known_at(vec2 tile) {
	return sqrt(fog_at(tile).r);
}
