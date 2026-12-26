shader_type canvas_item;

// Dark edges of the picture. The middle, where the hero stands, stays untouched.
uniform float strength : hint_range(0.0, 1.0) = 0.6;
uniform vec3 tint : source_color = vec3(0.012, 0.014, 0.022);

void fragment() {
	vec2 from_middle = (UV - vec2(0.5, 0.48)) * vec2(1.75, 1.85);
	float edge = smoothstep(0.42, 1.28, length(from_middle));
	// A little noise, or the dark gradient would show steps.
	float grain = fract(sin(dot(FRAGCOORD.xy, vec2(12.9898, 78.233))) * 43758.5453) - 0.5;
	COLOR = vec4(tint, clamp(edge * strength + grain * 0.012, 0.0, 1.0));
}
