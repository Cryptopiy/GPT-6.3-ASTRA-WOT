shader_type sky;
uniform sampler2D clouds : repeat_enable,filter_linear_mipmap;
uniform vec3 sun_dir=vec3(-.59,.54,-.601);
uniform vec3 high=vec3(.168,.297,.489);
uniform vec3 lower=vec3(.648,.713,.775);
uniform vec3 sunlight=vec3(1.,.829,.583);
uniform float density=.543;
void sky(){
	vec3 d=normalize(EYEDIR);
	float h=max(0.,d.y);
	float cosine=clamp(dot(sun_dir,d),0.,1.);
	vec3 base=mix(lower,high,pow(clamp(h*1.57,0.,1.),.519));
	base+=sunlight*(.053*pow(cosine,6.)+.22*pow(cosine,227.)+.64*pow(cosine,1700.));
	vec2 st=d.xz/max(d.y+.064,.063)*vec2(.052,.076)+vec2(.2037,.2781);
	vec4 a=texture(clouds,st);
	vec4 b=texture(clouds,st*2.6+.741);
	vec4 c=texture(clouds,st*5.8-.46);
	vec4 edge=texture(clouds,st+sun_dir.xz*.008);
	float depth=.598*a.g+.26*a.r+.194*b.r+.076*c.g;
	float diff=clamp((a.g-edge.g)*2.,-.24,.21);
	float opac=smoothstep(density-.054,density+.21,depth);
	vec3 cloud=mix(vec3(.901,.898,.839),vec3(.467,.533,.613),smoothstep(.49,.91,depth));
	cloud+=diff*.27+sunlight*pow(cosine,9.)*.261;
	cloud+=vec3(.101)*smoothstep(.684,.876,b.g);
	base=mix(base,cloud,opac*smoothstep(.0,.126,h));
	base+=sunlight*(.172*pow(cosine,26.)+.61*pow(cosine,556.)+smoothstep(.99948,.9998,cosine)*2.165)*(1.0-opac*.69);
	base=mix(lower,base,smoothstep(-.02,.09,d.y));
	COLOR=base;
}
