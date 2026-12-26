shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

// Smoke over a chimney or a fire. One mesh holds all the puffs and the vertex shader moves them, so it costs no processor time.
// COLOR.r: place of the puff in the queue, COLOR.g: a random number.
#include "res://art/nature/landscape.gdshaderinc"

uniform float strength = 1.0;
// 1 at night: moonlight must not paint the smoke blue.
uniform float night = 0.0;
// 1 for the dark smoke of burning trees and houses.
uniform float soot = 0.0;

varying float age;
varying float seed;
varying float seen;
varying float amount;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	// Neighbors do not puff in step, and the scale of the node tells how strong the fire is.
	float phase = fract(root.x * 0.379 + root.z * 0.713);
	amount = length(MODEL_MATRIX[0].xyz);
	seed = fract(COLOR.g + phase);
	age = fract(COLOR.r + phase + TIME * (0.095 + 0.03 * phase));
	// Strong wind presses the smoke down and tears it away.
	float power = wind_power();
	float rise = 1.95 * age * (1.25 - 0.35 * age) * (1.0 - 0.62 * power);
	vec2 lean = wind_way() * ((0.5 + 2.0 * power) * age * age + 2.6 * power * age);
	vec2 curl = vec2(sin(TIME * 0.7 + age * 5.0 + phase * 40.0), cos(TIME * 0.6 + age * 4.0 + phase * 23.0)) * 0.10 * age;
	vec3 center = root + vec3(0.0, rise, 0.0) + vec3(lean.x + curl.x, 0.0, lean.y + curl.y);
	float size = mix(0.055, 0.42, age) * (0.8 + 0.4 * seed) * mix(0.7, 1.0, amount);
	float turn = seed * 6.28 + age * (seed - 0.5) * 3.0;
	vec2 corner = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * VERTEX.xy * size;
	vec3 at = center + INV_VIEW_MATRIX[0].xyz * corner.x + INV_VIEW_MATRIX[1].xyz * corner.y;
	MODELVIEW_MATRIX = VIEW_MATRIX;
	VERTEX = at;
	NORMAL = vec3(0.0, 1.0, 0.0);
	seen = fog_at(root.xz).g;
}

void fragment() {
	vec2 from_middle = UV * 2.0 - 1.0;
	float body = 1.0 - smoothstep(0.15, 1.0, length(from_middle));
	float wisps = texture(fields, UV * 0.31 + vec2(seed * 7.0, seed * 3.0 - age * 0.3)).r;
	float cover = body * smoothstep(0.22, 0.72, wisps + 0.32 * body);
	float life = smoothstep(0.0, 0.07, age) * (1.0 - smoothstep(0.22, 1.0, age));
	ALPHA = clamp(cover * life * 0.55 * strength * amount * (1.0 - 0.35 * wind_power()), 0.0, 1.0) * seen;
	ALBEDO = pigment(mix(vec3(0.21, 0.205, 0.20), vec3(0.42, 0.42, 0.43), age));
	ALBEDO *= mix(1.0, 0.16 + 0.22 * age, soot);
	ALBEDO *= mix(vec3(1.0), vec3(0.42, 0.33, 0.25), night);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
