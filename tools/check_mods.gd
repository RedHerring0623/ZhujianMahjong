extends SceneTree

const Cards = preload("res://game/augments.gd")

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var directory := OS.get_environment("MAHJONG_MODS")
	if args.size() > 0:
		directory = args[0]
	if directory.is_empty():
		directory = "user://mods"
	if not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(directory)):
		printerr("扩展目录不存在，请传入包含各包文件夹的绝对路径。")
		quit(1)
		return
	Cards.load_mods(directory)
	print("海克斯 API v%d    官方 %d 张    扩展 %d 张" % [Cards.Packs.API,Cards.official_ids.size(),Cards.CARDS.size()-Cards.official_ids.size()])
	for pack in Cards.packs:
		print("%s    %s  %s" % [pack,Cards.packs[pack].name,Cards.packs[pack].version])
	for id in Cards.CARDS:
		if id not in Cards.official_ids:
			var card: Dictionary = Cards.CARDS[id]
			print("  %d  %s  %s  %s" % [id,card.key,card.title,", ".join(card.hooks.keys())])
	print("规则集 SHA-256  ",Cards.signature if not Cards.signature.is_empty() else "仅内置")
	if not Cards.errors.is_empty():
		printerr("校验失败：%d 项，请查看上方提示。" % Cards.errors.size())
		quit(1)
		return
	print("校验通过。")
	quit(0)
