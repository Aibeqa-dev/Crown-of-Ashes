shader_type canvas_item;
render_mode unshaded;
// Draws the ground of the map from one pixel of data per tile, so it stays sharp at any zoom.

uniform sampler2D tiles : filter_nearest, repeat_disable;
uniform sampler2D heights : filter_linear, repeat_disable;
// The part of the world that this rectangle shows, in tiles from the corner of the survey.
uniform vec2 origin;
uniform vec2 extent = vec2(1.0);

const int FOREST = 1;
const int WATER = 2;
const int RIVER = 3;
const int SWAMP = 4;
const int HILL = 5;
const int MOUNTAIN = 6;
const vec3 INK = vec3(0.17, 0.15, 0.11);

float hash(vec2 p) {
	p = fract(p * vec2(0.1031, 0.1130));
	p += dot(p, p.yx + 33.33);
	return fract((p.x + p.y) * p.x * 7.13);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0)), f.x), f.y);
}

ivec3 data(ivec2 cell) {
	return ivec3(round(texelFetch(tiles, clamp(cell, ivec2(0), textureSize(tiles, 0) - 1), 0).rgb * 255.0));
}

float is_water(ivec2 cell) {
	int kind = data(cell).r;
	return kind == WATER || kind == RIVER ? 1.0 : 0.0;
}

float water_near(vec2 at) {
	vec2 q = at - 0.5;
	ivec2 i = ivec2(floor(q));
	vec2 f = fract(q);
	return mix(mix(is_water(i), is_water(i + ivec2(1, 0)), f.x), mix(is_water(i + ivec2(0, 1)), is_water(i + ivec2(1)), f.x), f.y);
}

float height(vec2 at) {
	return texture(heights, at / vec2(textureSize(tiles, 0))).r;
}

float disc(vec2 d, float radius, float soft) {
	return 1.0 - smoothstep(radius - soft, radius + soft, length(d));
}

void fragment() {
	vec2 at = origin + UV * extent;
	float px = max(fwidth(at.x), 0.0001);
	float soft = clamp(px * 0.75, 0.01, 0.4);

	// Borders between kinds of ground wander a little instead of following the squares.
	vec2 bent = at + (vec2(noise(at * 1.7), noise(at * 1.7 + 41.0)) - 0.5) * 0.75;
	vec2 q = bent - 0.5;
	ivec2 base = ivec2(floor(q));
	vec2 f = smoothstep(0.0, 1.0, fract(q));
	float water = 0.0, forest = 0.0, swamp = 0.0, hill = 0.0, rock = 0.0, road = 0.0;
	for (int k = 0; k < 4; k++) {
		ivec2 step_to = ivec2(k & 1, k >> 1);
		float share = (step_to.x == 1 ? f.x : 1.0 - f.x) * (step_to.y == 1 ? f.y : 1.0 - f.y);
		ivec3 tile = data(base + step_to);
		water += share * float(tile.r == WATER || tile.r == RIVER);
		forest += share * float(tile.r == FOREST);
		swamp += share * float(tile.r == SWAMP);
		hill += share * float(tile.r == HILL);
		rock += share * float(tile.r == MOUNTAIN);
		road += share * float(tile.b > 0);
	}
	float patches = noise(at * 0.23) * 0.6 + noise(at * 0.9) * 0.4;
	float grain = noise(at * 5.0);
	vec3 land = mix(vec3(0.60, 0.60, 0.37), vec3(0.69, 0.65, 0.42), patches);
	land = mix(land, mix(vec3(0.36, 0.45, 0.27), vec3(0.42, 0.50, 0.30), patches), smoothstep(0.25, 0.75, forest));
	land = mix(land, mix(vec3(0.39, 0.46, 0.36), vec3(0.47, 0.51, 0.37), patches), smoothstep(0.25, 0.75, swamp));
	land = mix(land, mix(vec3(0.66, 0.54, 0.36), vec3(0.73, 0.62, 0.43), patches), smoothstep(0.25, 0.75, hill));
	land = mix(land, mix(vec3(0.55, 0.53, 0.50), vec3(0.67, 0.65, 0.62), patches), smoothstep(0.25, 0.75, rock));
	land *= 0.95 + 0.10 * grain;

	// Light falls from the upper left, as on printed maps.
	float level = height(at);
	vec2 slope = vec2(height(at + vec2(0.7, 0.0)) - height(at - vec2(0.7, 0.0)), height(at + vec2(0.0, 0.7)) - height(at - vec2(0.0, 0.7)));
	float light = clamp(dot(slope, vec2(0.7, 0.7)) * 0.62, -0.34, 0.30);
	land *= 1.0 + light * (1.0 + 0.5 * rock);
	float contour = level * 4.5;
	float line = abs(fract(contour) - 0.5) / max(fwidth(contour), 0.0001);
	land = mix(land, INK, (1.0 - smoothstep(0.35, 1.1, line)) * 0.20 * smoothstep(0.3, 0.8, hill + rock));
	land = mix(land, vec3(0.93, 0.93, 0.91), smoothstep(1.95, 2.25, level + (grain - 0.5) * 0.25) * rock);

	float lane = smoothstep(0.42, 0.62, road);
	land = mix(land, vec3(0.78, 0.67, 0.47) * (0.94 + 0.12 * grain), lane * 0.85);

	// Reeds and pools of the swamp.
	vec2 tuft = vec2(fract(at.x * 1.6 + 0.5 * mod(floor(at.y * 1.6), 2.0)), fract(at.y * 1.6)) - vec2(0.5, 0.6);
	float blades = (1.0 - smoothstep(0.03, 0.03 + soft * 1.6, min(abs(tuft.x), abs(abs(tuft.x) - 0.17 + tuft.y * 0.2)))) * step(abs(tuft.y), 0.24);
	land = mix(land, vec3(0.24, 0.31, 0.22), blades * 0.55 * smoothstep(0.6, 0.9, swamp) * (1.0 - smoothstep(0.12, 0.35, px)));

	// Trees, rocks and other things to gather. Lower rows overlap the upper ones.
	ivec2 here = ivec2(floor(at));
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			ivec2 cell = here + ivec2(x, y);
			ivec3 tile = data(cell);
			vec2 seed = vec2(cell);
			vec2 d = at - (seed + 0.5 + (vec2(hash(seed + 3.0), hash(seed + 7.0)) - 0.5) * 0.42);
			float roll = hash(seed + 11.0);
			bool tree = tile.g == 1;
			bool bush = tile.g == 0 && tile.r == FOREST && roll < 0.62;
			if (tree || bush) {
				float radius = tree ? 0.46 + 0.16 * roll : 0.24 + 0.12 * roll;
				float turn = atan(d.y, d.x);
				float edge = radius * (1.0 + 0.09 * sin(turn * 6.0 + roll * 20.0));
				land = mix(land, INK, disc(d - vec2(0.13, 0.17) * (tree ? 1.0 : 0.6), radius, soft + 0.06) * 0.38);
				vec3 leaves = mix(vec3(0.21, 0.33, 0.18), vec3(0.32, 0.43, 0.21), hash(seed + 19.0));
				leaves *= 1.0 - 0.38 * dot(d / radius, vec2(0.55, 0.62));
				float crown = disc(d, edge, soft);
				land = mix(land, mix(INK, leaves, disc(d, edge - 0.055, soft)), crown * (tree ? 1.0 : 0.8));
			} else if (tile.g == 2 || tile.g == 8) {
				vec2 e = vec2(d.x * 0.82 + d.y * 0.25, d.y);
				float facets = 0.29 + 0.022 * sin(atan(e.y, e.x) * 5.0 + roll * 9.0);
				land = mix(land, INK, disc(e - vec2(0.09, 0.11), facets, soft + 0.04) * 0.40);
				vec3 stone = (tile.g == 8 ? vec3(0.74, 0.34, 0.16) : vec3(0.66, 0.65, 0.62)) * (d.x + d.y > 0.02 ? 0.80 : 1.12);
				land = mix(land, mix(INK, stone, disc(e, facets - 0.05, soft)), disc(e, facets, soft));
			} else if (tile.g == 7) {
				land = mix(land, vec3(0.60, 0.33, 0.19), disc(d * vec2(0.8, 1.25), 0.30, soft + 0.05) * 0.75);
			} else if (tile.g == 6) {
				float stalk = min(abs(d.x), min(abs(d.x - 0.14 + d.y * 0.12), abs(d.x + 0.14 - d.y * 0.12)));
				land = mix(land, vec3(0.42, 0.40, 0.18), (1.0 - smoothstep(0.025, 0.025 + soft, stalk)) * step(abs(d.y), 0.30) * 0.85);
			} else if (tile.g == 9 || tile.g == 11) {
				vec3 petals = tile.g == 9 ? vec3(0.95, 0.93, 0.86) : vec3(0.72, 0.52, 0.74);
				float dots = max(disc(d, 0.09, soft), max(disc(d - vec2(0.17, 0.09), 0.08, soft), disc(d + vec2(0.13, -0.13), 0.08, soft)));
				land = mix(land, petals, dots * 0.9);
			}
		}
	}

	// Water gets darker away from the shore.
	float around = 0.0;
	for (int k = 0; k < 8; k++) {
		float turn = float(k) * 0.7853982;
		around += water_near(at + vec2(cos(turn), sin(turn)) * 2.3) * 0.125;
	}
	vec3 sea = mix(vec3(0.42, 0.62, 0.64), vec3(0.17, 0.34, 0.44), smoothstep(0.35, 1.0, around));
	float ripple = abs(fract(at.y * 0.9 + 0.16 * sin(at.x * 2.4 + floor(at.y * 0.9) * 2.1)) - 0.5);
	sea += vec3(0.10) * (1.0 - smoothstep(0.03, 0.03 + soft, ripple)) * step(0.55, noise(at * vec2(0.8, 0.9) + 9.0)) * (1.0 - smoothstep(0.15, 0.4, px));
	float shore = max(fwidth(water), 0.0001);
	float wet = smoothstep(0.5 - shore * 0.6, 0.5 + shore * 0.6, water);
	land = mix(land, vec3(0.80, 0.72, 0.52), smoothstep(0.16, 0.42, water) * 0.65);
	vec3 picture = mix(land, sea, wet);
	picture = mix(picture, INK, (1.0 - smoothstep(0.7, 1.9, abs(water - 0.5) / shore)) * 0.55);
	COLOR = vec4(picture, 1.0);
}
