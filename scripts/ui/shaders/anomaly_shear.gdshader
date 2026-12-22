shader_type canvas_item;
render_mode unshaded;

// Refract only pixels already painted in this slot. No added light or alpha flicker.
uniform sampler2D scene : hint_screen_texture, filter_nearest, repeat_disable;
uniform float age = 0.0;
uniform float phase = 0.0;

float beat(float t,float a,float b,float c,float d){
    return smoothstep(a,b,t)*(1.0-smoothstep(c,d,t));
}

void fragment() {
    vec2 p = floor(UV*40.0)+0.5;
    vec2 unit = SCREEN_PIXEL_SIZE / max(fwidth(UV)*40.0,vec2(0.001));
    float time = age+phase;
    float t = mod(time,3.0);
    float pull = beat(t,.16,.55,.69,1.08);
    float echo = beat(t,.91,1.03,1.11,1.32);
    float slip = beat(t,1.63,1.91,2.21,2.53);
    float kick = beat(t,2.40,2.52,2.58,2.78);
    float strength = max(max(pull,slip),max(echo,kick)*.78)*smoothstep(.1,.31,age);
    float handed = 1.0-2.0*step(1.48,t);
    float spine = 20.0 + 6.0*sin(2.094395*time+.3) + 2.0*sin(4.18879*time+.62);
    float y = p.y-spine;
    float band = 1.0-smoothstep(2.0,3.8,abs(y));
    float anti = 1.0-smoothstep(1.4,2.5,abs(y+5.5*handed));
    float nick = 1.0-smoothstep(.45,1.2,abs(y-6.7*handed));
    float snap = 1.0-2.0*max(echo,kick);
    float energy = max(band,max(anti,nick));
    float dx = round(handed*strength*snap*(5.2*band-3.2*anti+2.1*nick));
    // Each horizontal cut slides as one strip, retaining the ink at the edges.
    float inset = min(p.x,40.0-p.x);
    float mobile = smoothstep(1.5,5.5,inset);
    dx = round(dx*mobile);
    vec2 shift = vec2(clamp(p.x+dx,1.5,38.5)-p.x,0.);
    if (inset<1.5) shift.x = 0.;
    vec3 base = texture(scene,SCREEN_UV+unit*shift).rgb;
    // Two displaced impressions on broken edges, like ink out of register.
    float split=energy*strength*mobile;
    vec2 lens=vec2(round(1.0+strength)*handed,0.);
    vec3 a=texture(scene,SCREEN_UV+unit*(clamp(p+shift+lens,vec2(.5),vec2(39.5))-p)).rgb;
    vec3 b=texture(scene,SCREEN_UV+unit*(clamp(p+shift-lens,vec2(.5),vec2(39.5))-p)).rgb;
    vec3 ghosts=vec3(a.r,b.g,b.b);
    float rim=smoothstep(.11,.52,max(length(a-base),length(b-base)));
    vec3 result=mix(base,ghosts,split*rim*.76);
    COLOR=vec4(result,1.);
}
