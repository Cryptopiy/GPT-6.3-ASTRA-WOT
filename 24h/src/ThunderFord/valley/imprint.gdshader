shader_type spatial;
render_mode cull_disabled, depth_draw_never, blend_mix, world_vertex_coords;

uniform sampler2D contours : filter_linear, repeat_disable;
uniform sampler2DArray residue : filter_linear_mipmap_anisotropic, repeat_disable;
uniform float shoe_pitch = 0.16643;
uniform float runout = 6.5;
varying vec4 wear;
varying float travel;
varying vec2 ground;

// The same two triangles as Land.bed and Relief, including the diagonal.
// Interpolating the packed bytes with the hardware bilinear filter instead
// can sink a strip into the bank between the four survey vertices.
vec4 survey(vec2 p) {
	vec2 at = clamp(p+640.0,vec2(0.0),vec2(1279.9998));
	ivec2 cell = ivec2(floor(at));
	vec2 f = fract(at);
	int step_m = 1;
	if (f.x+f.y>1.0) {
		cell += ivec2(1);
		f = vec2(1.0)-f;
		step_m = -1;
	}
	return texelFetch(contours,cell,0)*(1.0-f.x-f.y)
		+ texelFetch(contours,cell+ivec2(step_m,0),0)*f.x
		+ texelFetch(contours,cell+ivec2(0,step_m),0)*f.y;
}

void vertex() {
	wear = INSTANCE_CUSTOM;
	bool tread = wear.r<0.5;
	bool foam = abs(wear.r-6.0)<0.25;
	travel = 0.0;
	if (tread) {
		// R = start fade, G = carried water, B = distance, A = heading change.
		// Both neighbours meet at the same two rail endpoints, even in a pivot.
		vec2 rail = MODEL_MATRIX[0].xz;
		vec2 end_rail = rail*cos(wear.a) + vec2(-rail.y,rail.x)*sin(wear.a);
		VERTEX.xz += (end_rail-rail)*(UV.x-0.5)*UV.y;
		float along = length(MODEL_MATRIX[2].xz)*UV.y;
		travel = (wear.b+along)/shoe_pitch;
		wear.g = max(0.0,wear.g-along/runout);
		wear.b = 1.0-smoothstep(0.0,0.21,wear.r-along);
		wear.r = 0.0;
	}
	ground = VERTEX.xz;
	float range_m = distance(CAMERA_POSITION_WORLD.xz,ground);
	float bias = clamp(0.021 + range_m*0.00038,0.021,0.086);
	if (foam) {
		VERTEX.y = 0.009;
		NORMAL = vec3(0.0,1.0,0.0);
	} else {
		vec4 point = survey(ground);
		float height_m = dot(point.rg,vec2(65280.0,255.0))/900.0-8.0;
		NORMAL = normalize(vec3((point.b-0.5)*2.83,1.0,(point.a-0.5)*2.83));
		if (abs(ground.x)<=9.05 && abs(ground.y)<=32.0) {
			height_m = 3.25;
			NORMAL = vec3(0.0,1.0,0.0);
			if (tread) { wear.b *= 0.43; }
		}
		VERTEX.y = height_m+bias;
		wear.b *= smoothstep(-0.026,0.016,height_m);
		if (tread) { wear.b *= 1.0-smoothstep(83.0,129.0,range_m); }
	}
}

void fragment() {
	bool tread = wear.r<0.5;
	bool foam = abs(wear.r-6.0)<0.25;
	bool wake = foam && wear.a<0.5;
	vec2 tc = UV;
	if (tread) {
		// Mirror the existing atlas layer over four links. Neither the texture
		// nor the cleats restart at the end of a sampled segment.
		tc.y = 0.08+0.84*abs(fract(travel*0.125)*2.0-1.0);
	} else if (wake) {
		tc += vec2(0.022,0.013)*sin(ground.yx*vec2(10.7,14.3)+TIME*2.1);
	}
	vec4 fleck = texture(residue,vec3(tc,round(wear.r)));
	float strength = fleck.a*wear.b;
	vec3 pigment = fleck.rgb*wear.g;
	float roughness = 0.84;
	float spec = 0.2;
	if (tread) {
		float damp = wear.g;
		float edge = min(UV.x,1.0-UV.x);
		float grit = sin(dot(ground,vec2(22.7,19.1)))*sin(dot(ground,vec2(-9.2,15.5)));
		float shoulder = smoothstep(0.012,0.176,edge+0.043*grit+0.031*(fleck.a-0.5));
		float grooves = smoothstep(0.26,0.46,abs(fract(travel)-0.5));
		grooves = mix(grooves,0.28,smoothstep(0.24,0.82,fwidth(travel)));
		strength = wear.b*shoulder*(0.24+0.29*fleck.a+0.17*grooves+0.11*damp+0.039*grit);
		pigment = mix(vec3(0.144,0.112,0.078),fleck.rgb,0.78*fleck.a);
		pigment *= (0.94-0.24*grooves)*(1.0-0.29*damp);
		roughness = mix(0.78,0.48,damp);
		spec = mix(0.14,0.25,damp);
	} else if (foam) {
		// Clip per fragment: a growing ring may straddle the bank even if
		// its centre is still in the channel.
		float bed = dot(survey(ground).rg,vec2(65280.0,255.0))/900.0-8.0;
		if (wake) {
			float broken = 0.54 + 0.24*sin(ground.x*15.7+ground.y*5.9+TIME*2.1)
				+ 0.22*sin(ground.y*21.0-ground.x*4.8-TIME*3.2);
			float ribbon = 1.0-smoothstep(0.08,0.43,abs(tc.x-0.5));
			float ends = 1.0-smoothstep(0.26,0.5,abs(UV.y-0.5));
			strength = wear.b*broken*ends*(0.86*fleck.a+0.28*ribbon);
			pigment = mix(vec3(0.56,0.64,0.58),fleck.rgb,fleck.a);
		}
		strength *= 1.0-smoothstep(-0.09,0.0,bed);
	}
	if (strength<0.025) { discard; }
	ALBEDO = pigment;
	ALPHA = strength;
	ROUGHNESS = roughness;
	SPECULAR = spec;
	EMISSION = foam ? pigment*(wake ? 0.24 : 0.45) : vec3(0.0);
}
