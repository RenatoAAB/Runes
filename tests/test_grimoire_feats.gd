extends SceneTree

const Feats := preload("res://scripts/logic/grimoire_feats.gd")
var earned: Array[String] = []
var failures := 0
var checks := 0


func _initialize() -> void:
	call_deferred("run")


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func run() -> void:
	EffectLogger.enabled = false
	var grid := GridManager.new()
	root.add_child(grid)
	var reader := Reader.new()
	var observer := Feats.new()
	observer.bind_reader(reader)
	observer.achieved.connect(earned.append)
	var first := RuneInstance.new(load("res://resources/runes/common/rune_gota.tres"))
	var second := RuneInstance.new(first.data)
	var cell := grid.get_slot(Vector2i.ZERO)
	var other := grid.get_slot(Vector2i.RIGHT)
	var battle := BattleContext.new(grid)
	reader.sequence_started.emit(battle)
	battle.rune_activation_started.emit(cell, first, -1)
	battle.rune_activation_started.emit(other, second, -1)
	battle.rune_activation_started.emit(cell, first, 1)
	battle.rune_activation_started.emit(cell, first, 1)
	battle.rune_activation_started.emit(other, second, 2)
	check(earned.is_empty(), "Sequential reads and repeated copies are not simultaneous")
	battle.on_rune_destroyed(cell, first)
	battle.on_rune_destroyed(other, second)
	check(earned == ["cinzento"], "One grant for destruction")
	var deposit := ActionApplyResidue.new()
	deposit.residue_id = "mana_residue"
	deposit.execute(EffectContext.new(first, cell, battle), [cell])
	reader.sequence_finished.emit(1)
	var previous := battle
	battle = BattleContext.new(grid)
	reader.sequence_started.emit(battle)
	battle.rune_activation_started.emit(other, second, 1)
	previous.rune_activation_started.emit(other, second, 1)
	check(earned.size() == 1, "Batch ids are scoped to the active reading")
	battle.rune_activation_started.emit(cell, first, 1)
	check(earned == ["cinzento", "tempestuoso"], "Two copies in one chain")
	var ctx := EffectContext.new(second, other, battle)
	deposit.residue_id = "mana_anomaly"
	deposit.execute(ctx, [other])
	check(earned.size() == 2, "Missing crystallization")
	ActionPetrify.new().execute(ctx, [cell])
	check(earned == ["cinzento", "tempestuoso", "alquimico"], "Three creations across two rounds of a run")
	reader.sequence_stopped.emit()
	observer.free()
	earned.clear()
	observer = Feats.new()
	observer.bind_reader(reader)
	observer.achieved.connect(earned.append)
	battle = BattleContext.new(grid)
	reader.sequence_started.emit(battle)
	ctx = EffectContext.new(second, other, battle)
	battle.effect_resolved.emit(&"mana_collect", cell, cell)
	battle.record_residue_created("mana_anomaly")
	ActionPetrify.new().execute(ctx, [other])
	reader.sequence_finished.emit(1)
	check(earned.is_empty(), "A new run cannot inherit deposits or count collection")
	battle = BattleContext.new(grid)
	reader.sequence_started.emit(battle)
	deposit.residue_id = "mana_residue"
	deposit.execute(EffectContext.new(first, cell, battle), [cell])
	reader.sequence_finished.emit(1)
	check(earned == ["alquimico"], "Modifier anomalies count across readings of this run")
	observer.free()
	reader.free()
	grid.free()
	print("Grimoire feats: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
