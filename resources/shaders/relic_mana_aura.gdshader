shader_type canvas_item;
uniform float progress=1.0;
uniform bool seeds_only=false;
void fragment() {
    vec4 field=texture(TEXTURE,UV);
    float d=field.r*32.0;
    float phase=clamp(progress/0.76,0.0,1.0);
    float radius=0.8+10.0*pow(phase,0.7);
    vec2 pixel=floor(UV*56.0);
    float turbulence=sin(pixel.x*0.91+pixel.y*0.59-phase*9.0)*sin(pixel.y*0.68-phase*6.0)*0.65*phase;
    float envelope=sin(phase*3.141593);
    float cloud=pow(clamp(1.0-(d+turbulence)/radius,0.0,1.0),0.75);
    float wave=(1.0-smoothstep(0.35,1.3,abs(d-radius*0.72+turbulence)))*0.40;
    float intensity=(cloud*0.60+wave)*envelope;
    vec3 mana=mix(vec3(0.043,0.369,0.396),vec3(0.188,0.882,0.725),clamp(cloud+wave,0.0,1.0));
    if(seeds_only){COLOR=vec4(vec3(0.561,0.973,0.886),field.g*envelope*0.8);}
    else{COLOR=vec4(mana,clamp(intensity,0.0,0.8));}
}
