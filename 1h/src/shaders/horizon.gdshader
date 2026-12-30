shader_type spatial;
render_mode unshaded,cull_disabled,fog_disabled;
uniform sampler2D grain:filter_linear_mipmap,repeat_enable;
varying vec3 p;
varying vec3 tint;
void vertex(){p=VERTEX;tint=COLOR.rgb;}
void fragment(){
	vec2 uv=p.xz*.0043;
	vec4 a=texture(grain,uv);
	vec4 b=texture(grain,p.xz*.055);
	float haze=smoothstep(263.,692.,length(p.xz));
	vec3 col=tint*mix(.66+a.g*.42+b.r*.151,.97,haze);
	vec3 edge = mix(col,vec3(.692,.737,.784),.16+.41*haze);
	ALBEDO=OUTPUT_IS_SRGB?edge:pow(edge,vec3(2.2));
}
