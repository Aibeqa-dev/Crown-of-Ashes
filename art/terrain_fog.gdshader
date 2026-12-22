shader_type spatial;
render_mode cull_disabled;

uniform sampler2D visibility_mask : filter_linear, repeat_disable;
uniform sampler2D fields : filter_linear_mipmap, repeat_enable;
uniform bool fog_enabled = false;
uniform vec2 fog_origin;
uniform vec2 fog_size = vec2(1.0);
uniform float surface_roughness = 0.94;
uniform bool is_water = false;
uniform bool ground_cover = false;
uniform float rain = 0.0;
uniform float snow = 0.0;
uniform float wind = 1.0;
uniform bool detail = true;

varying vec2 world_tile;
varying float slope;

void vertex() {
	vec3 world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_tile = world_position.xz;
	slope = 1.0 - normalize(MODEL_NORMAL_MATRIX * NORMAL).y;
	if (ground_cover && UV.x > 0.5 && wind > 0.0) {
		VERTEX.x += wind * 0.016 * sin(TIME * 2.5 + world_tile.x + 1.8 * world_tile.y);
	}
}

void fragment() {
	float explored = 1.0;
	float visible = 1.0;
	if (fog_enabled) {
		vec2 mask_uv = (world_tile + vec2(0.5) - fog_origin) / fog_size;
		vec2 inside = step(vec2(0.0), mask_uv) * (vec2(1.0) - step(vec2(1.0), mask_uv));
		vec2 fog = texture(visibility_mask, mask_uv).rg * inside.x * inside.y;
		explored = fog.r;
		visible = fog.g;
	}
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
		vec4 medium = texture(fields, mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * p * 0.143);
		vec4 fine = detail ? texture(fields, p * 0.491) : medium;
		if (is_water) {
			// Depth is interpolated from the same surface that defines the shore.
			float depth = max(0.0, UV2.y);
			float shallows = 1.0 - smoothstep(0.004, 0.145, depth);
			vec2 drift = vec2(0.011, -0.009) * (TIME * wind);
			vec2 wave_position = (p + vec2(broad.r, medium.r) * 0.29) * vec2(0.065, 0.177);
			vec2 counter_position = mat2(vec2(0.71, 0.71), vec2(-0.71, 0.71)) * p * vec2(0.107, 0.193);
			vec4 waves = texture(fields, wave_position + drift);
			vec4 counter = detail ? texture(fields, counter_position - drift * 0.79) : broad;
			float chop = waves.g + counter.g - 1.0;
			float crest = smoothstep(0.18, 0.47, chop + (waves.b - 0.5) * 0.33);
			float flecks = smoothstep(0.67, 0.86, waves.b) * smoothstep(0.44, 0.71, counter.g);
			tone = mix(vec3(0.079, 0.143, 0.166), vec3(0.14, 0.223, 0.233), broad.r);
			tone = mix(tone, vec3(0.231, 0.292, 0.242) + 0.095 * (fine.g - 0.5), shallows);
			tone += vec3(0.52, 0.67, 0.72) * (0.048 * chop + 0.042 * crest + 0.048 * flecks);
			float shade = 0.7 * broad.g + 0.3 * waves.r;
			tone += vec3(0.047, 0.066, 0.074) * (smoothstep(0.42, 0.79, shade) - 0.51);
			tone += vec3(0.028, 0.032, 0.031) * (counter.b - 0.42);
			float fringe = 1.0 - smoothstep(0.002, 0.023, depth);
			tone += vec3(0.076, 0.072, 0.04) * fringe * (0.44 + medium.g);
			if (detail && wind > 0.0 && rain > 0.01) {
				vec2 drop = p * 3.0;
				float age = fract(TIME * wind * 1.6 + texture(fields, floor(drop) * 0.129).r * 14.0);
				float ring = abs(length(fract(drop) - 0.5) - 0.41 * age);
				tone += 0.078 * rain * (1.0 - smoothstep(0.0, 0.055, ring)) * (1.0 - age);
			}
			NORMAL = normalize(NORMAL + vec3(waves.g - 0.5, counter.g - 0.5, chop) * 0.16);
			roughness += 0.04 + 0.07 * medium.r;
			highlights = 0.15;
		} else {
			float forest = COLOR.r;
			float upland = COLOR.g;
			float cliff = COLOR.b;
			float wetness = UV2.x;
			float verge = smoothstep(0.015, 0.355, wetness + (medium.g - 0.5) * 0.12);
			float straw = smoothstep(0.245, 0.825,
				0.48 * broad.r + 0.30 * medium.r + 0.22 * fine.r + 0.24 * upland - 0.23 * forest);
			float soil = smoothstep(0.525, 0.738, medium.r * 0.52 + broad.g * 0.32 + fine.r * 0.16 + upland * 0.17);
			vec3 turf = mix(vec3(0.214, 0.253, 0.161), vec3(0.329, 0.307, 0.193), straw);
			turf = mix(turf, vec3(0.147, 0.192, 0.134), clamp(forest * 1.36, 0.0, 1.0));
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
			vec3 granite = mix(vec3(0.205, 0.198, 0.185), vec3(0.42, 0.403, 0.353), 0.4 * medium.g + 0.6 * broad.r);
			granite *= 0.75 + 0.39 * smoothstep(0.08, 0.87, medium.g * 0.7 + fine.a * 0.3);
			tone = mix(tone, granite, rock);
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
					* (0.126 + rock * 0.25 + verge * 0.10));
			}
		}
	}
	ALBEDO = max(tone, vec3(0.0)) * light_level;
	EMISSION = vec3(0.018, 0.023, 0.034) * (1.0 - explored);
	SPECULAR = highlights * light_level;
	ROUGHNESS = clamp(roughness, 0.0, 1.0);
}
