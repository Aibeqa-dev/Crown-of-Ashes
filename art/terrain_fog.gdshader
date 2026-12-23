shader_type spatial;
render_mode cull_disabled;

#include "res://art/nature/landscape.gdshaderinc"

uniform float surface_roughness = 0.94;
uniform bool ground_cover = false;

varying vec2 world_tile;
varying float slope;
varying vec3 ground_position;
varying vec3 ground_normal;

void vertex() {
	vec3 world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_tile = world_position.xz;
	ground_position = world_position;
	ground_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	slope = 1.0 - ground_normal.y;
	if (ground_cover && UV.x > 0.5 && wind > 0.0) {
		VERTEX.x += wind * 0.016 * sin(TIME * 2.5 + world_tile.x + 1.8 * world_tile.y);
	}
}

void fragment() {
	vec2 fog = fog_at(world_tile);
	float explored = fog.r;
	float visible = fog.g;
	float light_level = max(explored * 0.48, visible);
	vec3 tone;
	float roughness = surface_roughness;
	float highlights = 0.18;
	if (ground_cover) {
		tone = mix(COLOR.rgb * (1.0 - 0.22 * rain), vec3(0.59, 0.64, 0.69), snow * 0.89);
		highlights = 0.04;
	} else {
		vec2 p = world_tile;
		vec4 broad = texture(fields, p * 0.044);
		vec4 medium = texture(fields, MEDIUM_TURN * p * 0.143);
		vec4 fine = detail ? texture(fields, p * 0.491) : medium;
		float forest = COLOR.r;
		float upland = COLOR.g;
		float cliff = COLOR.b;
		float wetness = UV2.x;
		float verge = smoothstep(0.015, 0.355, wetness + (medium.g - 0.5) * 0.24 + (fine.r - 0.5) * 0.10);
		float straw = straw_at(broad, medium, fine.r, forest, upland);
		float soil = soil_at(broad, medium, fine.r, upland);
		vec3 turf = turf_color(straw, forest);
		tone = mix(turf, vec3(0.305, 0.259, 0.188), soil * 0.85);
		float mottling = 0.48 * (broad.r - 0.5) + 0.35 * (medium.r - 0.5) + 0.17 * (fine.r - 0.5);
		tone += mottling * 0.117 + 0.04 * (COLOR.a - 0.5);
		float track = 0.0;
		float rut = 0.0;
		if (max(UV.x, UV.y) > 0.001) {
			// Continuous world coordinates carry both wheel tracks across chunk edges.
			vec2 center = mod(p + vec2(11.0), vec2(22.0)) - vec2(11.0);
			center += (broad.r - 0.5) * 0.61 + (medium.r - 0.5) * 0.094;
			vec2 across = abs(center.yx);
			vec2 weights = smoothstep(vec2(0.03), vec2(0.68), UV);
			vec2 wear = weights * (1.0 - smoothstep(vec2(0.32), vec2(0.72),
				across + (fine.b - 0.5) * 0.088 + (fine.r - 0.5) * 0.12));
			track = max(wear.x, wear.y);
			vec2 grooves = weights * (1.0 - smoothstep(vec2(0.014), vec2(0.089), abs(across - vec2(0.262))));
			rut = max(grooves.x, grooves.y);
			vec3 dust = mix(vec3(0.246, 0.202, 0.152), vec3(0.38, 0.317, 0.242), medium.r);
			tone = mix(tone, dust * (1.0 - rut * (0.22 + 0.14 * rain) * (0.54 + 0.88 * fine.r)),
				track * (0.88 + 0.10 * fine.g));
		}
		float rock = smoothstep(0.13, 0.62, cliff + 0.85 * slope + (medium.g - 0.5) * 0.18);
		vec2 relief_bump = vec2(0.0);
		if (rock > 0.0) {
			// Steep faces take their texture from the side so it does not smear downhill.
			vec3 facing = pow(abs(ground_normal), vec3(3.0));
			facing /= facing.x + facing.y + facing.z;
			vec4 stone = texture(fields, p * 0.21) * facing.y
				+ texture(fields, ground_position.zy * 0.21) * facing.x
				+ texture(fields, ground_position.xy * 0.21) * facing.z;
			vec4 crack = texture(fields, (p + ground_position.yy * 0.7) * 0.083);
			vec3 granite = mix(vec3(0.150, 0.147, 0.142), vec3(0.375, 0.360, 0.325),
				smoothstep(0.22, 0.78, 0.55 * stone.r + 0.45 * broad.r));
			// Bedding layers tilt gently and are broken up by the noise.
			float layer = ground_position.y * 3.4 + 0.35 * p.x + (crack.r - 0.5) * 3.2;
			float seam = abs(fract(layer) - 0.5) * 2.0;
			granite *= 0.80 + 0.26 * smoothstep(0.05, 0.42, seam);
			float fissure = 1.0 - smoothstep(0.0, 0.055, abs(crack.g - 0.5));
			granite *= 1.0 - 0.42 * fissure;
			granite *= 0.80 + 0.40 * smoothstep(0.2, 0.8, stone.g);
			// Moss and turf settle on the flatter ledges.
			float ledge = smoothstep(0.17, 0.05, slope) * smoothstep(0.44, 0.60, 0.6 * medium.r + 0.4 * stone.r);
			granite = mix(granite, turf * 0.92, 0.72 * ledge);
			relief_bump = (vec2(stone.g, stone.b) - 0.5) * 0.9 + vec2(crack.g - 0.5, seam - 0.5) * 0.22;
			tone = mix(tone, granite, rock);
		}
		vec3 bank = mix(vec3(0.37, 0.31, 0.223), vec3(0.176, 0.157, 0.114),
			smoothstep(0.24, 0.51, wetness));
		float gravel = smoothstep(0.14, 0.72, fine.a) * medium.g;
		tone = mix(tone, bank + gravel * 0.054, verge);
		float grit = (fine.g - 0.5) * 0.19 + (medium.b - 0.5) * 0.12 + (fine.b - 0.5) * 0.106;
		tone *= 1.0 + grit * 1.24 - UV2.y * UV2.y * 0.56;
		tone += (fine.a - 0.44) * 0.056 * (track + verge + rock);
		float puddle = smoothstep(0.51, 0.83, medium.r * 0.7 + 0.3 * broad.b + rut * 0.27) * rain;
		tone = mix(tone * (1.0 - 0.22 * rain), vec3(0.185, 0.202, 0.19), puddle * 0.57);
		roughness -= 0.19 * rain + 0.29 * puddle + 0.10 * verge;
		float frost = snow * smoothstep(0.07, 0.55, broad.r * 0.25 + medium.r * 0.4 + fine.g * 0.32
			+ snow * 0.13 - slope * 0.59 - 0.3 * rut - 0.36 * verge);
		tone = mix(tone, vec3(0.68, 0.733, 0.774) * (0.88 + 0.16 * fine.g), frost);
		if (detail) {
			NORMAL = normalize(NORMAL + vec3(fine.g - 0.5, medium.b - 0.5, 0.0)
				* (0.126 + verge * 0.10) + vec3(relief_bump.x, 0.0, relief_bump.y) * rock * 0.55);
		}
	}
#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
	tone = pigment(tone);
	if (ground_cover) {
		// Tiny blades take the light of the ground, or their far sides turn black.
		NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	}
#endif
	ALBEDO = max(tone, vec3(0.0)) * light_level * cloud_light(world_tile, TIME);
	EMISSION = vec3(0.018, 0.023, 0.034) * (1.0 - explored);
	SPECULAR = highlights * light_level;
	ROUGHNESS = clamp(roughness, 0.0, 1.0);
}
