class_name InfiniteLoopDetector
extends RefCounted

## Detects cyclic activation patterns in the reader sequence.
## Uses pattern matching to identify when the same sequence of runes is being
## activated repeatedly, indicating an infinite loop.

## Única constante de design: quantas repetições do ciclo confirmam um loop real.
## Valores menores = detecção mais rápida, mas risco de falso positivo.
## Valores maiores = mais seguro, mas o loop roda mais tempo antes de ser interrompido.
## A volta inicial já conta: A→B→C rompe no 60º acionamento do padrão.
const MIN_REPETITIONS: int = 20

## Caos embaralha as runas que recarrega, e um ciclo assim nunca repete a mesma
## ordem. Nenhum painel sem ciclo chega a tantos acionamentos numa rodada.
const RUNAWAY_LIMIT: int = 1000
var _since_last_loop := 0

## Derivados do grid — calculados em _init():
## O maior ciclo possível é o painel inteiro (5×5 = 25 runas).
## O buffer precisa caber MIN_REPETITIONS ciclos completos para detecção.
var max_cycle_length: int = 25
var buffer_size: int

## Buffer circular de ativações: [{rune_id, slot_position, remaining_activations}]
var activation_buffer: Array[Dictionary] = []

## Loops detectados durante esta sessão
var detected_loops: Array[Dictionary] = []


func _init() -> void:
	# GridManager.GRID_SIZE is 5, so max_cycle_length = 25
	max_cycle_length = 5 * 5  # Hardcoded to avoid dependency on GridManager class
	buffer_size = max_cycle_length * MIN_REPETITIONS


func _minimum_period() -> int:
	if not activation_buffer.is_empty() and activation_buffer.back().rune_id == &"the_machine":
		return 1
	return 2


## Count complete, stable repeats at the end of the same chronological buffer.
## This visual estimate never records a confirmed loop or changes the breaker.
func heat_candidate() -> Dictionary:
	var count := activation_buffer.size()
	for period in range(_minimum_period(), mini(max_cycle_length, count >> 1) + 1):
		var matched := period
		while matched < mini(count, period * MIN_REPETITIONS):
			var early := activation_buffer[count - 1 - matched]
			var late := activation_buffer[count - 1 - matched + period]
			if early.rune_id != late.rune_id or early.slot_position != late.slot_position:
				break
			if late.remaining_activations < early.remaining_activations:
				break
			matched += 1
		var repeats := floori(float(matched) / period)
		if repeats >= 2:
			var cells: Array[Vector2i] = []
			for index in range(count - period, count):
				var cell: Vector2i = activation_buffer[index].slot_position
				if not cells.has(cell):
					cells.append(cell)
			return {"cells": cells, "repeats": repeats}
	return {}


## Records an activation in the buffer.
## Call this after each rune activation in the reader.
func record_activation(rune_id: StringName, slot_position: Vector2i, remaining_activations: int) -> void:
	var entry := {
		"rune_id": rune_id,
		"slot_position": slot_position,
		"remaining_activations": remaining_activations
	}
	activation_buffer.append(entry)
	_since_last_loop += 1
	
	# Trim buffer if it exceeds max size
	if activation_buffer.size() > buffer_size:
		activation_buffer.pop_front()
	
	print("[InfiniteLoopDetector] Recorded: %s at %s (remaining: %d)" % [
		rune_id, str(slot_position), remaining_activations
	])


## Checks for a cyclic pattern in the activation buffer.
## Returns {} if no loop detected, or a Dictionary with loop data:
## {cycle_runes: Array[StringName], cycle_slots: Array[Vector2i], cycle_length: int, repetitions: int}
func check_for_loop() -> Dictionary:
	var buf_size := activation_buffer.size()
	
	var min_period := _minimum_period()
	if buf_size < MIN_REPETITIONS * min_period:
		return {}
	
	print("[InfiniteLoopDetector] Checking for loops... buffer_size=%d" % buf_size)
	
	# Test each possible cycle length from smallest (2) to largest
	for k in range(min_period, max_cycle_length + 1):
		var required_size := k * MIN_REPETITIONS
		if buf_size < required_size:
			continue
		
		var loop_data := _check_cycle_length(k, required_size)
		if not loop_data.is_empty():
			_since_last_loop = 0
			return loop_data
	
	return _check_runaway()


## The last board's worth of activations stands in for a cycle without a pattern.
func _check_runaway() -> Dictionary:
	if _since_last_loop < RUNAWAY_LIMIT:
		return {}
	_since_last_loop = 0
	var recent := activation_buffer.slice(-max_cycle_length)
	var cycle_runes: Array[StringName] = []
	var cycle_slots: Array[Vector2i] = []
	for entry in recent:
		cycle_runes.append(entry.rune_id)
		cycle_slots.append(entry.slot_position)
	var loop_data := {
		"cycle_runes": cycle_runes,
		"cycle_slots": cycle_slots,
		"cycle_length": recent.size(),
		"repetitions": MIN_REPETITIONS
	}
	detected_loops.append(loop_data)
	return loop_data


## Helper: Check if the last (k * MIN_REPETITIONS) entries form a repeating cycle of length k.
func _check_cycle_length(k: int, required_size: int) -> Dictionary:
	var buf_size := activation_buffer.size()
	var start_idx := buf_size - required_size
	
	# Extract the base pattern (first k entries in the window)
	var base_pattern: Array[StringName] = []
	for i in range(k):
		base_pattern.append(activation_buffer[start_idx + i]["rune_id"])
	
	print("[InfiniteLoopDetector] Testing cycle_length=%d... pattern=%s" % [k, str(base_pattern)])
	
	# Check if this pattern repeats MIN_REPETITIONS times
	for rep in range(1, MIN_REPETITIONS):
		var rep_start := start_idx + rep * k
		for i in range(k):
			var entry := activation_buffer[rep_start + i]
			if entry["rune_id"] != base_pattern[i] or entry["slot_position"] != activation_buffer[start_idx+i]["slot_position"]:
				# Pattern doesn't match at this repetition
				return {}
	
	print("[InfiniteLoopDetector] Pattern repeated %d/%d times. Checking activation stability..." % [
		MIN_REPETITIONS, MIN_REPETITIONS
	])
	
	# Verify that remaining_activations are stable (not decreasing = true infinite loop)
	# Compare the first and last repetition
	var is_stable := _check_activation_stability(start_idx, k)
	if not is_stable:
		print("[InfiniteLoopDetector] Activations are decreasing, loop will converge naturally")
		return {}
	
	# Loop confirmed! Extract cycle data
	var cycle_runes: Array[StringName] = []
	var cycle_slots: Array[Vector2i] = []
	for i in range(k):
		var entry := activation_buffer[start_idx + i]
		cycle_runes.append(entry["rune_id"])
		cycle_slots.append(entry["slot_position"])
	
	var loop_data := {
		"cycle_runes": cycle_runes,
		"cycle_slots": cycle_slots,
		"cycle_length": k,
		"repetitions": MIN_REPETITIONS
	}
	
	detected_loops.append(loop_data)
	
	print("[InfiniteLoopDetector] LOOP DETECTED: cycle_length=%d, runes=%s" % [k, str(cycle_runes)])
	
	return loop_data


## Helper: Check if activations are stable across repetitions.
## Returns true if remaining_activations are NOT decreasing (true infinite loop).
func _check_activation_stability(start_idx: int, k: int) -> bool:
	# Compare remaining_activations between first and last repetition
	for i in range(k):
		var first_entry := activation_buffer[start_idx + i]
		var last_entry := activation_buffer[start_idx + (MIN_REPETITIONS - 1) * k + i]
		
		# If activations are decreasing, the loop will eventually end naturally
		if last_entry["remaining_activations"] < first_entry["remaining_activations"]:
			return false
	
	return true


## Returns the total number of loops detected during this session.
func get_total_loops_detected() -> int:
	return detected_loops.size()


## Clears the buffer and detected loops. Call when starting a new battle.
func reset() -> void:
	activation_buffer.clear()
	detected_loops.clear()
	_since_last_loop = 0
	print("[InfiniteLoopDetector] Reset")
