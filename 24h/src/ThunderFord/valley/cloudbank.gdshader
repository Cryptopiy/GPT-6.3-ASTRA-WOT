shader_type sky;

uniform sampler2D dome : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 sun_axis = vec3(-0.749,0.48,-0.46);

void sky() {
	vec2 uv = vec2(0.5 + atan(EYEDIR.x,-EYEDIR.z)/TAU, acos(clamp(EYEDIR.y,-1.0,1.0))/PI);
	vec3 sunlight = vec3(1.0,0.94,0.78);
	float glare = max(dot(EYEDIR,normalize(sun_axis)),0.0);
	vec3 tone = texture(dome,uv).rgb;
	COLOR = tone + sunlight*(pow(glare,480.0)*0.12 + smoothstep(0.999927,0.999966,glare)*1.28);
}
