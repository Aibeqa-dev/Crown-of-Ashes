shader_type spatial;
render_mode cull_disabled, depth_draw_never;

#include "res://art/nature/landscape.gdshaderinc"

uniform sampler2D waves : filter_linear_mipmap, repeat_enable;

varying vec2 world_tile;

void vertex() {
	world_tile = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec2 fog = fog_at(world_tile);
	float light_level = max(fog.r * 0.48, fog.g);
	vec2 p = world_tile;
	float time = TIME * wind;
	// Depth is interpolated from the same surface that defines the shore.
	float depth = max(0.0, UV2.y);
	float open_water = smoothstep(0.02, 0.20, depth);
	vec4 broad = texture(fields, p * 0.021);

	// Three wave trains with unrelated sizes and headings hide the texture repeat.
	vec4 swell = texture(waves, p * 0.047 + vec2(0.0065, 0.0040) * time);
	vec4 ripple = texture(waves, mat2(vec2(0.80, -0.60), vec2(0.60, 0.80)) * p * 0.113 + vec2(-0.011, 0.012) * time);
	vec2 tilt = (swell.rg - 0.5) * 1.0 + (ripple.rg - 0.5) * 0.9;
	if (detail) {
		vec4 fine = texture(waves, mat2(vec2(0.31, 0.95), vec2(-0.95, 0.31)) * p * 0.271 + vec2(0.024, -0.015) * time);
		tilt += (fine.rg - 0.5) * 0.6;
	}
	tilt *= (0.36 + 0.64 * open_water) * mix(0.75, 1.0, broad.g) * (1.0 + 0.12 * rain);

	float rings = 0.0;
	if (detail && wind > 0.0 && rain > 0.01) {
		vec2 drop = p * 3.0;
		vec2 cell = floor(drop);
		float seed = texture(fields, cell * 0.129).r * 14.0;
		float age = fract(time * 1.6 + seed);
		vec2 offset = fract(drop) - 0.5;
		float ring = abs(length(offset) - 0.41 * age);
		rings = rain * (1.0 - smoothstep(0.0, 0.055, ring)) * (1.0 - age);
	}

	vec3 world_normal = normalize(vec3(-tilt.x * 0.30, 1.0, -tilt.y * 0.30));
	vec3 view_normal = normalize((VIEW_MATRIX * vec4(world_normal, 0.0)).xyz);
	// The camera is orthographic, so every point is seen from the same direction.
	vec3 water_view = INV_VIEW_MATRIX[2].xyz;
	float facing = clamp(dot(world_normal, water_view), 0.0, 1.0);
	float reflection = 0.04 + 0.96 * pow(1.0 - facing, 3.6);

	vec3 deep = mix(vec3(0.030, 0.072, 0.074), vec3(0.046, 0.098, 0.092), broad.r);
	vec3 body = mix(vec3(0.115, 0.190, 0.158), deep, open_water);
	// A snowy sky and banks keep the water from turning black.
	body += vec3(0.055, 0.070, 0.085) * snow;
	vec3 mirrored = reflect(-water_view, world_normal);
	vec3 sky = mix(vec3(0.48, 0.56, 0.58), vec3(0.22, 0.33, 0.40), clamp(mirrored.y, 0.0, 1.0));
	sky = mix(sky, vec3(0.32, 0.36, 0.39), 0.7 * max(rain, snow));
	vec3 tone = mix(body, sky, clamp(reflection * 1.9, 0.0, 0.8));

	// Bright facets where the ripples lean toward the light.
	float glint = smoothstep(0.50, 0.95, dot(tilt, vec2(-0.55, 0.83)));
	tone += vec3(0.42, 0.46, 0.44) * glint * 0.26 * open_water * (1.0 - 0.75 * max(rain, snow));

	// Foam gathers along the bank and washes in and out.
	float wash = 0.5 + 0.5 * sin(time * 0.9 + broad.r * 21.0 + p.x * 0.3);
	float lap = depth + (ripple.a - 0.5) * 0.045;
	float foam = (1.0 - smoothstep(0.008, 0.040 + 0.030 * wash, lap)) * smoothstep(0.34, 0.60, swell.a * 0.5 + ripple.a * 0.5);
	tone = mix(tone, vec3(0.50, 0.55, 0.53), 0.42 * foam);
	tone += rings * 0.10;

	ALBEDO = tone * light_level * cloud_light(p, TIME);
	EMISSION = vec3(0.018, 0.023, 0.034) * (1.0 - fog.r);
	NORMAL = view_normal;
	SPECULAR = 0.35 * light_level;
	ROUGHNESS = 0.24 + 0.16 * rain;
	// The bed shows through near the bank. Unexplored water stays opaque.
	float cover = mix(0.26, 0.95, smoothstep(0.0, 0.17, depth));
	cover = max(cover, foam * 0.75) * smoothstep(0.0, 0.012, depth);
	ALPHA = mix(1.0, cover, fog.r);
}
