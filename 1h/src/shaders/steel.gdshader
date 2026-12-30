shader_type spatial;
render_mode diffuse_burley,specular_schlick_ggx;
uniform sampler2D grain : repeat_enable,filter_linear_mipmap_anisotropic;
uniform float burnt=0.0;
uniform float patina=1.0;
uniform float body_y=0.0;
uniform float paint_seed=0.0;
uniform float side=0.0;
uniform float hit=0.0;
varying vec3 pos;
varying vec3 face;
varying vec4 tones;
void vertex(){
	pos=VERTEX;
	face=NORMAL;
	tones=COLOR;
}
void fragment(){
	vec2 p = (abs(face.y)>0.61 ? pos.xz : (abs(face.z)>abs(face.x)?pos.xy:pos.zy)) + vec2(paint_seed,paint_seed*0.8);
	vec4 g=texture(grain,p*0.31);
	vec4 h=texture(grain,p*0.14+0.43);
	vec4 f=texture(grain,UV*1.9);
	vec3 paint=tones.rgb;
	float y=pos.y+body_y;
	float light=clamp(dot(paint,vec3(0.30,0.59,0.11)),0.0,1.0);
	float scratch=clamp((g.b*.77+f.b*0.42)*patina,0.0,1.0);
	float cast=1.0-smoothstep(0.015,0.085,abs(tones.a-0.52));
	float steel=smoothstep(0.5,0.8,tones.a);
	float field=0.5*g.g+0.5*h.g;
	float mask=smoothstep(0.409,0.506,field+0.073*sin(6.0*p.y+3.5*p.x));
	vec3 shade=mix(vec3(0.68,0.70,0.58),vec3(0.74,0.615,0.485),side);
	paint*=mix(vec3(1.0),shade,mask*cast*patina);
	float dirt=clamp((1.07-y)*0.74+g.r*0.56+f.r*0.33-0.34,0.,0.84)*patina;
	paint=mix(paint,vec3(.282,.227,.158)*(0.54+g.r*0.76),dirt);
	paint*=0.762+g.r*.112+f.r*.091+h.g*.168;
	paint=mix(paint,vec3(.54,.503,.416),scratch*mix(.35,.62,steel));
	paint*=1.0-0.24*max(0.,-face.y);
	paint*=1.0-0.26*(1.-smoothstep(-.12,.38,y));
	paint=mix(paint,vec3(.094,.083,.076)*(g.r+0.42),burnt*.86);
	ALBEDO=OUTPUT_IS_SRGB?paint:pow(max(paint,vec3(0.0)),vec3(2.2));
	METALLIC=clamp((.13+.3*steel+.19*scratch)*(1.-dirt),.04,.62);
	ROUGHNESS=clamp(.775-0.21*steel+0.128*(g.r-.5)+.135*dirt-.14*scratch,.33,.94);
	SPECULAR=.34+light*.16;
	EMISSION=vec3(.6,.26,.08)*hit*.08;
}
