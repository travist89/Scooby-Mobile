class_name NpcInteractable
extends StaticBody3D

@export var npc_name: String = "Salty Dale"
@export var role_title: String = "Penn Valley Regular"

const BANTER_LINES: Array[String] = [
	"Heard Billy bolted a 1.1:1 drop-gear 5-speed in front of a 3.90 rear diff. Cooked the center viscous halfway up Hwy 20!",
	"If you're heading past Grass Valley in the rain on GripMax Summers, leave me your snowboards first.",
	"Angle-grinding an NA crossmember with a bargain-bin cutoff wheel? Yeah, that's a Penn Valley certified build right there.",
	"Nothing beats 3:00 PM at the saloon arguing whether 5x100 big-4 calipers clear stock 16s. Spoiler: they don't.",
	"Winter tires turn a rusted Borealis into a snowmobile. Timberline lift struts make it jump the creek off Spenceville Rd.",
	"Took the Sutter pickup up the muddy turnout with an empty bed — ended up pointing back toward town.",
]

var _line_idx: int = 0


func _ready() -> void:
	collision_layer = 16 # Layer 5: Interactable


func get_next_banter() -> String:
	var line: String = BANTER_LINES[_line_idx % BANTER_LINES.size()]
	_line_idx += 1
	return line


func get_job_hook_text() -> String:
	return "Job Board Preview (M1): Mrs. Henderson's '03 Timberline wagon needs rear struts + M+S tires before the Tahoe storm. Pays $160 + a cold six-pack."
