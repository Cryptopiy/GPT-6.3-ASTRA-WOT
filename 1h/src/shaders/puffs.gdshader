shader_type spatial;
render_mode unshaded,cull_disabled,depth_draw_never,blend_mix;
uniform sampler2D field:filter_linear_mipmap,repeat_enable;
varying vec4 tint;
varying vec4 params;
void vertex(){
	vec3 centre=MODEL_MATRIX[3].xyz;
	vec3 h=normalize(INV_VIEW_MATRIX[0].xyz);
	vec3 v=normalize(INV_VIEW_MATRIX[1].xyz);
	vec2 q=VERTEX.xy;
	float a=INSTANCE_CUSTOM.x;
	mat2 spin=mat2(vec2(cos(a),sin(a)),vec2(-sin(a),cos(a)));
	vec2 span=vec2(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[1].xyz));
	q=spin*(q*span);
	vec3 p=centre+h*q.x+v*q.y;
	POSITION=PROJECTION_MATRIX*VIEW_MATRIX*vec4(p,1.0);
	tint=COLOR;
	params=INSTANCE_CUSTOM;
}
void fragment(){
	vec2 p=UV-.5;
	float radius=dot(p,p);
	vec2 st=UV*.33+params.yz;
	vec4 a=texture(field,st);
	float shape=1.0-smoothstep(.018,.241,radius+.133*(a.g-.5)+.101*(a.r-.54));
	float glow=params.w;
	float core=1.-smoothstep(.0,.139,radius);
	float alpha=mix(shape*(.5+a.g*.5),core,glow*.781);
	vec3 base=tint.rgb*(.58+a.g*.56+a.r*.219);
	base=mix(base,tint.rgb*1.48+vec3(1.,.42,.11)*core,glow);
	ALBEDO=base;
	ALPHA=tint.a*alpha;
}
