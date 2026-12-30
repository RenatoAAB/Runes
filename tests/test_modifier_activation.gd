extends SceneTree
## Real modifier result hooks and production SlotUI presentation lifecycle.
var checks:=0
var failures:=0
var bus:Node
var grid:GridManager
var battle:BattleContext
var reader:Reader
var events:Array[Dictionary]=[]
class FixedSelector extends EffectSelector:
	var slots:Array[GridSlot]=[]
	func select(_ctx:EffectContext)->Array[GridSlot]:return slots
class RejectCondition extends NewEffectCondition:
	func evaluate(_ctx:EffectContext)->bool:return false
func _initialize()->void:call_deferred("run")
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:failures+=1;push_error(label)
func on_result(slot:GridSlot,id:String,result:Dictionary)->void:events.append({"slot":slot,"id":id,"result":result})
func count(id:String)->int:return events.filter(func(e):return e.id=="slot_"+id).size()
func setup()->void:
	events.clear();grid=GridManager.new();root.add_child(grid);battle=BattleContext.new(grid);battle.event_bus=bus
	bus.round_ledger=null;bus.set_battle_references(battle,grid);bus.is_battle_active=true
	reader=Reader.new();root.add_child(reader);reader.grid_manager=grid;reader.battle_context=battle;battle.score_event.connect(reader._on_score_event)
func put(index:int,element:int=GameEnums.Element.EARTH,charges:int=10)->RuneInstance:
	var data: RuneData=load("res://resources/runes/common/rune_rocha.tres").duplicate(true);data.effects.clear();data.elements.assign([element]);data.base_max_activations=charges
	var rune:=RuneInstance.new(data);grid.grid[index].set_rune(rune);return rune
func modify(index:int,id:String)->GridSlot:
	var slot:GridSlot=grid.grid[index];slot.slot.apply_modifier(load("res://resources/slot_modifiers/slot_"+id+".tres"));return slot
func activate(index:int)->void:reader._activate_rune(grid.grid[index],grid.grid[index].grid_position,reader.total_score)
func effect(action:EffectAction,targets:Array[GridSlot])->GameEffect:
	var result:=GameEffect.new();var selector:=FixedSelector.new();selector.slots=targets;result.selector=selector;result.action=action;return result
func score(amount:int,permanent:=false)->EffectAction:
	var action=load("res://scripts/effects/actions/action_score.gd").new();action.value=ValueResolver.new();action.value.base=amount;action.is_permanent=permanent;return action
func cleanup()->void:
	for slot in grid.grid:
		if slot.rune:slot.rune.data.effects.clear()
	reader.free();grid.free();bus.set_battle_references(null,null);battle=null
func result_hooks()->void:
	setup();var rune:=put(0);var slot:=modify(0,"charger");slot.on_before_rune_read(battle);check(count("charger")==0,"Charger ignores reading")
	slot.on_round_start(battle);check(count("charger")==0 and rune.stat_modifiers.get("activation_bonus",0)==0,"A Charger with nothing stored is silent")
	rune.current_activations=7;slot.on_round_end(battle);check(count("charger")==1 and slot.slot.equipment.stored_charges==3,"Charger stores the charges left over")
	rune.current_activations=0;slot.on_round_start(battle);check(count("charger")==2 and rune.stat_modifiers.activation_bonus==3,"Charger pulses the charges it hands back")
	slot.remove_rune();slot.on_round_start(battle);check(count("charger")==2 and slot.slot.equipment.stored_charges==3,"Empty Charger keeps waiting");cleanup()
	for key in ["igniter","resonator","stabilizer","pressurizer"]:
		for valid in [false,true]:
			setup();var source:=put(0);var target:=put(1);slot=modify(1,key)
			if key=="igniter":target.data.elements.assign([GameEnums.Element.FIRE if valid else GameEnums.Element.WATER])
			if key=="pressurizer":target.data.elements.assign([GameEnums.Element.AIR if valid else GameEnums.Element.WATER])
			if key=="stabilizer" and not valid:source.data.elements.assign([GameEnums.Element.WATER])
			var trigger:=ActionTriggerActivation.new();trigger.simultaneous=valid and key=="resonator"
			source.data.effects.assign([effect(trigger,[slot])]);activate(0)
			check(count(key)==(1 if valid else 0),key+" success and rejection in real trigger pipeline")
			check(target.current_activations==1,key+" preserves activation cost")
			cleanup()
	setup();rune=put(0,GameEnums.Element.AIR);slot=modify(0,"pressurizer");activate(0);check(count("pressurizer")==1 and rune.current_activations==1,"Pressurizer Reader bonus path")
	rune.is_disabled=true;activate(0);check(count("pressurizer")==1,"Disabled Pressurizer does not pulse");cleanup()
	setup();rune=put(0,GameEnums.Element.EARTH,5);slot=modify(0,"catalyzer");activate(0);check(count("catalyzer")==1 and rune.current_activations==3,"Catalyzer real batch keeps inherited ceil cost")
	rune.current_activations=rune.get_max_activations();activate(0);check(count("catalyzer")==1,"Exhausted Catalyzer no-op");cleanup()
	setup();rune=put(0);slot=modify(0,"accumulator");slot.on_before_rune_read(battle);check(count("accumulator")==0,"Empty accumulator memory does not pulse")
	slot.gain_permanent_score(12,battle);check(count("accumulator")==1,"Accumulator stores new permanent score")
	slot.on_before_rune_read(battle);check(count("accumulator")==2 and rune.stat_modifiers.score_bonus==12,"Accumulator applies stored score")
	slot.on_rune_activation(battle);check(count("accumulator")==2 and rune.stat_modifiers.score_bonus==0 and rune.permanent_buffs.score_bonus==12,"Accumulator cleanup has no false pulse");cleanup()
	for valid in [false,true]:
		setup();rune=put(0);slot=modify(0,"purifier")
		grid.slot_processor.set_slot_data(slot,"purifier_had_anomaly",valid);slot.on_before_rune_read(battle)
		check(count("purifier")==(1 if valid else 0),"Purifier only actual anomaly conversion");slot.on_rune_activation(battle);check(count("purifier")==(1 if valid else 0),"Purifier restore silent");cleanup()
	setup();put(0);put(1);slot=modify(0,"conector");modify(1,"conector");activate(0)
	check(count("conector")==2,"Connector sender and actual recipient pulse")
	grid.grid[1].rune.is_disabled=true;activate(0);check(count("conector")==2,"Connector no eligible recipient does not pulse");cleanup()
	setup();slot=modify(0,"condenser");grid.residue_processor.on_reader_visit(slot,battle);check(count("condenser")==0,"Condenser no residue silent")
	for id in ["mana_residue","mana_anomaly"]:slot.slot.apply_residue(id)
	grid.residue_processor.on_reader_visit(slot,battle);check(count("condenser")==2 and slot.slot.has_specific_residue("mana_residue") and slot.slot.has_specific_residue("mana_anomaly"),"Condenser reader restores both residues")
	rune=put(1);var consume=load("res://scripts/effects/actions/action_consume_residue.gd").new();effect(consume,[slot]).execute(EffectContext.new(rune,grid.grid[1],battle));check(count("condenser")==3 and slot.slot.has_specific_residue("mana_residue"),"Condenser action consumption path");cleanup()
	for wide in [false,true]:
		setup();rune=put(6);slot=modify(6,"refractor");put(0 if wide else 1)
		var gift=load("res://scripts/effects/actions/action_buff_activation.gd").new();gift.value=ValueResolver.new();gift.value.base=1
		var around:=GameEffect.new();around.selector=SelectorAdjacent.new();around.action=gift
		around.execute(EffectContext.new(rune,slot,battle))
		check(count("refractor")==(1 if wide else 0),"Refractor pulses only when a diagonal takes part")
		var denied:=effect(score(10),[slot]);denied.condition=RejectCondition.new();denied.execute(EffectContext.new(rune,slot,battle))
		check(reader.total_score==0,"Refractor no longer waives a failed condition");cleanup()
	for element in GameEnums.BASE_ELEMENTS:
		setup();rune=put(1);rune.data.elements.clear();slot=modify(1,"transmuter");put(0,element);slot.on_before_rune_read(battle)
		check(count("transmuter")==1 and events[-1].result.element==element and element in rune.get_base_elements(),"Transmuter event is actual copied enum "+str(element))
		slot.on_before_rune_read(battle);check(count("transmuter")==1,"Transmuter already-owned no-op");cleanup()
	for trial in 12:
		setup();rune=put(1);rune.data.elements.clear();slot=modify(1,"transmuter");put(0).data.elements.assign(GameEnums.BASE_ELEMENTS);slot.on_before_rune_read(battle)
		check(rune.get_base_elements().size()==1 and events[-1].result.element==rune.get_base_elements()[0],"Transmuter multiple candidates uses result without second RNG");cleanup()
	setup();slot=modify(0,"dispenser");slot.on_before_rune_read(battle);slot.on_rune_activation(battle);check(count("dispenser")==0 and slot.is_empty(),"Dispenser reading does not create")
	slot.on_round_end(battle);rune=slot.rune;check(count("dispenser")==1 and rune!=null and not rune.has_meta(ModifierRevealHold.META),"Dispenser creates once; no presenter fallback visible")
	slot.on_round_end(battle);check(count("dispenser")==1 and slot.rune==rune,"Occupied Dispenser no-op");slot.remove_rune();slot.slot.data=slot.slot.data.duplicate();slot.slot.data.is_void=true;slot.on_round_end(battle);check(count("dispenser")==1 and slot.is_empty(),"Void Dispenser no-op");cleanup()
func enhancer_hooks()->void:
	setup();var rune:=put(0);var slot:=modify(0,"enhancer");var ctx:=EffectContext.new(rune,slot,battle)
	var buff=load("res://scripts/effects/actions/action_buff_activation.gd").new();buff.value=ValueResolver.new();buff.value.base=0
	check(buff._get_enhancer_multiplier(slot)==2 and count("enhancer")==0,"Enhancer preview query is silent")
	effect(buff,[slot]).execute(ctx);check(count("enhancer")==0,"Enhancer neutral absent to zero is silent")
	buff.value.base=3;effect(buff,[slot]).execute(ctx);check(count("enhancer")==1 and rune.stat_modifiers.activation_bonus==6,"Enhancer actual doubled buff")
	var composite:=ActionComposite.new();composite.actions.assign([score(0,true),score(2,true)]);effect(composite,[slot]).execute(ctx)
	check(count("enhancer")==2 and rune.permanent_buffs.score_bonus==4,"Composite observes child benefit once, zero child silent")
	var create=load("res://scripts/effects/actions/action_create_rune.gd").new();create.activation_bonus=3;var other:=modify(1,"enhancer");effect(create,[other]).execute(ctx)
	check(count("enhancer")==3 and other.rune.permanent_buffs.activation_bonus==6,"Enhancer initial creation buff is observed")
	cleanup()
func presentation()->void:
	var main=load("res://scenes/main.tscn").instantiate();root.add_child(main);current_scene=main
	for i in 12:await process_frame
	main._on_view_panel_requested()
	var coord:=Vector2i(1,1);var slot:GridSlot=main.grid_manager.get_slot(coord)
	slot.remove_rune();slot.slot.apply_modifier(load("res://resources/slot_modifiers/slot_dispenser.tres"));main._on_grid_slot_changed(coord)
	var cell:SlotUI=main.grid_ui_slots[coord];var presenter=cell.modifier_activation_presenter
	var ctx:=BattleContext.new(main.grid_manager);ctx.event_bus=bus;bus.set_battle_references(ctx,main.grid_manager)
	slot.on_round_end(ctx)
	check(slot.rune!=null and presenter.visual.active and not cell.rune_ui.visible,"Production presenter holds new rune before UI frame")
	var generated:=slot.rune;var rect:=cell.get_global_rect();var scale:=cell.scale
	main._on_grid_slot_changed(coord);check(presenter.visual.active and not cell.rune_ui.visible,"update_slot_info preserves in-flight hold")
	await create_timer(.8).timeout
	check(cell.rune_ui.visible and not generated.has_meta(ModifierRevealHold.META) and cell.scale==scale and cell.get_global_rect()==rect,"Completed reveal restores rune without scaling equipment")
	slot.remove_rune();main._on_grid_slot_changed(coord);slot.on_round_end(ctx);generated=slot.rune;presenter.cancel()
	check(cell.rune_ui.visible and not generated.has_meta(ModifierRevealHold.META),"Cancel releases exact identity")
	slot.remove_rune();main._on_grid_slot_changed(coord);slot.on_round_end(ctx);generated=slot.rune
	var replacement:=RuneInstance.new(load("res://resources/runes/common/rune_rocha.tres").duplicate(true));slot.set_rune(replacement);main._on_grid_slot_changed(coord)
	check(cell.rune_ui.visible and not presenter.visual.active and not generated.has_meta(ModifierRevealHold.META),"Replacement cancels old token without hiding replacement")
	slot.remove_rune();main._on_grid_slot_changed(coord);slot.on_round_end(ctx);generated=slot.rune;main._generate_grid_ui()
	for i in 3:await process_frame
	cell=main.grid_ui_slots[coord];presenter=cell.modifier_activation_presenter
	check(cell.rune_ui.visible and not generated.has_meta(ModifierRevealHold.META),"Rebuild safely reveals without hold leak")
	slot.slot.apply_modifier(load("res://resources/slot_modifiers/slot_igniter.tres"));slot.set_rune(replacement);replacement.data.elements.assign([GameEnums.Element.FIRE]);main._on_grid_slot_changed(coord)
	slot.on_before_rune_read(ctx);slot.remove_rune();main._on_grid_slot_changed(coord)
	check(presenter.visual.active,"Successful equipment pulse survives rune destruction")
	await create_timer(.8).timeout;check(not presenter.visual.active,"Destroyed-rune pulse completes")
	slot.set_rune(replacement);main._on_grid_slot_changed(coord)
	for i in 40:slot.on_before_rune_read(ctx)
	check(presenter.visual.active and presenter.pending.size()>0,"Burst coalesces into one pending result")
	var captured=bus.capture_modifier_presentations(main.grid_manager);var played:int=presenter.visual.played
	await create_timer(1.55).timeout;check(not presenter.is_pending() and presenter.visual.played==played+1,"Forty successes bounded to two visual cycles")
	slot.on_before_rune_read(ctx);captured=bus.capture_modifier_presentations(main.grid_manager);bus.round_started.emit();slot.on_before_rune_read(ctx);bus.cancel_modifier_presentations(captured)
	check(presenter.visual.active,"Old drain epoch cannot cancel new-round presentation")
	var other:GridSlot=main.grid_manager.get_slot(Vector2i(2,1));other.slot.apply_modifier(load("res://resources/slot_modifiers/slot_charger.tres"));other.set_rune(RuneInstance.new(replacement.data.duplicate(true)));main._on_grid_slot_changed(other.grid_position);other.slot.equipment.stored_charges=1;other.on_round_start(ctx)
	check(presenter.visual.active and main.grid_ui_slots[other.grid_position].modifier_activation_presenter.visual.active,"Independent slots animate concurrently")
	slot.slot.apply_modifier(load("res://resources/slot_modifiers/slot_transmuter.tres"));var transmuted:=RuneInstance.new(replacement.data.duplicate(true));transmuted.data.elements.clear();slot.set_rune(transmuted);main._on_grid_slot_changed(coord)
	for element in [GameEnums.Element.FIRE,GameEnums.Element.WATER,GameEnums.Element.SPIRIT]:
		var previous:=RuneInstance.new(replacement.data.duplicate(true));previous.data.elements.assign([element]);main.grid_manager.get_slot(Vector2i(0,1)).set_rune(previous);slot.on_before_rune_read(ctx)
	check(presenter.visual.elemental_variant=="fire" and presenter.pending.element==GameEnums.Element.SPIRIT,"Transmuter queue keeps latest actual copied result")
	await create_timer(.78).timeout;check(presenter.visual.elemental_variant=="spirit" and GameEnums.Element.SPIRIT in transmuted.get_base_elements(),"Pending Transmuter playback uses actual last element")
	await create_timer(.78).timeout;check(not presenter.is_pending(),"Transmuter burst has bounded drain")
	main.queue_free();await process_frame;check(not bus.modifier_presentations_pending(captured),"Disposed presentation leaves no drain leak")
	bus.set_battle_references(null,null)
func reader_drain()->void:
	for key in ["dispenser","igniter"]:
		setup();var slot:=modify(0,key)
		for index in range(1,grid.grid.size()):grid.grid[index].slot.data=grid.grid[index].slot.data.duplicate();grid.grid[index].slot.data.is_void=true
		if key=="igniter":put(0,GameEnums.Element.FIRE)
		var cell:SlotUI=load("res://scenes/Slot.tscn").instantiate();cell.grid_coord=slot.grid_position;root.add_child(cell);cell.set_locked_state(true);cell.update_slot_info(slot);cell.set_rune(slot.rune)
		grid.slot_changed.connect(func(_coord):cell.set_rune(slot.rune);cell.update_slot_info(slot))
		for i in 3:await process_frame
		var completed:=[0];var released_on_finish:=[false]
		reader.sequence_finished.connect(func(_score):completed[0]+=1;released_on_finish[0]=not cell.modifier_activation_presenter.is_pending() and cell.rune_ui.visible)
		reader.step_delay=.001;reader.start_sequence()
		await create_timer(.08).timeout
		check(completed[0]==0 and cell.modifier_activation_presenter.visual.active,key+" real Reader waits at panel boundary without relics")
		if key=="dispenser":check(not cell.rune_ui.visible,"Real finish keeps generated rune hidden during pulse")
		await create_timer(.85).timeout
		check(completed[0]==1 and released_on_finish[0],key+" real sequence_finished follows reveal/completed final pulse")
		cell.queue_free();await process_frame;cleanup()
	setup();var slot:=modify(0,"dispenser")
	for index in range(1,grid.grid.size()):grid.grid[index].slot.data=grid.grid[index].slot.data.duplicate();grid.grid[index].slot.data.is_void=true
	var cell:SlotUI=load("res://scenes/Slot.tscn").instantiate();cell.grid_coord=slot.grid_position;root.add_child(cell);cell.update_slot_info(slot)
	grid.slot_changed.connect(func(_coord):cell.set_rune(slot.rune);cell.update_slot_info(slot))
	for i in 3:await process_frame
	var completed:=[0];reader.sequence_finished.connect(func(_score):completed[0]+=1);reader.step_delay=.001;reader.start_sequence()
	await create_timer(.08).timeout;var old_rune:=slot.rune;reader.stop_sequence();slot.remove_rune();cell.set_rune(null);cell.update_slot_info(slot);reader.start_sequence()
	await create_timer(.08).timeout
	check(completed[0]==0 and cell.modifier_activation_presenter.visual.active and not cell.rune_ui.visible and not old_rune.has_meta(ModifierRevealHold.META),"Restart during real drain releases old hold and preserves new sequence pulse")
	await create_timer(.85).timeout;check(completed[0]==1 and cell.rune_ui.visible,"Only new Reader generation finishes after reveal")
	cell.queue_free();await process_frame;cleanup()
func run()->void:
	EffectLogger.enabled=false;seed(141);bus=root.get_node("EventBus");bus.modifier_effect_applied.connect(on_result)
	result_hooks();enhancer_hooks();await presentation();await reader_drain()
	bus.modifier_effect_applied.disconnect(on_result);bus.is_battle_active=false;bus.round_ledger=null
	print("%d checks, %d failures"%[checks,failures]);quit(0 if failures==0 else 1)
