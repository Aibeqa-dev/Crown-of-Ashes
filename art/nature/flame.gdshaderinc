// Living flame on a card that turns to the camera around the vertical axis. UV.y is 0 at the tip.
#include "res://art/nature/landscape.gdshaderinc"

uniform float pace = 1.0;
// Where many flames stand close together, each one is fainter.
uniform float strength = 1.0;
// How far the card comes to the camera, in widths of the flame. The picture stays in place, but the logs no longer hide the fire.
uniform float forward = 0.0;

varying float seen;
varying float phase;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	phase = fract(root.x * 0.379 + root.z * 0.713);
	vec3 side = normalize(vec3(INV_VIEW_MATRIX[0].x, 0.0, INV_VIEW_MATRIX[0].z));
	float wide = length(MODEL_MATRIX[0].xyz);
	float high = length(MODEL_MATRIX[1].xyz);
	float up = 1.0 - UV.y;
	float sway = 0.16 * sin(TIME * pace * 3.3 + phase * 30.0) * up * up + 0.10 * up * up;
	// Leaning to the camera keeps the flame tall when it is seen from above.
	vec3 toward = normalize(vec3(INV_VIEW_MATRIX[2].x, 0.0, INV_VIEW_MATRIX[2].z));
	float power = wind_power() * pace;
	float flap = 1.0 + 0.22 * sin(TIME * 9.0 + phase * 30.0) + 0.12 * sin(TIME * 17.0 + phase * 11.0);
	VERTEX = root + side * (VERTEX.x + sway) * wide + vec3(0.0, VERTEX.y * high * (1.0 - 0.38 * power * power), 0.0) - toward * up * high * 0.30;
	// The wind lays the flame down, the tip most of all.
	VERTEX += vec3(wind_way().x, 0.0, wind_way().y) * power * flap * up * (0.35 + 0.65 * up) * high * 0.95;
	VERTEX += INV_VIEW_MATRIX[2].xyz * forward * wide;
	MODELVIEW_MATRIX = VIEW_MATRIX;
	seen = fog_at(root.xz).g;
}

void fragment() {
	float up = 1.0 - UV.y;
	float time = TIME * pace;
	vec2 at = vec2(UV.x * 0.20 + phase * 5.0, UV.y * 0.15);
	float slow = texture(fields, at + vec2(0.0, time * 0.17)).r;
	float quick = texture(fields, at * 2.1 + vec2(0.31, time * 0.36)).g;
	float x = (UV.x - 0.5) * 2.0 + (slow - 0.5) * 1.5 * up;
	float width = 0.95 * pow(max(1.0 - up, 0.0), 0.72) * smoothstep(-0.12, 0.16, up);
	float body = 1.0 - abs(x) / max(width, 0.001);
	float heat = body + (quick - 0.5) * 1.5 * (0.25 + up) - up * 0.32;
	float shape = smoothstep(0.02, 0.30, heat) * step(0.001, body);
	// Nothing may reach the border of the card, or its edge shows.
	shape *= smoothstep(0.0, 0.14, 0.5 - abs(UV.x - 0.5)) * smoothstep(0.0, 0.18, UV.y);
	vec3 tone = mix(vec3(0.75, 0.10, 0.010), vec3(1.0, 0.40, 0.055), smoothstep(0.08, 0.45, heat));
	tone = mix(tone, vec3(1.0, 0.80, 0.34), smoothstep(0.42, 0.95, heat) * (1.0 - 0.6 * up));
	ALBEDO = tone * shape * 2.1 * strength * seen;
#ifdef CLEAR
	// Added light leaves an opaque card on a picture without a background, so here the fire is as clear as it is dark.
	ALPHA = clamp(max(ALBEDO.r, max(ALBEDO.g, ALBEDO.b)), 0.0, 1.0);
	ALBEDO /= max(ALPHA, 0.001);
#endif
}
