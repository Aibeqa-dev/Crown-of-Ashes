shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// A place where the move of a raid leader lands. UV.x runs from the middle to the edge.

uniform vec3 tint : source_color = vec3(1.0, 0.35, 0.15);
uniform float progress = 0.0;
uniform float burst = 0.0;
uniform float strength = 1.0;

void fragment() {
	float r = UV.x;
	float rim = smoothstep(0.90, 0.945, r) * (1.0 - smoothstep(0.985, 1.0, r));
	float reach = smoothstep(progress + 0.015, progress - 0.015, r);
	float front = smoothstep(0.07, 0.0, abs(r - progress)) * step(r, 1.0);
	float ready = max(rim * 0.95, max(reach * mix(0.16, 0.36, progress), front * 0.55) + 0.10 * r * r);
	float wave = smoothstep(0.22, 0.0, abs(r - burst)) + 0.45 * (1.0 - r);
	float alpha = mix(ready, wave * (1.0 - burst), step(0.0001, burst));
	ALBEDO = mix(tint, vec3(1.0, 0.95, 0.80), 0.35 * front + 0.5 * step(0.0001, burst) * (1.0 - burst));
	ALPHA = clamp(alpha * strength, 0.0, 0.92) * (1.0 - smoothstep(0.985, 1.0, r));
}
