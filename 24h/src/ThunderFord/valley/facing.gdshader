shader_type spatial;

uniform sampler2DArray tile : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray grain : filter_linear_mipmap, repeat_enable;
uniform float relief_distance = 78.0;
varying vec3 patina;
varying float surface_id;
varying float height_band;
varying float roof_age;

void vertex() {
	patina = clamp(COLOR.rgb,vec3(0.68),vec3(1.0)) * clamp(INSTANCE_CUSTOM.rgb,vec3(0.82),vec3(1.13));
	surface_id = UV2.x;
	height_band = VERTEX.y;
	roof_age = fract(INSTANCE_CUSTOM.a*0.381966);
}

void fragment() {
	float distance_m = length(VERTEX);
	float id = floor(surface_id + 0.5);
	vec3 uvw = vec3(UV,id);
	vec3 sample_rgb = texture(tile,uvw).rgb;
	vec3 tint = pow(max(sample_rgb,vec3(0.0001)),vec3(0.87))*patina;
	float close = 1.0 - smoothstep(relief_distance*0.63,relief_distance,distance_m);
	float fade = 0.76 + 0.24*smoothstep(-0.15,1.08,height_band);
	float roughness = 0.79;
	float metal = 0.0;
	bool roof = id>=7.0 && id<=9.0;
	if (close>0.0) {
		vec4 bump = texture(grain,uvw);
		NORMAL_MAP = vec3(bump.rg,1.0);
		NORMAL_MAP_DEPTH = close*(roof ? 0.38 : 0.64);
		roughness = mix(roughness,bump.b,close);
		metal = bump.a*close;
	}
	if (roof) {
		tint *= vec3(0.69+roof_age*0.329,0.72+roof_age*0.279,0.75+roof_age*0.225);
		roughness = max(roughness,0.75);
		metal *= 0.37;
	}
	if (id==23.0 || id==32.0) {
		float reflection = pow(1.0-max(dot(NORMAL,VIEW),0.0),2.0);
		tint += vec3(0.12,0.17,0.21)*reflection;
		roughness = 0.22;
	}
	ALBEDO = tint * fade;
	EMISSION = tint * vec3(0.15,0.154,0.157);
	METALLIC = metal;
	ROUGHNESS = clamp(roughness,0.14,1.0);
	SPECULAR = roof ? 0.19 : 0.35;
}
