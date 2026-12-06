extends Node
signal pulse_started(index: int, count: int, duration: float)
signal completed
@export var base_duration := 0.22
@export var minimum_duration := 0.055
@export var backlog_acceleration := 0.08
@export var sequence_acceleration := 0.12
@export var aura_enabled := true
@export var source_light_enabled := true
var source: Reader
var source_generation := -1
var target: TextureRect
var bound_texture: Texture2D
var count := 0
var played := 0
var elapsed := 0.0
var duration := 0.0
var active := false
var manual := false
var original_instance: Variant
var durations: Array[float] = []
var aura: Sprite2D
var source_light: Sprite2D
var aura_material: ShaderMaterial
var light_material: ShaderMaterial
var source_map: Texture2D

func bind(icon: TextureRect) -> void:
 clear();target=icon;bound_texture=icon.texture
 var paths:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://resources/relics/activation/origins.json"))
 if not target.texture or not paths.has(target.texture.resource_path):return
 source_map=load(paths[target.texture.resource_path])
 aura=_make_layer(false);source_light=_make_layer(true)
 aura_material=aura.material;light_material=source_light.material

func _make_layer(front: bool) -> Sprite2D:
 var layer:=Sprite2D.new();layer.name="ManaOrigins" if front else "ManaAura"
 layer.texture=source_map;layer.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
 layer.position=target.size*0.5;layer.show_behind_parent=not front
 var mat:=ShaderMaterial.new();mat.shader=preload("res://resources/shaders/relic_mana_aura.gdshader")
 mat.set_shader_parameter("seeds_only",front);mat.set_shader_parameter("progress",1.0)
 layer.material=mat;target.add_child(layer);layer.hide();return layer

func duration_for(total: int, index: int) -> float:
 return maxf(minimum_duration,base_duration/(1.0+backlog_acceleration*maxi(total-1,0)+sequence_acceleration*index))

func play(total: int) -> void:
 clear()
 if total<=0 or not is_instance_valid(target) or not source_map:return
 count=total;played=0;durations.clear();active=true
 original_instance=target.get("item_instance")
 aura.visible=aura_enabled;source_light.visible=source_light_enabled
 _start_pulse()

func _start_pulse() -> void:
 elapsed=0.0;duration=duration_for(count,played);durations.append(duration)
 _set_phase(0.10);pulse_started.emit(played,count,duration)

func _set_phase(phase: float) -> void:
 aura_material.set_shader_parameter("progress",phase)
 light_material.set_shader_parameter("progress",phase)
 aura.position=target.size*0.5;source_light.position=target.size*0.5

func play_unit(seconds: float, reader: Reader) -> void:
 play(1)
 if not active:return
 source=reader;source_generation=reader._sequence_generation if reader else -1
 duration=maxf(seconds,0.001)

func _process(delta: float) -> void:
 if source and (not is_instance_valid(source) or source._sequence_generation!=source_generation):
  clear();return
 if not manual:advance(delta)

func advance(delta: float) -> void:
 if not active:return
 if not is_instance_valid(target) or target.is_queued_for_deletion() or not target.is_visible_in_tree() or target.get("item_instance")!=original_instance:
  clear();return
 elapsed+=maxf(delta,0.0)
 if elapsed>=duration:
  played+=1
  if played>=count:
   clear();completed.emit();return
  _start_pulse()
 _set_phase(maxf(0.10,minf(elapsed/duration,1.0)))

func clear() -> void:
 if is_instance_valid(aura):aura.hide()
 if is_instance_valid(source_light):source_light.hide()
 active=false;elapsed=0.0;source=null;source_generation=-1

func _exit_tree() -> void:
 clear()
 if is_instance_valid(aura):aura.queue_free()
 if is_instance_valid(source_light):source_light.queue_free()
