shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, specular_disabled;

uniform sampler2DArray canopy : filter_linear_mipmap, repeat_enable;
uniform float breeze = 1.0;
varying vec3 tint;
varying float layer;
varying vec3 upward;
varying float distant;

void vertex() {
	layer = UV2.x;
	tint = (layer>21.5 ? COLOR.rgb : clamp(COLOR.rgb,vec3(0.69),vec3(1.0))) * clamp(INSTANCE_CUSTOM.rgb,vec3(0.82),vec3(1.12));
	vec3 p = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
	// Every LOD shares the same planting point. INSTANCE_ID changes when
	// a batch is compacted, so never use it to choose a tree's colour.
	vec3 foot = MODEL_MATRIX[3].xyz;
	vec2 patch = sin(vec2(dot(foot.xz,vec2(0.028,0.016)),dot(foot.xz,vec2(-0.013,0.043)))
		+ foot.y*vec2(0.063,-0.039));
	float sunbreak = dot(patch,vec2(0.62,0.38));
	float autumn = fract(dot(foot.xz,vec2(0.1731,-0.0917)))*2.0-1.0;
	float height = smoothstep(-0.35,8.5,p.y-foot.y);
	float warm = (0.52*patch.y+0.48*autumn)*step(0.5,layer);
	tint *= mix(vec3(0.788,0.839,0.867),vec3(1.063,1.04,0.989),height);
	tint *= vec3(1.0)+sunbreak*vec3(0.088,0.068,0.038)+warm*vec3(0.125,0.032,-0.097);
	float metres = distance(CAMERA_POSITION_WORLD,foot);
	distant = smoothstep(46.0,163.0,metres);
	if (distant<1.0) {
		float wind = sin(0.34*p.x + 0.47*p.z + TIME*1.93);
		float gust = sin(0.45*p.z + p.y*1.9 + TIME*3.16);
		VERTEX.xz += vec2(1.0,0.31)*UV2.y*breeze*(1.0-distant)*(wind + 0.4*gust);
	}
	upward = mat3(VIEW_MATRIX) * vec3(0.0,1.0,0.0);
}

void fragment() {
	vec4 paint = layer>21.5 ? vec4(1.0) : texture(canopy,vec3(UV,floor(layer+0.5)),mix(-0.28,0.13,distant));
	if (paint.a<0.37) {
		discard;
	}
	if (layer>0.5) {
		vec3 n = FRONT_FACING ? NORMAL : -NORMAL;
		NORMAL = normalize(n*mix(0.47,0.23,distant) + upward*0.86);
	}
	vec3 leaf = pow(max(paint.rgb,vec3(0.0001)),vec3(0.86))*tint;
	ALBEDO = leaf;
	EMISSION = leaf*vec3(0.12,0.137,0.103);
	ROUGHNESS = 0.95;
}
