shader_type spatial;
render_mode cull_disabled,depth_draw_never,blend_mix,diffuse_burley,specular_disabled;
uniform sampler2D field : repeat_enable, filter_linear_mipmap;
varying vec3 p;
void vertex(){p=VERTEX;}
void fragment(){
	vec4 a=texture(field,p.xz*.74);
	float edge=1.-smoothstep(.28,.52,abs(UV.x-.5)+.11*(a.r-.5));
	float tread=.79+.22*smoothstep(.14,.23,abs(fract(UV.y*4.5)-.5));
	ALBEDO=vec3(.226,.182,.138)*(.56+a.r*.66);
	ALPHA=edge*tread*COLOR.a*(.73+a.b*.25);
	ROUGHNESS=.79;
}
