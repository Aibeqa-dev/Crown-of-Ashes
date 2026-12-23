shader_type spatial;
render_mode cull_disabled, depth_draw_never;

#include "res://art/nature/landscape.gdshaderinc"

uniform sampler2D waves : filter_linear_mipmap, repeat_enable;

#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
uniform sampler2D screen_picture : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform sampler2D screen_depth : hint_depth_texture, repeat_disable, filter_nearest;
const int REFLECTION_STEPS = 36;
const float REFLECTION_REACH = 9.0;

vec3 seen_at(vec2 uv, mat4 inv_projection) {
	vec4 point = inv_projection * vec4(uv * 2.0 - 1.0, textureLod(screen_depth, uv, 0.0).r, 1.0);
	return point.xyz / point.w;
}

// Follows the mirrored ray across the picture. rgb: what it meets, a: how sure the hit is.
vec4 mirror(vec3 from, vec3 heading, float jitter, mat4 projection, mat4 inv_projection) {
	float reach = 0.0;
	for (int i = 0; i < REFLECTION_STEPS; i++) {
		// Short steps near the surface, long ones far away.
		float share = (float(i) + 0.7 + 0.3 * jitter) / float(REFLECTION_STEPS);
		float previous = reach;
		reach = REFLECTION_REACH * mix(share, share * share, 0.75);
		vec3 at = from + heading * reach;
		vec4 clip = projection * vec4(at, 1.0);
		vec2 uv = clip.xy / clip.w * 0.5 + 0.5;
		if (any(lessThan(uv, vec2(0.0))) || any(greaterThan(uv, vec2(1.0)))) {
			return vec4(0.0);
		}
		float gap = seen_at(uv, inv_projection).z - at.z;
		if (gap > 0.0 && gap < 1.2) {
			float near = previous;
			float far = reach;
			for (int j = 0; j < 5; j++) {
				float middle = 0.5 * (near + far);
				at = from + heading * middle;
				clip = projection * vec4(at, 1.0);
				uv = clip.xy / clip.w * 0.5 + 0.5;
				if (seen_at(uv, inv_projection).z > at.z) {
					far = middle;
				} else {
					near = middle;
				}
			}
			vec2 border = smoothstep(vec2(0.0), vec2(0.06), uv) * smoothstep(vec2(0.0), vec2(0.06), 1.0 - uv);
			return vec4(textureLod(screen_picture, uv, 0.6).rgb,
				border.x * border.y * (1.0 - smoothstep(0.65, 1.0, reach / REFLECTION_REACH)));
		}
	}
	return vec4(0.0);
}
#endif

// Rings left by swimmers. x, y: place, z: age in seconds, w: strength.
uniform vec4 wake[24];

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

	vec2 ring_tilt = vec2(0.0);
	float ring_crest = 0.0;
	float churn = 0.0;
	if (detail) {
		for (int i = 0; i < 24; i++) {
			vec4 ring = wake[i];
			vec2 away = p - ring.xy;
			float reach = length(away);
			if (ring.w <= 0.0 || reach > 0.35 + ring.z * 0.62) {
				continue;
			}
			// A short train of waves runs outward, spreads and dies away.
			float front = reach - 0.52 * ring.z;
			float fade = ring.w * exp(-1.5 * ring.z) * (1.0 - smoothstep(1.7, 2.4, ring.z));
			float train = fade * exp(-front * front / (0.010 + 0.016 * ring.z)) * smoothstep(0.0, 0.10, ring.z);
			float slope = train * cos(front * 34.0);
			ring_tilt += away / max(reach, 0.02) * slope;
			ring_crest += train * sin(front * 34.0);
			// Broken water lingers where the body passed.
			churn += ring.w * exp(-2.6 * ring.z) * exp(-reach * reach / (0.012 + 0.05 * ring.z));
		}
		ring_tilt *= open_water;
		ring_crest *= open_water;
		tilt += ring_tilt * 0.8;
		churn = clamp(churn, 0.0, 1.0) * smoothstep(0.42, 0.62, 0.5 * ripple.a + 0.5 * texture(waves, p * 0.61).b + 0.12 * churn);
	}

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
	tone = mix(tone, vec3(0.50, 0.55, 0.53), 0.55 * churn);
	tone += rings * 0.10 + 0.05 * ring_crest;

	ALBEDO = tone * light_level * cloud_light(p, TIME);
	EMISSION = vec3(0.018, 0.023, 0.034) * (1.0 - fog.r);
	NORMAL = view_normal;
	SPECULAR = 0.35 * light_level;
	ROUGHNESS = 0.24 + 0.16 * rain;
	// The bed shows through near the bank. Unexplored water stays opaque.
	float cover = mix(0.26, 0.95, smoothstep(0.0, 0.17, depth));
	cover = max(cover, foam * 0.75) * smoothstep(0.0, 0.012, depth);
	ALPHA = mix(1.0, cover, fog.r);

#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
	// Real refraction and reflection replace the painted ones.
	vec2 bent = SCREEN_UV + tilt * vec2(0.010, -0.014) * open_water;
	vec3 bed = seen_at(bent, INV_PROJECTION_MATRIX);
	if (bed.z > VERTEX.z) {
		bent = SCREEN_UV;
		bed = seen_at(bent, INV_PROJECTION_MATRIX);
	}
	float thickness = max(0.0, VERTEX.z - bed.z);
	vec3 through = exp(-thickness * vec3(3.4, 1.75, 1.95));
	vec3 bottom = textureLod(screen_picture, bent, 0.0).rgb;

	vec3 calm_normal = normalize(vec3(-tilt.x * 0.075, 1.0, -tilt.y * 0.075));
	vec3 heading = normalize((VIEW_MATRIX * vec4(reflect(-water_view, calm_normal), 0.0)).xyz);
	float jitter = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	vec4 image = mirror(VERTEX, heading, jitter, PROJECTION_MATRIX, INV_PROJECTION_MATRIX);
	float mirroring = clamp(0.26 + 2.0 * reflection, 0.0, 0.8) * smoothstep(0.0, 0.05, depth);

	// The sky takes the light of the scene, so ambient light paints it instead of a fixed color.
	vec3 murk = pigment(body) * 0.9 * (1.0 - through);
	vec3 paint = mix(murk, pigment(sky) * 0.36, mirroring) * (1.0 - image.a * mirroring);
	paint = mix(paint, vec3(0.50, 0.55, 0.53), 0.5 * foam) + rings * 0.12 + 0.07 * ring_crest
		+ vec3(0.42, 0.46, 0.44) * glint * 0.22 * open_water * (1.0 - max(rain, snow));
	paint = mix(paint, vec3(0.50, 0.55, 0.53), 0.6 * churn);
	ALBEDO = max(paint, vec3(0.0)) * light_level * cloud_light(p, TIME);
	EMISSION = bottom * through * (1.0 - mirroring) * (1.0 - 0.5 * foam)
		+ image.rgb * image.a * mirroring * (1.0 - 0.5 * foam);
	EMISSION = mix(vec3(0.018, 0.023, 0.034), EMISSION, fog.r);
	SPECULAR = 0.5 * light_level;
	ROUGHNESS = 0.13 + 0.16 * rain;
	ALPHA = mix(1.0, smoothstep(0.0, 0.010, depth), fog.r);
#endif
}
