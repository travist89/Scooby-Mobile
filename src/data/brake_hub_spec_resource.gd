class_name BrakeHubSpecResource
extends Resource

enum LugPattern {
	NONE,
	PCD_5X100,
	PCD_5X114_3,
}

enum CaliperTier {
	STANDARD_SLIDER,
	SPORT_4POT_2POT,
	BIG_4POT_GOLD,
}

@export var lug_pattern: LugPattern = LugPattern.NONE
@export var parking_brake_drum_mm: int = 0
@export var caliper_clearance_tier: CaliperTier = CaliperTier.STANDARD_SLIDER
@export var min_wheel_diameter_in: int = 15
@export var wheel_diameter_in: int = 16
@export var clears_caliper_tiers: Array[int] = []
