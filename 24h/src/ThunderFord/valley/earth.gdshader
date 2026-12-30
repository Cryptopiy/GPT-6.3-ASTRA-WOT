shader_type spatial;
render_mode cull_disabled;

uniform sampler2D contours : filter_linear, repeat_disable;
uniform sampler2D field : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D harvest : filter_linear_mipmap, repeat_disable;
uniform sampler2DArray loam : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray furrows : filter_linear_mipmap, repeat_enable;
uniform sampler2D pressed : filter_linear, repeat_disable;
uniform vec2 impression_center;
uniform float impression_size = 160.0;
uniform vec4 ink_box = vec4(0.0,0.0,680.0,680.0);
uniform float detail_range = 139.0;
uniform float contact_range = 76.0;
varying vec2 land;
varying vec3 slope;
varying vec2 patches;

void vertex() {
	land = (MODEL_MATRIX*vec4(VERTEX,1.0)).xz;
	ivec2 cell = clamp(ivec2(round(land + vec2(640.0))),ivec2(0),ivec2(1280));
	vec4 encoded = texelFetch(contours, cell, 0);
	VERTEX.y += dot(encoded.rg,vec2(65280.0,255.0))/900.0-8.0;
	slope = vec3((encoded.b-0.5)*2.83333,1.0,(encoded.a-0.5)*2.83333);
	NORMAL = normalize(slope);
	// Broad lighting shared with the groves. Even the 8 m LOD samples
	// these wavelengths well. The patch phase never follows the camera.
	patches = sin(vec2(dot(land,vec2(0.028,0.016)),dot(land,vec2(-0.013,0.043)))
		+ VERTEX.y*vec2(0.063,-0.039));
}

void fragment() {
	float distance_m = length(VERTEX);
	vec2 footprint = fwidth(land);
	float grazing = smoothstep(0.075,0.55,max(footprint.x,footprint.y));
	vec2 coord = land/1280.0;
	vec4 base = texture(field, coord*(2560.0/2561.0)+0.5);
	vec4 parcel = texture(harvest,coord*(1280.0/1281.0)+0.5);
	float track = smoothstep(0.09,0.62,base.a);
	float wet = smoothstep(0.599,1.0,base.a);
	float crop = smoothstep(0.23,0.59,parcel.r);
	float shade = mix(1.0,parcel.a,smoothstep(contact_range*0.42,contact_range,distance_m));
	vec3 tone = base.rgb;
	float sunbreak = dot(patches,vec2(0.62,0.38));
	float open_ground = (1.0-track)*smoothstep(0.035,0.43,parcel.g+crop);
	float gold = open_ground*(0.57*patches.y+0.43*patches.x*patches.y);
	tone *= vec3(1.0)+sunbreak*vec3(0.088,0.068,0.038)+gold*vec3(0.089,0.021,-0.068);
	// Cool the lit ground progressively towards the foot of the outer
	// hills. Leave scene fog, sight distance and depth writes untouched.
	float basin = smoothstep(190.0,620.0,distance_m+sunbreak*71.0);
	tone *= vec3(1.0)-basin*vec3(0.123,0.102,0.03);
	float roughness = 0.89 - 0.21*track - 0.23*parcel.b;
	vec3 n = slope;
	float contact = 0.0;
	if (distance_m<66.0 && all(lessThanEqual(abs(land-ink_box.xy),ink_box.zw))) {
		vec2 stamp_uv = (land-impression_center)/impression_size+0.5;
		contact = texture(pressed,stamp_uv).r*(1.0-smoothstep(47.0,66.0,distance_m));
	}
	// Carry just the broad rotated soil sample through the middle distance.
	// The two sampling grids drift against each other in world space.
	float big = 0.51;
	if (distance_m<detail_range*2.15) {
		vec2 tilted = vec2(0.835*land.x-0.55*land.y,0.55*land.x+0.835*land.y);
		big = texture(loam,vec3(tilted*0.054+patches*0.19,0.0)).r;
		float mid = smoothstep(18.0,63.0,distance_m)*(1.0-smoothstep(detail_range,detail_range*2.15,distance_m));
		tone *= 1.0+clamp(big-0.51,-0.24,0.24)*mid*(0.14+0.37*open_ground);
	}
	if (distance_m<detail_range) {
		float close = 1.0 - smoothstep(detail_range*0.54,detail_range,distance_m);
		float patch = (track>0.51) ? 0.0 : ((crop>0.61) ? 2.0 : 1.0);
		// Bend only the repeating grain. The survey, wheel ruts, crop
		// masks and pressure still sample their exact world coordinates.
		vec2 drift = sin(vec2(dot(land,vec2(0.371,0.219)),
			dot(land,vec2(-0.267,0.435)))+patches*1.83);
		vec3 uvw = vec3(land*0.224+patches.yx*0.32+drift*0.162,patch);
		vec3 chips = texture(loam,uvw,0.32*grazing).rgb;
		vec4 micro = texture(furrows,uvw,0.51*grazing);
		float coeff = smoothstep(0.0,0.76,wet);
		wet = clamp(wet + close*coeff*(big-0.51)*0.95,0.0,1.0);
		float soften = 0.31*grazing;
		tone *= mix(vec3(1.0),chips*(1.57-soften) + vec3(0.115+(0.324+soften)*big),close);
		n.xz += close*close*(micro.rg-0.5)*vec2(0.72,-0.72)*(1.0-0.83*wet)*(1.0-0.58*grazing);
		roughness += close*(micro.b-0.735)*0.41;
	}
	// The pressed turf remains readable between the blades and where the
	// cards give way to the distant parcel. Keep specular off the cleats.
	tone *= mix(vec3(1.0),vec3(0.88,0.79,0.74),contact*(1.0-0.62*track));
	NORMAL = normalize(mat3(VIEW_MATRIX)*n);
	float glancing = pow(1.0-clamp(dot(VIEW,NORMAL),0.0,1.0),3.0);
	ALBEDO = tone*shade*(1.0-0.238*wet)*mix(0.79,0.92,track);
	SPECULAR = mix(0.204,0.255,wet)*(1.0-0.38*contact);
	ROUGHNESS = mix(clamp(roughness,0.39,1.0),0.46+0.12*contact,wet);
	EMISSION = vec3(0.119,0.143,0.171)*glancing*wet*(1.0-0.48*contact);
}
