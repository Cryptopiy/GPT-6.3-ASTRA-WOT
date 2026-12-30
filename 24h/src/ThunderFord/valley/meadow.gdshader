shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, specular_disabled;

uniform sampler2D contours : filter_linear, repeat_disable;
uniform sampler2D harvest : filter_linear, repeat_disable;
uniform sampler2D pressed : filter_linear, repeat_disable;
uniform sampler2DArray canopy : filter_linear_mipmap, repeat_disable;
uniform vec2 impression_center;
uniform float impression_size = 160.0;
uniform vec4 ink_box = vec4(0.0,0.0,680.0,680.0);
uniform float dense_range = 23.0;
uniform float stray_range = 49.0;
varying float variety;
varying float lightness;
varying vec3 up;
varying float density;
varying float card_seed;
varying vec2 blade_root;
varying float minify;
varying float near_ink;

// Place the anchor on the same survey triangle as the tread, even on
// a sloped bank where rounding to the nearest metre leaves roots in air.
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
	vec2 anchor = (MODEL_MATRIX*vec4(VERTEX.x,0.0,VERTEX.z,1.0)).xz;
	float local_seed = fract(COLOR.a+INSTANCE_CUSTOM.r);
	float choice = fract(COLOR.b+INSTANCE_CUSTOM.g);
	bool sparse = INSTANCE_CUSTOM.b>0.5;
	float dist = distance(anchor,CAMERA_POSITION_WORLD.xz);
	float limit = sparse ? stray_range : dense_range;
	// Every tuft has a fixed transition distance. No frame, screen or
	// camera-bearing noise, and the outer layer already exists up close.
	float end_m = limit*mix(0.86,1.0,choice);
	// Vertices start coincident at the anchor. Outside the radius leave
	// them there, skipping all terrain, pressure and wind work.
	vec4 field = vec4(0.0);
	if (dist<end_m) { field = textureLod(harvest,anchor/1281.0+vec2(0.5),0.0); }
	float edge = 1.0-smoothstep((sparse ? 0.64 : 0.56)*end_m,end_m,dist);
	float coverage = smoothstep(choice-0.21,choice+0.21,field.g*1.84)*smoothstep(0.0,0.15,field.g);
	density = sqrt(edge)*coverage;
	// Even opaque texels cannot pass the minimum alpha cut below this
	// density. The entire tuft can stay degenerate, without terrain reads.
	if (density>=0.25+0.084*local_seed) {
		vec4 terrain = survey(anchor);
		vec2 stamp_uv = (anchor-impression_center)/impression_size+0.5;
		float height_m = dot(terrain.rg,vec2(65280.0,255.0))/900.0-8.0;
		float size_m = mix(0.31,0.67,COLOR.g);
		float span_m = mix(0.55,1.12,COLOR.r);
		variety = (local_seed<0.48) ? 13.0 : 14.0;
		if (field.r>0.46) {
			variety = (local_seed<0.62) ? 15.0 : 21.0;
			size_m *= 1.14;
			if (field.r>0.79 && local_seed>0.88) {
				variety = 20.0;
				size_m *= 1.83;
				span_m *= 1.44;
			}
		} else if (field.b>0.39 && height_m<1.43) {
			variety = 16.0;
			size_m *= 1.84;
		} else if (local_seed>0.917) {
			variety = (field.r>0.14 || local_seed>0.99) ? 18.0 : 17.0;
			size_m *= 0.96;
		}
		if (sparse) {
			span_m *= 1.21;
			size_m *= 1.07;
		}
		float sway = sin(TIME*1.781 + dot(anchor,vec2(0.61,0.31)))*0.113;
		sway += sin(TIME*2.8 + dot(anchor,vec2(-0.9,0.47)))*0.048;
		minify = smoothstep(8.0,42.0,dist);
		sway *= 1.0-0.68*minify;
		float lift = 1.0-UV.y;
		vec2 offset = UV2*span_m*edge*smoothstep(0.0,0.38,coverage);
		vec2 tilt = (mat3(MODEL_MATRIX)*vec3(offset.x,0.0,offset.y)).xz;
		blade_root = stamp_uv+tilt/impression_size;
		vec3 contact = vec3(0.0);
		near_ink = 0.0;
		if (all(lessThanEqual(abs(anchor-ink_box.xy),ink_box.zw))) {
			near_ink = 1.0;
			contact = textureLod(pressed,stamp_uv,0.0).rgb;
			vec3 outer = textureLod(pressed,blade_root,0.0).rgb;
			if (outer.r>contact.r) { contact = mix(contact,outer,0.78); }
		}
		float pushed = contact.r;
		// The patch rotates in quarter turns. Both wind and track lay are
		// world vectors, so convert them back to the local card frame once.
		vec2 bend = (contact.gb*2.0-contact.rr)*0.55;
		bend += vec2(1.0,0.33)*sway*(1.0-pushed);
		bend *= lift*size_m*edge*coverage;
		vec2 local_bend = (transpose(mat3(MODEL_MATRIX))*vec3(bend.x,0.0,bend.y)).xz;
		lightness = mix(0.87,1.13,lift)*mix(0.81,1.08,field.a)*mix(0.83,1.11,COLOR.g);
		lightness *= 1.0-pushed*0.21;
		VERTEX.y = height_m - 0.057 - dot(tilt+bend,(terrain.ba-0.5)*2.833);
		VERTEX.y += size_m*lift*edge*coverage*(1.0-pushed*0.91);
		VERTEX.xz += offset + local_bend;
		up = mat3(VIEW_MATRIX)*vec3(0.0,1.0,0.0);
		card_seed = local_seed;
	}
}

void fragment() {
	vec4 grass = texture(canopy,vec3(UV,floor(variety+0.5)),mix(-0.55,0.065,minify));
	// Break up the rectangle on the sides and at the tips. This envelope
	// stays on the blades, including when the view crosses a patch boundary.
	float seed = card_seed*TAU;
	float lift = 1.0-UV.y;
	float cutoff = 0.25 + 0.14*smoothstep(0.45,0.97,UV.y) + 0.084*card_seed;
	if (grass.a*density<cutoff) { discard; }
	float side = min(UV.x,1.0-UV.x);
	float fringe = sin(UV.y*15.0+seed+UV.x*4.2)*0.032;
	fringe += sin(UV.y*28.0-seed+UV.x*9.0)*0.018;
	float rim = 0.055 + lift*lift*0.095 + fringe;
	float feather = smoothstep(rim-0.05,rim+0.11,side);
	float tips = 0.055 + 0.039*sin(UV.x*42.0+seed) + 0.03*sin(UV.x*71.0-seed);
	feather *= smoothstep(tips-0.05,tips+0.055,UV.y);
	float root = 0.5+0.5*sin(UV.x*87.0+seed+2.7*sin(UV.x*25.7));
	feather *= mix(0.32+0.68*root,1.0,smoothstep(0.04,0.29,lift));
	if (grass.a*feather*density<cutoff) { discard; }
	// A wide card can straddle the edge of a shoe. Clip only the tips
	// rooted in compressed earth, keeping the blades between the tracks.
	if (near_ink>0.5) {
		float crushed = textureLod(pressed,blade_root,0.0).r;
		if (lift*crushed>0.19+0.1*card_seed) { discard; }
	}
	vec3 pigment = grass.rgb * lightness;
	vec3 facing = FRONT_FACING ? NORMAL : -NORMAL;
	NORMAL = normalize(up*0.96 + facing*0.16*abs(dot(facing,VIEW)));
	ALBEDO = pigment;
	EMISSION = pigment*vec3(0.091,0.105,0.072);
	ROUGHNESS = 0.99;
}
