shader_type spatial;

// A pile of snow that lies on the terrain. UV: slope of the full height, UV2.x: full height, UV2.y: share of the peak.
#include "res://art/nature/landscape.gdshaderinc"

// How far the drift has grown, from 0 to 1.
uniform float amount = 0.0;
// Where people have pressed the snow down: position, radius, depth from 0 to 1.
uniform vec4 furrow[96];
// How many of them are in use.
uniform int furrow_count = 0;

varying vec2 world_tile;
varying float share;
varying float pressed;
varying vec2 facing;

float press_at(vec2 tile) {
	float deepest = 0.0;
	for (int i = 0; i < furrow_count; i++) {
		vec4 mark = furrow[i];
		if (mark.w > 0.0) {
			deepest = max(deepest, mark.w * (1.0 - smoothstep(0.55, 1.35, distance(tile, mark.xy) / mark.z)));
		}
	}
	return deepest;
}

void vertex() {
	world_tile = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	share = UV2.y;
	pressed = press_at(world_tile);
	vec2 press_slope = vec2(press_at(world_tile + vec2(0.09, 0.0)), press_at(world_tile + vec2(0.0, 0.09))) - pressed;
	float rough = textureLod(fields, world_tile * 0.19, 0.0).r - 0.5;
	float height = UV2.x * amount;
	vec2 lean = UV * amount * (1.0 - pressed) - height * press_slope / 0.09;
	// The rim dips under the ground, so the drift grows out of the snow around it.
	float rim = share * amount + rough * 0.16;
	VERTEX.y += (height + rough * 0.10 * smoothstep(0.1, 0.5, share) * amount) * (1.0 - pressed) + 0.012 - 0.07 * (1.0 - smoothstep(-0.02, 0.12, rim));
	NORMAL = normalize(vec3(NORMAL.x - lean.x, NORMAL.y, NORMAL.z - lean.y));
	facing = NORMAL.xz;
}

void fragment() {
	vec4 medium = texture(fields, MEDIUM_TURN * world_tile * 0.143);
	vec4 fine = detail ? texture(fields, world_tile * 0.491) : medium;
	vec2 fog = fog_at(world_tile);
	vec4 ripple = texture(fields, vec2(world_tile.x * 0.34 + world_tile.y * 0.12, world_tile.y * 0.95 - world_tile.x * 0.2));
	float body = smoothstep(0.0, 0.5, share * amount);
	vec3 tone = SNOW_TONE * (0.86 + 0.06 * body + 0.20 * fine.g);
	// Snow falls at night, when the light is flat. A bright and a shaded side keep the shape readable.
	float side = dot(facing, vec2(-0.80, -0.60)) + (ripple.r - 0.5) * 0.45 * body;
	tone *= clamp(1.0 + 0.85 * side, 0.50, 1.35);
	// Winter snow also lies under a clear sky, where a full tone burns out to flat white.
	tone *= mix(0.62, 1.0, smoothstep(0.62, 1.0, snow));
	// Packed snow in a furrow lies in shade.
	tone *= mix(vec3(1.0), vec3(0.66, 0.73, 0.84), pressed);
	if (detail) {
		vec2 grain = (vec2(fine.g, medium.b) - 0.5) * 0.16 + (ripple.rg - 0.5) * 0.5 * body
			+ (vec2(texture(fields, world_tile * 1.9).r, texture(fields, world_tile.yx * 1.9 + 0.3).r) - 0.5) * (0.10 + 0.5 * pressed);
		NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(grain.x, 0.0, grain.y, 0.0)).xyz);
	}
	ALBEDO = pigment(tone) * max(fog.r * 0.48, fog.g) * cloud_light(world_tile, TIME);
	EMISSION = UNKNOWN_LAND * (1.0 - fog.r);
	SPECULAR = 0.10;
	ROUGHNESS = 0.92;
}
