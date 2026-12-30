extends Node
## The lesson limits the stock and the available controls. The real shop still
## owns the transaction, delivery, price, remaining Mana and feedback.
signal bought(rune: RuneInstance)
signal crossed(inside: bool)

const TEMPO := preload("res://resources/runes/common/rune_tempo.tres")
const MIDDLE := 1
var inside := false
var _open := false
var _reviewing := false
var _board: MainController
var _ui: ShopUI
var _sold := false
var _offer_ready := false

func attach(lesson) -> void:
	_board = lesson.board
	_ui = _board.shop_ui
	preload("res://scripts/ui/shop_reconstruction.gd").new().attach(_board, lesson.record, true)
	_sold = lesson.runes.has("tempo")
	var shop := _board.get_shop_manager()
	shop.available_runes.clear()
	if not _sold:
		shop.available_runes.assign([null, TEMPO, null])
	shop.free_rune_picks = 0
	shop.available_modifiers.clear()
	shop.available_relics.clear()
	shop.available_pieces.clear()
	# Hide the input surfaces only. The decorations and water keep moving,
	# but the player cannot reroll, spend the lesson budget or sell Tempo.
	_ui.get_node("ElementPedestals").hide()
	_ui.element_distribution_hover_area.hide()
	_ui.overclock_button.hide()
	_ui.relic_seal_button.hide()
	_ui.sell_area.hide()
	# The altar also checks the pointer over its empty circle independently
	# of its button. Keep the action tooltip out of the lesson's book.
	var tips := _board.get_node("UI/TooltipManager") as TooltipManager
	tips.shop_actions_paused = true
	_board._update_money_display()
	_ui.rune_purchased.connect(_received)
	# These callbacks run after MainController's own button handlers. By then
	# both the new visibility and the purchase hitbox have been resolved.
	_board.enter_shop_button.pressed.connect(_cross)
	_ui.enter_panel_button.pressed.connect(_cross)
	_board.game_manager.phase_changed.connect(_phase)
	_sync()

func allow(open: bool) -> void:
	_open = open
	_sync()

func set_reviewing(active: bool) -> void:
	_reviewing = active
	_sync()

func present_offer(show_offer: bool, can_purchase: bool) -> void:
	_offer_ready = can_purchase
	var row := _ui.get_node_or_null("RunePresentation") as CanvasItem
	if row: row.visible = show_offer
	_sync()

func offer_control() -> Control:
	return _ui.purchasable_runes_container.get_child(MIDDLE) as Control

func restore_inside() -> void:
	if _open and not inside:
		_board._on_enter_shop_pressed()
		_cross()

func _phase(_new_phase: int) -> void:
	_sync()

func _sync() -> void:
	var planning := _board.game_manager.current_phase == GameEnums.GamePhase.PLANNING
	_board.enter_shop_button.visible = _open and planning and not inside
	_board.enter_shop_button.disabled = not _open or _reviewing or not planning
	_ui.enter_panel_button.disabled = _reviewing or not inside
	var can_buy := _offer_ready and inside and _open and not _reviewing and not _sold
	offer_control().mouse_filter = Control.MOUSE_FILTER_STOP if can_buy else Control.MOUSE_FILTER_IGNORE

func _cross() -> void:
	if inside == _ui.visible:
		return
	inside = _ui.visible
	_sync()
	crossed.emit(inside)

func _received(rune: RuneInstance) -> void:
	if _sold or rune.data.id != "tempo":
		return
	_sold = true
	_sync()
	bought.emit(rune)
