// The wind, set by scripts/world_view_3d.gd for all plants, flames and smoke at once.
// xy: where it blows, as long as it is strong (0 to 1). zw: how far the gusts have travelled across the land.
global uniform vec4 wind_flow;
// How far the rustling of the grass has come, in radians. It is added up frame by frame, because a pace that
// changes with the wind must never multiply TIME: after some minutes the slightest change makes the blades jump.
global uniform float wind_rustle;

float wind_power() {
	return length(wind_flow.xy);
}

vec2 wind_way() {
	return wind_flow.xy / max(length(wind_flow.xy), 0.001);
}

// How far the wind bends a tree at this height above its root. Trunk and crown use it, so they stay together.
vec3 tree_bend(vec3 at, vec3 root, float time) {
	float power = wind_power();
	float high = max(at.y - root.y, 0.0);
	float phase = dot(root.xz, vec2(0.71, 0.47));
	float rock = 0.6 * sin(time * 1.35 + phase) + 0.4 * sin(time * 2.3 + phase * 1.7);
	float push = (power * power * (0.052 + 0.030 * rock) + power * 0.006 * rock) * high * high;
	vec2 way = wind_way();
	return vec3(way.x * push, -0.35 * push * push / max(high, 0.3), way.y * push);
}

// Turns a shift in the world into the space of a model that is only rotated and evenly scaled.
vec3 into_model(mat4 model, vec3 shift) {
	return transpose(mat3(model)) * shift / dot(model[1].xyz, model[1].xyz);
}
