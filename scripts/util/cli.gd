extends RefCounted
## The only place that reads the command line. Test and audition switches (--fresh, --boss, --live, --unlock-filter, --pillar= ...)
## work in the editor binary (JOGAR.bat, tests, probes) and do nothing in an exported game, release or debug: a player's save
## and rules can never change through a shortcut. tests/test_export_paths.gd fails if a game script calls OS.get_cmdline_* itself.
## Use: const Cli = preload("res://scripts/util/cli.gd")


## Arguments after "--".
static func user_args() -> PackedStringArray:
	return PackedStringArray() if OS.has_feature("template") else OS.get_cmdline_user_args()


## Arguments before "--" (Godot's own and the ones the live bridge passes there).
static func args() -> PackedStringArray:
	return PackedStringArray() if OS.has_feature("template") else OS.get_cmdline_args()


## True when the game opened in one of the livestream modes (scripts/game_3d.gd `live_mode`).
static func live_mode() -> bool:
	var all := args()
	all.append_array(user_args())
	for a in all:
		if a == "--live" or a == "--autoplay" or a.begins_with("--live-ws="):
			return true
	return false
