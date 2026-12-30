shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2D pattern: repeat_enable,filter_linear_mipmap_anisotropic;
varying vec3 local;
varying vec3 surface;
varying vec3 wp;
varying vec4 color;
void vertex(){
	local=VERTEX;
	wp=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	surface=NORMAL;
	color=COLOR;
}
float line(float v,float w){
	float val=abs(fract(v+0.5)-0.5);
	float aa=max(fwidth(v)*0.69,0.002);
	return 1.0-smoothstep(w-aa,w+aa,val);
}
void fragment(){
	float mat=color.a;
	vec3 base=color.rgb;
	vec3 n=abs(surface);
	vec2 uv=n.y>0.62 ? local.xz:(n.x>n.z?local.zy:local.xy);
	vec2 seed = vec2(wp.x+wp.z*.3,wp.y+.31*wp.z);
	vec4 a=texture(pattern,uv*.178);
	vec4 b=texture(pattern,uv*.042+0.212);
	vec4 large=texture(pattern,seed*.021);
	float occ=clamp(0.68+local.y*.242,0.57,1.0);
	float wash=clamp(.28-0.30*local.y+.23*large.b,0.,.29);
	base*=.64+a.r*.415+large.g*.24+b.a*.074;
	float rough=.86;
	if (mat<.19){
		base*=1.-smoothstep(.59,.79,b.g+a.r*.25)*.218;
		base=mix(base,vec3(.47,.39,.32),wash);
	} else if (mat<.29){
		base*=.61+.37*a.b+.28*b.r+.11*a.a;
		if (mat<.25){
			float row=uv.y*3.85;
			float grid=max(line(row,.036),line(uv.x*1.69+floor(row)*.5,.022));
			base*=1.-grid*.27;
		}
		base=mix(base,vec3(.22,.23,.14),smoothstep(.61,.819,b.g)*.41);
	} else if (mat<.41) {
		vec2 w=vec2(uv.x*.085,uv.y*.637);
		base*=.604+.48*texture(pattern,w*1.17).b+.24*a.g+.132*b.a;
		base*=1.0-line(uv.x*5.7,.027)*.165;
	} else if (mat<.51){
		vec2 tile=vec2(uv.x*3.4,uv.y*3.8);
		float grid=max(line(tile.y,.055),line(tile.x+floor(tile.y)*.5,.031));
		base*=.79+sin(tile.y*6.283)*.062+.29*a.g+.228*b.r-.27*grid;
		rough=.78;
	} else if (mat>.75){
		float reflectivity=pow(1.0-max(dot(normalize(NORMAL),normalize(VIEW)),0.),3.);
		base=mix(base,vec3(.53,.635,.68),.14+.51*reflectivity);
		rough=.276;
	} else {
		rough=.639;
	}
	base*=mix(1.,.77,clamp(-surface.y,0.,1.));
	base*=mix(1.,occ,1.-smoothstep(.3,.5,mat));
	ALBEDO=OUTPUT_IS_SRGB?base:pow(max(base,vec3(0.0)),vec3(2.2));
	ROUGHNESS=rough;
	SPECULAR=.24;
}
