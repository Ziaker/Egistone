extends RefCounted
## Single place that reads command-line flags (tests, probes and visual-option prototypes).
##
## Debug/probe flags (`--fresh`, `--unlock-filter`, `--pillar=`, `--ankh-fx=` ...) only work in debug builds
## (editor, `godot --path .`, debug exports). In a release export `has()` is always false and `value()` always
## returns the default, so no test flag can change a player's game or save.
##
## Use through a preload (no class_name on purpose, so a stale global class cache never breaks a launch):
##     const CliOpts = preload("res://scripts/util/cli_opts.gd")
##     if CliOpts.has("--fresh"): ...
##     var style := CliOpts.value("--pillar=")


## True when debug/probe flags are honoured (never in a release export).
static func enabled() -> bool:
	return OS.is_debug_build()


## User args (after `--`), or an empty list in a release export.
static func user_args() -> PackedStringArray:
	if not enabled():
		return PackedStringArray()
	return OS.get_cmdline_user_args()


## True if the exact flag (e.g. "--fresh") was passed. Always false in a release export.
static func has(flag: String) -> bool:
	return flag in user_args()


## Value of the first `prefix + value` arg (prefix includes the "=", e.g. "--pillar="), or `default` when the flag
## is absent or in a release export.
static func value(prefix: String, default := "") -> String:
	for a in user_args():
		if a.begins_with(prefix):
			return a.trim_prefix(prefix)
	return default


## Frames per second of Godot's Movie Maker (`--write-movie`, optional `--fixed-fps N`), or 0.0 when not recording.
## Engine flag, not a probe flag: read in every build.
static func movie_fps() -> float:
	var args := OS.get_cmdline_args()
	if not ("--write-movie" in args):
		return 0.0
	var fps := 30.0
	var i := args.find("--fixed-fps")
	if i >= 0 and i + 1 < args.size():
		fps = maxf(1.0, float(args[i + 1]))
	return fps
