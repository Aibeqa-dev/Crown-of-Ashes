shader_type sky;

// The game camera never sees the sky. This one only feeds ambient light and reflections,
// so it has no sun disc: the directional light already makes that highlight.
uniform vec3 zenith = vec3(0.16, 0.30, 0.58);
uniform vec3 horizon = vec3(0.52, 0.62, 0.72);
uniform vec3 ground = vec3(0.12, 0.10, 0.06);
uniform vec3 aureole = vec3(1.0, 0.82, 0.58);
uniform vec3 sun_heading = vec3(0.0, 1.0, 0.0);

void sky() {
	float up = EYEDIR.y;
	vec3 tone = mix(horizon, zenith, pow(clamp(up, 0.0, 1.0), 0.55));
	tone += aureole * pow(max(dot(EYEDIR, sun_heading), 0.0), 6.0);
	COLOR = mix(ground, tone, smoothstep(-0.12, 0.10, up));
}
