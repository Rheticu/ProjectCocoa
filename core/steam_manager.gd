extends Node

var is_steam_ready: bool = false
var steam_id: int = 0
var steam_name: String = ""

func _ready() -> void:
	var init_result: Dictionary = Steam.steamInitEx()
	print("Steam init: ", init_result)

	# status 0 = OK
	if init_result["status"] != 0:
		push_warning("SteamManager: Steam no se pudo inicializar: %s" % init_result.get("verbal", "?"))
		return

	is_steam_ready = true
	steam_id = Steam.getSteamID()
	steam_name = Steam.getPersonaName()
	print("SteamManager: conectado como %s (%d)" % [steam_name, steam_id])

func _process(_delta: float) -> void:
	if is_steam_ready:
		Steam.run_callbacks()
