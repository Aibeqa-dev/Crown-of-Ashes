shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

// One shaft of light per instance. It leans toward the sun and turns its flat side to the camera.
// COLOR.r: a random number of the shaft. VERTEX: x across from -0.5 to 0.5, y along from 0 to 1.
uniform vec3 heading = vec3(0.0, 1.0, 0.0);
uniform vec3 tone : source_color = vec3(1.0, 0.72, 0.42);
uniform float strength = 0.0;
/// 0 keeps the shafts still for players who asked for less motion.
uniform float pace = 1.0;

varying float shimmer;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	vec3 side = normalize(cross(heading, INV_VIEW_MATRIX[2].xyz));
	float width = 0.45 + 0.75 * fract(COLOR.r * 7.13);
	float reach = 2.6 + 1.4 * fract(COLOR.r * 3.71);
	VERTEX = root + side * VERTEX.x * width * (1.0 - 0.35 * VERTEX.y) + heading * (VERTEX.y * reach);
	VERTEX = (inverse(MODEL_MATRIX) * vec4(VERTEX, 1.0)).xyz;
	shimmer = 0.65 + 0.35 * sin(pace * TIME * (0.25 + 0.3 * COLOR.r) + COLOR.r * 43.0);
}

void fragment() {
	float across = 1.0 - smoothstep(0.0, 0.5, abs(UV.x - 0.5));
	float along = smoothstep(0.0, 0.40, UV.y) * (1.0 - smoothstep(0.40, 1.0, UV.y));
	ALBEDO = tone;
	ALPHA = strength * shimmer * across * across * along;
}
