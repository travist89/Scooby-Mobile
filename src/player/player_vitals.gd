class_name PlayerVitals
extends Node

signal vitals_changed

@export var hunger: float = 78.0 # 100 = full
@export var thirst: float = 72.0 # 100 = hydrated
@export var fatigue: float = 18.0 # 0 = rested, 100 = exhausted
@export var bac: float = 0.0 # 0.00 - 0.25
@export var cash_usd: int = 240
@export var bills_due_usd: int = 185
@export var beers_consumed: int = 0

var _tick_accum: float = 0.0


func _process(dt: float) -> void:
	# Gentle real-time decay so M0 testing feels alive without nagging
	hunger = maxf(0.0, hunger - dt * 0.08)
	thirst = maxf(0.0, thirst - dt * 0.14)
	fatigue = minf(100.0, fatigue + dt * 0.06)
	if bac > 0.0:
		bac = maxf(0.0, bac - dt * 0.0018)

	_tick_accum += dt
	if _tick_accum >= 0.4:
		_tick_accum = 0.0
		vitals_changed.emit()


func drink_beer() -> bool:
	if cash_usd < 4:
		return false
	cash_usd -= 4
	beers_consumed += 1
	thirst = minf(100.0, thirst + 12.0)
	hunger = minf(100.0, hunger + 3.0)
	fatigue = minf(100.0, fatigue + 3.0)
	bac = minf(0.25, bac + 0.035)
	vitals_changed.emit()
	return true


func drink_coffee() -> bool:
	if cash_usd < 3:
		return false
	cash_usd -= 3
	thirst = minf(100.0, thirst + 8.0)
	fatigue = maxf(0.0, fatigue - 18.0)
	bac = maxf(0.0, bac - 0.025)
	vitals_changed.emit()
	return true


func pay_bill_chunk(amount: int = 50) -> bool:
	if bills_due_usd <= 0 or cash_usd <= 0:
		return false
	var pay: int = mini(amount, mini(cash_usd, bills_due_usd))
	cash_usd -= pay
	bills_due_usd -= pay
	vitals_changed.emit()
	return true
