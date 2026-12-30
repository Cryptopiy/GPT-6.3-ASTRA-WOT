shader_type spatial;
render_mode cull_disabled, depth_draw_never, blend_mix;

uniform sampler2DArray residue : filter_linear_mipmap, repeat_disable;
varying vec4 wear;

void vertex(){
	wear = INSTANCE_CUSTOM;
}

void fragment(){
	vec4 fleck = texture(residue,vec3(UV,round(wear.r)));
	if(fleck.a*wear.b<0.025) { discard; }
	ALBEDO = fleck.rgb * wear.g;
	ALPHA = fleck.a*wear.b;
	ROUGHNESS = 0.55;
	SPECULAR = 0.24;
}
