shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;
uniform vec3 glint : source_color = vec3(0.48,0.68,0.66);
uniform float lift=0.;
void fragment(){
	vec3 n=normalize(NORMAL);
	float shine=pow(1.-clamp(dot(n,VIEW),0.,1.),1.8);
	float surface=dot(n,normalize(vec3(-.51,.78,.36)))*.5+.5;
	float engraved=0.5+0.5*sin((FRAGCOORD.x-FRAGCOORD.y)*1.37);
	vec3 color=glint*(0.12+0.47*surface+0.65*shine+lift+engraved*.037);
	ALBEDO=color+vec3(.031,.043,.042);
}
