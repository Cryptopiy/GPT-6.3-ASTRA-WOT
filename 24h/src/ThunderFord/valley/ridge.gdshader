shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;

// Only for the baked outer ring. Its range far exceeds the playable land.
// A separate air perspective preserves relief past the normal fog limit.
uniform vec3 air : source_color = vec3(0.655,0.706,0.753);
uniform vec3 sun_axis = vec3(-0.75,0.48,-0.46);
varying vec3 point;
varying vec3 stone;
varying float aerial;

void vertex() {
	point = (MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	vec3 n = MODEL_NORMAL_MATRIX * NORMAL;
	n *= inversesqrt(max(0.00001,dot(n,n)));
	if (n.y<0.0) { n = -n; }
	float aspect = clamp(0.48+0.61*dot(n,sun_axis),0.0,1.0);
	float lightness = dot(COLOR.rgb,vec3(0.24,0.64,0.12));
	vec3 foothill = mix(vec3(0.175,0.263,0.28),vec3(0.349,0.379,0.312),aspect);
	stone = foothill * (0.78+0.40*lightness) + 0.21*(COLOR.rgb-lightness);
	float metres = distance(point,CAMERA_POSITION_WORLD);
	aerial = mix(0.36,0.84,smoothstep(280.0,2030.0,metres));
}

// Interpolate four adjacent values in a horizontal slice of the hill.
float slice_at(vec4 cells, vec2 f) {
	vec4 h = fract(cells);
	h *= h+27.17;
	h = fract(h*(h+h));
	vec2 row = mix(h.xz,h.yw,f.x);
	return mix(row.x,row.y,f.y);
}

// World volume, so a copse never stretches into a stripe on a cliff.
// Fade fine detail before a cell shrinks below two pixels.
float copses(vec3 p) {
	vec3 cell = floor(p);
	vec3 f = fract(p);
	f = f*f*(3.0-2.0*f);
	vec4 x = cell.x+vec4(0.0,1.0,0.0,1.0);
	vec4 z = cell.z+vec4(0.0,0.0,1.0,1.0);
	vec4 cells = x*0.10337+z*0.27961;
	float lower = slice_at(cells+cell.y*0.14753,f.xz);
	float upper = slice_at(cells+(cell.y+1.0)*0.14753,f.xz);
	vec3 d = fwidth(p);
	return (mix(lower,upper,f.y)-0.5)*(1.0-smoothstep(0.21,0.53,max(d.x,max(d.y,d.z))));
}

void fragment() {
	// Stable folds in world metres. Distant valleys collect more light
	// than the ridgelines, without a horizontal transition across the map.
	vec2 flow = sin(vec2(dot(point.xz,vec2(0.011,0.0067)),
		dot(point.xz,vec2(-0.007,0.018)))+point.y*vec2(0.008,-0.011));
	float fold = 0.64*flow.x+0.36*flow.y;
	float low = 1.0-smoothstep(-18.0,136.0,point.y+fold*47.0);
	float shoulder = sin(dot(point.xz,vec2(0.038,0.021))+point.y*0.035+flow.y*2.31);
	float grove = copses(point*vec3(0.107,0.148,0.103)+0.8*vec3(flow.x,fold,flow.y));
	float clearing = smoothstep(-0.42,0.54,0.53*fold+0.34*shoulder+0.96*grove);
	vec3 slope = stone*mix(vec3(0.77,0.86,0.93),vec3(1.24,1.16,1.01),clearing);
	float mist = clamp(aerial+0.087*low-0.066*fold,0.32,0.93);
	vec3 sky = mix(air*vec3(0.936,0.977,1.0),air*vec3(1.005,1.0,0.976),low);
	// Meet the sunlit, hazy ground at the foot of the outer mesh. Vary
	// the height of this transition along each fold, not camera pitch.
	float foot = 1.0-smoothstep(0.0,51.0+23.0*fold+7.0*shoulder+8.0*grove,point.y);
	vec3 basin = air*vec3(1.04,0.99,0.924)+vec3(0.018,0.014,0.009)*fold;
	ALBEDO = mix(mix(slope,sky,mist),basin,foot*0.94);
}
