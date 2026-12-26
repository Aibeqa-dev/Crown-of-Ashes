shader_type spatial;
// Falling rain. Every drop is a card along its flight, placed by its number and the way the rain has fallen so far,
// so the processor does nothing per drop. The camera has no perspective, so near drops are drawn larger and faster.
render_mode cull_disabled, depth_draw_never, shadows_disabled, specular_disabled, diffuse_lambert_wrap, world_vertex_coords;

uniform vec3 focus;
uniform vec3 travelled;
uniform vec3 fall = vec3(0.0, -15.0, 0.0);
uniform vec3 box = vec3(30.0, 14.0, 30.0);
uniform float amount : hint_range(0.0, 1.0) = 1.0;
/** Size of a pixel in the world. */
uniform float pixel = 0.02;
uniform float gusts = 0.0;

varying flat float strength;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = p - cell;
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(cell), hash(cell + vec2(1.0, 0.0)), f.x), mix(hash(cell + vec2(0.0, 1.0)), hash(cell + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	vec4 seed = INSTANCE_CUSTOM;
	float own = fract(seed.w * 91.7);
	// Few drops are near, most of them are far away.
	float near = smoothstep(0.90, 1.0, own);
	float speed = mix(0.82, 1.12, fract(seed.w * 37.3)) * mix(1.0, 1.7, near);
	vec3 corner = focus - box * vec3(0.5, 0.12, 0.5);
	vec3 place = corner + mod(seed.xyz * box + travelled * speed - corner, box);
	// Gusts drive the rain in sheets.
	float sheet = mix(1.0, smoothstep(0.18, 0.75, noise((place.xz - travelled.xz * 0.35) * 0.16)), 0.25 + 0.35 * gusts);
	vec3 way = normalize(fall);
	vec3 forward = -normalize(INV_VIEW_MATRIX[2].xyz);
	vec3 side = normalize(cross(way, forward));
	float width = mix(0.007, 0.030, near);
	float drawn = max(width, pixel * 1.15);
	float streak = length(fall) * speed * mix(0.020, 0.036, fract(seed.w * 53.1));
	VERTEX = place + side * VERTEX.x * drawn + way * VERTEX.y * streak;
	NORMAL = -forward;
	strength = mix(0.95, 0.26, near) * mix(0.35, 1.0, fract(seed.w * 11.9)) * mix(0.55, 1.0, sheet) * clamp(width / drawn * 1.6, 0.35, 1.0);
	// The rows at the top and at the bottom of the box fade, so that nothing pops up.
	float level = (place.y - corner.y) / box.y;
	strength *= smoothstep(0.0, 0.06, level) * smoothstep(1.0, 0.92, level);
	if (seed.w > amount * mix(0.5, 1.0, sheet)) {
		VERTEX = focus - vec3(0.0, 1000.0, 0.0);
	}
}

void fragment() {
	float across = 1.0 - abs(UV.x * 2.0 - 1.0);
	// The lower end is brighter, as the drop is there when the eye catches it.
	float along = smoothstep(0.0, 0.55, UV.y) * smoothstep(1.0, 0.90, UV.y);
	ALBEDO = vec3(0.90, 0.96, 1.0);
	ALPHA = strength * smoothstep(0.0, 0.7, across) * along;
	ROUGHNESS = 1.0;
}
