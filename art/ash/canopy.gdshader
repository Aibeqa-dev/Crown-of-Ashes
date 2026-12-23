shader_type spatial;
render_mode cull_disabled;

uniform sampler2D grain_tex : source_color, filter_linear_mipmap;
uniform sampler2D leaf_tex : filter_linear_mipmap, repeat_enable;
uniform float snow = 0.0;
uniform float wind = 1.0;
uniform float rain = 0.0;
// Trees only: 0 keeps the plain look of herbs and reeds.
uniform float crown = 0.0;
// Off on low quality: no separate leaves, only the rounded and tinted crown.
uniform bool detail = true;
uniform bool needles = false;
uniform vec3 crown_center = vec3(0.0, 1.8, 0.0);
uniform vec3 crown_extent = vec3(1.0);
uniform vec3 leaf_tint = vec3(1.0);

varying float upness;
varying vec3 crown_position;
varying vec3 flat_side;
varying vec3 tree_tint;

void vertex() {
	upness = abs(normalize(MODEL_NORMAL_MATRIX * NORMAL).y);
	flat_side = abs(NORMAL);
	crown_position = VERTEX;
	tree_tint = vec3(1.0);
	vec3 world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (crown > 0.0) {
		// Neighboring trees differ a little in color. The cell keeps the choice stable.
		vec2 cell = floor(MODEL_MATRIX[3].xz + 0.5);
		float first = fract(sin(dot(cell, vec2(12.9898, 78.233))) * 43758.5453);
		float second = fract(first * 57.31);
		tree_tint = mix(vec3(0.80, 0.84, 0.80), vec3(1.14, 1.06, 0.92), first) * (0.90 + 0.20 * second);
		// Rounded normals light the crown as one volume instead of separate facets.
		vec3 outward = (VERTEX - crown_center) / crown_extent;
		NORMAL = normalize(mix(NORMAL, normalize(outward + vec3(0.0, 0.55, 0.0)), 0.62));
	}
	if (wind > 0.0) {
		float gust = sin(world_position.x * 1.7 + world_position.z * 0.72 + TIME * 2.2)
			+ 0.32 * sin(world_position.z * 3.94 + TIME * 4.3);
		VERTEX.x += wind * (0.013 + rain * 0.009) * clamp(VERTEX.y, 0.0, 2.4) * gust;
		if (crown > 0.0) {
			float flutter = sin(TIME * 5.3 + dot(world_position, vec3(9.1, 6.7, 8.3)));
			VERTEX += NORMAL * flutter * wind * (0.006 + 0.008 * rain);
		}
	}
}

void fragment() {
	vec3 foliage = texture(grain_tex, UV).rgb * COLOR.rgb;
	float luminance = dot(foliage, vec3(0.24, 0.61, 0.15));
	foliage = mix(foliage, luminance * vec3(0.90, 0.95, 0.76), 0.26);
	foliage *= 1.0 - 0.32 * smoothstep(0.31, 0.77, luminance);
	float cover = 1.0;
	if (crown > 0.0) {
		float shade = 0.44;
		if (detail) {
			vec2 at = flat_side.y > max(flat_side.x, flat_side.z) ? crown_position.xz
				: (flat_side.x > flat_side.z ? crown_position.zy : crown_position.xy);
			vec4 leaf = texture(leaf_tex, at * (needles ? 1.7 : 1.25));
			shade = needles ? leaf.a : leaf.g;
			if ((needles ? leaf.b : leaf.r) < 0.42) {
				discard;
			}
		}
		vec3 outward = (crown_position - crown_center) / crown_extent;
		// Inner and lower leaves sit in the shade of the ones above.
		float depth = smoothstep(0.25, 1.0, length(outward));
		float height = clamp(outward.y * 0.5 + 0.5, 0.0, 1.0);
		foliage *= leaf_tint * tree_tint;
		foliage *= (0.58 + 0.90 * shade) * mix(0.72, 1.0, depth) * mix(0.96, 1.06, height);
		cover = smoothstep(0.30, 0.62, shade + 0.18 * height);
		// The bent normal must not flip on the far side of a leaf.
		if (!FRONT_FACING) {
			NORMAL = -NORMAL;
		}
	}
	float frost = snow * smoothstep(0.25, 0.89, upness) * 0.86 * cover;
	if (crown == 0.0) {
		frost = max(frost, snow * 0.55 * smoothstep(0.10, 0.45, crown_position.y));
	}
	ALBEDO = mix(foliage * (1.0 - 0.18 * rain), vec3(0.71, 0.79, 0.86), frost);
#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
	ALBEDO = mix(1.12 * pow(foliage * (1.0 - 0.18 * rain), vec3(1.38)), vec3(0.71, 0.79, 0.86), frost);
	// Sunlight passes through the leaves.
	BACKLIGHT = ALBEDO * vec3(0.62, 0.66, 0.30) * (1.0 - 0.8 * frost);
#endif
	ROUGHNESS = 0.87 - 0.22 * rain;
	SPECULAR = 0.15;
}
