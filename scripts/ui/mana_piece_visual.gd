class_name ManaPieceVisual
extends RefCounted
## One bounded reflective heightfield per actual piece; shared slot edges are fluid.
const DX := 2.0
const DT := 1.0/60.0
const WAVE_SPEED := 36.0
const DAMPING := 0.60
const DROP_INTERVAL := 1.6
const DRIVE_ACCELERATION := 6.5
## Playback scales the shared wall clock only; the seeded physical loop stays intact.
const PLAYBACK_SPEED := 0.5
const LOOP_BANK := preload("res://resources/visual/mana_loop_states.res")
# Residual heat affects the displayed standing wave only. No extra physics
# steps, force, elemental displacement, or changes to the shared panel clock.
const HOT_SECONDS := 2.75
var afterheat_scale := 1.0
var warmth := Vector3(0.0,0.0,-1.0)
var _turn_start := 0.0
var _warm_wave: Dictionary = {}
var loop_seeded := false
var loop_seed_usec := 0
var drive_indices := PackedInt32Array()
var drive_weights := PackedFloat32Array()
var last_drive := 0.0
var panel_clock: Dictionary
var clock_tick := 0
var phase_seconds := 0.0
var last_drop_time := -100.0
var drop_times: Array[float] = []
var identity: String
var source_instance_id: int
var logical_root: Vector2i
var cells: Array[Vector2i] = []
var origin_cell: Vector2i
var field_size: Vector2i
var heights := PackedFloat32Array()
var velocities := PackedFloat32Array()
var active := PackedInt32Array()
var neighbors := PackedInt32Array()
var field_texture: ImageTexture
var topology_texture: ImageTexture
var topology_joints: Array=[]
var simulation_time := 0.0
var step_count := 0
var upload_count := 0
var drop_count := 0
var automatic_drops := true
var manual_stepping := false
var last_step_usec := 0
var worst_step_usec := 0
var _accumulator := 0.0
var _last_frame := -1
var _next_drop := 0.0
var _image: Image
var _live_indices: Dictionary = {}

func _init(group_id: String, coords: Array[Vector2i], instance_id := 0, offset := 0.0, clock: Dictionary = {}) -> void:
	panel_clock = clock if not clock.is_empty() else {"tick":0,"accumulator":0.0,"frame":-1}
	identity = group_id
	source_instance_id = instance_id
	cells.assign(coords)
	if cells.is_empty(): return
	logical_root = cells[0]
	origin_cell = cells[0]
	var high := cells[0]
	for cell in cells:
		origin_cell = origin_cell.min(cell)
		high = high.max(cell)
	field_size = (high-origin_cell+Vector2i.ONE)*20
	heights.resize(field_size.x*field_size.y)
	velocities.resize(heights.size())
	neighbors.resize(heights.size()*4)
	for cell in cells:
		var local := (cell-origin_cell)*20
		for y in range(20):
			for x in range(20):
				var i := (local.y+y)*field_size.x+local.x+x
				active.append(i)
				_live_indices[i] = true
	for i in active:
		var point := Vector2i(i%field_size.x,i/field_size.x)
		var n := 0
		for dir in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
			var next: Vector2i = point+dir
			var j := next.y*field_size.x+next.x
			# Neumann ghost = center value, NEVER zero/absorbing or bbox wraparound.
			neighbors[i*4+n] = j if next.x>=0 and next.y>=0 and next.x<field_size.x and next.y<field_size.y and _live_indices.has(j) else i
			n += 1
	phase_seconds = offset*DROP_INTERVAL
	clock_tick = int(panel_clock.tick)
	simulation_time = float(clock_tick)*DT
	_next_drop = ceil((simulation_time-phase_seconds)/DROP_INTERVAL)*DROP_INTERVAL+phase_seconds
	_prepare_drive()
	_seed_mature_loop()
	var topology:=ManaPieceTopology.build(self)
	topology_texture=topology.texture
	topology_joints=topology.joints
	_upload()

func loop_key() -> String:
	var parts: Array[String]=[]
	for cell in cells:parts.append("%d,%d"%[cell.x-origin_cell.x,cell.y-origin_cell.y])
	parts.sort() # Sort a copy only: placement order also defines the source and modifiers.
	var source:=cells[cells.size()/2]-origin_cell
	return ";".join(parts)+"|%d,%d"%[source.x,source.y]

func _seed_mature_loop() -> void:
	var started:=Time.get_ticks_usec()
	var expected:={"dx":DX,"dt":DT,"speed":WAVE_SPEED,"damping":DAMPING,"period":DROP_INTERVAL,"drive":DRIVE_ACCELERATION}
	var parameters:Dictionary=LOOP_BANK.get_meta("parameters")
	for name in expected:
		if not parameters.has(name) or absf(float(parameters[name])-float(expected[name]))>1e-12:
			push_warning("Mana loop bank parameters changed; regenerate with tools/generate_mana_loop_states.py")
			return
	var states:Dictionary=LOOP_BANK.get_meta("states")
	var key:=loop_key()
	if not states.has(key):
		# New/custom content is explicit; installed content coverage is tested exhaustively.
		push_warning("Mana loop bank lacks domain/source: "+key+"; regenerate the bank")
		return
	var basis:Dictionary=states[key]
	for field in ["h_cos","h_sin","v_cos","v_sin"]:
		if not basis.has(field) or not basis[field] is PackedFloat32Array or basis[field].size()!=heights.size():
			push_warning("Invalid mana loop bank field: "+key+"/"+field)
			return
	var period_ticks:=roundi(DROP_INTERVAL/DT)
	var theta:=TAU*(float(clock_tick%period_ticks)*DT-phase_seconds)/DROP_INTERVAL
	var co:=cos(theta)
	var si:=sin(theta)
	for i in active:
		heights[i]=basis.h_cos[i]*co+basis.h_sin[i]*si
		velocities[i]=basis.v_cos[i]*co+basis.v_sin[i]*si
	_warm_wave=basis
	loop_seeded=true
	loop_seed_usec=Time.get_ticks_usec()-started

static func phase_for_ordinal(ordinal: int) -> float:
	# Radical inverse: stable0,1/2,1/4,3/4,... independent of placement time.
	var value := 0.0
	var weight := 0.25
	while ordinal > 0:
		value += float(ordinal%2)*weight
		ordinal = ordinal/2
		weight *= 0.5
	return value

func warm_after_spend(coord: Vector2i) -> void:
	if coord not in cells:
		return
	_turn_start = fposmod(_advance_angle(),TAU) if warmth.z>=0.0 else 0.0
	var origin := Vector2(coord - origin_cell)*40.0 + Vector2(20,20)
	warmth = Vector3(origin.x,origin.y,0.0)

func _advance_angle() -> float:
	# Smoothly finish a whole extra cycle, so the cold phase matches exactly.
	var u := clampf(warmth.z / HOT_SECONDS,0.0,1.0)
	return lerpf(_turn_start, TAU if _turn_start<PI else TAU*2.0, u*(2.0-u))

func clear_field() -> void:
	warmth.z = -1.0
	heights.fill(0.0)
	velocities.fill(0.0)
	simulation_time = 0.0
	clock_tick = 0
	step_count = 0
	drop_count = 0
	_accumulator = 0.0
	_next_drop = phase_seconds
	last_drop_time = -100.0
	drop_times.clear()
	_upload()

## Local Gaussian splash + compensating annulus: zero mean without global forcing.
func inject_drop(center_pixels: Vector2, amplitude := 0.9) -> void:
	var positive := PackedFloat32Array()
	var negative := PackedFloat32Array()
	var indices := PackedInt32Array()
	var pos_sum := 0.0
	var neg_sum := 0.0
	for i in active:
		var point := (Vector2(i%field_size.x,i/field_size.x)+Vector2(0.5,0.5))*DX
		var r2 := point.distance_squared_to(center_pixels)
		if r2 > 256.0: continue
		var a := exp(-r2/32.0)
		var b := exp(-r2/92.48)
		indices.append(i)
		positive.append(a)
		negative.append(b)
		pos_sum += a
		neg_sum += b
	if indices.is_empty(): return
	var ratio := pos_sum/neg_sum
	for k in range(indices.size()):
		heights[indices[k]] += amplitude*(positive[k]-ratio*negative[k])
	drop_count += 1
	_upload()

func advance_frame(delta: float) -> void:
	if manual_stepping: return
	var frame := Engine.get_process_frames()
	if panel_clock.frame != frame:
		panel_clock.accumulator += minf(delta,0.1)*PLAYBACK_SPEED
		var shared_steps := mini(6,int(panel_clock.accumulator/DT))
		panel_clock.tick += shared_steps
		panel_clock.accumulator -= float(shared_steps)*DT
		panel_clock.frame = frame
	if _last_frame == frame: return
	_last_frame = frame
	if warmth.z >= 0.0:
		warmth.z += delta / afterheat_scale
		if warmth.z >= HOT_SECONDS:
			warmth.z = -1.0
			_upload()
	var due := maxi(0,panel_clock.tick-clock_tick)
	var steps := mini(6,due)
	if due>6:
		# Resume a hidden basin at the common epoch without clearing its field,
		# replaying a backlog of impacts, or doing an unbounded catch-up.
		clock_tick = int(panel_clock.tick)-steps
		simulation_time = float(clock_tick)*DT
		_next_drop = ceil((simulation_time-phase_seconds)/DROP_INTERVAL)*DROP_INTERVAL+phase_seconds
	for ignored in range(steps): step_fixed()

func _prepare_drive() -> void:
	# One broad localized, spatially compensated source per actual piece.
	var source_cell := cells[cells.size()/2]
	var center := Vector2(source_cell-origin_cell)*40.0+Vector2(20,12)
	var positive := PackedFloat32Array()
	var negative := PackedFloat32Array()
	var pos_sum := 0.0
	var neg_sum := 0.0
	for i in active:
		var point := (Vector2(i%field_size.x,i/field_size.x)+Vector2(0.5,0.5))*DX
		var r2 := point.distance_squared_to(center)
		if r2>576.0:continue
		var a := exp(-r2/72.0)
		var b := exp(-r2/200.0)
		drive_indices.append(i)
		positive.append(a)
		negative.append(b)
		pos_sum += a
		neg_sum += b
	for k in drive_indices.size():drive_weights.append(positive[k]-pos_sum/neg_sum*negative[k])

func step_fixed() -> void:
	var started := Time.get_ticks_usec()
	var coefficient := WAVE_SPEED*WAVE_SPEED/(DX*DX)*DT
	var decay := exp(-DAMPING*DT)
	# A continuous sinusoidal local drive launches a sustained wave train.
	# It acts on velocity, never replaces the heightfield or fades its display.
	if automatic_drops:
		var basin_gain := minf(2.0,sqrt(9.0/float(cells.size())))
		last_drive = DRIVE_ACCELERATION*basin_gain*sin(TAU*(simulation_time-phase_seconds)/DROP_INTERVAL)
		var forcing := last_drive*DT
		for k in drive_indices.size():velocities[drive_indices[k]] += forcing*drive_weights[k]
	for i in active:
		var lap := heights[neighbors[i*4]]+heights[neighbors[i*4+1]]+heights[neighbors[i*4+2]]+heights[neighbors[i*4+3]]-4.0*heights[i]
		velocities[i] = (velocities[i]+coefficient*lap)*decay
	for i in active:heights[i] += velocities[i]*DT
	clock_tick += 1
	simulation_time = float(clock_tick)*DT
	step_count += 1
	if step_count%2 == 0:_upload()
	last_step_usec = Time.get_ticks_usec()-started
	worst_step_usec = maxi(worst_step_usec,last_step_usec)

func _upload() -> void:
	var surface := heights
	if warmth.z >= 0.0 and not _warm_wave.is_empty():
		# Shift only the periodic component. Keep any live impacts or ripples.
		var theta := TAU * (simulation_time-phase_seconds)/DROP_INTERVAL
		var shifted := theta + _advance_angle()
		var dc := cos(shifted)-cos(theta)
		var ds := sin(shifted)-sin(theta)
		var hc: PackedFloat32Array = _warm_wave.h_cos
		var hs: PackedFloat32Array = _warm_wave.h_sin
		surface = heights.duplicate()
		for i in active:
			surface[i] += hc[i]*dc + hs[i]*ds
	_image = Image.create_from_data(field_size.x,field_size.y,false,Image.FORMAT_RF,surface.to_byte_array())
	if field_texture == null: field_texture = ImageTexture.create_from_image(_image)
	else: field_texture.update(_image)
	upload_count += 1

func energy() -> float:
	var value := 0.0
	for i in active:
		value += velocities[i]*velocities[i]
		for n in [1,3]:
			var difference := (heights[neighbors[i*4+n]]-heights[i])/DX
			value += WAVE_SPEED*WAVE_SPEED*difference*difference
	return value*0.5
