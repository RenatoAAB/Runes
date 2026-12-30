shader_type canvas_item;
render_mode unshaded;
uniform bool bronze_enabled = false;
uniform sampler2D bronze_frame : filter_nearest, repeat_disable;
uniform sampler2D wave_field : filter_linear, repeat_disable;
uniform vec2 cell_pixels = vec2(0.0);
uniform vec2 field_pixels = vec2(120.0);
uniform bool enabled = true;
// xy is the spent rune in piece pixels, z is seconds since the vortex closed.
uniform vec3 afterheat = vec3(0.0,0.0,-1.0);
uniform float wave_contrast : hint_range(0.0, 1.0) = 0.5;
uniform float stone_fill : hint_range(0.0, 1.0) = 0.0;
uniform float stone_break : hint_range(0.0, 1.0) = 0.0;
uniform float stone_stress : hint_range(0.0, 1.0) = 0.0;
uniform float loop_churn : hint_range(0.0, 1.0) = 0.0;
// Local age in seconds after the stone touches its own pool; -1 is at rest.
uniform float soul_wave_age = -1.0;
// Preview light belongs to the liquid under the rune. Adjacent recipients
// sample a common wavefront in board space, even across different basins.
uniform float insight_phase = -1.0;
uniform vec2 insight_cell_offset = vec2(0.0);
// Elemental affinity breathes in place, underneath the travelling preview crest.
uniform int affinity_element = -1;
uniform float affinity_weight = 0.0;
uniform bool open_internal_walls = false;
uniform int divider_detail_level = 1;
uniform bool red_divider_joints = false;
uniform vec3 divider_accent = vec3(0.7647058824,0.1411764706,0.3294117647);
uniform vec3 divider_highlight = vec3(0.9882352941,0.6549019608,0.5647058824);
uniform sampler2D opening_map : filter_nearest, repeat_disable;
// r04 analytical field, evaluated at 2px centers before bilinear interpolation.
uniform bool elemental_activation_waves = false;
uniform int activation_count = 0;
uniform vec4 activation_origins[32]; // origin.xy, age, score strength
uniform vec4 activation_weights[32]; // normalized envelope, elemental bit mask
uniform sampler2D activation_domain : filter_nearest, repeat_disable;
const float speeds[5] = {68.0,58.0,42.0,84.0,50.0};
const vec3 crests[5] = {vec3(229.,151.,105.)/255.,vec3(108.,189.,207.)/255.,vec3(195.,175.,118.)/255.,vec3(161.,207.,189.)/255.,vec3(191.,155.,207.)/255.};
const vec3 bases[5] = {vec3(0.9,0.3,0.1),vec3(0.2,0.6,1.0),vec3(0.6,0.4,0.2),vec3(0.55,0.95,1.0),vec3(0.8,0.6,1.0)};
void activation_texel(vec2 coord,out float h,out vec4 color,out vec3 crest){
    vec2 position=(clamp(coord,vec2(0.),field_pixels/2.-1.)+0.5)*2.;
    h=0.;color=vec4(0.);crest=vec3(0.);
    if(texture(activation_domain,position/field_pixels).r<0.5)return;
    float hues=0.;
    for(int i=0;i<activation_count;i++){
        vec4 event=activation_origins[i];
        vec2 d=position-event.xy;
        float radius=length(d);
        float angle=atan(d.y,d.x);
        float t=event.z;
        float scale=activation_weights[i].x;
        int mask=int(activation_weights[i].y);
        // Preserve the neutral ripple and the pool below the rune.
        if (mask != 0 && !elemental_activation_waves) continue;
        // Obscurecido removes effective elements but not the activation itself.
        // A neutral mana ripple preserves feedback without inventing an element.
        if(mask==0){
            float spread=12.+58.*t;
            float reach=1.-smoothstep(spread-8.,spread,radius);
            float local=exp(-dot(d,d)/(spread*spread));
            float wave=cos(radius*.32-t*15.)*local*reach;
            h+=.15*scale*wave;
            float support=reach*.22*local+.78*min(1.,abs(wave));
            float hue=scale*support*support*support;
            vec3 neutral=vec3(199.,220.,208.)/255.;
            hues+=hue;
            color.rgb+=neutral*hue;
            crest+=neutral*hue;
        }
        for(int e=0;e<5;e++){
            if((mask & (1<<e))==0)continue;
            float spread=12.+speeds[e]*t;
            float reach=1.-smoothstep(spread-8.,spread,radius);
            float local=exp(-dot(d,d)/(spread*spread));
            float detail=0.;
            if(e==0)detail=sin(d.x*.42+sin(d.y*.22+t*17.))*sin(d.y*.35+t*23.);
            else if(e==1)detail=cos(radius*.32-t*15.)+.3*sin(d.x*.15+d.y*.18-t*9.);
            else if(e==2)detail=sin((abs(d.x)+abs(d.y))*.36-t*10.)*sin(t*17.);
            else if(e==3)detail=sin(d.x*.20+d.y*.10-t*19.+sin(angle*2.+t*6.));
            else detail=cos(radius*.24-t*9.+sin(angle*3.+t*4.))*cos(d.y*.12+t*6.);
            float wave=detail*local*reach;
            h+=.15*scale*wave;
            float support=reach*.22*local+.78*min(1.,abs(wave));
            float hue=scale*support*support*support;
            hues+=hue;
            color.rgb+=bases[e]*hue;
            crest+=crests[e]*hue;
            color.a+=scale*min(1.,support*2.8);
        }
    }
    h=clamp(h,-.18,.18);
    if(hues>0.){color.rgb/=hues;crest/=hues;}
    color.a=clamp(color.a*.5,0.,.5);
}
void activation_sample(vec2 position,out float h,out vec4 color,out vec3 crest){
    vec2 coord=position/2.-.5;
    vec2 lo=floor(coord);vec2 f=fract(coord);
    float h0,h1,h2,h3;vec4 c0,c1,c2,c3;vec3 k0,k1,k2,k3;
    activation_texel(lo,h0,c0,k0);
    activation_texel(lo+vec2(1.,0.),h1,c1,k1);
    activation_texel(lo+vec2(0.,1.),h2,c2,k2);
    activation_texel(lo+vec2(1.,1.),h3,c3,k3);
    h=mix(mix(h0,h1,f.x),mix(h2,h3,f.x),f.y);
    color=mix(mix(c0,c1,f.x),mix(c2,c3,f.x),f.y);
    crest=mix(mix(k0,k1,f.x),mix(k2,k3,f.x),f.y);
}
// Mineral planes are cut in piece space. Adjacent hardened cells share
// their veins, while the front crosses each 40 px basin independently.
vec2 mineral_seed(vec2 p) {
    vec3 q = fract(p.xyx * vec3(.1031, .1030, .0973));
    q += dot(q, q.yzx + 33.33);
    return fract((q.xx + q.yz) * q.zy);
}

// Reopen the exact seams that were present when the Mana hardened.
vec3 fracture_surface(vec2 d, vec3 stone, vec3 water, float grain, float ridge,
                      vec2 near_delta, vec2 far_delta, bool lit) {
    vec3 seam = vec3(82.,69.,114.)/255.;
    vec3 blue = vec3(92.,127.,155.)/255.;
    vec3 glint = vec3(222.,247.,238.)/255.;
    float t = stone_break;
    float r = length(d);
    // Both sides of a joint are measured from their common bisector.
    vec2 scale = vec2(15.,12.);
    float gap = .5 * (dot(far_delta,far_delta)-dot(near_delta,near_delta))
              / max(.001,length((far_delta-near_delta)/scale));
    vec2 center = d + near_delta*scale;
    float pulse = t - r*.009;
    if (pulse < 0.) return stone;
    float delay = .11*grain + .35*clamp(length(center)/25.,0.,1.);
    float sink = smoothstep(.28+delay,.54+delay,t);
    // The mineral faces stay flat. They lose their inner edge first.
    float opening = 2.5*smoothstep(.115,.47,pulse) + 12.*sink;
    float edge = min(gap, r - 5.*smoothstep(.16,.52,t)) - opening;
    if (edge < 0.) return water;
    if (edge < .63 && pulse < .11) return seam;
    if (edge < .94) return lit ? glint : blue;
    if (edge < 1.65 && pulse < .24 && lit) return glint;
    return stone;
}

vec3 mineral_surface(vec3 water, vec2 p, vec2 local) {
    vec2 tile = p / vec2(15.0, 12.0);
    vec2 cell = floor(tile);
    vec2 near_delta = vec2(0.0);
    vec2 far_delta = vec2(0.0);
    float first = 10.0;
    float second = 10.0;
    float grain = 0.0;
    for (int y = -1; y <= 1; y++) {
        for (int x = -1; x <= 1; x++) {
            vec2 key = cell + vec2(float(x), float(y));
            vec2 seed = mineral_seed(key + vec2(37., 91.));
            vec2 d = key + .12 + .76 * seed - tile;
            float dist = dot(d, d);
            if (dist < first) {
                second = first;
                far_delta = near_delta;
                first = dist;
                near_delta = d;
                grain = seed.x;
            } else if (dist < second) {
                second = dist;
                far_delta = d;
            }
        }
    }
    // A broken cooling front runs from the lower left to the opposite lip.
    float ridge = sqrt(second) - sqrt(first);
    float front = stone_fill * 71.0 - 6.0 - (local.x * .56 + 40.0 - local.y)
                + 3.0 * (grain - .5) + 3.0 * ridge;
    if (front < -1.5) return water;
    if (front < 0.0) return vec3(222., 247., 238.) / 255.;
    vec3 face = (grain < .28 ? vec3(157., 199., 215.) :
                (grain < .72 ? vec3(179., 216., 222.) : vec3(194., 224., 222.))) / 255.;
    bool lit = dot(near_delta - far_delta, vec2(.5, 1.)) > 0.;
    if (ridge < .085 && lit && (grain < .70 || first > .23)) face = vec3(213., 242., 233.) / 255.;
    if (ridge < .090 && !lit && (grain < .70 || first > .23)) {
        face = (grain < .32 ? vec3(124., 112., 152.) : vec3(92., 127., 155.)) / 255.;
    }
    if (front < 1.3) face = vec3(135., 188., 207.) / 255.;
    if (stone_stress > .0 && ridge < .14 * stone_stress) {
        face = lit ? vec3(227., 250., 243.) / 255. : vec3(82., 69., 114.) / 255.;
    }
    if (stone_break > 0.) return fracture_surface(local - vec2(20.),face,water,grain,ridge,near_delta,far_delta,lit);
    return face;
}

varying vec4 original_modulation;
void vertex(){original_modulation=COLOR;}
void fragment(){
    vec4 src=texture(TEXTURE,UV);
    vec4 result=src;
    bool mana_pixel=src.a>0.99 && all(lessThan(abs(src.rgb-vec3(199.0,220.0,208.0)/255.0),vec3(0.001)));
    vec2 piece_pixel=cell_pixels+floor(UV*40.0)+0.5;
    bool removed_wall=open_internal_walls && texture(opening_map,piece_pixel/field_pixels).r>0.5;
    if(enabled && (mana_pixel || removed_wall)){
        result=vec4(vec3(199.0,220.0,208.0)/255.0,1.0);
        vec2 pixel=(floor(UV*40.0)+0.5);
        float height=texture(wave_field,(cell_pixels+pixel)/field_pixels).r;
        float activation=0.;vec4 local_color=vec4(0.);vec3 activation_tint=vec3(0.);
        if(activation_count>0)activation_sample(cell_pixels+pixel,activation,local_color,activation_tint);
        height+=activation;
        float soul_wave = 0.0;
        if (soul_wave_age >= 0.0) {
            vec2 contact = (pixel - vec2(20.0, 23.0)) * vec2(0.94, 1.20);
            float distance_to_crest = length(contact) - (7.5 + 39.0 * soul_wave_age);
            float envelope = smoothstep(0.0, 0.035, soul_wave_age)
                * (1.0 - smoothstep(0.12, 0.38, soul_wave_age));
            soul_wave = cos(distance_to_crest * 0.85) * exp(-0.048 * distance_to_crest * distance_to_crest) * envelope;
            height += 0.065 * soul_wave;
        }
        // Retained outer frame stays intact. Internal frame becomes mana plus a low ridge.
        if(height>0.020) result.rgb=vec3(1.0);
        else if(height< -0.020) result.rgb=vec3(155.0,171.0,178.0)/255.0;
        // Soften only the animated water; preserve the wall material below.
        result.rgb=mix(vec3(199.0,220.0,208.0)/255.0,result.rgb,wave_contrast);
        if (afterheat.z >= 0.) {
            float dist = length(piece_pixel - afterheat.xy);
            float age = afterheat.z;
            float arrival = 0.0038 * dist;
            float hot = smoothstep(arrival,arrival + .21,age) * (1.0-smoothstep(.78,2.75,age));
            hot *= mix(1.0, .48, smoothstep(14.,98.,dist));
            // Retain the silhouettes of the basin crests and metal dividers.
            vec3 amber = vec3(1.0,.698,.428);
            if (height > .020) amber = vec3(1.0,.913,.646);
            if (height < -.020) amber = vec3(.862,.458,.322);
            result.rgb = mix(result.rgb,amber,hot*.92);
        }
        result.rgb += soul_wave * vec3(0.075, 0.085, 0.080);
        float activity=clamp(abs(activation)*9.,0.,.75);
        result.rgb=mix(result.rgb,activation>0. ? mix(activation_tint,vec3(1.),.45) : activation_tint*.65,activity);
        result.rgb=mix(result.rgb,local_color.rgb,local_color.a);
        if (loop_churn > 0.001) {
            vec2 d = pixel - 20.0;
            float phase = TIME * 12.0 + dot(cell_pixels, vec2(0.09,0.11));
            float surge = sin(length(d) * 0.56 - phase + 1.9*sin(d.x*0.31+d.y*0.12+phase*0.45));
            float crossing = sin(d.x*0.41 - d.y*0.32 + phase*0.78);
            float crest = smoothstep(0.60,0.85,surge+0.33*crossing);
            float trough = smoothstep(0.56,0.82,-surge-crossing*0.26);
            result.rgb = mix(result.rgb, vec3(0.32,0.29,0.47), trough*loop_churn*0.58);
            result.rgb = mix(result.rgb, vec3(1.0,0.84,0.62), crest*loop_churn*0.82);
        }
        if(affinity_element >= 0 && affinity_element < 5){
            vec2 face = abs(pixel - vec2(20.0));
            float border = max(face.x, face.y);
            float pool = (1.0 - smoothstep(15.,20.,border))
                       * (.80 + .20*sin(dot(pixel,vec2(.24,.16)) + height*18.));
            result.rgb = mix(result.rgb,bases[affinity_element],pool*affinity_weight);
        }
        if(insight_phase >= 0.0){
            vec2 from_source = insight_cell_offset + pixel - vec2(20.0);
            float r = length(from_source);
            float fold = 1.5*sin(from_source.x*.19 + from_source.y*.12)
                       + 1.1*sin(from_source.x*.07 - from_source.y*.26)
                       + clamp(height*45.0,-1.5,1.5);
            float distance_to_front = r + fold - mix(-7.,77.,insight_phase);
            float skirt = 1. - smoothstep(3.,13.,abs(distance_to_front + 2.));
            float crest = 1. - smoothstep(.6,3.4,abs(distance_to_front));
            float glint = smoothstep(.35,.80,sin(pixel.x*.36+pixel.y*.28+height*35.));
            float reach = 1. - smoothstep(52.,65.,r);
            vec3 reflected = mix(result.rgb, vec3(.18,.59,.67), skirt*.80*reach);
            result.rgb = mix(reflected, vec3(.88,1.,.94), crest*(.60+.40*glint)*reach);
        }
        if(removed_wall && !bronze_enabled){
            vec4 divider_sample=texture(opening_map,piece_pixel/field_pixels);
            vec3 divider=divider_sample.rgb;
            if(divider_detail_level==1 && divider.g>0.5) result.rgb=divider_highlight;
            if(divider_detail_level>=2 && divider.b>0.1){
                result.rgb=divider.b>0.85 ? (red_divider_joints ? divider_accent : vec3(195.0,36.0,84.0)/255.0) : (divider.b>0.5 ? divider_highlight : (red_divider_joints ? divider_accent : vec3(62.0,53.0,70.0)/255.0));
            }
            if(red_divider_joints && divider_sample.a>0.1) result.rgb=divider_sample.a>0.75 ? divider_accent : divider_highlight;
        }
    }
    if (stone_fill > 0.0 && (mana_pixel || removed_wall)) {
        // Keep the actual metal joints and the modifier hardware intact.
        vec4 joint = texture(opening_map, piece_pixel / field_pixels);
        bool hardware = removed_wall && (joint.b > .1 || (red_divider_joints && joint.a > .1));
        if (!hardware) result.rgb = mineral_surface(result.rgb, piece_pixel, piece_pixel - cell_pixels);
    }
    // The flat frame includes its own dividers. Transparent pixels keep the live field.
    if (bronze_enabled) {
        vec4 frame = texture(bronze_frame, piece_pixel / field_pixels);
        result.rgb = mix(result.rgb, frame.rgb, frame.a);
    }
    COLOR=result*original_modulation;
}
