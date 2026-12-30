shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2DArray tile : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray grain : filter_linear_mipmap, repeat_enable;
varying flat float surface;
varying vec3 point;
varying flat vec3 dims;
void vertex(){
	dims=INSTANCE_CUSTOM.xyz;
	point=VERTEX*dims;
	surface=INSTANCE_CUSTOM.a;
}
void fragment(){
	float id=floor(surface+.5);
	vec3 v=point+.5*dims;
	bool roof=id>=7. && id<=9.;
	bool horizontal=dims.y<max(dims.x,dims.z) && dims.y<.3;
	vec2 coords=vec2(v.x+v.z,v.y);
	if(horizontal)coords=dims.x>dims.z?vec2(v.z+v.y,v.x):vec2(v.x+v.y,v.z);
	if(roof)coords=vec2(v.x,v.z+v.y);
	vec3 uvw=vec3(coords/(roof?3.25:2.58),id);
	vec3 paint=pow(max(texture(tile,uvw).rgb,vec3(.0001)),vec3(.87));
	vec3 patina=mix(vec3(.87),COLOR.rgb,.17);
	vec4 grain_sample=texture(grain,uvw);
	float light=roof?.73:.92;
	vec3 tone=paint*patina*light;
	ALBEDO=tone;
	EMISSION=tone*.14;
	NORMAL_MAP=vec3(grain_sample.rg,1.);
	NORMAL_MAP_DEPTH=roof?.38:.64;
	ROUGHNESS=max(.78,grain_sample.b);
	METALLIC=grain_sample.a*.2;
}
