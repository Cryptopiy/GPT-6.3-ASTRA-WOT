shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled, depth_draw_never, fog_disabled, blend_add;
uniform sampler2D zmap : hint_depth_texture, filter_nearest, repeat_disable;
uniform float power;
varying vec3 source;
void vertex(){
	source=(MODELVIEW_MATRIX*vec4(0.,0.,0.,1.)).xyz;
	POSITION=vec4(VERTEX.xy,1.,1.);
}
void fragment(){
	float z=textureLod(zmap,SCREEN_UV,0.).r;
	#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		vec3 ndc=vec3(SCREEN_UV,z)*2.-1.;
	#else
		vec3 ndc=vec3(SCREEN_UV*2.-1.,z);
	#endif
	vec4 q=INV_PROJECTION_MATRIX*vec4(ndc,1.);
	vec3 pos=q.xyz/max(q.w,.000001);
	vec3 vec=source-pos;
	vec3 surf=cross(dFdx(pos),dFdy(pos));
	float r2=dot(vec,vec);
	float n_dot_l=abs(dot(surf,vec))*inversesqrt(max(dot(surf,surf)*r2,1e-12));
	float glow=power*(1.-smoothstep(40.,225.,r2))*(.21+.79*min(n_dot_l,1.))/(2.5+r2);
	ALBEDO=vec3(1.,.54,.175)*min(.83,glow);
	ALPHA=step(.000001,z);
}
