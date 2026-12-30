shader_type spatial;
render_mode unshaded, cull_disabled;

uniform sampler2D wavelets : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bank_profile : filter_linear, repeat_disable;
uniform sampler2D contours : filter_linear, repeat_disable;
uniform sampler2D dome : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 sun_axis = vec3(-0.749,0.48,-0.46);
varying vec3 wp;

void vertex(){
	wp=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
}

// The two truss planes have separate forward intersections. Choosing a
// plane by the sign of the water point would swap them at the centreline.
float truss_at(vec3 origin, vec3 ray, float plane_x, float footprint) {
	if (abs(ray.x)<0.0005) { return 0.0; }
	float t = (plane_x-origin.x)/ray.x;
	if (t<=0.0 || t>146.0) { return 0.0; }
	vec3 hit = origin+ray*t;
	float bay = (hit.z+31.6)/7.9;
	float diagonal = abs(mod(bay,2.0)-1.0);
	float chords = min(abs(hit.y-9.91),abs(hit.y-4.05));
	float brace = abs(hit.y-(9.86-5.61*diagonal))*0.815;
	float post = abs(fract(bay+0.5)-0.5)*7.9;
	float bars = min(chords,min(brace,post));
	float blur = 0.09 + 0.003*t + 0.32*footprint;
	float span = 1.0-smoothstep(31.7,32.0+blur,abs(hit.z));
	span *= smoothstep(3.22-blur,3.52,hit.y)*(1.0-smoothstep(10.03,10.27+blur,hit.y));
	return span*(1.0-smoothstep(0.125,0.235+blur,bars))*(1.0-smoothstep(92.0,146.0,t))/(1.0+0.66*footprint);
}

float deck_at(vec2 p, float blur) {
	vec2 d = abs(p)-vec2(9.05,32.0);
	return 1.0-smoothstep(-blur,blur,max(d.x,d.y));
}

// Sample the actual survey triangle. In Compatibility a nearest-filtered
// height byte would quantize the shallows into metre-wide colour bands.
float bed_height(vec2 p) {
	vec2 grid = clamp(p+640.0,vec2(0.0),vec2(1279.9998));
	ivec2 cell = ivec2(floor(grid));
	vec2 f = fract(grid);
	int step_m = 1;
	if (f.x+f.y>1.0) {
		cell += ivec2(1);
		f = vec2(1.0)-f;
		step_m = -1;
	}
	vec2 rg = texelFetch(contours,cell,0).rg*(1.0-f.x-f.y)
		+ texelFetch(contours,cell+ivec2(step_m,0),0).rg*f.x
		+ texelFetch(contours,cell+ivec2(0,step_m),0).rg*f.y;
	return dot(rg,vec2(65280.0,255.0))/900.0-8.0;
}

void fragment(){
	vec2 uv = wp.xz;
	// Measured in metres on the plane. In particular the far bank can
	// span several ripple periods per pixel at a low grazing angle.
	vec2 px = fwidth(uv);
	float footprint = min(1.0,max(px.x,px.y));
	float wide = smoothstep(0.046,0.59,footprint);
	vec2 current = uv - vec2(0.49,0.065)*TIME;
	vec2 curl = sin(vec2(uv.y*0.43+0.29*TIME,current.x*0.173+uv.y*0.097));
	vec4 a = texture(wavelets,(current+curl*0.69)*0.051,0.12+wide*0.56);
	vec2 diagonal = vec2(uv.x*0.83+uv.y*0.56,uv.y*0.83-uv.x*0.56);
	vec4 b = texture(wavelets,diagonal*0.083-vec2(0.024,-0.015)*TIME+0.034*curl.yx,0.24+wide);
	vec2 fine = 0.48*(b.rg-0.5)+0.34*(a.ba-b.ab);
	vec2 wave = ((a.rg-0.5)+fine*(1.0-0.88*wide))*(1.0-0.64*wide);
	float h = bed_height(uv);
	float depth = smoothstep(0.0,0.68,-h);
	float silt = smoothstep(-1.63,-0.05,h+wave.x*0.22);
	vec3 river = mix(vec3(0.106,0.198,0.201),vec3(0.313,0.292,0.177),silt);
	river += vec3(0.016,0.012,-0.008)*curl.y+vec3(0.016,0.026,0.029)*wave.y;
	vec2 slope = wave*vec2(0.093,0.078)*mix(0.48,1.0,depth);
	vec3 normal = normalize(vec3(slope.x,1.0,slope.y));
	vec3 sight = normalize(CAMERA_POSITION_WORLD - wp);
	vec3 refl = reflect(-sight,normal);
	vec2 reflected_uv = vec2(0.5 + atan(refl.x,-refl.z)/TAU, acos(clamp(abs(refl.y),0.0,1.0))/PI);
	vec3 sky = textureLod(dome,reflected_uv,2.1+wide).rgb;
	float fresnel = pow(1.0-clamp(dot(sight,normal),0.0,1.0),3.0);
	float sun = pow(clamp(dot(refl,sun_axis),0.0,1.0),mix(215.0,97.0,wide))*(1.0-0.6*wide);
	// Reproject the existing survey profile without a screen copy or a
	// second scene pass. Fade grazing, upstream rays before changing banks.
	float side = (refl.z>0.0) ? 0.75 : 0.25;
	float opposite = textureLod(bank_profile,vec2(uv.x/1281.0+0.5,side),0.0).r*128.0-64.0;
	float inv_z = sign(refl.z)/max(0.034,abs(refl.z));
	float d = clamp((opposite-uv.y)*inv_z,0.0,146.0);
	float sx = uv.x+refl.x*d+wave.x*1.12;
	vec4 profile = textureLod(bank_profile,vec2(sx/1281.0+0.5,side),0.0);
	d = clamp((profile.r*128.0-64.0-uv.y)*inv_z,0.0,146.0);
	float elevation = max(refl.y,0.0)*(d+14.0)+wave.y*0.76;
	float veil = smoothstep(0.03,0.12,abs(refl.z))*(1.0-smoothstep(105.0,143.0,d));
	veil *= smoothstep(0.0,0.8,d);
	float canopy = 1.0-smoothstep(profile.b*32.0-1.24,profile.b*32.0+1.4,elevation);
	float shore = 1.0-smoothstep(profile.g*32.0-1.09,profile.g*32.0+0.94,elevation);
	vec3 trees = mix(vec3(0.306,0.311,0.272),vec3(0.197,0.238,0.151),profile.a);
	sky = mix(sky,trees,canopy*veil*0.83);
	sky = mix(sky,vec3(0.319,0.323,0.239),shore*veil*0.82);

	float steel = 0.0;
	float deck = 0.0;
	if (refl.y>0.0 && abs(wp.x)<157.0) {
		float t = 2.61/max(refl.y,0.001);
		deck = deck_at(uv+refl.xz*t,0.12+0.004*t+0.57*footprint)*(1.0-smoothstep(116.0,146.0,t));
		steel = max(truss_at(wp,refl,-8.68,footprint),truss_at(wp,refl,8.68,footprint));
	}
	sky = mix(sky,vec3(0.167,0.169,0.151),steel*0.94);
	sky = mix(sky,vec3(0.104,0.127,0.123),deck*0.94);
	float shelter = deck_at(uv,1.7);
	float shadow = deck_at(uv+sun_axis.xz*(3.25/max(sun_axis.y,0.1)),1.12);
	float froth = (1.0-smoothstep(0.045,0.22,-h+0.092*wave.x))*smoothstep(0.15,0.51,wave.y);
	vec3 tone = mix(river,sky,(0.27+0.51*fresnel)*mix(0.44,1.0,depth));
	tone += vec3(0.21,0.24,0.19)*froth*smoothstep(0.0,0.04,-h);
	tone += vec3(1.0,0.832,0.59)*sun*0.57*(1.0-max(deck,steel))*(1.0-shadow);
	ALBEDO = tone*(1.0-0.19*shelter-0.17*shadow);
}
