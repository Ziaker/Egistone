extends "res://scripts/menu.gd"
## The real menu; only the cut between panels is handed to the transition under study.
var director


## The list of open panels only changes when the panel does: the system's own Back button is not a tap.
func open(name: String) -> void:
	if not director.busy:
		super(name)


func back() -> bool:
	return true if director.busy else super()


func _cut(swap: Callable, _dir := "forward") -> void:
	director.panel(swap)
