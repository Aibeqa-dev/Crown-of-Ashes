shader_type spatial;
render_mode cull_disabled;

// Leaf cards of trees and undergrowth. The atlas is painted by art/forge/leaves.py:
// R light, G hue shift, B flowers, A coverage. COLOR: R light inside the crown, G hue shift, B sway.
#include "res://art/nature/landscape.gdshaderinc"

uniform sampler2D leaf_tex : filter_linear_mipmap, repeat_disable;
uniform vec3 deep = vec3(0.010, 0.028, 0.012);
uniform vec3 bright = vec3(0.150, 0.215, 0.040);
// The color a crown drifts to where the hue shift is high.
uniform vec3 warm = vec3(0.260, 0.225, 0.040);
// The same three colors in autumn. Plants that shed also lose most of their leaves.
uniform vec3 fall_deep = vec3(0.050, 0.018, 0.006);
uniform vec3 fall_bright = vec3(0.300, 0.105, 0.022);
uniform vec3 fall_warm = vec3(0.420, 0.215, 0.030);
uniform bool sheds = false;
uniform float bare = 0.0;
uniform vec3 petal = vec3(0.62, 0.56, 0.40);
// Undergrowth is part of the ground and hides in the fog of war with it.
uniform bool ground_plant = false;
// Share of the snow that stays on the leaves. Upright ones hold little.
uniform float snow_hold = 0.90;
// How far a fire has eaten this tree, from 0 to 1.
instance uniform float charred : instance_index(0), hint_range(0.0, 1.0) = 0.0;
// The part of a broken trunk that this piece keeps, as heights in the model, and the share of leaves the blow tore off.
instance uniform vec2 kept : instance_index(2) = vec2(-100.0, 100.0);
instance uniform float torn : instance_index(3), hint_range(0.0, 1.0) = 0.0;
// The place of the player, and 1 while leaves in front of it should thin out.
uniform vec4 hero = vec4(0.0);

varying vec3 tint;
varying float height_light;
varying float upness;
varying vec3 place;
varying vec3 grown;
varying float known;
varying float mist;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// Neighbors differ a little in color. The place keeps the choice stable.
	place = at;
	grown = VERTEX;
	vec2 cell = floor(root.xz * 4.0 + 0.5);
	float first = fract(sin(dot(cell, vec2(12.9898, 78.233))) * 43758.5453);
	float second = fract(first * 57.31);
	tint = vec3(first, second, 1.0);
	height_light = COLOR.r;
	upness = normalize(MODEL_NORMAL_MATRIX * NORMAL).y;
	vec2 fog = fog_at(root.xz);
	known = fog.r;
	mist = mist_at(root.xz, fog.r);
	// What the mist has swallowed throws no shadow on it either.
	VERTEX *= 1.0 - smoothstep(0.90, 0.98, mist);
	if (ground_plant) {
		VERTEX *= 1.0 - smoothstep(0.25, 0.50, trodden_at(root.xz));
		tint.z = max(fog.r * 0.48, fog.g) * cloud_light(root.xz, TIME);
	} else {
		// Trees sink into the dark at the edge of the known land together with the ground.
		known = sqrt(fog.r);
		tint.z = known;
	}
	if (wind > 0.0) {
		float gust = sin(at.x * 0.9 + at.z * 0.5 + TIME * 1.7) + 0.4 * sin(at.z * 2.7 + TIME * 3.6);
		float flutter = sin(TIME * 6.1 + dot(at, vec3(9.1, 6.7, 8.3)));
		float power = wind_power();
		vec3 shift = vec3(wind_way().x, 0.0, wind_way().y) * COLOR.b * (0.05 * power * power + (0.014 + 0.050 * power) * gust);
		if (!ground_plant) {
			shift += tree_bend(at, root, TIME);
		}
		VERTEX += into_model(MODEL_MATRIX, shift);
		VERTEX += NORMAL * flutter * (0.006 + 0.022 * power) * COLOR.b;
	}
}

void fragment() {
	if (grown.y < kept.x || grown.y > kept.y) {
		discard;
	}
	if (torn > 0.0) {
		vec3 bunch = floor(grown * 9.0);
		if (fract(sin(dot(bunch, vec3(12.9898, 78.233, 37.719))) * 43758.5453) < torn) {
			discard;
		}
	}
	// A slightly sharper mipmap keeps single leaves apart from the game camera.
	vec4 leaf = texture(leaf_tex, UV, -0.6);
	// Mipmaps thin the leaves out, so distant ones get their coverage back.
	vec2 texels = UV * vec2(textureSize(leaf_tex, 0));
	float lod = log2(max(1.0, max(length(dFdx(texels)), length(dFdy(texels)))));
	if (leaf.a * (1.0 + 0.10 * lod) < 0.5) {
		discard;
	}
	float lost = max(sheds ? bare : 0.0, charred);
	if (lost > 0.0) {
		// Leaves fall in small groups. A few dry ones hang on until spring.
		vec3 group = floor((place - NODE_POSITION_WORLD) * 9.0);
		float hold = fract(sin(dot(group, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
		if (hold < lost * 0.94) {
			discard;
		}
	}
	if (hero.w > 0.0 && !IN_SHADOW_PASS) {
		vec3 toward = INV_VIEW_MATRIX[2].xyz;
		vec3 away = place - hero.xyz - vec3(0.0, 0.55, 0.0);
		float ahead = dot(away, toward);
		float gap = length(away - toward * ahead);
		float veil = smoothstep(0.55, 1.05, gap) + step(ahead, 0.35);
		float grain = fract(52.9829189 * fract(dot(floor(FRAGCOORD.xy), vec2(0.06711056, 0.00583715))));
		if (veil < 1.0 && grain > 0.22 + 0.78 * veil) {
			discard;
		}
	}
	float light = clamp(leaf.r * 0.80 + 0.95 * (COLOR.r - 0.5) + 0.08, 0.0, 1.0);
	float hue = clamp(0.34 * leaf.g + 0.45 * COLOR.g + 0.42 * tint.x - 0.30, 0.0, 1.0);
	float glow = light * light * (3.0 - 2.0 * light);
	vec3 tone = mix(deep, mix(bright, warm, hue), glow);
	// Some trees turn earlier than their neighbors.
	float turned = smoothstep(0.0, 0.55, autumn * 1.3 - 0.45 * tint.y - 0.25 * (1.0 - COLOR.r) * (1.0 - autumn));
	tone = mix(tone, mix(fall_deep, mix(fall_bright, fall_warm, clamp(hue + 0.7 * (tint.x - 0.35), 0.0, 1.0)), glow), turned);
	// A cold land: leaves lose the strength of their green and gold, the lit ones most of all.
	float grey = dot(tone, vec3(0.25, 0.65, 0.10));
	tone = mix(tone, grey * vec3(0.98, 1.0, 0.80), ground_plant ? mix(0.36, 0.20, greenery * (1.0 - autumn)) : mix(mix(0.44, 0.22, greenery), 0.34, turned)) * (1.0 - 0.16 * glow);
	tone *= 0.86 + 0.30 * tint.y;
	tone = mix(tone, petal * leaf.r, step(0.5, leaf.b));
	tone *= 1.0 - 0.22 * rain;
	// Snow lies on the outer, upper leaves and leaves the shade under them dark.
	float frost = snow * smoothstep(0.62, 1.02, upness * 0.42 + COLOR.r * 0.46 + leaf.r * 0.42);
	tone = mix(tone, vec3(0.62, 0.69, 0.76), frost * snow_hold);
	tone = mix(tone, vec3(0.014, 0.011, 0.009), smoothstep(0.0, 0.45, charred));
	ALBEDO = pigment(tone) * tint.z;
	ALBEDO = mix(ALBEDO, mix(EDGE_MIST, EDGE_MIST_SNOW, snow), mist);
	EMISSION = UNKNOWN_LAND * (1.0 - known) * (1.0 - mist);
	// The bent normal must not flip on the far side of a leaf.
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	NORMAL = normalize(mix(NORMAL, (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz, mist));
#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
	// Sunlight passes through the leaves.
	BACKLIGHT = ALBEDO * vec3(0.85, 0.80, 0.30) * (1.0 - 0.8 * frost) * (1.0 - mist);
#endif
	ROUGHNESS = 0.82 - 0.25 * rain;
	SPECULAR = 0.18 * known * (1.0 - mist);
}
