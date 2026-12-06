extends Node
## Presentation-only r04 response. CPU cost scales with pulses/slots, never texels.
## Score scopes close synchronously so nested activations and passive hooks cannot
## borrow one another's power. Values from score_event already include slot factors.
const MAX_PULSES := 32
## Every valid activation is visible; only its own positive score adds power.
const BASE_STRENGTH := 0.6
var manual := false
var enabled := true
var slots: Dictionary = {}
var fields: Dictionary = {}
var pending: Array[Dictionary] = []
var pulses: Array[Dictionary] = []
var context: BattleContext
var bus: Node
var last_update_usec := 0

func _ready() -> void:
	bus=get_node_or_null("/root/EventBus")
	if bus:
		bus.battle_started.connect(_on_battle_started)
		bus.battle_ended.connect(_on_battle_ended)
		bus.run_started.connect(_on_run_started)
		bus.run_ended.connect(_on_run_ended)
		bus.panel_completed.connect(_on_panel_completed)

func setup(ui_slots: Dictionary) -> void:
	clear()
	fields.clear()
	slots=ui_slots.duplicate()
	_sync_fields()

func _sync_fields() -> void:
	var live: Dictionary={}
	for ui in slots.values():
		if not is_instance_valid(ui) or ui.is_queued_for_deletion() or not ui._mana_group:continue
		var group: ManaPieceVisual=ui._mana_group
		live[group.identity]=true
		if fields.has(group.identity) and fields[group.identity].group==group:continue
		pulses=pulses.filter(func(e):return e.group!=group.identity)
		pending=pending.filter(func(e):return e.group!=group.identity)
		var mask:=PackedByteArray();mask.resize(group.heights.size())
		for i in group.active:mask[i]=255
		fields[group.identity]={"group":group,"mask":ImageTexture.create_from_image(Image.create_from_data(group.field_size.x,group.field_size.y,false,Image.FORMAT_R8,mask))}
	for key in fields.keys():
		if not live.has(key):
			fields.erase(key)
			pulses=pulses.filter(func(e):return e.group!=key)
			pending=pending.filter(func(e):return e.group!=key)

func bind_context(next: BattleContext) -> void:
	if context==next:return
	clear()
	if context:
		if context.score_event.is_connected(on_score):context.score_event.disconnect(on_score)
		if context.rune_activation_finished.is_connected(on_finished):context.rune_activation_finished.disconnect(on_finished)
	context=next
	if context:
		context.score_event.connect(on_score)
		context.rune_activation_finished.connect(on_finished)

func on_activation(slot: GridSlot, rune: RuneInstance, batch_id: int=-1) -> void:
	if not enabled or not slot or not slot.slot or not rune or not rune.data:return
	if bus:bind_context(bus.battle_context)
	_sync_fields()
	if not slot.slot.has_meta("mana_visual_group"):return
	var group: ManaPieceVisual=slot.slot.get_meta("mana_visual_group")
	if not group or not fields.has(group.identity) or fields[group.identity].group!=group:return
	pending.append({"rune_id":rune.get_instance_id(),"group":group.identity,
		"origin":Vector2(slot.grid_position-group.origin_cell)*40.0+Vector2(20,20),
		"elements":GameEnums.normalize_elements(rune.get_elements()),"score":0,"batch":batch_id,"age":0.0})

func on_score(amount: int, source: RuneInstance) -> void:
	if not enabled or not source:return
	for i in range(pending.size()-1,-1,-1):
		if pending[i].rune_id==source.get_instance_id():
			pending[i].score+=amount
			return

func on_finished(_slot: GridSlot, rune: RuneInstance, _batch_id: int=-1) -> void:
	if not rune:return
	for i in range(pending.size()-1,-1,-1):
		if pending[i].rune_id!=rune.get_instance_id():continue
		var event: Dictionary=pending[i]
		pending.remove_at(i)
		event.strength=strength_for(event.score)
		event.duration=0.75+0.65*event.strength
		pulses.append(event)
		while pulses.size()>MAX_PULSES:pulses.pop_front()
		return

static func strength_for(score: int) -> float:
	var score_power := clampf(log(1.0+float(maxi(score,0))/25.0)/log(17.0),0.0,1.0)
	return BASE_STRENGTH+(1.0-BASE_STRENGTH)*score_power

func _process(delta: float) -> void:
	if not manual:advance(delta)

func advance(delta: float) -> void:
	var start:=Time.get_ticks_usec()
	_sync_fields()
	if not slots.is_empty() and slots.values().all(func(ui):return not is_instance_valid(ui) or ui.is_queued_for_deletion()):
		bind_context(null)
		slots.clear()
	for event in pulses:event.age+=delta
	pulses=pulses.filter(func(e):return e.age<e.duration)
	if pulses.is_empty():
		for ui in slots.values():
			if is_instance_valid(ui) and ui._mana_material:ui._mana_material.set_shader_parameter("activation_count",0)
		last_update_usec=Time.get_ticks_usec()-start
		return
	var packs: Dictionary={}
	for key in fields:
		var positions:=PackedVector4Array();positions.resize(MAX_PULSES)
		var weights:=PackedVector4Array();weights.resize(MAX_PULSES)
		var count:=0
		for event in pulses:
			if event.group!=key:continue
			var mask:=0
			for element in event.elements:mask|=1<<element
			var a:float=event.age/event.duration
			var envelope:=sin(PI*clampf(a*2.5,0.0,0.5))*pow(1.0-a,1.25)
			positions[count]=Vector4(event.origin.x,event.origin.y,event.age,event.strength)
			weights[count]=Vector4(event.strength*envelope/float(maxi(1,event.elements.size())),float(mask),0,0)
			count+=1
		packs[key]={"positions":positions,"weights":weights,"count":count}
	for ui in slots.values():
		if not is_instance_valid(ui) or not ui._mana_group or not ui._mana_material:continue
		var key: String=ui._mana_group.identity
		if not fields.has(key) or fields[key].group!=ui._mana_group:continue
		var mat: ShaderMaterial=ui._mana_material
		mat.set_shader_parameter("activation_count",packs[key].count)
		if packs[key].count==0:continue
		mat.set_shader_parameter("activation_domain",fields[key].mask)
		mat.set_shader_parameter("activation_origins",packs[key].positions)
		mat.set_shader_parameter("activation_weights",packs[key].weights)
	last_update_usec=Time.get_ticks_usec()-start

func clear() -> void:
	pending.clear();pulses.clear()
	for ui in slots.values():
		if is_instance_valid(ui) and ui._mana_material:ui._mana_material.set_shader_parameter("activation_count",0)

func _on_battle_started(_count: int) -> void:bind_context(null);clear()
func _on_battle_ended(_score: int,_target: int,_victory: bool) -> void:bind_context(null);clear()
func _on_run_started(_seed: int,_level: int) -> void:bind_context(null);clear()
func _on_run_ended(_victory: bool,_level: int) -> void:bind_context(null);clear()
func _on_panel_completed(_event) -> void:bind_context(null);clear()

func _exit_tree() -> void:
	bind_context(null)
	clear()
	fields.clear();slots.clear()
