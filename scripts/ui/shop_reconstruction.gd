extends Node2D
## Installed only for the shelf's free runs and the Scientist's restricted store.
const Ink := preload("res://scripts/ui/shop_ink.gd")
const Awakening := preload("res://scripts/ui/shop_awakening.gd")
const Library := preload("res://sprites/scenes/shop/restoration.res")
const Save := preload("res://scripts/tutorial/lapidario/registro.gd")
const ART := {
	1:["Panels/neutral"],
	2:["Panels/water","Panels/fire","Panels/earth","Panels/air","Panels/soul","CrystalLantern"],
	3:["ShopSpiral"], 4:["BenchLower","Background/StudyDesk"],
	5:["BenchUpper","ShopIvy"], 6:["RelicAltar"],
	7:["RelicPedestalLeft","RelicPedestalRight","RelicCrystalLeft","RelicCrystalRight"],
	8:["Furnace","ForgeTools"]
}
const INPUTS := {
	1:["ElementPedestals/Repeat"],
	2:["ElementPedestals/Fire","ElementPedestals/Air","ElementPedestals/Water","ElementPedestals/Earth","ElementPedestals/Spirit"],
	3:["ElementDistribution/HoverArea"],4:["PurchasableSlotsPieces"],
	5:["PurchasableSlotsModifiers"],6:["PurchasableRelics","RelicPresentation"],
	7:["RelicSealButton"],8:["ExtraOptionsFurnace"]
}
const FRAMES := [0,39,58,58,46,46,52,118,116]
var _textures: Dictionary = Library.get_meta("textures")
var _save: Save
var _board: MainController
var _shop: ShopUI
var _art: Node2D
var _manager: ShopManager
var _lesson := false
var _ready_art := false
var _ruins := {}
var _ink: Array = []
var _fx := Awakening.new()
var _water := Sprite2D.new()
var _elapsed := 0.0
var active: Array = []
var _guide

func attach(board:MainController, record:Save, lesson:=false) -> void:
	name="Reconstruction"
	_board=board
	_shop=board.shop_ui
	_art=_shop.get_node("FountainArt")
	_save=record
	_lesson=lesson
	_manager=board.get_shop_manager()
	_shop.add_child(self)
	_shop.move_child(self,_art.get_index()+1)
	texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	_manager.station_access=usable
	_manager.station_stock=record.shop_open
	if not lesson:
		_guide = preload("res://scripts/tutorial/desbloqueios/guia.gd").new()
		_guide.bind_shop(board, record)
		board.grid_manager.slot_changed.connect(_slot_changed)
		board.get_node("PanelManager").battle_completed.connect(_after_reading)
		var feats:=preload("res://scripts/logic/grimoire_feats.gd").new()
		add_child(feats)
		feats.achieved.connect(record.earn_book)
		feats.attach(board)
	visibility_changed.connect(_visit)
	set_process(false)
	_build.call_deferred()

func _after_reading(_score:int) -> void:
	_slot_changed(Vector2i.ZERO)
	var panel = _board.get_node("PanelManager").get_active_panel()
	if panel and not panel.attached_relics.is_empty():
		_save.relic_round_played()

func _slot_changed(_pos:Vector2i) -> void:
	if _save.shop_open(4):return
	var occupied:=0
	for cell in _board.grid_manager.grid:
		if cell.rune:occupied+=1
	if occupied>=6:
		_save.open_shop_parts([4])
		_manager.stock_expansion()

func usable(id:int) -> bool:
	return not _lesson and _save.shop_seen(id)

func _built(id:int) -> bool:
	return _save.shop_seen(id) or active.has(id)

func _build() -> void:
	_art.get_node("Background/FloorFinish").texture=_textures.floor
	_water.centered=false
	_water.texture=_textures.flow
	_water.hframes=12
	_water.position=Vector2(224,108)
	add_child(_water)
	for id in ART:
		var ruin:=Sprite2D.new()
		ruin.centered=false
		ruin.texture=_textures["ruin"+str(id)]
		add_child(ruin)
		_ruins[id]=ruin
	for i in 2:
		var brush:=Ink.new()
		brush.z_index=4
		add_child(brush)
		_ink.append(brush)
	_fx.z_index=5
	add_child(_fx)
	_fx.setup(_art,_shop,_textures)
	_ready_art=true
	_sync()
	_visit()

func _visit() -> void:
	if not _ready_art:return
	set_process(is_visible_in_tree())
	if not is_visible_in_tree():return
	_save.open_shop_parts([1])
	if active.is_empty():_next()

func _next() -> void:
	active.clear()
	_elapsed=0
	for id in ART:
		if _save.shop_open(id) and not _save.shop_seen(id) and (not _lesson or id==1):
			active.append(id)
			if id==2:active.append(3)
			break
	_sync()
	if active.is_empty():
		if not _water.visible: set_process(false)
		if _guide: _guide.stations_ready()

func _sync() -> void:
	for id in ART:
		var built:=_built(id)
		_ruins[id].visible=not built
		for path in ART[id]:
			var node=_art.get_node_or_null(path)
			if node:node.visible=built
		for path in INPUTS[id]:
			var control=_shop.get_node_or_null(path)
			if control:control.visible=usable(id)
	_water.visible=not _built(2)
	_water.texture=_textures.flow1 if _built(1) else _textures.flow
	_art.get_node("FountainWater").visible=not _water.visible
	_water.frame=_art.get_node("FountainWater").frame
	_fx.apply_seal(1.0 if _save.shop_seen(7) else -1.0)
	_fx.apply_fire(1.0 if _save.shop_seen(8) else -1.0)
	for brush in _ink:brush.hide()
	if not active.is_empty():_paint(0.0)

func _paint(t:float) -> void:
	for i in active.size():
		_ink[i].show_step(active[i],t,_textures)
	if active.has(7):_fx.apply_seal(t)
	if active.has(8):_fx.apply_fire(t)

func _process(delta:float) -> void:
	if _water.visible:_water.frame=_art.get_node("FountainWater").frame
	if active.is_empty():return
	_elapsed+=delta
	var t:=minf(1.0,_elapsed*20.0/FRAMES[active[0]])
	_paint(t)
	if t>=1.0:
		_save.mark_shop_seen(active)
		_next()
		if _shop.shop_manager:
			_shop._update_reroll_button()
