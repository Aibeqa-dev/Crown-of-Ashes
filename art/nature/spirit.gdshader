shader_type spatial;
render_mode blend_mix, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

// A spirit of the shrine: a hood and a robe of cold mist, thin in the middle and torn below. Light sets it on fire.
uniform float burn = 0.0;
uniform float strength = 1.0;
uniform float phase = 0.0;
uniform float pace = 1.0;

varying float up;
varying vec3 spot;

float weave(vec3 p) {
	return sin(p.x * 9.0 + p.y * 5.0) * sin(p.z * 8.0 - p.y * 7.0) + 0.5 * sin(p.y * 19.0 + p.x * 13.0 + p.z * 11.0);
}

void vertex() {
	up = clamp(VERTEX.y / 1.45, 0.0, 1.0);
	spot = VERTEX;
	float loose = 1.0 - up;
	float time = TIME * pace + phase;
	VERTEX.x += sin(time * 2.6 + VERTEX.y * 4.5) * 0.10 * loose;
	VERTEX.z += cos(time * 2.1 + VERTEX.y * 3.7) * 0.10 * loose - loose * loose * 0.16;
}

void fragment() {
	float edge = pow(1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))), 1.6);
	float time = TIME * pace + phase;
	float mist = 0.5 + 0.33 * weave(spot * 1.2 - vec3(0.0, time * 0.45, 0.0));
	float torn = smoothstep(0.02, 0.42, up + (mist - 0.5) * 0.35);
	vec3 cold = mix(vec3(0.05, 0.16, 0.20), vec3(0.55, 0.92, 0.95), clamp(edge * 1.1 + mist * 0.30 - 0.18, 0.0, 1.0));
	vec3 hot = mix(vec3(0.85, 0.16, 0.02), vec3(1.0, 0.78, 0.30), clamp(edge + mist * 0.4, 0.0, 1.0));
	ALBEDO = mix(cold, hot * 1.5, burn);
	ALPHA = clamp((0.22 + 0.70 * edge + 0.18 * mist) * torn * strength, 0.0, 0.92);
}
