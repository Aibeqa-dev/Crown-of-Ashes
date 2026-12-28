// The dark edge of the known land. scripts/fog_of_war_manager.gd blurs the mask, so its outline runs in curves.
uniform sampler2D visibility_mask : filter_linear, repeat_disable;
// The mask shown before this one, and how far the change has come.
uniform sampler2D visibility_before : filter_linear, repeat_disable;
uniform float fog_turn = 1.0;
uniform bool fog_enabled = false;
uniform vec2 fog_origin;
uniform vec2 fog_size = vec2(1.0);

const vec3 UNKNOWN_LAND = vec3(0.018, 0.023, 0.034);
// The mist behind the border of the map. It is painted like ground, so the light of the hour falls on it.
const vec3 EDGE_MIST = vec3(0.108, 0.130, 0.146);
const vec3 EDGE_MIST_SNOW = vec3(0.330, 0.375, 0.415);

// Cells between this place and the border of the map, 0 inside.
float beyond_map(vec2 tile) {
	vec2 at = tile + vec2(0.5) - fog_origin;
	return length(max(max(-at, at - fog_size), vec2(0.0)));
}

// How much of the land behind the border the mist hides. explored: x of fog_at at the same place.
// Where the player has not been the mist begins at the border, so no black emptiness ever shows out there.
float mist_at(vec2 tile, float explored) {
	float away = fog_enabled ? beyond_map(tile) : 0.0;
	if (away <= 0.0) {
		return 0.0;
	}
	float wisp = 1.7 * sin(tile.x * 0.31 + tile.y * 0.17 + 1.3 * sin(tile.y * 0.11)) + 0.8 * sin(tile.y * 0.63 - tile.x * 0.41);
	return max(smoothstep(12.0, 25.0, away + wisp), (1.0 - explored) * smoothstep(0.0, 5.0, away));
}

// x: explored, y: visible now.
vec2 fog_at(vec2 tile) {
	if (!fog_enabled) {
		return vec2(1.0);
	}
	vec2 mask_uv = (tile + vec2(0.5) - fog_origin) / fog_size;
	// The mask repeats its last cells outside, so the land behind the border is as well known as the border.
	vec2 seen = textureLod(visibility_mask, mask_uv, 0.0).rg;
	if (fog_turn < 1.0) {
		seen = mix(textureLod(visibility_before, mask_uv, 0.0).rg, seen, fog_turn);
	}
	// The blurred mask is about one half on the outline, so nearly all of the fade lies on the known side. Same in map_fog.gdshader.
	return smoothstep(vec2(0.35), vec2(0.85), seen);
}

// Light of a tree or rock at this place. They stand out of the dark a little sooner than the ground.
float known_at(vec2 tile) {
	return sqrt(fog_at(tile).r);
}
