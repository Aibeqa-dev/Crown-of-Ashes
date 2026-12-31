shader_type spatial;
// The land: every layer has its own shine, with mud and standing water after rain.
render_mode cull_disabled;

#include "res://art/nature/landscape.gdshaderinc"

uniform float surface_roughness = 0.94;
uniform bool ground_cover = false;
// Water in the soil, from 0 to 1. It rises with the rain and dries up later.
uniform float soaked = 0.0;
// What the sky puts into still water.
uniform vec3 sky_tone = vec3(0.17, 0.21, 0.25);
// Layers: meadow, forest litter, trodden mud, pebbles, rock, bare soil, stony ground, dry grass. Colors average 0.5; normals keep the height in B.
uniform sampler2DArray layer_color : filter_linear_mipmap, repeat_enable;
uniform sampler2DArray layer_shape : filter_linear_mipmap, repeat_enable;

// Picks a slightly sharper mipmap, because the camera always looks down at the same angle.
const float SHARPEN = 0.62;
// The same for a plain texture read, as a step between mipmaps: log2(SHARPEN).
const float SHARPEN_BIAS = -0.6897;
const float MEADOW = 0.0;
const float LITTER = 1.0;
const float PATH = 2.0;
const float PEBBLES = 3.0;
const float ROCK = 4.0;
const float SOIL = 5.0;
const float STONES = 6.0;
const float HAY = 7.0;

const float MOST_PUDDLES = 0.265;
// Keep in step with WATER_SURFACE_Y in world_system.gd.
const float WATER_LEVEL = -0.21;

varying vec2 world_tile;
varying float slope;
varying vec3 ground_position;
varying vec3 ground_normal;

void vertex() {
	vec3 world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_tile = world_position.xz;
	ground_position = world_position;
	ground_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	slope = 1.0 - ground_normal.y;
	if (ground_cover && UV.x > 0.5 && wind > 0.0) {
		VERTEX.x += wind * 0.016 * sin(TIME * 2.5 + world_tile.x + 1.8 * world_tile.y);
	}
}

// A layer wins where its own bumps stand above what lies below, so edges follow blades and stones.
float over(float weight, float height, float softness) {
	return smoothstep(0.0, softness, weight * (1.0 + softness) + (height - 1.0) * (1.0 - weight) * step(0.001, weight) - softness * (1.0 - weight));
}

// Rings of raindrops on still water: a slope in x and y.
vec2 drops(vec2 p, float time) {
	vec2 tilt = vec2(0.0);
	for (int layer = 0; layer < 2; layer++) {
		vec2 at = p * (3.1 + 1.7 * float(layer)) + 0.37 * float(layer);
		vec2 cell = floor(at);
		vec4 seed = texture(fields, cell * 0.129 + 0.31 * float(layer));
		float age = fract(time * 1.3 + seed.r * 14.0);
		vec2 away = fract(at) - 0.5 - (seed.gb - 0.5) * 0.4;
		float reach = length(away);
		float ring = exp(-pow((reach - 0.38 * age) * 22.0, 2.0)) * (1.0 - age);
		tilt += away / max(reach, 0.02) * ring;
	}
	return tilt;
}

// One side of a steep face. Sides that hardly show are not read.
void face(inout vec3 stone, inout vec3 crag, vec2 uv, vec2 dx, vec2 dy, float share) {
	if (share > 0.01) {
		stone += textureGrad(layer_color, vec3(uv, ROCK), dx, dy).rgb * share;
		crag += textureGrad(layer_shape, vec3(uv, ROCK), dx, dy).rgb * share;
	}
}

void lay(inout vec3 tone, inout vec3 relief, vec2 uv, vec2 dx, vec2 dy, float layer, vec3 paint, float weight, float bumps) {
	// At the maximum possible height (1.0), over() still gives zero below this threshold.
	const float SOFTNESS = 0.22;
	if (weight < SOFTNESS / (1.0 + 2.0 * SOFTNESS)) {
		return;
	}
	vec3 tex = textureGrad(layer_color, vec3(uv, layer), dx, dy).rgb * 2.0;
	vec3 shape = textureGrad(layer_shape, vec3(uv, layer), dx, dy).rgb;
	float share = over(weight, shape.b, SOFTNESS);
	tone = mix(tone, tex * paint, share);
	relief = mix(relief, vec3((shape.rg - 0.5) * bumps, shape.b), share);
}

void fragment() {
	vec2 fog = fog_at(world_tile);
	float explored = fog.r;
	float visible = fog.g;
	float light_level = max(explored * 0.48, visible);
	float mist = mist_at(world_tile, explored);
	// Haze lies in the chasms.
	mist = max(mist, 0.85 * smoothstep(-1.2, -4.6, ground_position.y));
	vec3 tone = vec3(0.0);
	float roughness = surface_roughness;
	float highlights = 0.18;
	if (ground_cover) {
		tone = mix(0.62 * pow(COLOR.rgb, vec3(1.35)) * (1.0 - 0.22 * rain), vec3(0.59, 0.64, 0.69), snow * 0.89);
		highlights = 0.04;
	} else if (mist < 0.995 && light_level > 0.0) {
		// Land that nobody has seen stays black, so it needs none of this.
		vec2 p = world_tile;
		vec4 broad = texture(fields, p * 0.044);
		vec4 medium = texture(fields, MEDIUM_TURN * p * 0.143);
		vec4 fine = detail ? texture(fields, p * 0.491) : medium;
		float forest = COLOR.r;
		float upland = COLOR.g;
		float cliff = COLOR.b;
		float wetness = UV2.x;
		float straw = straw_at(broad, medium, fine.r, forest, upland);
		// Hills dry out on top and keep the green in the hollows.
		float crest = smoothstep(0.35, 2.1, ground_position.y) * (1.0 - cliff);
		straw = clamp(straw + 0.34 * crest - 0.06, 0.0, 1.0);
		float soil = soil_at(broad, medium, fine.r, upland);
		vec2 dx = dFdx(p) * SHARPEN;
		vec2 dy = dFdy(p) * SHARPEN;

		vec3 meadow = texture(layer_color, vec3(p * 0.25, MEADOW), SHARPEN_BIAS).rgb * 2.0;
		vec3 shape = texture(layer_shape, vec3(p * 0.25, MEADOW), SHARPEN_BIAS).rgb;
		if (detail) {
			// A second, turned copy hides the repeating tile.
			vec2 q = MEDIUM_TURN * p * 0.187 + 0.37;
			mat2 turned = MEDIUM_TURN * 0.187;
			float mask = smoothstep(0.42, 0.58, medium.g + (shape.b - 0.5) * 0.3);
			if (mask > 0.0) {
				meadow = mix(meadow, textureGrad(layer_color, vec3(q, MEADOW), turned * dx, turned * dy).rgb * 2.0, mask);
				shape = mix(shape, textureGrad(layer_shape, vec3(q, MEADOW), turned * dx, turned * dy).rgb, mask);
			}
		}
		vec3 turf = turf_color(straw, forest);
		tone = turf * meadow * (0.80 + 0.40 * medium.r) * (0.90 + 0.20 * COLOR.a);
		vec3 relief = vec3((shape.rg - 0.5) * 0.9, shape.b);
		// How rough the layer is when dry, and how much water it drinks: earth turns dark, grass and stone hardly do.
		float dry = 0.90 - 0.10 * shape.b;
		float thirst = 0.35;

		// Withered grass lies over the dry parts of the meadow.
		lay(tone, relief, p * 0.23, dx * 0.23, dy * 0.23, HAY, turf * 0.92, 0.85 * smoothstep(0.38, 0.80, straw) * (1.0 - forest), 0.9);

		// Fallen leaves gather under the trees, bare soil shows through a dry meadow.
		float litter = clamp(forest * 1.15 - 0.30 + (medium.r - 0.5) * 1.1, 0.0, 0.92);
		litter = max(litter, smoothstep(0.25, 0.85, UV2.y + (fine.r - 0.5) * 0.35) * 0.80);
		lay(tone, relief, p * 0.24, dx * 0.24, dy * 0.24, LITTER, vec3(0.098, 0.072, 0.036), litter, 1.0);
		thirst = mix(thirst, 0.60, litter);
		lay(tone, relief, p * 0.19, dx * 0.19, dy * 0.19, SOIL, vec3(0.180, 0.128, 0.068), soil * 0.66 * (1.0 - forest), 0.9);
		thirst = mix(thirst, 1.0, soil * 0.66 * (1.0 - forest));

		float stony = 0.92 * smoothstep(0.47, 0.63, medium.b * 0.55 + broad.g * 0.45);
		// Yards and footpaths. Tufts reach into them, so the edge is ragged.
		float trodden = trodden_at(p);
		if (trodden > 0.0) {
			// The middle of a path is packed hard and pale, a yard is darker and keeps islands of grass.
			vec3 earth = mix(vec3(0.112, 0.082, 0.048), vec3(0.206, 0.154, 0.094), medium.r * 0.6 + fine.b * 0.4);
			earth *= 0.88 + 0.36 * smoothstep(0.60, 1.0, trodden);
			trodden = smoothstep(0.20, 0.72, trodden + (fine.r - 0.5) * 0.52 + (medium.g - 0.5) * 0.72 * (1.15 - trodden));
			lay(tone, relief, p * 0.42, dx * 0.42, dy * 0.42, PATH, earth, trodden * 0.96, 0.6);
			// Stones come out of the mud where it is washed away.
			lay(tone, relief, p * 0.31, dx * 0.31, dy * 0.31, STONES, earth * 1.12, trodden * stony, 1.2);
			thirst = mix(thirst, 1.0, trodden);
			dry = mix(dry, 0.97, trodden);
		}

		float track = 0.0;
		float rut = 0.0;
		if (max(UV.x, UV.y) > 0.001) {
			// Continuous world coordinates carry both wheel tracks across chunk edges.
			vec2 across = off_track(p, broad, medium);
			vec2 weights = track_weights(UV);
			vec2 wear = weights * (1.0 - smoothstep(vec2(0.34), vec2(0.86),
				across + (fine.b - 0.5) * 0.16 + (fine.r - 0.5) * 0.20));
			track = max(wear.x, wear.y);
			vec2 grooves = weights * (1.0 - smoothstep(vec2(0.02), vec2(0.13), abs(across - vec2(0.262))));
			rut = max(grooves.x, grooves.y);
			// Grass survives between the wheels.
			vec2 spine = weights * (1.0 - smoothstep(vec2(0.03), vec2(0.12), across));
			float path = track * (1.0 - 0.45 * max(spine.x, spine.y) * smoothstep(0.4, 0.6, medium.g));
			vec3 dust = mix(vec3(0.150, 0.108, 0.062), vec3(0.262, 0.196, 0.118), medium.r) * (1.0 - 0.46 * rut);
			lay(tone, relief, p * 0.42, dx * 0.42, dy * 0.42, PATH, dust, path, 0.8);
			lay(tone, relief, p * 0.31, dx * 0.31, dy * 0.31, STONES, dust * 1.12, path * stony * (1.0 - 0.6 * rut), 1.3);
			thirst = mix(thirst, 1.0, path);
			dry = mix(dry, 0.97 - 0.12 * rut, path);
		}

		float rock = smoothstep(0.13, 0.62, cliff + 0.85 * slope * (1.0 - 0.8 * smoothstep(0.02, 0.20, wetness)) + (medium.g - 0.5) * 0.18);
		vec2 relief_bump = vec2(0.0);
		if (rock > 0.0) {
			// Steep faces take their texture from the side so it does not smear downhill.
			vec3 facing = pow(abs(ground_normal), vec3(4.0));
			facing /= facing.x + facing.y + facing.z;
			vec3 at = ground_position * 0.23;
			vec3 at_dx = dFdx(ground_position) * 0.23;
			vec3 at_dy = dFdy(ground_position) * 0.23;
			vec3 stone = vec3(0.0);
			vec3 crag = vec3(0.0);
			face(stone, crag, at.xz, at_dx.xz, at_dy.xz, facing.y);
			face(stone, crag, at.zy, at_dx.zy, at_dy.zy, facing.x);
			face(stone, crag, at.xy, at_dx.xy, at_dy.xy, facing.z);
			vec4 crack = texture(fields, (p + ground_position.yy * 0.7) * 0.083);
			vec3 granite = stone * 2.0 * mix(vec3(0.120, 0.112, 0.100), vec3(0.255, 0.232, 0.196), broad.r);
			// Bedding layers tilt gently and are broken up by the noise.
			float layer = ground_position.y * 3.4 + 0.35 * p.x + (crack.r - 0.5) * 3.2;
			float seam = abs(fract(layer) - 0.5) * 2.0;
			granite *= 0.80 + 0.24 * smoothstep(0.05, 0.30, seam + (crag.b - 0.5) * 0.5);
			granite *= 0.55 + 0.85 * crag.b;
			// Moss and turf settle on the flatter ledges.
			float ledge = smoothstep(0.20, 0.05, slope) * smoothstep(0.42, 0.58, 0.6 * medium.r + 0.4 * crag.b);
			granite = mix(granite, turf * meadow, 0.85 * ledge);
			float share = over(rock, crag.b, 0.3);
			relief_bump = (crag.rg - 0.5) * 2.6 + vec2(crack.g - 0.5, seam - 0.5) * 0.22;
			tone = mix(tone, granite, share);
			relief *= 1.0 - share;
			rock = share;
			thirst = mix(thirst, 0.45, share);
			dry = mix(dry, 0.86 - 0.22 * crag.b, share);
		}

		// The shore: turf breaks off into damp earth, then silt. Pebbles lie in drifts and not all around the water.
		float verge = smoothstep(0.035, 0.26, wetness + (medium.g - 0.5) * 0.16 + (fine.r - 0.5) * 0.10);
		float sunk = smoothstep(0.24, 0.51, wetness);
		vec3 silt = mix(vec3(0.225, 0.172, 0.104), vec3(0.262, 0.216, 0.142), medium.b) * mix(1.0, 0.42, smoothstep(0.10, 0.30, wetness));
		lay(tone, relief, p * 0.33, dx * 0.33, dy * 0.33, SOIL, silt, verge, 0.7);
		float gravel = smoothstep(0.43, 0.56, broad.g * 0.55 + medium.b * 0.45 + 0.10 * sunk) * smoothstep(0.10, 0.34, wetness + (fine.b - 0.5) * 0.14);
		vec3 bank = mix(vec3(0.232, 0.218, 0.190), vec3(0.085, 0.080, 0.062), sunk);
		lay(tone, relief, p * 0.46, dx * 0.46, dy * 0.46, PEBBLES, bank, gravel, 1.6);
		thirst = mix(thirst, 0.7, verge);
		dry = mix(dry, 0.84 - 0.18 * relief.b, verge);
		// What the waves have just left is dark and shines. The line wanders, and the soil above it stays damp.
		float lapped = 0.0;
		if (wetness > 0.12) {
			float above = ground_position.y - WATER_LEVEL + (medium.r - 0.5) * 0.070 + (fine.g - 0.5) * 0.040 + (relief.b - 0.5) * 0.030;
			// The bed under the water keeps its own look, or it would glitter through.
			float ashore = smoothstep(0.12, 0.26, wetness) * smoothstep(-0.050, -0.004, ground_position.y - WATER_LEVEL);
			lapped = (1.0 - smoothstep(0.022, 0.050, above)) * ashore;
			float seeped = (1.0 - smoothstep(0.040, 0.130, above)) * ashore;
			tone *= (1.0 - 0.22 * seeped) * (1.0 - 0.38 * lapped);
			// The last high water left a thin line of dead reeds and leaves.
			float drift = smoothstep(0.050, 0.064, above) * (1.0 - smoothstep(0.070, 0.092, above)) * verge * smoothstep(0.42, 0.60, fine.r * 0.6 + medium.g * 0.4);
			tone = mix(tone, vec3(0.070, 0.050, 0.028) * (0.6 + 0.8 * relief.b), 0.62 * drift);
		}

		// Deep gaps between blades and stones stay dark.
		tone *= 0.62 + 0.62 * relief.b;
		tone *= 1.0 - UV2.y * UV2.y * 0.30;
		float puddle = 0.0;
		roughness = dry;
		if (soaked > 0.0 || rain > 0.0) {
			// Water gathers in ruts, on trodden earth and in the hollows of the relief, and never on a slope.
			float hollow = medium.r * 0.50 + broad.b * 0.28 + fine.b * 0.10 + 0.20 * rut + 0.11 * trodden + 0.05 * track
				- 0.13 * relief.b - 0.10 * litter;
			float shore = 1.0 - MOST_PUDDLES * soaked;
			float level = (1.0 - smoothstep(0.02, 0.10, slope)) * (1.0 - rock) * (1.0 - verge) * smoothstep(0.0, 0.25, soaked);
			puddle = smoothstep(shore * 0.72, shore * 0.72 + 0.045, hollow) * level;
			float mud = max(puddle, smoothstep(shore * 0.72 - 0.14, shore * 0.72 + 0.01, hollow) * level);
			float damp = max(soaked, 0.8 * rain);
			tone *= 1.0 - damp * thirst * (0.36 + 0.24 * mud);
			// Shallow water keeps the color of its bed and takes some of the sky.
			vec3 pool = tone * vec3(0.42, 0.43, 0.42) + sky_tone * 0.30;
			tone = mix(tone, pool, puddle);
			roughness = mix(dry, dry * 0.72, damp * (0.4 + 0.6 * thirst));
			roughness = mix(roughness, 0.42, mud * thirst);
			roughness = mix(roughness, 0.06, puddle);
			highlights = mix(highlights + 0.12 * damp + 0.14 * mud * thirst, 0.55, puddle);
		}
		roughness = mix(roughness - 0.22 * smoothstep(0.24, 0.45, wetness), 0.34 - 0.08 * relief.b, 0.85 * lapped);
		highlights = mix(highlights, 0.42, lapped);
		float frost = 0.0;
		if (snow > 0.0) {
			frost = frost_at(broad, medium, fine.g, slope * 0.59 + 0.3 * rut + 0.36 * verge + 0.25 * trodden);
			tone = mix(tone, SNOW_TONE * (0.86 + 0.20 * fine.g), frost * (0.90 + 0.10 * relief.b));
			roughness = mix(roughness, 0.80, frost);
			highlights = mix(highlights, 0.25, frost);
		}
		if (detail) {
			// Texture space follows the world axes, so the bump is turned into view space directly.
			vec2 lean = (relief.xy * 2.4 + relief_bump * rock) * (1.0 - 0.75 * frost) * (1.0 - puddle)
				+ (vec2(fine.g, medium.b) - 0.5) * 0.10 * (1.0 - puddle);
			if (puddle > 0.01 && rain > 0.01 && wind > 0.0) {
				lean += drops(p, TIME) * 0.55 * rain * puddle;
			}
			NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(lean.x, 0.0, -lean.y, 0.0)).xyz);
		}
	}
	// Clay and sand are as pale and cold as the grass around them.
	tone = mix(tone, dot(tone, vec3(0.25, 0.65, 0.10)) * vec3(0.96, 0.97, 0.94), 0.17);
	tone = pigment(tone);
#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
	if (ground_cover) {
		// Tiny blades take the light of the ground, or their far sides turn black.
		NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	}
#endif
	ALBEDO = max(tone, vec3(0.0)) * light_level * cloud_light(world_tile, TIME);
	EMISSION = UNKNOWN_LAND * (1.0 - explored) * (1.0 - mist);
	SPECULAR = highlights * light_level * (1.0 - mist);
	ROUGHNESS = clamp(roughness, 0.0, 1.0);
	if (mist > 0.0) {
		float drift = textureLod(fields, world_tile * 0.021, 2.0).r;
		ALBEDO = mix(ALBEDO, mix(EDGE_MIST, EDGE_MIST_SNOW, snow) * (0.86 + 0.28 * drift), mist);
		NORMAL = normalize(mix(NORMAL, (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz, mist));
	}
}
