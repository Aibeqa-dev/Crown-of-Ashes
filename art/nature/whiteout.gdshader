shader_type spatial;
render_mode unshaded, blend_mix, depth_test_disabled, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

// Snow in the air of the black winter. Reads how far the ground behind every pixel lies from the middle of the picture.
uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D fields : filter_linear_mipmap, repeat_enable;
uniform float strength = 0.0;
uniform float day = 1.0;
uniform vec2 center;
uniform vec2 travelled;
uniform vec2 way = vec2(1.0, 0.0);
// Place, reach and brightness of the fires nearby.
uniform vec4 fires[12];
// Height of the ground under them.
uniform float fire_levels[12];
uniform int fire_count = 0;
// Everything is clear up to the first distance and lost beyond the second.
uniform vec2 sight = vec2(2.6, 8.6);

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	float depth = texture(depth_texture, SCREEN_UV).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc = vec3(SCREEN_UV, depth) * 2.0 - 1.0;
#else
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, depth);
#endif
	vec4 seen = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	vec3 world = (INV_VIEW_MATRIX * vec4(seen.xyz / seen.w, 1.0)).xyz;
	// Tall things rise out of the snow towards the camera, so their tops count as a little farther away.
	float away = distance(world.xz, center) + max(0.0, world.y - 1.5) * 0.35;

	// The drifts lie on the level of the ground, or walls and roofs would bend them.
	vec3 ray = (INV_VIEW_MATRIX * vec4(0.0, 0.0, -1.0, 0.0)).xyz;
	vec2 slope = ray.xz / ray.y;
	vec2 p = world.xz - slope * world.y - travelled;
	float broad = texture(fields, p * 0.030).r;
	float torn = texture(fields, p * 0.085 + 0.37).g;
	float swirl = broad * 0.6 + torn * 0.4;
	float veil = smoothstep(sight.x, sight.y, away + (swirl - 0.5) * 4.5);

	// In the thick of it the glow hangs in the air and does not show what stands behind.
	float glow = 0.0;
	for (int i = 0; i < fire_count; i++) {
		vec2 gap = world.xz - slope * (world.y - fire_levels[i]) * veil - fires[i].xy;
		glow += fires[i].w * exp(-dot(gap, gap) / (fires[i].z * fires[i].z));
	}
	glow = min(glow, 1.0);

	vec3 night = vec3(0.010, 0.015, 0.027);
	vec3 noon = vec3(0.118, 0.142, 0.174);
	vec3 white = mix(night, noon, day) * (0.72 + 0.62 * swirl);
	// Fine snow races along the wind in long threads.
	vec2 thread = vec2(dot(p, way) * 0.045, dot(p, vec2(-way.y, way.x)) * 0.62);
	float threads = smoothstep(0.56, 0.80, texture(fields, thread).g) * smoothstep(0.35, 0.65, broad);
	white *= 1.0 + 0.75 * threads;
	white += vec3(0.85, 0.30, 0.07) * glow * mix(0.24, 0.30, day);
	ALBEDO = white;
	// Gusts also cross the clear middle, and a fire opens a window in the white.
	float cover = max(veil * 0.985, 0.34 * smoothstep(0.50, 0.78, swirl) + 0.22 * threads);
	// The air around a fire glows on the near side as well.
	cover = max(cover, mix(0.35, 0.55, day) * glow * smoothstep(sight.x, sight.x * 2.0, away));
	ALPHA = clamp(cover * (1.0 - 0.40 * glow) * strength, 0.0, 1.0);
}
