extends SceneTree

# Pass custom effects through the real player-pack JSON parser. These deliberately
# use different IDs, titles and colors from the official catalog.
const Cards = preload("res://game/augments.gd")
const Round = preload("res://game/round.gd")
const Effects = preload("res://game/augments/effects.gd")
const MatchState = preload("res://game/match_state.gd")
const Decisions = preload("res://game/augments/decisions.gd")
const Edits = preload("res://game/augments/edits.gd")
const ROOT := "user://pack-action-tests"
var failures := 0

func check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ",what)

func reject(effects: Array) -> void:
	check(Cards.Spec.compile_rules(JSON.parse_string(JSON.stringify(effects))).has("error"),"unexpected valid rule "+str(effects))

func add_pack_card(key: String, effects: Array, tier := "gold") -> int:
	var row := {"id":key,"title":"样例"+str(Cards.CARDS.size()),"tier":tier,"icon":"ink:1","rule":"共享接口验证","effects":effects}
	var path := "augments/"+key+".json"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(ROOT+"/augments"))
	var file := FileAccess.open(ROOT+"/"+path,FileAccess.WRITE)
	file.store_string(JSON.stringify(row))
	file.close()
	var parsed := Cards.Packs._card(ROOT,path,"fixture")
	check(not parsed.has("error"),key+" "+str(parsed.get("error","")))
	if parsed.has("error"): return 0
	Cards.register(parsed.id,parsed.data,parsed.spec)
	return parsed.id

func with_cards(ids: Array) -> Round:
	var g := Round.new()
	g.augment_pools[0] = ids
	g.powers[0].augment = ids[0]
	g.rng.seed = 321
	return g

func finish(label: String) -> void:
	print(label,": ",failures," failures.")
	quit(int(failures>0))
