extends Sprite2D
## Per-object heights keep each plinth and its decoration on the same beat.
const INK := """
shader_type canvas_item;
render_mode unshaded;
uniform float progress;
uniform int part;
uniform sampler2D cold : filter_nearest;
void fragment(){
	vec2 q=floor(UV*vec2(640.,360.));
	float x=q.x;
	float y=q.y;
	vec2 band=vec2(66.,120.);
	if(part==2){
		band=x>550.?vec2(173.,222.):(y<160.?vec2(91.,152.):(x>270. && x<350.?vec2(218.,278.):vec2(184.,265.)));
	}else if(part==3){band=x<260.?vec2(28.,128.):vec2(10.,94.);}
	else if(part==4){band=y>255. ? vec2(260.,360.):vec2(181.,240.);}
	else if(part==5){band=x>190. ? vec2(31.,125.):vec2(138.,194.);}
	else if(part==6){band=y<84.?vec2(10.,80.):vec2(120.,218.);}
	else if(part==7){band=x>580.?vec2(46.,105.):(x<528.?vec2(37.,108.):vec2(66.,136.));}
	else if(part==8){band=vec2(8.,157.);}
	float p=progress;
	float span=band.y-band.x;
	float u=clamp((p-.025)/.855,0.,1.);
	float n=mod(x*313.+y*117.+x*y*17.,31.)/31.;
	float z=clamp((band.y-y+sin(x*.27)*1.5)/span,0.,1.);
	float edge=(u*1.14-.07-z)*span+2.0*(.65*sin(x*.32+u*10.)+.45*sin(x*.52-y*.17+u*13.))+(n-.5)*.52;
	float pulse=clamp((p+.035)*10.,0.,1.)*clamp((1.-p)*7.,0.,1.);
	vec4 old=texture(TEXTURE,UV);
	vec4 ice=part==8?texture(cold,UV):vec4(0.);
	vec4 c=edge<0. && p<.95?old:ice;
	if(u>0. && u<1. && old.a>.0){
		float w=edge/2.;
		float k=w<-.55?.28*clamp((4.+w)/3.5,0.,1.):(w>.76?.69*pow(1.-clamp((w-.76)/6.,0.,1.),2.):(n<.14?.55:1.));
		vec3 ink=w<-.55?vec3(.055,.686,.608):(w>.76?vec3(.188,.882,.725):(n>.68&&w>-.28?vec3(1.):vec3(.56,.973,.886)));
		c=vec4(mix(c.rgb,ink,c.a>0.?pulse*k:1.),max(c.a,pulse*k));
	}
	if(part==3 && x>=291. && x<=349. && abs(y-40.)<5. && p>.98){
		float lamp=floor((x-290.)/12.);
		float d=abs(x-(296.+12.*lamp))+abs(y-40.);
		if(d<4.) c=vec4(.2,.15,.21,1.-smoothstep(.99+lamp*.095,1.08+lamp*.095,p));
	}
	COLOR=c;
}
"""
func _init():
	centered=false
	texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	var ink_shader:=Shader.new()
	ink_shader.code=INK
	var brush:=ShaderMaterial.new()
	brush.shader=ink_shader
	material=brush
	hide()

func show_step(id:int, t:float, textures:Dictionary):
	var span:=0.32 if id==7 else (0.355 if id==8 else (0.68 if id==3 else 0.94))
	if t>=1.0 or (t>=span and id!=3):
		hide()
		return
	texture=textures["before"+str(id)]
	material.set_shader_parameter("cold",textures.cold)
	material.set_shader_parameter("part",id)
	material.set_shader_parameter("progress",t/span)
	show()
