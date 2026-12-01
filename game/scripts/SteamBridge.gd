extends Node

const ACHIEVEMENT_IDS := {
	"First Standard": "ACH_FIRST_STANDARD",
	"Realm Builder": "ACH_REALM_BUILDER",
	"Master Cartographer": "ACH_MASTER_CARTOGRAPHER",
	"Royal Treasury": "ACH_ROYAL_TREASURY",
	"Lord of the Realm": "ACH_LORD_OF_THE_REALM",
	"Guild Diplomat": "ACH_GUILD_DIPLOMAT"
}

var available := false
var steam = null


func _ready() -> void:
	if Engine.has_singleton("Steam"):
		available = _initialize_steam()
		if not available:
			push_warning("Steam was detected but Steamworks initialization failed.")


func _process(_delta: float) -> void:
	if available and steam.has_method("run_callbacks"):
		steam.call("run_callbacks")


func _initialize_steam() -> bool:
	steam = Engine.get_singleton("Steam")
	var result = null
	if steam.has_method("steamInitEx"):
		result = steam.call("steamInitEx", false)
	elif steam.has_method("steamInit"):
		result = steam.call("steamInit")
	else:
		return false

	if result is Dictionary:
		return result.get("status") == 1 or result.get("success") == true
	return result == true or result == 1


func unlock_achievement(name: String) -> void:
	if not available or not ACHIEVEMENT_IDS.has(name):
		return

	var achievement_id: String = ACHIEVEMENT_IDS[name]
	if steam.has_method("setAchievement"):
		steam.call("setAchievement", achievement_id)


func set_stat_int(name: String, value: int) -> void:
	if available and steam.has_method("setStatInt"):
		steam.call("setStatInt", name, value)


func set_rich_presence(key: String, value: String) -> void:
	if available and steam.has_method("setRichPresence"):
		steam.call("setRichPresence", key, value)


func flush() -> void:
	if available and steam.has_method("storeStats"):
		steam.call("storeStats")
