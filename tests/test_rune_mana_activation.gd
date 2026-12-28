extends "res://tests/test_rune_interactions.gd"
## Source attribution is exercised through production RuneInstance + EventBus.
var fx: Node
var battle: BattleContext
var bus: Node
var slot: GridSlot

class RecursiveScore extends EffectAction:
	var depth:=0
	func execute(ctx: EffectContext,_targets: Array[GridSlot]) -> void:
		ctx.battle.add_score(25,ctx.source_rune)
		if depth==0:
			depth+=1
			ctx.source_rune.on_activate(ctx.battle,ctx.source_slot)
			depth-=1
			ctx.battle.add_score(100,ctx.source_rune)

func scored_data(score: int) -> RuneData:
	var data: RuneData=load("res://resources/runes/common/rune_labareda.tres").duplicate(true)
	var effect: GameEffect=load("res://resources/effects/rune_effects/ge_s3_labareda_score_100.tres").duplicate(true)
	effect.action.value.base=float(score)
	data.effects.assign([effect])
	return data

func activate(score: int) -> RuneInstance:
	fx.clear()
	main.grid_manager.remove_rune(Vector2i(1,1))
	main.grid_manager.place_rune(scored_data(score),Vector2i(1,1))
	slot=main.grid_manager.get_slot(Vector2i(1,1))
	battle.set_current_context(slot,slot.rune)
	slot.rune.on_activate(battle,slot)
	return slot.rune

func run() -> void:
	if not OS.get_user_data_dir().contains("runes-victory-tests"):quit(1);return
	EffectLogger.enabled=false
	main=load("res://scenes/main.tscn").instantiate()
	viewport=SubViewport.new();viewport.size=Vector2i(640,360);viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	var host:=SubViewportContainer.new();host.size=Vector2(640,360)
	root.size=Vector2i(640,360);root.add_child(host);host.add_child(viewport);viewport.add_child(main);current_scene=host
	capture="--capture" in OS.get_cmdline_user_args()
	await settle();main._on_view_panel_requested();await settle()
	bus=root.get_node("EventBus")
	fx=root.get_node("JuiceManager")._mana_activation
	fx.manual=true
	battle=BattleContext.new(main.grid_manager)
	bus.set_battle_references(battle,main.grid_manager)
	for score in [0,-25,1,25,100,400,800]:
		var rune:=activate(score)
		check(fx.pending.is_empty(),"Synchronous finished closes scope "+str(score))
		check(fx.pulses.size()==1,"Every valid activation has visible base, including zero "+str(score))
		if not fx.pulses.is_empty():
			check(fx.pulses[0].score==score,"Score is not cumulative "+str(score))
			check(is_equal_approx(fx.pulses[0].strength,fx.strength_for(score)),"Base plus own score scale "+str(score))
		check(not rune.can_activate(),"Presentation preserves spent sole charge")
		var count: int=fx.pulses.size()
		rune.on_activate(battle,slot)
		check(fx.pulses.size()==count,"Exhausted rejects activation")
	check(is_equal_approx(fx.strength_for(0),0.6),"Zero has visible base strength")
	check(fx.strength_for(-25)==fx.strength_for(0),"Negative score preserves base")
	check(fx.strength_for(1)>fx.strength_for(0) and fx.strength_for(25)>fx.strength_for(1) and fx.strength_for(100)>fx.strength_for(25),"Positive own points add above base monotonically")
	check(is_equal_approx(fx.strength_for(100),0.6+0.4*log(5.0)/log(17.0)),"100 points add normalized power to universal base")
	check(fx.strength_for(400)==fx.strength_for(800),"400 cap")
	var rune:=activate(25)
	battle.add_score(999,rune);battle.add_score(999,null)
	check(fx.pulses[0].score==25,"Passive and null scores after finished are excluded")
	fx.clear();rune.reset_state();rune.permanent_elements.assign([GameEnums.Element.WATER])
	rune.on_activate(battle,slot)
	check(fx.pulses[0].elements==rune.get_elements() and fx.pulses[0].elements.size()==2,"Effective permanent multielements captured")
	fx.clear();rune.reset_state();rune.set_element_override([GameEnums.Element.AIR])
	rune.on_activate(battle,slot)
	check(fx.pulses[0].elements==[GameEnums.Element.AIR],"Effective override captured")
	for own_score in [0,100]:
		rune=activate(own_score);fx.clear();rune.reset_state()
		slot.add_state("obscurecido",1)
		rune.on_activate(battle,slot)
		check(fx.pulses.size()==1 and fx.pulses[0].elements.is_empty(),"Obscurecido still activates with neutral pulse "+str(own_score))
		if not fx.pulses.is_empty():
			check(fx.pulses[0].score==own_score and is_equal_approx(fx.pulses[0].strength,fx.strength_for(own_score)),"Neutral pulse preserves own score and base "+str(own_score))
			fx.advance(.2)
			var neutral_weights:PackedVector4Array=main.grid_ui_slots[Vector2i(1,1)]._mana_material.get_shader_parameter("activation_weights")
			check(neutral_weights[0].y==0 and is_finite(neutral_weights[0].x) and neutral_weights[0].x>0,"Empty element mask has finite nonzero energy "+str(own_score))
		slot.remove_state("obscurecido");fx.clear();rune.reset_state();rune.on_activate(battle,slot)
		check(fx.pulses.size()==1 and fx.pulses[0].elements==[GameEnums.Element.FIRE],"Clearing obscurecido restores effective elemental response "+str(own_score))
	fx.clear();rune.reset_state();rune.is_disabled=true;rune.on_activate(battle,slot)
	check(fx.pulses.is_empty(),"Disabled activation does not create pulse")
	rune=activate(25);fx.clear();rune.reset_state()
	rune.stat_modifiers.activation_bonus=4
	rune.data.effects[0].action=RecursiveScore.new()
	rune.on_activate(battle,slot)
	check(fx.pending.is_empty() and fx.pulses.size()==2,"Nested same-source scopes close")
	check(fx.pulses[0].score==25 and fx.pulses[1].score==125,"Nested inner and resumed outer have distinct own scores")
	fx.clear();rune.reset_state();rune.stat_modifiers.activation_bonus=4
	rune.data.effects[0].action=load("res://resources/effects/rune_effects/ge_s3_labareda_score_100.tres").duplicate(true).action
	battle.begin_simultaneous_batch();rune.on_activate(battle,slot);rune.on_activate(battle,slot);battle.end_simultaneous_batch()
	check(fx.pulses.size()==2 and fx.pulses[0].batch==fx.pulses[1].batch,"Repeated same-frame batch remains separate")
	fx.advance(.2)
	var ui: SlotUI=main.grid_ui_slots[Vector2i(1,1)]
	check(ui._mana_material.get_shader_parameter("activation_count")==2,"Real production material receives pulses")
	check(ui.scale==Vector2.ONE and ui.rune_ui.modulate==Color.WHITE,"Old flash and scale do not obscure mana")
	ui.update_slot_info(slot);fx.advance(0.)
	check(ui._mana_material.get_shader_parameter("activation_count")==2,"Material recreation retains active piece pulse")
	fx.advance(3.)
	check(fx.pulses.is_empty() and ui._mana_material.get_shader_parameter("activation_count")==0,"Duration returns exactly to idle")
	activate(100);main._generate_grid_ui()
	check(fx.pulses.is_empty() and fx.pending.is_empty(),"Grid rebuild clears even reused dictionary")
	activate(100);bus.battle_ended.emit(100,200,false)
	check(fx.pulses.is_empty() and fx.context==null,"Battle end disconnects and clears")
	activate(100);bus.battle_started.emit(1)
	check(fx.pulses.is_empty() and fx.context==null,"Battle restart clears")
	activate(100);bus.panel_completed.emit(null)
	check(fx.pulses.is_empty(),"Panel completion clears")
	activate(100);var old:=battle;battle=BattleContext.new(main.grid_manager);bus.set_battle_references(battle,main.grid_manager)
	activate(25)
	check(not old.score_event.is_connected(fx.on_score),"New context disconnects old score source")
	fx.clear()
	main.grid_manager.remove_rune(Vector2i(1,1))
	main.grid_manager.place_rune(load("res://resources/runes/uncommon/rune_acido.tres"),Vector2i(1,1))
	slot=main.grid_manager.get_slot(Vector2i(1,1));battle.set_current_context(slot,slot.rune)
	slot.rune.on_activate(battle,slot)
	check(fx.pulses.size()==1,"Native non-scoring Acido creates a base pulse")
	if not fx.pulses.is_empty():
		check(fx.pulses[0].score==0 and is_equal_approx(fx.pulses[0].strength,0.6),"Native Acido keeps zero real score and universal base")
		check(fx.pulses[0].elements==[GameEnums.Element.FIRE,GameEnums.Element.WATER],"Native Acido keeps both elements at base")
		fx.advance(.2)
		var weights:PackedVector4Array=main.grid_ui_slots[Vector2i(1,1)]._mana_material.get_shader_parameter("activation_weights")
		var age:float=.2/fx.pulses[0].duration
		var envelope:float=sin(PI*clampf(age*2.5,0.0,0.5))*pow(1.0-age,1.25)
		check(is_equal_approx(weights[0].x*2.0,0.6*envelope),"Multielement base divides energy rather than doubling it")
	fx.clear();fx.on_finished(slot,slot.rune);fx.on_score(999,null)
	check(fx.pulses.is_empty(),"Finished or null score without activation never creates a pulse")
	# Null/unrelated source cannot color a live scope; signed contributions sum.
	fx.clear();rune=activate(25);fx.clear();rune.reset_state()
	fx.on_activation(slot,rune)
	fx.on_score(999,null);fx.on_score(999,RuneInstance.new(scored_data(100)))
	fx.on_score(100,rune);fx.on_score(-75,rune);fx.on_finished(slot,rune)
	check(fx.pulses.size()==1 and fx.pulses[0].score==25,"Null/unrelated sources rejected and signed own sum retained")
	fx.clear()
	var other:=RuneInstance.new(scored_data(100))
	fx.on_activation(slot,rune,1);fx.on_score(25,rune)
	fx.on_activation(slot,other,2);fx.on_score(100,other);fx.on_score(25,rune)
	fx.on_finished(slot,other,2);fx.on_score(50,rune);fx.on_finished(slot,rune,1)
	check(fx.pulses.size()==2 and fx.pulses[0].score==100 and fx.pulses[1].score==100,"Nested distinct sources remain independent before and after return")
	fx.clear()
	for i in 40:
		fx.on_activation(slot,rune);fx.on_score(25,rune);fx.on_finished(slot,rune)
	check(fx.pulses.size()==32,"Visual queue is bounded without changing gameplay")
	# Destruction executes inside ON_READ; its source survives only in the scope.
	rune=activate(100);fx.clear();rune.reset_state()
	var destroy:GameEffect=rune.data.effects[0].duplicate(true);destroy.action=ActionDestroyRune.new()
	rune.data.effects.append(destroy);rune.on_activate(battle,slot)
	check(slot.rune==null and fx.pulses.size()==1 and fx.pulses[0].score==100,"Self-destruction keeps source snapshot and own power")
	await settle();fx.advance(.2)
	check(main.grid_ui_slots[Vector2i(1,1)]._mana_material.get_shader_parameter("activation_count")==1,"Self-destroyed RuneUI does not remove piece response")
	# Same identity string but new group after reset must accept current activations.
	var panel:PanelInstance=main._panel_manager.get_panel(0)
	var previous_group:ManaPieceVisual=panel.mana_visual_groups[0]
	panel.full_reset();main._refresh_grid_ui_from_logic()
	rune=activate(100)
	check(fx.pulses.size()==1 and fx.fields[previous_group.identity].group!=previous_group,"Reset with stable string identity discovers fresh group")
	# Native battle path: no effect replacements, real mouse click starts Reader.
	fx.clear();fx.manual=false
	for coord in main.grid_ui_slots:main.grid_manager.remove_rune(coord)
	main.grid_manager.place_rune(load("res://resources/runes/common/rune_labareda.tres"),Vector2i(0,0))
	main.grid_manager.place_rune(load("res://resources/runes/common/rune_explosao.tres"),Vector2i(0,1))
	main.grid_manager.place_rune(load("res://resources/runes/common/rune_gota.tres"),Vector2i(1,0))
	main.grid_manager.place_rune(load("res://resources/runes/uncommon/rune_acido.tres"),Vector2i(2,0))
	await settle()
	var activator:Node2D=main.get_node("UI/GameUI/ativador")
	var sprite:Sprite2D=activator.get_node("Sprite2D")
	var used:Rect2i=sprite.texture.get_image().get_used_rect()
	var hit:=sprite.get_rect().position+Vector2(used.get_center())
	check(activator._is_opaque_pixel(hit),"Activator gesture targets authored opaque sprite pixel")
	var motion:=InputEventMouseMotion.new();motion.position=sprite.to_global(hit);motion.global_position=motion.position
	if capture:
		# Offscreen Windows rendering polls the real OS cursor over synthetic motion.
		# Input is covered by the default headless run; rendered proof calls the same action.
		main.game_manager.start_battle()
	else:
		Input.parse_input_event(motion)
		var click:=InputEventMouseButton.new();click.position=motion.position;click.global_position=motion.position;click.button_index=MOUSE_BUTTON_LEFT;click.pressed=true
		Input.parse_input_event(click);await settle();click=click.duplicate();click.pressed=false;Input.parse_input_event(click);await settle()
	check(bus.is_battle_active,"Native battle action starts Reader" if capture else "Real activator mouse input starts battle")
	var native_pulses:Array=[];var photographed:=false
	var light: Node = main.get_node("UI/GameUI/PanelInscription/ReaderLight")
	var heard_bass := false
	var reached_crystal := false
	var reached_discharge := false
	var stayed_in_battle := true
	for frame in 1200:
		if light.bass.playing:
			heard_bass = true
		if light.crystal.visible:
			reached_crystal = true
			reached_discharge = reached_discharge or light.crystal.frame >= 24
			stayed_in_battle = stayed_in_battle and bus.is_battle_active
		for event in fx.pulses:
			if not native_pulses.any(func(e):return e.rune_id==event.rune_id):native_pulses.append(event.duplicate(true))
			if capture and not photographed and event.age>.25:
				await snap("mana-native-reader");photographed=true
		if not bus.is_battle_active:break
		await create_timer(.01).timeout
	check(heard_bass and reached_crystal and reached_discharge, "The activator leads from the symphony to absorption and the discharge")
	check(stayed_in_battle and not light.orb.visible and not light.crystal.visible and not light.bass.playing, "Round result waits for the discharge and clears both effects")
	check(not native_pulses.is_empty(),"Native Reader score reaches production GPU pulses")
	check(native_pulses.any(func(e):return e.score==100 and e.elements==[GameEnums.Element.FIRE]),"Native Labareda generates its own 100 score")
	check(native_pulses.any(func(e):return e.elements==[GameEnums.Element.FIRE,GameEnums.Element.WATER] and e.score==0 and is_equal_approx(e.strength,0.6)),"Native Reader gives Acido base without invented points")
	check(not bus.is_battle_active and fx.pulses.is_empty() and fx.context==null,"Real battle finish clears pulse state and context")
	FileAccess.open(OS.get_user_data_dir().path_join("mana-native-reader.json"),FileAccess.WRITE).store_string(JSON.stringify(native_pulses,"\t"))
	# Empty slots still get their reader/residue visits. With no activation
	# the next panel has no musical ending to discharge.
	if main.victory_laser.playing:
		await main.victory_laser.finished
		await settle()
	check(main.game_manager._result_screen != null, "The result is ready before continuing to another reading")
	if main.game_manager._result_screen:
		main.game_manager._result_screen.continue_pressed.emit()
	await settle()
	for coord in main.grid_ui_slots:
		main.grid_manager.remove_rune(coord)
	var silent_slot: GridSlot = main.grid_manager.get_slot(Vector2i.ZERO)
	silent_slot.slot.apply_residue("mana_residue")
	main.game_manager.start_battle()
	var invented_finale := false
	var silent_deadline := Time.get_ticks_msec() + 6000
	while bus.is_battle_active and Time.get_ticks_msec() < silent_deadline:
		invented_finale = invented_finale or light.bass.playing or light.crystal.visible
		await process_frame
	check(not bus.is_battle_active and not invented_finale and not silent_slot.slot.has_specific_residue("mana_residue"), "A silent panel collects its residue and finishes without a bass or crystal discharge")
	fx.clear();fx.bind_context(null)
	main.queue_free();await settle();fx.advance(0.)
	check(fx.fields.is_empty() and fx.slots.is_empty(),"Scene teardown releases group and UI references")
	print("MANA ACTIVATION: %d checks, %d failures"%[checks,failures])
	quit(1 if failures else 0)
