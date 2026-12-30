shader_type spatial;
render_mode cull_disabled,diffuse_burley,specular_schlick_ggx;
uniform sampler2D current : repeat_enable, filter_linear_mipmap;
uniform vec4 vehicle_base=vec4(-600.,-600.,0.,-1.);
uniform float speed=0.;
uniform vec3 ripple=vec3(0.,0.,10.);
varying vec2 world;
void vertex(){
	world=VERTEX.xz;
}
void fragment(){
	vec2 t=vec2(TIME*.051,TIME*.008);
	vec3 swell=texture(current,world*vec2(.034,.083)-t).rgb;
	vec3 grain=texture(current,world*vec2(.17,.378)+t.yx*1.41).rgb;
	vec3 glint=texture(current,world*vec2(.276,.752)-t*2.28).rgb;
	float edge=smoothstep(.34,1.,abs(UV.y)+.139*(grain.g-.5));
	vec2 d=world-vehicle_base.xy;
	vec2 body=vec2(dot(d,vec2(-vehicle_base.w,vehicle_base.z)),dot(d,vehicle_base.zw));
	float off=length(max(vec2(0.),abs(body)-vec2(1.47,2.343)));
	float energy=(1.-smoothstep(.08,3.8,off))*smoothstep(.08,4.5,speed);
	float ripples=sin(off*8.-TIME*5.4+grain.r*6.);
	vec2 dist=(swell.rg-.5)*.219+(grain.gb-.5)*.187+(glint.gb-.5)*.125;
	dist+=energy*ripples*normalize(d+vec2(.002,.002))*.22;
	vec2 offset=world-ripple.xy;
	float crest=length(offset)-ripple.z*3.57;
	float wave=(1.-smoothstep(.1,1.7,abs(crest)))*(1.-smoothstep(.17,2.96,ripple.z));
	dist+=normalize(offset+vec2(.021))*cos(crest*7.1)*wave*.209;
	vec3 n=normalize(mat3(VIEW_MATRIX)*vec3(dist.x,1.,dist.y));
	float f=pow(1.-clamp(dot(n,VIEW),0.,1.),3.4);
	vec3 deep=mix(vec3(.19,.297,.294),vec3(.362,.377,.287),edge);
	deep*=.72+swell.g*.44+grain.g*.087;
	float foam=smoothstep(.62,.79,.47*grain.g+.52*glint.g+.162*ripples)*energy;
	foam=max(foam,wave*smoothstep(.46,.95,cos(crest*7.1))*.624);
	vec3 rgb=mix(deep,vec3(.561,.656,.699),.73*f+.082);
	rgb=mix(rgb,vec3(.769,.791,.714),foam*.829);
	ALBEDO=OUTPUT_IS_SRGB?rgb:pow(max(rgb,vec3(0.)),vec3(2.2));
	ROUGHNESS=.238+.25*foam+.094*edge;
	SPECULAR=.59;
	NORMAL=n;
}
