extends Node
## One bounded presentation lane per visible slot. Repeated successes coalesce
## into one latest pending result; gameplay is never queued behind this lane.
const VISUAL=preload("res://scripts/ui/modifier_activation_visual.gd")
const HOLD=preload("res://scripts/ui/modifier_reveal_hold.gd")
const IDS=["accumulator","catalyzer","charger","condenser","conector","dispenser","enhancer","igniter","pressurizer","purifier","refractor","resonator","stabilizer","transmuter"]
var host:SlotUI
var visual
var bus:Node
var bound_slot:GridSlot
var bound_id:=""
var bound_rune:RuneInstance
var pending:Dictionary={}
var hold:ModifierRevealHold
var accepted_count:=0
var epoch:=0
func _ready()->void:
	host=get_parent() as SlotUI
	bus=get_node_or_null("/root/EventBus")
	visual=VISUAL.new();visual.name="ModifierActivationVisual";visual.z_index=10;host.add_child.call_deferred(visual)
	visual.playback_ended.connect(_on_ended)
	if bus:
		bus.modifier_effect_applied.connect(_on_result)
		bus.round_started.connect(cancel)
		bus.register_modifier_presenter(self)
func refresh()->void:
	if not is_instance_valid(host) or not is_instance_valid(visual):return
	var slot:=host.current_slot_data
	var id:=""
	if host.slot_context==SlotUI.SlotContext.PANEL and host.is_unlocked and slot and slot.slot and slot.slot.data:
		id=slot.slot.data.id.trim_prefix("slot_")
	if id not in IDS:id=""
	if bound_slot!=slot or bound_id!=id or (slot and slot.rune and bound_rune!=slot.rune):
		cancel();bound_slot=slot;bound_id=id;bound_rune=slot.rune if slot else null
	elif slot and bound_rune!=slot.rune:
		# The equipment still succeeded when its rune destroyed itself. Keep its
		# current pulse, but discard results tied to the departed rune.
		pending={};_release_hold();bound_rune=slot.rune
	visual.key=id
	visual.position=(host.size*0.5).floor()+host._modifier_visual_offset
	if id.is_empty():return
	# UI refresh may put the static texture back. Keep the current atlas frame,
	# and always restore this model's source texture rather than a stale atlas.
	visual.overlay=host._modifier_overlay
	visual.original_overlay=slot.slot.data.modifier_overlay_texture
	visual._sync_overlay()
func _process(_delta:float)->void:
	refresh()
	if hold and not hold.pending_for(bound_slot,bound_rune):_release_hold()
	if not host.is_visible_in_tree():cancel()
func _on_result(slot:GridSlot,id:String,result:Dictionary)->void:
	refresh()
	if slot!=bound_slot or id!="slot_"+bound_id or bound_id.is_empty() or not host.is_visible_in_tree():return
	var rune=result.get("rune") as RuneInstance
	if bound_id!="condenser" and slot.rune and rune!=slot.rune:return
	if bound_id=="transmuter":
		var element:int=int(result.get("element",-1))
		if not rune or element not in GameEnums.BASE_ELEMENTS or element not in rune.get_base_elements():return
	accepted_count+=1
	if bound_id=="dispenser":
		if not rune:return
		_release_hold();hold=HOLD.begin(slot,rune)
	if visual.active:
		pending=result.duplicate() # At most one extra cycle, latest copied element wins.
	else:_play(result)
func _play(result:Dictionary)->void:
	var variant:=""
	if bound_id=="transmuter":
		variant=["fire","water","earth","air","spirit"][int(result.element)]
		visual.elemental_variant=variant
	var file:="res://sprites/slots/modifiers/activation/%s-sheet.png"%("transmuter-"+variant if bound_id=="transmuter" else bound_id)
	visual.bind_overlay(host._modifier_overlay,load(file) if ResourceLoader.exists(file) else null)
	visual.original_overlay=bound_slot.slot.data.modifier_overlay_texture
	visual.play()
	# Match the real mechanical stroke, including a coalesced second cycle.
	# Rejected events and hidden sockets never reach this presentation.
	var sounds := get_node_or_null("/root/SoundManager")
	if sounds:
		sounds.play_detail(&"set_gear")
func _on_ended(reason:String)->void:
	_release_hold()
	if reason=="completed" and not pending.is_empty():
		var next:=pending;pending={};_play(next)
func _release_hold()->void:
	if hold:hold.release();hold=null
func cancel()->void:
	epoch+=1
	pending={}
	if is_instance_valid(visual):visual.cancel()
	_release_hold()
func is_pending()->bool:
	return is_instance_valid(visual) and (visual.active or not pending.is_empty() or (hold and hold.active))
func _exit_tree()->void:
	cancel()
	if is_instance_valid(bus):
		if bus.modifier_effect_applied.is_connected(_on_result):bus.modifier_effect_applied.disconnect(_on_result)
		if bus.round_started.is_connected(cancel):bus.round_started.disconnect(cancel)
	if is_instance_valid(visual) and not visual.is_queued_for_deletion():visual.queue_free()
