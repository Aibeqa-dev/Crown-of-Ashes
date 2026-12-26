shader_type spatial;
render_mode cull_disabled, depth_draw_never;

// One print per instance. INSTANCE_CUSTOM: time of birth, kind (0 boot, 1 hoof, 2 claw, 3 paw), random.
#include "res://art/nature/landscape.gdshaderinc"

// Position inside a cycle, from 0 to 1. A print lives for life_share of it.
uniform float clock = 0.0;
uniform float life_share = 0.5;

varying vec2 world_tile;
varying flat vec3 print;

void vertex() {
	world_tile = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	print = vec3(fract(clock - INSTANCE_CUSTOM.x + 1.0) / life_share, INSTANCE_CUSTOM.y, INSTANCE_CUSTOM.z);
	// A new print may be a rounding step ahead of the clock.
	print.x *= step(print.x, 1.5);
}

float oval(vec2 p, vec2 center, vec2 radius) {
	return (length((p - center) / radius) - 1.0) * min(radius.x, radius.y);
}

float stroke(vec2 p, vec2 a, vec2 b, float radius) {
	vec2 along = b - a;
	return length(p - a - along * clamp(dot(p - a, along) / dot(along, along), 0.0, 1.0)) - radius;
}

// Distance to the edge of the print, negative inside. The toes point to +y.
float outline(vec2 p) {
	if (print.y < 0.5) {
		float sole = oval(p, vec2(0.0, 0.26), vec2(0.58, 0.50));
		float heel = oval(p, vec2(0.0, -0.46), vec2(0.45, 0.32));
		return min(sole, heel);
	}
	if (print.y < 1.5) {
		p.x = abs(p.x);
		return oval(p, vec2(0.33, 0.0), vec2(0.29, 0.70));
	}
	if (print.y > 2.5) {
		p.x = abs(p.x);
		float pad = oval(p, vec2(0.0, -0.36), vec2(0.42, 0.34));
		return min(pad, min(oval(p, vec2(0.23, 0.50), vec2(0.18, 0.28)), oval(p, vec2(0.62, 0.14), vec2(0.18, 0.27))));
	}
	float toe = stroke(vec2(abs(p.x), p.y), vec2(0.0, -0.15), vec2(0.60, 0.50), 0.15);
	return min(toe, stroke(p, vec2(0.0, -0.70), vec2(0.0, 0.70), 0.15));
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	vec4 broad = texture(fields, world_tile * 0.044);
	vec4 medium = texture(fields, MEDIUM_TURN * world_tile * 0.143);
	vec4 fine = detail ? texture(fields, world_tile * 0.491) : medium;
	float edge = outline(p) + (texture(fields, world_tile * 2.7).r - 0.5) * 0.10;
	float soft = max(0.10, fwidth(edge));
	float pit = 1.0 - smoothstep(-soft, soft * 0.4, edge);
	float rim = smoothstep(-0.02, 0.08, edge) * (1.0 - smoothstep(0.10, 0.30, edge));
	// Falling snow softens the print from the start and fills it at the end.
	float left = (1.0 - 0.35 * print.x) * (1.0 - smoothstep(0.6, 1.0, print.x));
	left *= smoothstep(0.10, 0.45, snow) * smoothstep(0.15, 0.75, frost_at(broad, medium, fine.g, 0.0));

	vec2 fog = fog_at(world_tile);
	vec3 tone = SNOW_TONE * (0.86 + 0.20 * fine.g);
	tone = mix(min(tone * 1.18, vec3(0.92)), tone * vec3(0.20, 0.25, 0.36), pit);
	ALBEDO = pigment(tone) * max(fog.r * 0.48, fog.g) * cloud_light(world_tile, TIME);
	EMISSION = vec3(0.018, 0.023, 0.034) * (1.0 - fog.r);
	ALPHA = clamp(pit * 0.94 + rim * 0.75, 0.0, 1.0) * left;
	SPECULAR = 0.10;
	ROUGHNESS = 0.94;
}
