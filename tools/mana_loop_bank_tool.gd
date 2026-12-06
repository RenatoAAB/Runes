extends SceneTree
## Offline helper: enumerate actual content, or pack verified quadratures for export.
func _initialize() -> void:
	var args:=OS.get_cmdline_user_args()
	if args[0]=="pack":
		var data:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(args[1]))
		var bank:=Resource.new()
		bank.set_meta("parameters",data.parameters)
		var states:Dictionary={}
		for key in data.states:
			var entry:Dictionary=data.states[key]
			for field in ["h_cos","h_sin","v_cos","v_sin"]:entry[field]=PackedFloat32Array(entry[field])
			states[key]=entry
		bank.set_meta("states",states)
		var result:=ResourceSaver.save(bank,"res://resources/visual/mana_loop_states.res",ResourceSaver.FLAG_COMPRESS)
		print("BANK_PACK ",result," states=",states.size())
		quit(result)
		return
	var output:Dictionary={"parameters":{"dx":ManaPieceVisual.DX,"dt":ManaPieceVisual.DT,"speed":ManaPieceVisual.WAVE_SPEED,"damping":ManaPieceVisual.DAMPING,"period":ManaPieceVisual.DROP_INTERVAL,"drive":ManaPieceVisual.DRIVE_ACCELERATION},"states":{},"coverage":[]}
	for folder in ["res://resources/panels","res://resources/slot_pieces"]:
		var names:=DirAccess.get_files_at(folder)
		for name in names:
			if not name.ends_with(".tres"):continue
			var resource:=load(folder+"/"+name)
			if resource is PanelData:
				add_shape(output,resource.get_initial_unlocked_positions(),name)
			elif resource is SlotPieceData:
				for rotation in range(4):add_shape(output,resource.get_rotated_shape(rotation),name+":"+str(rotation))
	var file:=FileAccess.open(args[1],FileAccess.WRITE)
	file.store_string(JSON.stringify(output))
	print("BANK_ENUM ",output.states.size()," coverage=",output.coverage.size())
	quit()

func add_shape(output:Dictionary,coords:Array[Vector2i],label:String) -> void:
	var g:=ManaPieceVisual.new(label,coords)
	var parts:Array[String]=[]
	for c in coords:parts.append("%d,%d"%[c.x-g.origin_cell.x,c.y-g.origin_cell.y])
	parts.sort()
	var source:=coords[coords.size()/2]-g.origin_cell
	var key:=";".join(parts)+"|%d,%d"%[source.x,source.y]
	output.coverage.append({"content":label,"key":key})
	output.states[key]={"active":Array(g.active),"neighbors":Array(g.neighbors),"drive_indices":Array(g.drive_indices),"drive_weights":Array(g.drive_weights),"size":g.heights.size(),"cells":coords.size()}
