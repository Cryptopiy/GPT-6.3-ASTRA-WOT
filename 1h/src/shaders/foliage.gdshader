shader_type spatial;
render_mode cull_disabled,diffuse_lambert_wrap,specular_disabled;
uniform sampler2D wear : repeat_disable,filter_linear;
uniform sampler2D mask_tex:filter_linear_mipmap,repeat_disable;
uniform float wind=1.0;
uniform float blades=0.0;
uniform float sway=.05;
uniform vec4 vehicle_base=vec4(500.,500.,0.,-1.);
uniform float end_distance=300.;
varying vec3 pigment;
varying vec3 wp;
varying float viewer_distance;
void vertex(){
	wp=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	viewer_distance=length(CAMERA_POSITION_WORLD.xz-wp.xz);
	float breeze=sin(dot(wp.xz,vec2(.75,.42))+TIME*1.78);
	float wobble=(breeze+.44*sin(3.1*TIME+.87*wp.x+.68*wp.y));
	float weight=mix(.42+.49*(1.0-UV.y),1.0-UV.y,blades);
	VERTEX.x+=wobble*sway*weight*wind;
	VERTEX.z+=sway*.47*weight*wind*sin(wp.y*1.7+TIME*1.36);
	pigment=COLOR.rgb;
	if (blades>.5) {
		float fade=1.-smoothstep(end_distance*.75,end_distance,viewer_distance);
		vec2 relative=wp.xz-vehicle_base.xy;
		vec2 local=vec2(dot(relative,vec2(-vehicle_base.w,vehicle_base.z)),dot(relative,vehicle_base.zw));
		float pressure=1.-smoothstep(0.,.66,length(max(abs(local)-vec2(1.33,2.37),vec2(0.))));
		vec4 marks=textureLod(wear,(MODEL_MATRIX[3].xz/1024.)+.5,0.);
		float bent=max(pressure,marks.r);
		vec2 gravity=marks.ba*2.-1.;
		vec3 bend=transpose(mat3(MODEL_MATRIX))*vec3(gravity.x,0.,gravity.y);
		VERTEX.xz+=bend.xz*marks.r*VERTEX.y*.91;
		VERTEX.y=VERTEX.y*fade*(1.-.965*bent)-.14*(1.-fade)-.03*bent-.47*marks.g;
		pigment*=1.-marks.g*.76-marks.r*.095;
	}
	NORMAL=normalize(NORMAL+vec3(0.,.39,0.));
}
void fragment(){
	vec4 a=texture(mask_tex,UV);
	float basecut=mix(.292,.153,smoothstep(12.,93.,viewer_distance));
	ALPHA=a.a;
	ALPHA_SCISSOR_THRESHOLD=basecut;
	float tint=.883+.109*sin(wp.x*.54+wp.z*.51)+.058*sin(wp.z*1.92+wp.x*.39);
	vec3 rgb=pigment*(.43+a.rgb*.92)*tint;
	rgb*=1.0-blades*.18*UV.y;
	ALBEDO=OUTPUT_IS_SRGB?rgb:pow(max(rgb,vec3(0.0)),vec3(2.2));
	EMISSION=ALBEDO*mix(.12,.05,blades);
	ROUGHNESS=.956;
}
