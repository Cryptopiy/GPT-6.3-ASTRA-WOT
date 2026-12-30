shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform vec2 support[6];
uniform int axles = 5;
uniform float density = 1.0;
varying vec2 footprint;

void vertex() {
    footprint = VERTEX.xz;
    // Follow the same left and right contact heights as the suspension.
    float span = (VERTEX.z + 2.1) * float(axles - 1) / 4.2;
    int k = clamp(int(floor(span)),0,axles-2);
    vec2 ground = mix(support[k],support[k+1],clamp(span-float(k),-.46,1.46));
    float crosswise = clamp(.5 + VERTEX.x/2.53,-.21,1.21);
    VERTEX.y = mix(ground.x,ground.y,crosswise) + .039;
}

float rounded_box(vec2 p, vec2 extents, float radius) {
    vec2 d = abs(p) - extents + radius;
    return min(0.0,max(d.x,d.y))+length(max(d,vec2(0.0)))-radius;
}

void fragment() {
    // Soft shade under the belly, tighter only where the lower run bears weight.
    float shell = 1.0 - smoothstep(-.54,.61,rounded_box(footprint,vec2(1.51,2.79),.68));
    float half_shoe = axles==6 ? .328 : .30;
    float near_track = rounded_box(vec2(abs(footprint.x)-1.265,footprint.y),vec2(half_shoe,2.29),.15);
    float contact = 1.0 - smoothstep(-.065,.142,near_track);
    float cavity = 1.0 - smoothstep(.38,1.27,abs(footprint.x));
    ALBEDO = vec3(.024,.022,.018);
    ALPHA = density * min(.848,shell*(.51+.256*cavity)+.562*contact);
}
