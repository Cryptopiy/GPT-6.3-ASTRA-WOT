shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

// The paint fields are scalar data, sampled in the part's own metre-based UVs.
uniform sampler2D foundry : repeat_enable, filter_linear_mipmap;
uniform sampler2D stencil : repeat_disable, filter_linear_mipmap;
uniform sampler2D seams : repeat_disable, filter_linear_mipmap;
uniform vec3 enamel = vec3(0.37, 0.395, 0.265);
uniform bool heavy = false;
uniform vec4 callsign = vec4(10.0, 1.0, 7.0, 2.0);
uniform vec2 lot = vec2(0.0);
uniform mat4 to_hull = mat4(1.0);
uniform vec2 travel = vec2(0.0);
uniform float burnt = 0.0;
uniform float flame = 0.0;
uniform float splash = 0.0;
uniform int fidelity = 0;
uniform int mark_count = 0;
uniform vec4 strikes[22];
uniform vec4 directions[22];

varying vec3 local;
varying vec3 body;
varying vec2 recipe;
varying vec2 chart_uv;
varying flat float part;
varying flat float slot;
varying float delivery;

vec3 light_space(vec3 tint) {
    if (OUTPUT_IS_SRGB) {
        return tint;
    }
    return pow(max(tint,vec3(0.0)), vec3(2.2));
}

// Select a mip from the continuous paint coordinates, before jumping between
// glyphs. Derivatives across an atlas boundary otherwise leave a pale rectangle.
float stencil_mask(vec2 text_point) {
    vec2 texels = text_point * vec2(80.0,128.0);
    float size = max(length(dFdx(texels)),length(dFdy(texels)));
    float lod = clamp(log2(max(1.0,size)),0.0,3.42);
    bool short_code = callsign.y>11.5;
    float cell = (short_code ? 1.5 : 2.0) + text_point.x;
    float line = .5 - text_point.y;
    if (cell<=0.0 || cell>=(short_code ? 3.0 : 4.0) || line<=0.0 || line>=1.0) {
        return 0.0;
    }
    if (short_code && cell>=1.0) { cell += 1.0; }
    float letter = cell<1.0 ? callsign.x : (cell<2.0 ? callsign.y : (cell<3.0 ? callsign.z : callsign.w));
    float inside = min(min(fract(cell),1.0-fract(cell)),min(line,1.0-line));
    vec2 sample_uv = vec2((letter+fract(cell))/12.0,line);
    return textureLod(stencil,sample_uv,lod).r * smoothstep(.0,.047,inside);
}

void vertex() {
    local = VERTEX;
    part = floor(UV2.y * 0.5 + 0.02);
    slot = part*256.0 + float(INSTANCE_ID);
    recipe = vec2(floor(UV2.x + .015), UV2.y - 2.0 * part);
    chart_uv = (vec2(UV2.x-recipe.x,recipe.y-1.11))/vec2(.78,.76);
    if (part>3.5) {
        // Each real shoe keeps its dirt pattern as it passes around both sprockets.
        UV += fract(vec2(.56531,.77371)*float(INSTANCE_ID))*1.817;
    }
    // The flexible tip responds to driver acceleration and cross-country movement.
    if (UV2.x > 13.5 && UV2.x < 14.5) {
        float h = max(0.0, VERTEX.y - 1.23);
        float f = min(1.0, abs(travel.x) * 0.115);
        VERTEX.x += h*h * ((0.009+0.038*f)*sin(TIME*5.32+lot.y) + travel.y*0.003);
        VERTEX.z += h*h * (0.008*travel.x + (0.009+0.027*f)*sin(TIME*7.7));
    }
    body = (to_hull * MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
    delivery = clamp(1.0 - length((MODELVIEW_MATRIX * vec4(VERTEX,1.0)).xyz) * 0.0028, 0.2, 1.0);
}

void fragment() {
    int kind = int(recipe.x+0.5);
    float ao = clamp(recipe.y, 0.1, 1.0);
    float edge = 0.0;
    // Narrow gutters suffice when the selected mip stays inside the face chart.
    if (recipe.y > 1.07 && fidelity==0) {
        float footprint = max(length(dFdx(chart_uv)),length(dFdy(chart_uv))) * 1536.0;
        float level = clamp(log2(max(.00001,footprint)),0.0,1.45);
        vec2 sample_rg = textureLod(seams,chart_uv,level).rg;
        ao = clamp(sample_rg.r,.15,1.0);
        edge = sample_rg.g;
    }
    float wear = COLOR.a;
    vec3 base = COLOR.rgb;
    vec2 tex = UV * 0.463 + lot;
    vec4 noise1 = texture(foundry,tex);
    vec4 noise2 = texture(foundry,tex*2.929+vec2(0.22,0.174));
    float grain = noise2.a - 0.5;
    float stain = noise1.g + 0.33*grain;
    float patina = noise1.r - 0.5;
    float chipped = noise2.b * 0.86 + noise1.b*0.14;
    float oxide = smoothstep(0.68,0.84,stain+patina*.14);
    float exposed = 0.0;
    float surface = 0.0;
    float metal = 0.08;
    float rough = 0.77;
    float spec = 0.44;
    vec3 glow = vec3(0.0);

    if (kind < 2) {
        base *= enamel;
        // Long oil runs beneath fittings and contrasting worn edges.
        base *= 1.0 + 0.38*patina + 0.137*grain - 0.148*(stain-0.5);
        if (heavy && part<1.5) {
            float rolled = smoothstep(.241,.79,noise1.r*.66+noise1.g*.34);
            base *= mix(vec3(.881,.895,.937),vec3(1.08,1.065,1.014),rolled);
        }
        float rivet = smoothstep(0.73,0.93,wear+noise1.b*0.28);
        exposed = smoothstep(0.926-wear*0.232,0.989-wear*0.213,chipped+patina*.115);
        float edge_wear = smoothstep(.515,.855,edge*.65+chipped*.71+patina*.19);
        float worn = clamp(exposed + rivet*0.14 + edge_wear*.79, 0.0, 1.0);
        vec3 primer = mix(vec3(.365,.245,.165), vec3(.512,.502,.427), smoothstep(.3,.72,noise1.r));
        base = mix(base, primer, worn);
        base = mix(base, vec3(.228,.161,.115), oxide * .31);
        base = mix(base,vec3(.534,.529,.448),edge_wear*.69);
        base = mix(base,vec3(.204,.169,.11),max(.97-ao,0.0)*smoothstep(.36,.76,stain)*.73);
        if (kind==1) {
            float runoff = smoothstep(.528,.885,stain-.13*patina) * (1.0-smoothstep(.28,1.11,local.y));
            base = mix(base,vec3(.213,.166,.098),runoff*.43);
        }
        rough = .652 + .117*patina + .121*(stain-.5) - worn*.26;
        metal = .155 + worn*.52;
        surface = .0021*grain + .00125*(noise1.a-.5) - .0013*exposed;
        // Paint belongs to the turret skin. There are no floating sign boards.
        if (part>.5 && part<1.5 && fidelity < 2) {
            float pigment = 0.0;
            if (kind==1 && abs(local.x)>1.0) {
                pigment = stencil_mask(vec2(-sign(local.x)*(local.z-.063)/.18,(local.y-.638)/.277));
            } else if (heavy && local.z>1.625 && abs(local.x)<.23) {
                pigment = stencil_mask(vec2(local.x/.093,(local.y-.693)/.156))*.82;
            } else if (!heavy && local.z>1.393 && abs(local.x+.266)<.18) {
                pigment = stencil_mask(vec2((local.x+.266)/.068,(local.y-.755)/.104))*.77;
            }
            pigment *= (1.0-.9*exposed)*(1.0-.66*smoothstep(.71,.93,stain));
            base = mix(base, vec3(.812,.781,.657)*(1.0+.13*patina), pigment*.93);
        }
    } else if (kind == 2 || kind == 12 || kind == 14) {
        exposed = smoothstep(.18,.79,wear*noise1.g+noise2.a*.29);
        metal = .52 + .27*exposed;
        rough = .63 - .234*exposed + grain*.11;
        base *= .968 + patina*.18 + grain*.182 + .152*exposed;
        base = mix(base, vec3(.321,.196,.134), oxide*.63);
        surface = (kind==12 ? .0035 : .0015) * grain;
    } else if (kind == 3) {
        metal = .0;
        rough = .818 + .12*patina;
        base *= 1.0 + patina*.16 + .207*grain;
        surface = .0025*grain;
    } else if (kind == 4) {
        metal = .0;
        rough = .937;
        spec = .25;
        vec2 threads = sin(UV*810.0);
        base *= 1.0 + patina*.251 + grain*.23 + .026*threads.x*threads.y;
        surface = .0018*grain;
    } else if (kind == 5 || kind == 9 || kind == 10) {
        rough = .183 + .07*patina;
        spec = .84;
        metal = .19;
        float sky = pow(max(0.0, 1.0-dot(NORMAL,VIEW)), 2.2);
        if (kind==5) {
            base += vec3(.062,.111,.149)*sky;
            glow = vec3(.015,.061,.083)*(.36+sky);
        } else {
            glow = base * (kind==9 ? .195 : .31);
        }
    } else if (kind == 6) {
        metal = .382;
        rough = .745;
        base *= .94+.46*patina+.28*grain;
        surface = .0041*grain;
    } else if (kind == 7) {
        metal = 0.0;
        base *= 1.0+.46*patina+.24*grain+.22*(noise1.g-.5);
        rough = .82;
        surface = .0036*grain;
    } else {
        metal = .06;
        rough = .815;
        base *= .99+.325*patina+.187*grain;
    }

    // The low body and running gear collect wet earth. Bare grip ridges shine through.
    float skirt = 1.0-smoothstep(.17,1.76,body.y);
    float thrown = smoothstep(.56,1.115,noise1.g*.84+noise2.r*.20+patina*.44+skirt*.338);
    float mud = clamp(skirt*(.24+.84*thrown)+thrown*.38,0.0,.87);
    bool gear = part>3.5;
    float clean = 0.0;
    float joint = 0.0;
    float detail = 0.0;
    if (gear) {
        detail = smoothstep(.84,.965,delivery);
        mud = min(.87,mud+.16);
        if (kind==3) {
            // Flexing rubber sheds the continuous film, but keeps the splash pattern.
            mud *= .31+.26*thrown;
        } else if (kind<2 && part<6.5) {
            // Both wheel banks have their outboard face at positive local X.
            // Keep earth behind the dish. Raised lips, caps and bolts dry first.
            float raised = max(smoothstep(.121,.214,local.x),.65*smoothstep(.54,.72,wear));
            clean = ao * raised * (fidelity==0 ? 1.0 : .60);
            mud *= 1.0-.47*clean;
            base = mix(base,vec3(.489,.468,.403)*(1.0+.26*patina+.13*grain),.41*clean);
        } else if (part==7.0) {
            // Cast ribs and the pin ends are separate faces on each moving shoe.
            float rib = kind==12 ? smoothstep(.44,.64,wear) : .52*smoothstep(.18,.29,abs(local.x));
            clean = rib*ao*detail;
            joint = kind==12 ? smoothstep(.045,.083,abs(local.z))*(1.0-rib)*detail : 0.0;
            mud *= 1.0-.48*clean;
            base = mix(base,vec3(.538,.515,.453)*(1.0+.20*patina),.50*clean);
        }
    }
    if (kind==12) {
        mud *= 1.0-.71*exposed;
    }
    vec3 earth = mix(vec3(.205,.162,.112),vec3(.448,.365,.244),noise2.r*.66+noise1.a*.34);
    base = mix(base,earth,mud);
    // Occlusion from the fenders, trapped earth at the wheel wells and damp hems.
    if (gear) {
        float overhang = smoothstep(.49,1.16,body.y) + .66*(1.0-smoothstep(.025,.233,body.y));
        float recess = 1.0-smoothstep(1.167,1.524,abs(body.x));
        base *= 1.0 - .266*overhang*(1.0-.52*clean) - .156*recess;
        base *= 1.0 - .30*joint;
        base *= 1.0 + .162*patina + .101*grain;
    } else if (part<.5 && abs(body.x)>1.495 && abs(body.z)<2.85) {
        float hem = 1.0 - smoothstep(.81,1.281,body.y);
        float dried = smoothstep(.25,.76,stain+.19*patina);
        // Dry deposits on exposed steel, darker earth retained under the fittings.
        float open = (kind<2 && fidelity<2) ? ao*max(.58*dried,max(edge,wear)) : 0.0;
        vec3 dust = mix(vec3(.255,.19,.116),vec3(.419,.358,.246),open);
        base = mix(base,dust,hem*(.191+.431*dried)*(1.0-.46*open));
    }
    rough = mix(rough,.51+.185*patina,mud);
    metal *= 1.0-.72*mud;
    surface += .007*thrown*grain*skirt;
    // Water lingers longest on the lower run. Limit the lobe on small moving faces.
    float wet = gear ? splash*skirt : splash;
    rough -= wet * skirt * .21;
    base *= 1.0-wet*.185*skirt;
    if (gear) {
        rough = max(rough+.16*joint,.57-.13*detail-.043*wet*skirt);
        metal *= 1.0-.36*joint;
    }

    // Marks are evaluated on the original body, turret or moving barrel surface.
    // Axial allowance keeps the scar on the cast surface when hit proxies are inset.
    if (mark_count>0 && fidelity<2) {
        int frame = part<.5 || part>3.5 ? 0 : (part<1.5 ? 1 : 2);
        vec3 test_point = frame==0 ? body : local;
        for (int i=0;i<22;i++) {
            if (i>=mark_count) { break; }
            int recipient = int(directions[i].w+.5);
            bool moving = recipient>=1024;
            if (recipient!=(moving ? int(slot+.5) : frame)) { continue; }
            vec3 q = (moving ? local : test_point)-strikes[i].xyz;
            if (dot(q,q)>.247) { continue; }
            vec3 axis = directions[i].xyz;
            float axial = dot(q,axis);
            if (abs(axial)>.32) { continue; }
            float through = strikes[i].w;
            vec3 planar = q-axis*axial;
            float radius = (.077+through*.037) * (part>2.5 && part<3.5 ? .60 : (moving ? .81 : 1.0));
            if (dot(planar,planar)>radius*radius*7.25) { continue; }
            vec3 u = normalize(cross(axis,abs(axis.y)<.87 ? vec3(0,1,0) : vec3(1,0,0)));
            vec2 spot = vec2(dot(planar,u),dot(planar,cross(axis,u))) / radius;
            float a = dot(strikes[i].xyz,vec3(17.16,-4.18,9.7));
            spot = mat2(vec2(cos(a),sin(a)),vec2(-sin(a),cos(a)))*spot;
            spot *= mix(vec2(.61,1.29),vec2(.97,1.032),through);
            float d = length(spot);
            float angle = atan(spot.y,spot.x+.00001);
            float fracture = .097*sin(7.0*angle+a) + .076*sin(11.0*angle+1.4*a);
            float ragged = d + .59*grain + .29*patina + fracture;
            float scorch = (1.0-smoothstep(.6,2.07,ragged))*.73;
            float rim = 1.0-smoothstep(.12,.44,abs(ragged-.795));
            float cavity = 1.0-smoothstep(.36,.65,ragged);
            base = mix(base,vec3(.113,.084,.057),scorch);
            base = mix(base,vec3(.658,.583,.462)*(.82+patina*.45+spot.y*.12),rim*.93);
            base = mix(base,mix(vec3(.221,.186,.148),vec3(.042,.033,.025),through),cavity);
            rough = mix(rough,.371,rim);
            metal = mix(metal,.71,rim);
            surface += .012*rim - .029*cavity;
        }
    }

    // Char follows the centre of the fighting compartment and the rear deck.
    float core = 1.0-smoothstep(.31,1.79,length(body.xz-vec2(.0,1.125)));
    float fire = max(burnt*.83,flame*core);
    if (fire>.001) {
        float soot = clamp(fire*(.96+.36*patina+.16*grain),0.0,1.0);
        base = mix(base,vec3(.125,.104,.088)*(.82+.48*patina),soot);
        rough = mix(rough,.788,soot);
        metal *= 1.0-.59*soot;
        glow *= 1.0-soot;
        float ember = smoothstep(.71,.965,noise1.r+patina*.28+grain*.21);
        glow += max(flame,burnt*.24)*core*ember*vec3(.60,.17,.031)*(.76+.24*sin(TIME*9.41+body.z*4.3));
    }

    if (fidelity==0) {
        vec3 dx = dFdx(VERTEX);
        vec3 dy = dFdy(VERTEX);
        vec3 r1 = cross(dy,NORMAL);
        vec3 r2 = cross(NORMAL,dx);
        float det = dot(dx,r1);
        vec3 grad = (dFdx(surface)*r1+dFdy(surface)*r2)*sign(det);
        NORMAL = normalize(max(abs(det),.0000001)*NORMAL-grad*delivery*.56);
    }
    ALBEDO = light_space(clamp(base*(.192+.808*ao), vec3(.014),vec3(.985)));
    ROUGHNESS = clamp(rough,.13,.97);
    METALLIC = clamp(metal,.0,.96);
    SPECULAR = spec;
    EMISSION = light_space(glow);
    AO = ao;
    AO_LIGHT_AFFECT = .29;
}

