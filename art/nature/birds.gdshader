shader_type spatial;
render_mode cull_disabled, specular_schlick_ggx;
// Birds of a flock beat their wings on the graphics card. INSTANCE_CUSTOM: turn of the beat, its pace, turn of the glide.

const float SHOULDER = 0.07;
const float WRIST = 0.36;

void vertex() {
	float beat = TIME * INSTANCE_CUSTOM.y + INSTANCE_CUSTOM.x;
	// From time to time a bird stretches its wings and glides.
	float effort = smoothstep(-0.55, 0.1, sin(TIME * 0.9 + INSTANCE_CUSTOM.z));
	float reach = max(0.0, abs(VERTEX.x) - SHOULDER);
	float inner = 0.16 + 0.62 * effort * sin(beat);
	float outer = inner + 0.45 * effort * sin(beat - 1.1);
	float arm = min(reach, WRIST - SHOULDER);
	float hand = reach - arm;
	float side = sign(VERTEX.x);
	if (reach > 0.0) {
		VERTEX.x = side * (SHOULDER + arm * cos(inner) + hand * cos(outer));
		VERTEX.y += arm * sin(inner) + hand * sin(outer);
		NORMAL = normalize(vec3(-side * sin(inner), cos(inner), 0.0));
	}
	// The body sinks while the wings go up.
	VERTEX.y -= 0.04 * effort * sin(beat);
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.55;
	SPECULAR = 0.35;
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
}
