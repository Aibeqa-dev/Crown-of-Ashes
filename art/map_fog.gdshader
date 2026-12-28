shader_type canvas_item;
render_mode unshaded;

uniform vec2 board_origin;
uniform vec2 board_size = vec2(1.0);
uniform vec2 fog_origin;
uniform vec2 fog_size = vec2(1.0);
uniform bool regional = false;

void fragment() {
	vec2 mask_uv = (board_origin + UV * board_size - fog_origin) / fog_size;
	vec2 inside = step(vec2(0.0), mask_uv) * (vec2(1.0) - step(vec2(1.0), mask_uv));
	// The same soft edge as in the world, see nature/fog.gdshaderinc.
	vec2 fog = smoothstep(vec2(0.35), vec2(0.85), texture(TEXTURE, mask_uv).rg) * inside.x * inside.y;
	float alpha = (1.0 - fog.g) * mix(1.0, 0.50, fog.r);
	// Unknown areas contain only procedural paper and fixed survey marks.
	vec2 position = UV * board_size;
	float grain = fract(52.982 * fract(dot(floor(position*3.),vec2(.06711,.005837))));
	vec3 ink = vec3(.086,.092,.086) + .017*grain;
	if(regional){
		vec2 grid = abs(fract(position/16.+.5)-.5);
		ink += vec3(.085,.065,.032) * (1.-smoothstep(.002,.019,min(grid.x,grid.y)));
		vec2 d = (UV - vec2(.81,.78))*board_size;
		float r = length(d);
		float circles = 1.-smoothstep(.06,.30,min(abs(r-13.),abs(r-10.8)));
		float a = atan(d.y,d.x+.00001);
		float rays = 1.-smoothstep(.28,.60,abs(sin(a*4.))*r*.25);
		float radius = 8. + 8.*pow(abs(cos(2.*a)),3.);
		float compass = (1.-smoothstep(radius,radius+.3,r))*rays;
		ink += vec3(.24,.178,.093)*max(circles,compass)*(1.-fog.r);
	}
	COLOR = vec4(ink, alpha);
}
