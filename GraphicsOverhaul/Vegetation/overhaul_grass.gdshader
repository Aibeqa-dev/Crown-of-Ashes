shader_type spatial;
#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
render_mode cull_disabled;
#else
render_mode cull_disabled, shadows_disabled;
#endif

// A closed carpet with taller and shorter parts, seed heads, dark roots and gusts that can be seen from afar.
// One tuft per instance. COLOR: forest, upland, random, cart tracks (see _grass_buffer in world_terrain_3d.gd). UV: height on the blade, tone of the blade.
#include "res://art/nature/landscape.gdshaderinc"

varying vec3 blade;
varying float unexplored;
varying float shine;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	// A visible 8x8 patch can extend past the camera. All vertices of one tuft
	// share a root. Allow 1.4 m for the largest blade and 1.2 m for storm sway.
	vec2 root_clip = (PROJECTION_MATRIX * vec4(MODELVIEW_MATRIX[3].xyz, 1.0)).xy;
	vec2 margin = 3.0 * abs(vec2(PROJECTION_MATRIX[0][0], PROJECTION_MATRIX[1][1]));
	if (PROJECTION_MATRIX[3][3] == 1.0 && any(greaterThan(abs(root_clip), vec2(1.0) + margin))) {
		VERTEX = vec3(0.0);
		blade = vec3(0.0);
		shine = 0.0;
		unexplored = 0.0;
	} else {
		vec2 p = root.xz;
		float tip = UV.x;
		vec4 broad = textureLod(fields, p * 0.044, 0.0);
		vec4 medium = textureLod(fields, MEDIUM_TURN * p * 0.143, 0.0);
		float straw = clamp(straw_at(broad, medium, 0.5, COLOR.r, COLOR.g) + 0.34 * smoothstep(0.35, 2.1, root.y) - 0.06, 0.0, 1.0);
		float soil = soil_at(broad, medium, 0.5, COLOR.g);
		// Lush islands stand knee-high, the rest of the meadow is grazed. Woods keep the grass low.
		float lush = smoothstep(0.38, 0.68, medium.b * 0.62 + broad.b * 0.38) * (1.0 - 0.6 * COLOR.r);

		// The tuft starts in the ground color, so it reads as the same meadow.
		float dry = clamp(straw + (COLOR.b - 0.5) * 0.30 + (UV.y - 0.5) * 0.34 - 0.10 * lush, 0.0, 1.0);
		vec3 turf = turf_color(dry, COLOR.r);
		turf = mix(turf, turf * vec3(0.80, 0.98, 0.80), lush * (1.0 - autumn));
		blade = turf * mix(0.46, 1.50 + 0.55 * COLOR.b, tip);
		// Ripe heads catch the sun over the tall islands.
		float ripe = lush * step(0.72, UV.y) * smoothstep(0.55, 1.0, tip);
		blade = mix(blade, vec3(0.31, 0.265, 0.165), 0.55 * ripe);
		blade *= 1.0 - 0.20 * rain;
		blade = mix(blade, vec3(0.62, 0.67, 0.72), snow * (0.45 + 0.50 * tip));

		VERTEX.y *= mix(1.0, 2.0, lush);
		VERTEX.xz *= mix(1.0, 1.25, lush);
		VERTEX *= (1.0 - 0.30 * soil) * (1.0 - 0.45 * snow);
		// Feet and wheels leave no grass on a path and only short tufts at its edge.
		vec2 road = track_weights(vec2(floor(COLOR.a) / 15.0, fract(COLOR.a) / 0.9));
		vec2 rolled = road * (1.0 - smoothstep(vec2(0.42), vec2(1.15), off_track(p, broad, medium)));
		float worn = max(trodden_at(p), max(rolled.x, rolled.y));
		VERTEX *= 1.0 - smoothstep(0.10, 0.62, worn + (COLOR.b - 0.5) * 0.3 * step(0.01, worn));
		shine = 0.0;
		if (wind > 0.0) {
			// Gusts travel across the meadow with the wind.
			float gust = textureLod(fields, p * 0.027 - wind_flow.zw, 2.0).r;
			float power = wind_power();
			float push = (gust - 0.32) * (0.16 + 0.48 * power) + 0.17 * power * power + (0.013 + 0.026 * power) * sin(wind_rustle + p.x * 2.3 + p.y * 1.7 + UV.y * 4.0);
			vec3 sway = vec3(wind_way().x, -0.25 - 0.35 * power, wind_way().y) * push * wind * tip * tip * mix(0.8, 1.5, lush);
			// Tufts only turn and scale evenly, so the transpose replaces a full matrix inverse.
			VERTEX += transpose(mat3(MODEL_MATRIX)) * sway / dot(MODEL_MATRIX[1].xyz, MODEL_MATRIX[1].xyz);
			// Bent blades turn their pale side up.
			shine = smoothstep(0.50, 0.66, gust) * tip * (1.0 - snow);
			blade *= 1.0 + 0.34 * shine;
		}
		vec2 fog = fog_at(p);
		blade *= max(fog.r * 0.48, fog.g) * cloud_light(p, TIME);
		float mist = mist_at(p, fog.r);
		blade = mix(blade, mix(EDGE_MIST, EDGE_MIST_SNOW, snow), mist);
		unexplored = (1.0 - fog.r) * (1.0 - mist);
	}
}

void fragment() {
	// Blades take the light of the ground they stand on.
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	ALBEDO = pigment(blade);
#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
	BACKLIGHT = ALBEDO * vec3(0.38, 0.42, 0.26);
#endif
	EMISSION = UNKNOWN_LAND * unexplored;
	SPECULAR = 0.10 + 0.12 * shine;
	ROUGHNESS = mix(0.88, 0.62, rain);
}
