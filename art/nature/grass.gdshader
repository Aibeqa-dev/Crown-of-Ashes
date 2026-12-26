shader_type spatial;
#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
render_mode cull_disabled;
#else
render_mode cull_disabled, shadows_disabled;
#endif

// One tuft per instance. COLOR: forest, upland, random, brightness from root to tip.
#include "res://art/nature/landscape.gdshaderinc"

varying vec3 blade;
varying float unexplored;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	vec2 p = root.xz;
	float tip = UV.x;
	vec4 broad = textureLod(fields, p * 0.044, 0.0);
	vec4 medium = textureLod(fields, MEDIUM_TURN * p * 0.143, 0.0);
	float straw = straw_at(broad, medium, 0.5, COLOR.r, COLOR.g);
	float soil = soil_at(broad, medium, 0.5, COLOR.g);
	// The tuft starts in the ground color, so it reads as the same meadow.
	vec3 turf = turf_color(clamp(straw + (COLOR.b - 0.5) * 0.42, 0.0, 1.0), COLOR.r);
	blade = turf * mix(0.62, 1.55 + 0.75 * COLOR.b, tip);
	blade *= 1.0 - 0.20 * rain;
	blade = mix(blade, vec3(0.62, 0.67, 0.72), snow * (0.45 + 0.50 * tip));

	VERTEX *= (1.0 - 0.55 * soil) * (1.0 - 0.45 * snow);
	// Feet leave no grass on a path and only short tufts at its edge.
	VERTEX *= 1.0 - smoothstep(0.12, 0.62, trodden_at(p) + (COLOR.b - 0.5) * 0.3);
	if (wind > 0.0) {
		// Gusts travel across the meadow with the wind.
		vec4 gust = textureLod(fields, p * 0.027 - wind_flow.zw, 2.0);
		float power = wind_power();
		float push = (gust.r - 0.32) * (0.10 + 0.34 * power) + 0.14 * power * power + (0.010 + 0.022 * power) * sin(TIME * (3.1 + 4.0 * power) + p.x * 2.3 + p.y * 1.7);
		vec3 sway = vec3(wind_way().x, -0.4 * power, wind_way().y) * push * wind * tip * tip;
		// Tufts only turn and scale evenly, so the transpose replaces a full matrix inverse.
		VERTEX += transpose(mat3(MODEL_MATRIX)) * sway / dot(MODEL_MATRIX[1].xyz, MODEL_MATRIX[1].xyz);
		blade *= 1.0 + 0.55 * (gust.r - 0.5) * tip;
	}
	vec2 fog = fog_at(p);
	blade *= max(fog.r * 0.48, fog.g) * cloud_light(p, TIME);
	unexplored = 1.0 - fog.r;
}

void fragment() {
	// Blades take the light of the ground they stand on.
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	ALBEDO = pigment(blade);
#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
	BACKLIGHT = ALBEDO * 0.35;
#endif
	EMISSION = vec3(0.018, 0.023, 0.034) * unexplored;
	SPECULAR = 0.06;
	ROUGHNESS = 0.92;
}
