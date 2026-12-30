shader_type spatial;
// Drops that burst on everything that lies open to the sky: ground, roofs, steps. One card covers the picture and
// finds the surfaces in the depth of the scene. It only makes them brighter, so splashes are as dark as the night.
render_mode unshaded, blend_mul, depth_test_disabled, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

uniform sampler2D depths : hint_depth_texture, filter_nearest, repeat_disable;
uniform float amount : hint_range(0.0, 1.0) = 1.0;
uniform float clock = 0.0;
uniform float pixel = 0.02;

const float CELL = 0.34;

vec4 hash4(vec3 p) {
	vec4 q = vec4(dot(p, vec3(127.1, 311.7, 74.7)), dot(p, vec3(269.5, 183.3, 246.1)), dot(p, vec3(113.5, 271.9, 124.6)), dot(p, vec3(419.2, 371.9, 98.2)));
	return fract(sin(q) * 43758.5453);
}

void vertex() {
	POSITION = vec4(VERTEX.xy * 2.0, 1.0, 1.0);
}

float splashes(vec2 at, vec2 right, vec2 ahead, float rise, float flat_ground, float layer) {
	vec2 cell = floor(at / CELL);
	// Centers vary by 0.35 cells, spray spreads by at most 1.25 * 0.10.
	// A vertical jump projects only along the camera's forward direction.
	float bead = max(0.015, pixel * 1.25);
	float reach = 0.35 * CELL + 0.125 + bead;
	vec2 jump = ahead * (rise * 1.25 * 0.60 * 0.25);
	vec2 lower = min(vec2(0.0), jump) - reach;
	vec2 upper = max(vec2(0.0), jump) + reach;
	float light = 0.0;
	for (int x = -1; x <= 1; x++) {
		for (int y = -1; y <= 1; y++) {
			vec2 home = cell + vec2(float(x), float(y));
			vec2 offset = at - (home + 0.5) * CELL;
			if (any(lessThan(offset, lower)) || any(greaterThan(offset, upper))) {
				continue;
			}
			float phase = clock * 1.55 + hash4(vec3(home, layer)).x * 7.0;
			float age = fract(phase) / 0.42;
			if (age >= 1.0) {
				continue;
			}
			vec4 dice = hash4(vec3(home, floor(phase) + layer * 57.0));
			if (dice.z > amount * 0.85 + 0.1) {
				continue;
			}
			float size = mix(0.6, 1.25, dice.w);
			vec2 q = at - (home + 0.15 + 0.7 * dice.xy) * CELL;
			// A ring on the wet ground.
			float edge = max(0.010, pixel * 0.9);
			float front = abs(length(q) - size * (0.012 + 0.060 * sqrt(age)));
			light += 0.38 * flat_ground * (1.0 - age) * (1.0 - age) * (1.0 - smoothstep(0.0, edge, front));
			// Droplets jump up and out. What is higher covers ground that is farther from the camera.
			vec2 seen = vec2(dot(q, right), dot(q, ahead));
			float spread = size * 0.10 * age + bead;
			if (abs(seen.x) > spread || seen.y < -spread || seen.y > spread + rise * size * 0.60 * age * (1.0 - age)) {
				continue;
			}
			for (int i = 0; i < 4; i++) {
				float turn = 6.2832 * (dice.x + float(i) * 0.25 + 0.09 * sin(float(i) * 5.0 + dice.y * 9.0));
				vec2 out_way = vec2(cos(turn), sin(turn)) * size * 0.10 * age;
				out_way.y += rise * size * (0.10 + 0.05 * sin(float(i) * 3.0 + dice.w * 8.0)) * 4.0 * age * (1.0 - age);
				light += 1.9 * (1.0 - age * age) * (1.0 - smoothstep(0.0, bead, length(seen - out_way)));
			}
		}
	}
	return light;
}

void fragment() {
	float depth = texture(depths, SCREEN_UV).r;
	vec4 view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	vec3 place = (INV_VIEW_MATRIX * vec4(view.xyz / view.w, 1.0)).xyz;
	vec3 facing = cross(dFdy(place), dFdx(place));
	facing /= max(length(facing), 1e-9);
	vec3 ahead = -INV_VIEW_MATRIX[2].xyz;
	facing *= -sign(dot(facing, ahead));
	float open = smoothstep(0.45, 0.80, facing.y);
	float light = 0.0;
	if (open > 0.0 && depth > 0.0 && pixel < 0.045) {
		vec2 along = normalize(ahead.xz);
		vec2 right = normalize(INV_VIEW_MATRIX[0].xz);
		float rise = length(ahead.xz) / max(0.2, abs(ahead.y));
		// Rings only spread on level ground, a roof just sprays.
		float level = smoothstep(0.90, 0.98, facing.y);
		// Far away from the ground a splash is smaller than a pixel.
		float near = 1.0 - smoothstep(0.024, 0.045, pixel);
		light = (splashes(place.xz, right, along, rise, level, 1.0) + splashes(place.xz + 17.3, right, along, rise, level, 2.0)) * open * near;
	}
	ALBEDO = vec3(1.0) + min(light, 2.4) * vec3(1.05, 1.15, 1.25);
}
