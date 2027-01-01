shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

// Two sparks on a card that looks the same way as the wolf. Seen from behind it stays dark.
uniform float strength = 0.0;

varying float facing;

void vertex() {
	vec3 ahead = normalize((MODEL_MATRIX * vec4(0.0, 0.0, 1.0, 0.0)).xyz);
	facing = smoothstep(-0.25, 0.35, dot(ahead, normalize(INV_VIEW_MATRIX[2].xyz)));
	// The card turns to the camera around the head and comes a little forward, out of the fur.
	vec3 middle = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz + INV_VIEW_MATRIX[2].xyz * 0.16;
	float size = length(MODEL_MATRIX[0].xyz);
	vec3 across = normalize((MODEL_MATRIX * vec4(1.0, 0.0, 0.0, 0.0)).xyz);
	across -= INV_VIEW_MATRIX[2].xyz * dot(across, INV_VIEW_MATRIX[2].xyz);
	vec3 up = normalize(cross(INV_VIEW_MATRIX[2].xyz, across));
	VERTEX = (VIEW_MATRIX * vec4(middle + (across * VERTEX.x + up * VERTEX.y) * size, 1.0)).xyz;
	POSITION = PROJECTION_MATRIX * vec4(VERTEX, 1.0);
}

void fragment() {
	vec2 p = (UV - 0.5) * vec2(2.5, 1.0);
	float left = length(p - vec2(-0.33, 0.0));
	float right = length(p - vec2(0.33, 0.0));
	float near = min(left, right);
	float spark = smoothstep(0.20, 0.04, near) + 0.30 * smoothstep(0.5, 0.0, near);
	ALBEDO = vec3(3.2, 2.1, 0.5) * spark;
	ALPHA = spark * facing * strength;
}
