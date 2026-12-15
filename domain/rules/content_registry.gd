extends RefCounted
const ExternalContent=preload("res://domain/resources/external_content.gd")
const Capabilities=preload("res://domain/rules/capability_registry.gd")
const SHARED_ART = {
	"BG36_241t": "BG36_246",
	"BG_LOE_021": "BG_BOT_312t",
	"BG_LOE_021_G": "TB_BaconUps_032t",
	"BG_INVOCATION_OF_EARTH": "KW_INVOKE_EARTH",
	"BG_INVOCATION_OF_FIRE": "KW_INVOKE_FIRE",
	"BG_INVOCATION_OF_AIR": "KW_INVOKE_AIR",
	"BG_INVOCATION_OF_WATER": "KW_INVOKE_WATER",
	"BG_COMMAND_THE_ELEMENTS": "KW_COMMAND_ELEMENTS",
	"BG_BEARS_CUB": "BG26_800t",
	"BG_BEARS_CUB_G": "BG26_800_Gt",
	"BG34_272e": "BG34_272",
}
var pack: Dictionary
var definitions: Dictionary
var rules: Dictionary
var assets: Dictionary
var ui_assets: Dictionary={}
var hero_power_bindings: Dictionary={}
var trinket_bindings: Dictionary={}
var content_hash: String
var numeric_profile_hash: String
var power_sources: Dictionary={}
var quest_config: Dictionary={}
var errors: Array = []
var diagnostics: Array = []
func _init() -> void:
	var file = FileAccess.open("res://content/packs/catalog.json", FileAccess.READ)
	if file == null:
		errors.append("CATALOG_MISSING")
		return
	var raw = file.get_as_text()
	var catalog_hash=raw.sha256_text()
	pack = JSON.parse_string(raw)
	definitions = pack.definitions
	rules = pack.rules
	assets = JSON.parse_string(FileAccess.get_file_as_string("res://content/packs/assets.json"))
	var ui_pack=JSON.parse_string(FileAccess.get_file_as_string("res://content/packs/ui_assets.json"))
	if ui_pack is Dictionary:
		for entry in ui_pack.get("assets",[]): ui_assets[str(entry.get("asset_key",""))]=entry
	hero_power_bindings=JSON.parse_string(FileAccess.get_file_as_string("res://content/packs/hero_power_ui_bindings.json"))
	trinket_bindings=JSON.parse_string(FileAccess.get_file_as_string("res://content/packs/trinket_ui_bindings.json"))
	if FileAccess.file_exists("res://content/packs/round132_sources.json"):power_sources=JSON.parse_string(FileAccess.get_file_as_string("res://content/packs/round132_sources.json"))
	quest_config=JSON.parse_string(FileAccess.get_file_as_string("res://content/packs/round135.json"))
	ExternalContent.apply(self)
	numeric_profile_hash=ExternalContent.numeric_hash(definitions)
	content_hash=profile_content_hash(catalog_hash)
	validate()
func profile_content_hash(catalog_hash: String,profile_hash: String="") -> String:
	return (catalog_hash+":"+(numeric_profile_hash if profile_hash.is_empty() else profile_hash)).sha256_text()
func validate() -> void:
	if int(pack.get("schema_version",0)) != 1: errors.append("UNSUPPORTED_SCHEMA")
	for id in definitions:
		var d = definitions[id]
		if d.id != id: errors.append("ID_MISMATCH:"+id)
		if d.kind == "minion":
			if int(d.health)<=0 or int(d.tier)<1 or int(d.tier)>7: errors.append("INVALID_STATS:"+id)
			if d.get("golden_id","") != "" and not definitions.has(d.golden_id): errors.append("MISSING_GOLDEN:"+id)
		if d.get("implemented",false):
			if d.has("cost") and int(d.cost)<0: errors.append("NEGATIVE_COST:"+id)
			for e in d.get("effects",[]):
				if e.has("amount") and (typeof(e.amount) not in [TYPE_INT,TYPE_FLOAT] or float(e.amount)<0 or floor(float(e.amount))!=float(e.amount)): errors.append("INVALID_AMOUNT:"+id+":"+str(e.get("handler","")))
				if e.has("id") and not definitions.has(str(e.id)): errors.append("MISSING_REFERENCE:"+id+":"+str(e.id))
				if not Capabilities.supports(d,e):
					var issue="UNSUPPORTED_CAPABILITY:"+id+":"+str(e.get("trigger","(none)"))+":"+str(e.get("handler",""))
					if d.kind=="dark_gift": diagnostics.append(issue)
					else: errors.append(issue)
func canonical_minion_id(id: String) -> String:
	return str(definitions.get(id,{}).get("alias_of",id))
func get_def(id: String) -> Dictionary:
	return definitions.get(canonical_minion_id(id),{})
func pool(kind: String, enabled: Array, only_shop: bool = true, max_spell_tier: int = 6) -> Array:
	var result = []
	for id in definitions:
		var d = definitions[id]
		if d.get("round132_excluded",false):continue
		if d.get("acquisition_policy","") in ["dependency_only","excluded_round6","excluded_round7","structural_alias","initial_power_only"]: continue
		
		
		if only_shop and d.kind=="spell" and (d.get("generated_only",false) or int(d.get("tier",1))>max_spell_tier): continue
		if only_shop and d.kind=="minion" and ((d.get("golden",false) and not d.get("unique_golden_shop",false)) or int(d.tier)>6): continue
		# Hero-power ids end with _P, which is also the golden-index suffix.
		if str(id).ends_with("_P"):continue
		if d.kind == kind and d.implemented and (not only_shop or d.shop_pool) and eligible(d,enabled):
			result.append(id)
	result.sort()
	return result
static func eligible(d: Dictionary, enabled: Array) -> bool:
	# Event cards (a season mechanic) are never part of the shop pool.
	if d.get("event_card",false): return false
	if d.get("kind", "") == "hero" and intersects(d.get("excluded_pool_tribes", []), enabled): return false
	var associated = d.get("associated_pool_tribes",[])
	if not associated.is_empty() and not intersects(associated,enabled): return false
	var card_types = d.get("card_types",[])
	return card_types.is_empty() or "全部种族" in card_types or intersects(card_types,enabled)
static func intersects(a: Array,b: Array) -> bool:
	for x in a:
		if x in b: return true
	return false
func art_path(id: String) -> String:
	id=canonical_minion_id(id)
	id=SHARED_ART.get(id,id)
	var d=get_def(id)
	var role="artwork" if d.get("kind","")=="minion" else "portrait" if d.get("kind","")=="hero" else "icon"
	if d.get("kind","")=="dependency" and assets.has(id+":artwork:normal:neutral"):
		role="artwork"
	if d.get("kind","")=="wheel_result":role="result_tile"
	var direct_key=id+":"+role+":normal:neutral"
	if assets.has(direct_key):return art_path_for_key(direct_key)
	var candidates=[]
	for key in assets:
		var a=assets[key]
		if a.get("content_id","")==id and a.has("path") and (key.find(":"+role+":")>=0 or key.find(":portrait:")>=0):
			candidates.append(key)
	candidates.sort_custom(func(a,b):return (0 if a.begins_with(id+":"+role+":") else 1)<(0 if b.begins_with(id+":"+role+":") else 1))
	return str(assets[candidates[0]].path) if not candidates.is_empty() else ""
func art_path_for_key(key: String) -> String:
	var entry=assets.get(key,{})
	return str(entry.get("path",""))
func hero_power_art(hero_id: String) -> String:
	var row=hero_power_binding(hero_id)
	return art_path_for_key(str(row.get("asset_key","")))
func hero_power_binding(hero_id: String) -> Dictionary:
	var definition=get_def(hero_id)
	var power_id=hero_id if definition.get("kind","")=="hero_power" else str(definition.get("initial_power_id",""))
	for row in hero_power_bindings.get("rows",[]):
		if str(row.get("content_id",""))==power_id:
			return row
	return {}
func trinket_binding(item_id: String) -> Dictionary:
	for row in trinket_bindings.get("rows",[]):
		if str(row.get("content_id",""))==item_id: return row
	return {}
func ui_asset(key: String) -> Dictionary:
	return ui_assets.get(key,{})

