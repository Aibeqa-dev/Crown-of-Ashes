shader_type canvas_item;
// Water on the screen, as on a window: here and there drops that sit still, and a few that run down and leave a trail.
// A drop is a small lens that shows the scene behind it upside down.
render_mode unshaded;

uniform sampler2D scene : hint_screen_texture, filter_linear, repeat_disable;
uniform float amount : hint_range(0.0, 1.0) = 0.0;
uniform float clock = 0.0;
uniform vec2 aspect = vec2(1.7778, 1.0);
/** Another pattern for every shower. */
uniform float shower = 0.0;

vec3 hash3(vec2 p) {
	vec3 q = vec3(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)), dot(p, vec2(419.2, 371.9)));
	return fract(sin(q) * 43758.5453);
}

float noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = p - cell;
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash3(cell).x, hash3(cell + vec2(1.0, 0.0)).x, f.x), mix(hash3(cell + vec2(0.0, 1.0)).x, hash3(cell + vec2(1.0, 1.0)).x, f.x), f.y);
}

// Where water gathers. The middle of the picture, where the hero is, stays almost clear.
float patches(vec2 at) {
	float edge = smoothstep(0.22, 0.62, length((at / aspect - 0.5) * vec2(1.05, 1.0)));
	return smoothstep(0.50, 0.74, noise(at * 3.1 + shower * 13.7)) * mix(0.03, 1.0, edge);
}

// Returns the slope of a drop in xy and its cover in z.
vec3 bead(vec2 q, float radius) {
	float d = length(q) / radius;
	if (d >= 1.0) {
		return vec3(0.0);
	}
	return vec3(q / radius * (0.35 + 0.65 * d * d), 1.0 - smoothstep(0.86, 1.0, d));
}

vec3 stronger(vec3 a, vec3 b) {
	return a.z >= b.z ? a : b;
}

vec3 still(vec2 at, float count, float share) {
	vec2 cell = floor(at * count);
	vec2 inside = at * count - cell;
	vec3 found = vec3(0.0);
	// The far neighbor on each axis is at least one cell from its center.
	// Even with the center offset, 1.0 - 0.28 exceeds both reach limits below.
	vec2 first = floor(inside + 0.5) - 1.0;
	for (int x = 0; x < 2; x++) {
		for (int y = 0; y < 2; y++) {
			vec2 offset = first + vec2(float(x), float(y));
			// Most neighbors are too far away: a drop keeps to the middle of its cell and reaches half a cell at most.
			vec2 gap = abs(inside - offset - 0.5) - 0.28;
			if (gap.x > 0.58 || gap.y > 0.70) {
				continue;
			}
			vec2 home = cell + offset;
			vec3 dice = hash3(home + shower * 3.0 + count);
			// A drop lands, sits for a while and dries.
			float life = clock / mix(9.0, 21.0, dice.z) + dice.x * 5.0;
			vec3 now = hash3(home + floor(life) * 7.31 + count * 1.7);
			if (now.z > share * amount) {
				continue;
			}
			vec2 center = (home + 0.22 + 0.56 * now.xy) / count;
			float age = fract(life);
			float radius = mix(0.13, 0.40, now.x * now.y + 0.25 * dice.y) / count * smoothstep(0.0, 0.012, age) * smoothstep(1.0, 0.72, age);
			vec2 q = at - center;
			// Include the full wobble and the vertical stretch before sampling the noise.
			vec2 bounds = vec2(1.0, 1.25) * max(radius, 0.0001) + radius * 0.16;
			if (radius <= 0.0 || any(greaterThan(abs(q), bounds)) || now.z > share * amount * patches(center)) {
				continue;
			}
			// No drop is quite round, and its weight hangs down.
			q += radius * 0.16 * vec2(sin(q.y / radius * 2.1 + dice.x * 6.0), sin(q.x / radius * 1.7 + dice.y * 6.0));
			q.y *= q.y < 0.0 ? 0.80 : 1.0;
			found = stronger(found, bead(q, max(radius, 0.0001)));
		}
	}
	return found;
}

vec3 running(vec2 at) {
	const float COLUMNS = 9.0;
	float column = floor(at.x * COLUMNS);
	vec3 found = vec3(0.0);
	for (int x = -1; x <= 1; x++) {
		// A drop and its trail stay within a quarter of a column from their line.
		if (abs(at.x * COLUMNS - column - float(x) - 0.5) - 0.25 > 0.28) {
			continue;
		}
		float home = column + float(x);
		vec3 dice = hash3(vec2(home, shower + 4.0));
		float life = clock / mix(5.0, 9.0, dice.x) + dice.y * 9.0;
		vec3 now = hash3(vec2(home + 0.5, floor(life) + shower * 5.0));
		float start = now.y * 0.55 - 0.1;
		float middle = (home + 0.25 + 0.5 * now.x) / COLUMNS;
		// The widest drop (0.017) plus both sideways bends (0.006 + 0.003).
		if (abs(at.x - middle) > 0.0261) {
			continue;
		}
		if (now.z > 0.75 * amount || now.z > 0.75 * amount * smoothstep(0.0, 0.5, patches(vec2(middle, start + 0.25)))) {
			continue;
		}
		float t = fract(life);
		// It hangs, slips, catches and slips again.
		float way = t + 0.055 * sin(t * 19.0) + 0.022 * sin(t * 43.0 + dice.z * 6.0);
		float head = start + max(way, 0.0) * mix(0.5, 1.15, now.x);
		float bend = 0.006 * sin(at.y * 23.0 + dice.z * 9.0) + 0.003 * sin(at.y * 61.0);
		float fade = smoothstep(1.0, 0.86, t);
		float radius = mix(0.010, 0.017, now.y) * smoothstep(0.0, 0.03, t) * fade;
		vec2 q = vec2(at.x - middle - bend, at.y - head);
		vec2 heavy = q;
		heavy.y *= q.y < 0.0 ? 0.55 : 1.0;
		found = stronger(found, bead(heavy, max(radius, 0.0001)));
		// The trail breaks up into beads.
		float behind = head - at.y;
		if (behind > 0.0 && at.y > start) {
			float row = floor(at.y * 62.0);
			vec3 drop = hash3(vec2(row, home + floor(life)));
			vec2 spot = vec2(q.x + (drop.x - 0.5) * 0.007, at.y - (row + 0.5) / 62.0);
			float size = 0.0065 * drop.y * smoothstep(0.42, 0.02, behind) * fade;
			found = stronger(found, bead(spot, max(size, 0.0001)));
		}
	}
	return found;
}

void fragment() {
	vec2 at = SCREEN_UV * aspect;
	vec3 drop = stronger(running(at), stronger(still(at, 13.0, 0.55), still(at + 3.7, 34.0, 0.45)));
	if (drop.z <= 0.003) {
		discard;
	}
	vec3 seen = texture(scene, clamp(SCREEN_UV - drop.xy * vec2(0.055, 0.075), vec2(0.002), vec2(0.998))).rgb;
	float light = dot(texture(scene, SCREEN_UV - vec2(0.0, 0.08)).rgb, vec3(0.33));
	float rim = dot(drop.xy, drop.xy);
	// Dark where the light bends away, with a glint of the sky.
	seen *= 1.0 - 0.42 * rim * smoothstep(0.5, -0.8, drop.y);
	seen += (0.10 + 0.9 * light) * 0.55 * smoothstep(0.30, 0.05, length(drop.xy - vec2(-0.26, -0.34)));
	COLOR = vec4(seen, drop.z);
}
