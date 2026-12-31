shader_type spatial;
render_mode cull_disabled, depth_draw_never;

// The edge of the water fades over the wet silt, the foam breaks up into patches and the shallows are clear.

#include "res://art/nature/landscape.gdshaderinc"

uniform sampler2D waves : filter_linear_mipmap, repeat_enable;

#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
// The mirror images of banks and houses. Without them the water still takes the color of the sky.
uniform bool reflections = true;
uniform sampler2D screen_picture : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform sampler2D screen_depth : hint_depth_texture, repeat_disable, filter_nearest;
const int REFLECTION_STEPS = 36;
const float REFLECTION_REACH = 9.0;

vec3 seen_at(vec2 uv, mat4 inv_projection) {
	vec4 point = inv_projection * vec4(uv * 2.0 - 1.0, textureLod(screen_depth, uv, 0.0).r, 1.0);
	return point.xyz / point.w;
}

// Only the z of seen_at. The other two numbers of a projection do not change it.
float seen_depth(vec2 uv, mat4 inv_projection) {
	vec2 point = mat2(inv_projection[2].zw, inv_projection[3].zw) * vec2(textureLod(screen_depth, uv, 0.0).r, 1.0);
	return point.x / point.y;
}

// Follows the mirrored ray across the picture. rgb: what it meets, a: how sure the hit is.
vec4 mirror(vec3 from, vec3 heading, float jitter, mat4 projection, mat4 inv_projection) {
	float reach = 0.0;
	// The way across the picture is a straight line, so a step costs no matrix.
	vec4 clip_from = projection * vec4(from, 1.0);
	vec4 clip_heading = projection * vec4(heading, 0.0);
	for (int i = 0; i < REFLECTION_STEPS; i++) {
		// Short steps near the surface, long ones far away.
		float share = (float(i) + 0.7 + 0.3 * jitter) / float(REFLECTION_STEPS);
		float previous = reach;
		reach = REFLECTION_REACH * mix(share, share * share, 0.75);
		vec4 clip = clip_from + clip_heading * reach;
		vec2 uv = clip.xy / clip.w * 0.5 + 0.5;
		if (any(lessThan(uv, vec2(0.0))) || any(greaterThan(uv, vec2(1.0)))) {
			return vec4(0.0);
		}
		float gap = seen_depth(uv, inv_projection) - from.z - heading.z * reach;
		if (gap > 0.0 && gap < 1.2) {
			float near = previous;
			float far = reach;
			for (int j = 0; j < 5; j++) {
				float middle = 0.5 * (near + far);
				clip = clip_from + clip_heading * middle;
				uv = clip.xy / clip.w * 0.5 + 0.5;
				if (seen_depth(uv, inv_projection) > from.z + heading.z * middle) {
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
// Rings behind this number have died away.
uniform int wake_count = 0;

// Thickness of the ice and the damage of its cells. r: cracks, g: hole.
uniform float ice = 0.0;
uniform bool has_ice_damage = false;
uniform sampler2D ice_marks : filter_linear, repeat_disable, hint_default_black;
uniform vec2 ice_origin;
const float ICE_SIDE = 64.0;
const float PLATES = 1.55;

varying vec2 world_tile;

vec2 ice_damage(vec2 tile) {
	vec2 uv = (tile + 0.5 - ice_origin) / ICE_SIDE;
	return any(lessThan(uv, vec2(0.0))) || any(greaterThan(uv, vec2(1.0))) ? vec2(0.0) : textureLod(ice_marks, uv, 0.0).rg;
}

vec2 scatter(vec2 cell) {
	vec3 mixed = fract(vec3(cell.xyx) * vec3(0.1031, 0.1030, 0.0973));
	mixed += dot(mixed, mixed.yzx + 33.33);
	return fract((mixed.xx + mixed.yz) * mixed.zy);
}

// Splits the plane into plates. xy: middle of the plate, z: distance to its edge, w: a random number of the plate.
vec4 plate_at(vec2 at) {
	vec2 cell = floor(at);
	vec2 middle = vec2(0.0);
	vec2 home = cell;
	float nearest = 9.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 other = cell + vec2(float(x), float(y));
			vec2 seed = other + 0.12 + 0.76 * scatter(other);
			float away = dot(seed - at, seed - at);
			if (away < nearest) {
				nearest = away;
				middle = seed;
				home = other;
			}
		}
	}
	float edge = 9.0;
	for (int y = -2; y <= 2; y++) {
		for (int x = -2; x <= 2; x++) {
			vec2 other = home + vec2(float(x), float(y));
			vec2 seed = other + 0.12 + 0.76 * scatter(other);
			vec2 across = seed - middle;
			if (dot(across, across) > 0.0001) {
				edge = min(edge, dot(0.5 * (middle + seed) - at, normalize(across)));
			}
		}
	}
	return vec4(middle, edge, scatter(home + 17.0).x);
}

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
	if (detail && wake_count > 0) {
		for (int i = 0; i < wake_count; i++) {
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

	// Ice grows from the banks. Where it is broken, single floes drift between the edges.
	float sheet = 0.0;
	vec3 ice_tone = vec3(0.0);
	float ice_rough = 0.0;
	float pit = 0.0;
	vec2 ice_tilt = vec2(0.0);
	if (ice > 0.0) {
		vec4 grain = texture(fields, p * 0.093);
		sheet = smoothstep(0.0, 0.08, ice * 1.35 - 0.22 * open_water - 0.34 * grain.r);
		vec2 bend = (grain.rg - 0.5) * 0.35 + (texture(fields, p * 0.41).rg - 0.5) * 0.10;
		vec2 damage = vec2(0.0);
		float hole = 0.0;
		float gap = 0.0;
		float rim = 0.0;
		// Only fresh cracks and holes need the fine floe pattern.
		if (has_ice_damage) {
			vec4 plate = plate_at((p + bend) * PLATES);
			damage = ice_damage(p);
			hole = ice_damage(plate.xy / PLATES - bend).g;
			gap = plate.z / PLATES;
			if (hole > 0.34 + 0.22 * plate.w) {
				float floe = step(0.46, fract(plate.w * 7.31));
				pit = 1.0;
				float solid = floe * smoothstep(0.075, 0.090, gap - 0.10 * fract(plate.w * 3.7));
				rim = solid * (1.0 - smoothstep(0.09, 0.15, gap - 0.10 * fract(plate.w * 3.7)));
				sheet *= solid;
			} else {
				// The edge along a hole is wet and white.
				rim = smoothstep(0.02, 0.30, damage.g) * (1.0 - smoothstep(0.02, 0.10, gap));
			}
		}
		// The wind sweeps the snow into patches, so bare ice shows between them.
		float dusting = snow * smoothstep(0.42, 0.62, 0.5 * grain.r + 0.3 * broad.g + 0.2 * swell.a + 0.12 * (snow - 0.6));
		dusting = max(dusting * 0.9, (1.0 - smoothstep(0.0, 0.07, depth)) * snow);
		vec3 bare_ice = mix(vec3(0.165, 0.265, 0.305), vec3(0.330, 0.435, 0.475), smoothstep(0.30, 0.72, 0.6 * grain.g + 0.4 * broad.b));
		ice_tone = mix(bare_ice, SNOW_TONE * (0.92 + 0.12 * grain.b), dusting);
		// Old seams run through whole ice. Fresh cracks open under a crowd.
		vec4 old = plate_at((p + bend * 2.4) * 0.31 + 40.0);
		float seam = (1.0 - smoothstep(0.004, 0.022, old.z / 0.31)) * 0.55 * (1.0 - 0.8 * dusting);
		float strain = smoothstep(0.03, 0.30, damage.r) * (1.0 - step(0.999, hole));
		float crack = strain * (1.0 - smoothstep(0.006, 0.016 + 0.022 * damage.r, gap));
		float bruise = strain * (1.0 - smoothstep(0.0, 0.16, gap)) * 0.45;
		ice_tone = mix(ice_tone, vec3(0.60, 0.70, 0.74), max(seam, bruise));
		ice_tone = mix(ice_tone, vec3(0.045, 0.095, 0.115), crack * smoothstep(0.15, 0.55, damage.r));
		ice_tone = mix(ice_tone, vec3(0.70, 0.78, 0.82), rim * 0.8);
		ice_rough = mix(0.20, 0.92, max(dusting, 0.6 * max(crack, rim)));
		ice_tilt = (swell.rg - 0.5) * 0.10 + (grain.ba - 0.5) * 0.10;
	}

	vec3 world_normal = normalize(vec3(-tilt.x * 0.30, 1.0, -tilt.y * 0.30));
	vec3 view_normal = normalize((VIEW_MATRIX * vec4(world_normal, 0.0)).xyz);
	// The camera is orthographic, so every point is seen from the same direction.
	vec3 water_view = INV_VIEW_MATRIX[2].xyz;
	float facing = clamp(dot(world_normal, water_view), 0.0, 1.0);
	float reflection = 0.04 + 0.96 * pow(1.0 - facing, 3.6);

	vec3 deep = mix(vec3(0.028, 0.058, 0.064), vec3(0.042, 0.078, 0.080), broad.r);
	vec3 body = mix(vec3(0.105, 0.152, 0.136), deep, open_water);
	// A snowy sky and banks keep the water from turning black.
	body += vec3(0.055, 0.070, 0.085) * snow;
	vec3 mirrored = reflect(-water_view, world_normal);
	vec3 sky = mix(vec3(0.39, 0.45, 0.48), vec3(0.165, 0.235, 0.285), clamp(mirrored.y, 0.0, 1.0));
	sky = mix(sky, vec3(0.32, 0.36, 0.39), 0.7 * max(rain, snow));
	vec3 tone = mix(body, sky, clamp(reflection * 1.9, 0.0, 0.8));

	// Bright facets where the ripples lean toward the light.
	float glint = smoothstep(0.50, 0.95, dot(tilt, vec2(-0.55, 0.83)));
	tone += vec3(0.42, 0.46, 0.44) * glint * 0.26 * open_water * (1.0 - 0.75 * max(rain, snow));

	// Foam gathers along the bank and washes in and out.
	float wash = 0.5 + 0.5 * sin(time * 0.9 + broad.r * 21.0 + p.x * 0.3);
	float lap = depth + (ripple.a - 0.5) * 0.045;
	float foam = (1.0 - smoothstep(0.008, 0.040 + 0.030 * wash, lap)) * smoothstep(0.34, 0.60, swell.a * 0.5 + ripple.a * 0.5);
	// Foam lies where the wind drives it, not all around the bank.
	foam *= 0.55 * smoothstep(0.46, 0.60, texture(fields, p * 0.11 + 0.23).g);
	tone = mix(tone, vec3(0.50, 0.55, 0.53), 0.42 * foam);
	tone = mix(tone, vec3(0.50, 0.55, 0.53), 0.55 * churn);
	tone += rings * 0.10 + 0.05 * ring_crest;

	ALBEDO = tone * light_level * cloud_light(p, TIME);
	EMISSION = UNKNOWN_LAND * (1.0 - fog.r);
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
	vec3 through = exp(-thickness * vec3(4.6, 2.5, 2.7));
	vec3 bottom = textureLod(screen_picture, bent, 0.0).rgb;

	vec3 calm_normal = normalize(vec3(-tilt.x * 0.075, 1.0, -tilt.y * 0.075));
	vec3 heading = normalize((VIEW_MATRIX * vec4(reflect(-water_view, calm_normal), 0.0)).xyz);
	float jitter = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	float mirroring = clamp(0.26 + 2.0 * reflection, 0.0, 0.8) * smoothstep(0.0, 0.13, depth);
	// Ice, dry banks and unknown water show no mirror image.
	bool mirrors = reflections && sheet <= 0.99 && mirroring > 0.004 && fog.r > 0.0;
	vec4 image = mirrors ? mirror(VERTEX, heading, jitter, PROJECTION_MATRIX, INV_PROJECTION_MATRIX) : vec4(0.0);

	// The sky takes the light of the scene, so ambient light paints it instead of a fixed color.
	vec3 murk = pigment(body) * 0.9 * (1.0 - through);
	vec3 paint = mix(murk, pigment(sky) * mix(0.18, 0.30, broad.b), mirroring) * (1.0 - image.a * mirroring);
	paint = mix(paint, vec3(0.50, 0.55, 0.53), 0.5 * foam) + rings * 0.12 + 0.07 * ring_crest
		+ vec3(0.42, 0.46, 0.44) * glint * 0.22 * open_water * (1.0 - max(rain, snow));
	paint = mix(paint, vec3(0.50, 0.55, 0.53), 0.6 * churn);
	ALBEDO = max(paint, vec3(0.0)) * light_level * cloud_light(p, TIME);
	EMISSION = bottom * through * (1.0 - mirroring) * (1.0 - 0.5 * foam)
		+ image.rgb * image.a * mirroring * (1.0 - 0.5 * foam);
	EMISSION = mix(UNKNOWN_LAND, EMISSION, fog.r);
	SPECULAR = 0.5 * light_level;
	ROUGHNESS = 0.13 + 0.16 * rain;
	ALPHA = mix(1.0, smoothstep(0.0, 0.055, depth), fog.r);
#endif

	// Under the ice the water is black.
	ALBEDO *= 1.0 - 0.55 * pit;
	EMISSION *= 1.0 - 0.55 * pit * fog.r;
	if (sheet > 0.0) {
		ALBEDO = mix(ALBEDO, ice_tone * light_level * cloud_light(p, TIME), sheet);
		EMISSION = mix(EMISSION, UNKNOWN_LAND * (1.0 - fog.r), sheet);
		NORMAL = normalize(mix(NORMAL, normalize((VIEW_MATRIX * vec4(-ice_tilt.x, 1.0, -ice_tilt.y, 0.0)).xyz), sheet));
		ROUGHNESS = mix(ROUGHNESS, ice_rough, sheet);
		SPECULAR = mix(SPECULAR, 0.5 * light_level, sheet);
		ALPHA = mix(ALPHA, mix(1.0, smoothstep(0.0, 0.006, depth), fog.r), sheet);
	}
	// A river flows on behind the border until the mist hides it.
	float mist = mist_at(p, fog.r);
	ALBEDO = mix(ALBEDO, mix(EDGE_MIST, EDGE_MIST_SNOW, snow), mist);
	EMISSION *= 1.0 - mist;
	SPECULAR *= 1.0 - mist;
	NORMAL = normalize(mix(NORMAL, (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz, mist));
	ALPHA = mix(ALPHA, step(0.0, depth), mist);
}
