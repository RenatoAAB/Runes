extends RefCounted
## Every tutorial owns its checkpoint. Completion and unlocks survive replays.
const PATH := "user://grimorios-v1.cfg"
var db := ConfigFile.new()

func _init() -> void:
	if db.load(PATH) != OK:
		db.load(PATH+".bak")

func is_open(id: String) -> bool:
	return id == "lapidario" or db.get_value("abertos",id,false)

func done(id: String) -> bool:
	return db.get_value("concluidos",id,false)

func restore(id: String) -> Dictionary:
	return db.get_value("retomar",id,{})

func mark(id: String, completed_step: String) -> void:
	db.set_value("passos_"+id,completed_step,true)

func store(id: String, data: Dictionary, completed_step: String = "") -> void:
	db.set_value("retomar",id,data.duplicate(true))
	if completed_step != "":
		mark(id,completed_step)
	_flush()

func finish(id: String, next: String, record: Dictionary) -> void:
	db.set_value("concluidos",id,true)
	db.set_value("abertos",next,true)
	db.set_value("historico",id,record.duplicate(true))
	db.set_value("retomar",id,{})
	_flush()

func skip_tutorials() -> void:
	for id in ["lapidario", "magmatico", "cientista"]:
		db.set_value("abertos", id, true)
		db.set_value("concluidos", id, true)
		db.set_value("retomar", id, {})
	db.set_value("abertos", "invernal", true)
	_flush()

func _flush() -> void:
	var file := ProjectSettings.globalize_path(PATH)
	if db.save(file+".tmp") != OK:
		push_error("Não foi possível guardar o progresso.")
		return
	if FileAccess.file_exists(file):
		DirAccess.rename_absolute(file, file+".bak")
	if DirAccess.rename_absolute(file+".tmp",file) != OK:
		push_error("Não foi possível finalizar o registro de progresso.")


# Permanently earned content and finished animations are separate.
const EXTRA_BOOKS := {3:"cinzento", 4:"tempestuoso", 5:"alquimico"}

func earn_book(id: String) -> void:
	if id in EXTRA_BOOKS.values() and not is_open(id):
		db.set_value("abertos",id,true)
		db.set_value("revelar",id,true)
		_flush()

func pending_books() -> Array[int]:
	var result: Array[int] = []
	for i in EXTRA_BOOKS:
		if db.get_value("revelar",EXTRA_BOOKS[i],false):
			result.append(i)
	return result

func seen_book(i:int) -> void:
	var key: String = EXTRA_BOOKS[i]
	db.set_value("revelar",key,false)
	db.set_value("licoes_estante",key,true)
	_flush()

func pending_cover_lessons() -> Array[String]:
	var pending: Array[String] = []
	for key in EXTRA_BOOKS.values():
		if is_open(key) and db.get_value("licoes_estante",key,false) and not read_lesson(key):
			pending.append(key)
	return pending

func shop_open(id:int) -> bool:
	return db.get_value("loja",str(id),false)

func open_shop_parts(ids:Array) -> void:
	var changed := false
	for id in ids:
		if not shop_open(id):
			db.set_value("loja",str(id),true)
			changed = true
	if changed:
		_flush()

func start_shop_round(level:int) -> void:
	# Read dependencies before granting anything for this round.
	var grants := []
	if shop_open(4) and shop_open(5):
		grants.append(8)
	if db.get_value("loja","rodada_com_reliquia",false):
		grants.append(7)
	if level>=4:
		grants.append_array([2,3])
	if level>=6:
		grants.append(5)
	if level>=8:
		grants.append(6)
	open_shop_parts(grants)

func relic_round_played() -> void:
	if not db.get_value("loja","rodada_com_reliquia",false):
		db.set_value("loja","rodada_com_reliquia",true)
		_flush()

func shop_seen(id:int) -> bool:
	return db.get_value("loja_vista",str(id),false)

func mark_shop_seen(ids:Array) -> void:
	for id in ids:
		db.set_value("loja_vista",str(id),true)
	_flush()


# Contextual tips are remembered separately from the physical reveals.
func read_lesson(key: String) -> bool:
	return db.get_value("licoes", key, false)

func mark_lesson(key: String) -> void:
	if not read_lesson(key):
		db.set_value("licoes", key, true)
		_flush()

func tried(key: String) -> bool:
	return db.get_value("primeiro_uso", key, false)

func mark_tried(key: String) -> void:
	if not tried(key):
		db.set_value("primeiro_uso", key, true)
		_flush()

