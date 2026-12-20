extends RefCounted

const Round = preload("res://game/round.gd")
const PLAYER := "player"
const PATH := "user://local_mahjong.sqlite3"
const STANDARD := "standard"
const HEX := "hex"
# Optional profile data stays separate from the ledger and live match snapshots.
const CHARACTER_TABLE := """CREATE TABLE IF NOT EXISTS local_characters(
	player_id TEXT PRIMARY KEY REFERENCES players(id), character_id INTEGER NOT NULL)"""
const BOT_TABLE := """CREATE TABLE IF NOT EXISTS local_bot_preferences(
	player_id TEXT PRIMARY KEY REFERENCES players(id), level INTEGER NOT NULL CHECK(level IN (0,1)))"""
const SKILLS := "character_skills"
const VOICES := "character_voices"
const DEFAULTS := {SKILLS:false, VOICES:true}
const OPTION_TABLE := """CREATE TABLE IF NOT EXISTS local_options(
	player_id TEXT REFERENCES players(id), option TEXT, enabled INTEGER NOT NULL CHECK(enabled IN (0,1)),
	PRIMARY KEY(player_id,option))"""
const SCHEMA := [
	"CREATE TABLE IF NOT EXISTS players(id TEXT PRIMARY KEY, points INTEGER NOT NULL DEFAULT 0)",
	CHARACTER_TABLE,
	BOT_TABLE,
	OPTION_TABLE,
	"""CREATE TABLE IF NOT EXISTS settlements(
		seq INTEGER PRIMARY KEY, match_id TEXT NOT NULL UNIQUE, player_id TEXT NOT NULL REFERENCES players(id),
		mode TEXT NOT NULL CHECK(mode IN ('standard','hex')), settled_at TEXT NOT NULL,
		hand_count INTEGER NOT NULL CHECK(hand_count BETWEEN 1 AND 5), net INTEGER NOT NULL,
		balance INTEGER NOT NULL, history TEXT NOT NULL CHECK(json_array_length(history)=hand_count))""",
	"""CREATE TABLE IF NOT EXISTS hex_progress(
		player_id TEXT PRIMARY KEY REFERENCES players(id), match_id TEXT NOT NULL UNIQUE,
		rev INTEGER NOT NULL, state TEXT NOT NULL)""",
]

var error := ""
var _path: String
var _db: MahjongDatabase

func _init(path := PATH) -> void:
	_path = ProjectSettings.globalize_path(path) if path.begins_with("user://") else path

static func new_id() -> String:
	return Crypto.new().generate_random_bytes(16).hex_encode()

static func hand_record(game: Round) -> Dictionary:
	var hand := game.hand_result()
	if hand.is_empty():
		return {}
	var cards := []
	var titles := {}
	for seat in range(4):
		cards.append(game.cards_for(seat).duplicate())
		for id in cards[seat]:
			titles[str(id)] = Round.Augments.CARDS[id].title
	hand.merge({"number":game.number,"dealer":game.dealer,"turn":game.turn,"cards":cards,"card_titles":titles,
		"bot_level":game.bot_levels[1],
		"fan":game.winning_score.get("fan",0),"wildcard":game.wildcard,
		"substitutions":game.winning_score.get("substitutions",[]),
		"melds":[] if game.winner < 0 else game.melds[game.winner].duplicate(true)})
	return hand

func _query(statement: String, bindings := []) -> Array:
	var rows = _db.query(statement,bindings)
	if rows == null:
		error = "读写本地积分失败，请检查设备存储空间后重试。"
		print_verbose("Local database: " + _db.last_error())
		return []
	return rows

func _end_transaction() -> bool:
	if error.is_empty():
		_query("COMMIT")
	if not error.is_empty():
		_db.query("ROLLBACK",[])
		return false
	return true

func _open() -> bool:
	error = ""
	if _db != null:
		return true
	_db = MahjongDatabase.new()
	if not _db.open(_path):
		error = "无法打开本地数据库，请检查存储权限后重试。"
		_db = null
		return false
	_query("PRAGMA foreign_keys=ON")
	var version := _query("PRAGMA user_version")
	if not version.is_empty() and error.is_empty():
		match int(version[0].user_version):
			1:
				# Existing version-one databases may predate the menu preference.
				_query(CHARACTER_TABLE)
				_query(BOT_TABLE)
				_query(OPTION_TABLE)
				if error.is_empty():
					return true
			0:
				_query("BEGIN IMMEDIATE")
				for statement in SCHEMA:
					if not error.is_empty():
						break
					_query(statement)
				if error.is_empty():
					_query("INSERT OR IGNORE INTO players(id) VALUES(?)",[PLAYER])
				if error.is_empty():
					_query("PRAGMA user_version=1")
				if _end_transaction():
					return true
			_: error = "本地数据库版本过高，请更新游戏。"
	_db = null
	return false

func profile() -> Dictionary:
	if not _open():
		return {}
	var rows := _query("""SELECT id,points,(SELECT count(*) FROM settlements WHERE player_id=players.id) AS matches
		FROM players WHERE id=?""",[PLAYER])
	if rows.is_empty():
		error = "无法读取本地玩家资料，请检查数据库。"
		return {}
	return rows[0]

func bot_level() -> int:
	if not _open():
		return Round.Difficulty.NORMAL
	var rows := _query("SELECT level FROM local_bot_preferences WHERE player_id=?",[PLAYER])
	return Round.Difficulty.NORMAL if rows.is_empty() else int(rows[0].level)

func set_bot_level(level: int) -> bool:
	if level not in Round.Difficulty.values():
		error = "人机难度无效。"
		return false
	if not _open():
		return false
	_query("""INSERT INTO local_bot_preferences(player_id,level) VALUES(?,?)
		ON CONFLICT(player_id) DO UPDATE SET level=excluded.level""",[PLAYER,level])
	if not error.is_empty():
		error = "无法保存人机难度，请检查设备存储空间后重试。"
	return error.is_empty()

func enabled(option: String) -> bool:
	if not DEFAULTS.has(option):
		error = "设置项无效。"
		return false
	if not _open():
		return DEFAULTS[option]
	var rows := _query("SELECT enabled FROM local_options WHERE player_id=? AND option=?",[PLAYER,option])
	return DEFAULTS[option] if rows.is_empty() else bool(rows[0].enabled)

func set_enabled(option: String, value: bool) -> bool:
	if not DEFAULTS.has(option):
		error = "设置项无效。"
		return false
	if not _open():
		return false
	_query("""INSERT INTO local_options(player_id,option,enabled) VALUES(?,?,?)
		ON CONFLICT(player_id,option) DO UPDATE SET enabled=excluded.enabled""",[PLAYER,option,int(value)])
	if not error.is_empty():
		error = "无法保存设置，请检查设备存储空间后重试。"
	return error.is_empty()

func preferred_character() -> int:
	if not _open():
		return 0
	var rows := _query("SELECT character_id FROM local_characters WHERE player_id=?",[PLAYER])
	if not error.is_empty():
		return 0
	if not rows.is_empty() and Round.Characters.profiles.has(rows[0].character_id):
		return rows[0].character_id
	return Round.Characters.FIRST_PICK

func set_preferred_character(id: int) -> bool:
	if not Round.Characters.profiles.has(id):
		error = "该角色不可用，请重新选择。"
		return false
	if not _open():
		return false
	_query("""INSERT INTO local_characters(player_id,character_id) VALUES(?,?)
		ON CONFLICT(player_id) DO UPDATE SET character_id=excluded.character_id""",[PLAYER,id])
	if not error.is_empty():
		error = "无法保存本地角色，请检查设备存储空间后重试。"
	return error.is_empty()

func records(limit: int, offset := 0) -> Array:
	if not _open():
		return []
	var rows := _query("""SELECT match_id,mode,settled_at,hand_count,net,balance,history
		FROM settlements WHERE player_id=? ORDER BY seq DESC LIMIT ? OFFSET ?""",[PLAYER,limit,offset])
	for row in rows:
		row.history = JSON.parse_string(row.history)
	return rows

# Read only names from completed receipts. A player's open hex room
# contributes its own history separately until it is settled.
func scored_fans() -> Array:
	if not _open():
		return []
	var rows := _query("""SELECT DISTINCT fan.key AS title
		FROM settlements, json_each(settlements.history) AS hand,
			json_each(hand.value, '$.details') AS fan
		WHERE settlements.player_id=? AND json_extract(hand.value, '$.winner')=0
			AND fan.type IN ('integer','real') AND fan.value>0""",[PLAYER])
	return rows.map(func(row): return row.title)

func progress() -> Dictionary:
	if not _open():
		return {}
	var rows := _query("SELECT match_id,rev,state FROM hex_progress WHERE player_id=?",[PLAYER])
	return {} if rows.is_empty() else rows[0]

# A second game window must never overwrite a more recent move or resurrect a finished match.
func save_hex(match_id: String, rev: int, state: String) -> bool:
	if not _open():
		return false
	var rows: Array
	if rev == 0:
		rows = _query("""INSERT INTO hex_progress(player_id,match_id,rev,state)
			SELECT ?,?,1,? WHERE NOT EXISTS(SELECT 1 FROM settlements WHERE match_id=?)
			ON CONFLICT DO NOTHING RETURNING rev""",[PLAYER,match_id,state,match_id])
	else:
		rows = _query("""UPDATE hex_progress SET state=?,rev=rev+1
			WHERE player_id=? AND match_id=? AND rev=? RETURNING rev""",[state,PLAYER,match_id,rev])
	if rows.is_empty() and error.is_empty():
		error = "牌局已更新，请重新进入房间。"
	return not rows.is_empty()

func settle_standard(match_id: String, hand: Dictionary) -> Dictionary:
	return _settle(match_id,STANDARD,[hand],0)

func settle_hex(match_id: String, rev: int, history: Array) -> Dictionary:
	return _settle(match_id,HEX,history,rev)

# Only the player's net change enters the account. Consume the exact checkpoint,
# update the balance and append its receipt together, including zero-point draws.
func _settle(match_id: String, mode: String, history: Array, rev: int) -> Dictionary:
	if not _open():
		return {}
	if match_id.is_empty() or history.size() > 5:
		error = "牌局记录无效。"
		return {}
	var net := 0
	for hand in history:
		var delta: Array = hand.get("delta",[])
		if delta.size() != 4 or delta[0]+delta[1]+delta[2]+delta[3] != 0:
			error = "小局分数不完整。"
			return {}
		net += int(delta[0])
	var payload := JSON.stringify(history)
	_query("BEGIN IMMEDIATE")
	if not error.is_empty():
		return {}
	var previous := _query("SELECT mode,net,balance,history FROM settlements WHERE match_id=?",[match_id])
	if not previous.is_empty():
		var old: Dictionary = previous[0]
		if old.mode != mode or old.history != payload:
			error = "该牌局已结算，不能再次更改。"
		return {"net":old.net,"balance":old.balance} if _end_transaction() else {}
	if mode == HEX and error.is_empty():
		var removed := _query("""DELETE FROM hex_progress
			WHERE player_id=? AND match_id=? AND rev=? RETURNING rev""",[PLAYER,match_id,rev])
		if removed.is_empty() and error.is_empty():
			error = "牌局已更新，请重新进入房间。"
	var receipt := {}
	if error.is_empty():
		var account := _query("UPDATE players SET points=points+? WHERE id=? RETURNING points",[net,PLAYER])
		if account.is_empty():
			error = "本地积分未保存，请重试。"
		else:
			receipt = {"net":net,"balance":account[0].points}
	# Leaving before the first completed hand just clears the saved room.
	if error.is_empty() and not history.is_empty():
		_query("""INSERT INTO settlements(match_id,player_id,mode,settled_at,hand_count,net,balance,history)
			VALUES(?,?,?,?,?,?,?,?)""",
			[match_id,PLAYER,mode,Time.get_datetime_string_from_system(false,true),history.size(),net,receipt.balance,payload])
	return receipt if _end_transaction() else {}
