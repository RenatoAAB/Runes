class_name ModifierRevealHold
extends RefCounted
## Presentation-only hold. Model creation is immediate; no gameplay is paused.
signal released
const META=&"modifier_reveal_hold"
var active:=true
var slot_ref:WeakRef
var rune_ref:WeakRef
static func begin(slot:GridSlot,rune:RuneInstance)->ModifierRevealHold:
	var previous=rune.get_meta(META) if rune.has_meta(META) else null
	if previous is ModifierRevealHold:previous.release()
	var hold:=ModifierRevealHold.new();hold.slot_ref=weakref(slot);hold.rune_ref=weakref(rune);rune.set_meta(META,hold);return hold
func pending_for(slot:GridSlot,rune:RuneInstance)->bool:
	return active and slot!=null and rune!=null and slot_ref.get_ref()==slot and rune_ref.get_ref()==rune and slot.rune==rune
func pending_for_ui(rune:RuneInstance,coord:Vector2i,known_slot:GridSlot)->bool:
	var slot=slot_ref.get_ref()
	return slot!=null and pending_for(slot,rune) and slot.grid_position==coord and (known_slot==null or known_slot==slot)
func release()->void:
	if not active:return
	active=false
	var rune=rune_ref.get_ref()
	if rune and rune.has_meta(META) and rune.get_meta(META)==self:rune.remove_meta(META)
	released.emit()
