# 竹间麻将美术源文件

客户端只读 `client/assets/` 下的成品。运行游戏无需安装 Blender、Python 或 FFmpeg。本目录用于复刻牌身转面、三维短片和配乐。菜单、桌布、海克斯与远景原画的来源和生成提示词见 [水墨原画提示词](../docs/美术/水墨原画提示词.md)。

## 在 Blender 里修改

用 Blender 5.3.1 打开 [Blender素材](../Blender素材/) 里的 `.blend` 文件即可编辑。[jade.blend](../Blender素材/jade.blend) 是青玉牌图集，十五部动画的文件名对应下方的片名。复制七部 88 番工程时请带上同名的 `.wav`，以便视频序列编辑器找到配乐。六部 64 番和两部 48 番工程只有画面，可单独打开。

若要从代码重新生成工程，在仓库根目录运行下面的命令。最后的片名可只保留需要编辑的一个。

```sh
blender --background --factory-startup --python-exit-code 1 -P artwork/bake.py -- jade lotus winds dragons bamboo pillars koi orphans
blender --background --factory-startup --python-exit-code 1 -P artwork/bake.py -- teacups twins seal passes banners lanterns
blender --background --factory-startup --python-exit-code 1 -P artwork/bake.py -- fans grove
```

脚本写入 `build/films/edit/`，不会覆盖 `Blender素材/` 下的手工修改。

所有镜头每秒 24 帧，打开时停在封面帧。88 番有 102 帧，封面取第 87 帧。64 番与 48 番有 54 帧，封面取第 46 帧。按 Shift + 左方向键回到开头，按空格播放。镜头、灯光、物件和材质参数已写入原生动画曲线，锦鲤游动、风旗起伏和折扇开合使用绝对形态键。打开工程不用运行脚本。实体视图便于编辑，按 F12 检查最终光影。

1. 修改后用 Ctrl + F12 渲染动画。以 `lotus.blend` 为例，默认写到工程旁的 `renders/lotus/001.png` 至 `102.png`。请保留 1440 × 900 画幅和片长，留出画面下部给番名与当局手牌。
2. 在仓库根目录运行下面两条命令，把帧目录换成实际位置。编码会合成原配乐并更新游戏短片及第 87 帧封面。建议在「番型鉴赏」里检查一次。

```sh
python artwork/encode.py lotus --frames-dir "Blender素材/renders/lotus"
godot --headless --path client --import
```

编码需要 NumPy 和带 libtheora、libvorbis 的 FFmpeg。可用 `--ffmpeg` 指定程序路径。脚本也能自动查找系统的 FFmpeg 或 `imageio-ffmpeg` 提供的程序。

青玉牌工程 `jade.blend` 是一张静态图集。35 个角度共享牌身网格和材质。用 F12 渲染后，将透明 PNG 保存到 `client/assets/tiles/jade.png`，分辨率保持 1792 × 1600。

## 烘焙麻将牌

在仓库根目录运行以下命令。制作环境为 Blender 5.3.1、Cycles。脚本检测 GPU 渲染设备，也可以用 CPU。

```sh
blender --background --factory-startup --python-exit-code 1 -P artwork/tiles.py
```

脚本写入 `client/assets/tiles/jade.png`。每帧 256 × 320，共 7 列 5 行，从牌背翻至牌面。若改相机俯角、牌厚或图集尺寸，需要同步 [art.gd](../client/ui/art.gd) 中的投影坐标。实时牌面仍使用项目的原有贴图，避免为每种牌面保存整套动画。

## 重制番型演出

以九莲宝灯为例，先在低分辨率检查几帧，确认构图后再渲染正片。预览写入 `build/films/lotus/proof/`，与正片隔离。每帧由指定帧号直接计算，可以跳帧检查。

```sh
blender --background --factory-startup --python-exit-code 1 -P artwork/films.py -- lotus --frames 1,16,42,78,102 --width 768 --samples 6
blender --background --factory-startup --python-exit-code 1 -P artwork/films.py -- lotus --samples 22
python artwork/encode.py lotus
godot --headless --path client --import
```

可把命令里的 `lotus` 换成下表中的片名。

| 片名 | 番型 | 场景脚本 |
| --- | --- | --- |
| `winds` | 大四喜 | [heaven.py](heaven.py) |
| `dragons` | 大三元 | [dragons.py](dragons.py) |
| `bamboo` | 绿一色 | [bamboo.py](bamboo.py) |
| `lotus` | 九莲宝灯 | [lotus.py](lotus.py) |
| `pillars` | 四杠 | [palace.py](palace.py) |
| `koi` | 连七对 | [koi.py](koi.py) |
| `orphans` | 十三幺 | [heaven.py](heaven.py) |
| `teacups` | 四暗刻 · 四只盖碗依次合盖 | [shorts.py](shorts.py) |
| `twins` | 一色双龙会 · 两龙围双珠 | [shorts.py](shorts.py) |
| `seal` | 字一色 · 朱印落纸 | [shorts.py](shorts.py) |
| `passes` | 清幺九 · 云海中两座界碑 | [shorts.py](shorts.py) |
| `banners` | 小四喜 · 三面风旗和一对北风穗 | [silk.py](silk.py) |
| `lanterns` | 小三元 · 中、發主灯和一对白灯 | [silk.py](silk.py) |
| `fans` | 一色四同顺 · 四把朱扇各展一二三 | [fourfold.py](fourfold.py) |
| `grove` | 一色四节高 · 四簇玉竹，每簇三竿齐平 | [fourfold.py](fourfold.py) |

[film_specs.py](film_specs.py) 统一定义帧数和封面帧，[inscriptions.py](inscriptions.py) 保存篆印、风旗等镜头的字形笔画。编码脚本检查所有帧，编码后完整解码，验证通过才写入客户端。88 番放在 `client/assets/settlement/limit/` 下。64 番与 48 番导出为纯 Theora 视频，放在 `client/assets/settlement/shorts/` 下。原始帧和预览留在被 Git 忽略的 `build/films/`。

以《四暗刻》为例，预览和重制正片可分别运行下列命令。重新编码手工修改的 Blender 工程时，给编码命令补上 `--frames-dir "Blender素材/renders/teacups"`。该目录应有 `001.png` 到 `054.png`。本批短片使用 `imageio-ffmpeg` 提供的 FFmpeg 7.1 编码。

```sh
blender --background --factory-startup --python-exit-code 1 -P artwork/films.py -- teacups --frames 1,13,28,46,54 --width 768 --samples 6
blender --background --factory-startup --python-exit-code 1 -P artwork/films.py -- teacups --samples 22
python artwork/encode.py teacups
godot --headless --path client --import
```

普通胡牌的翻面和金光在引擎内完成，音效用 `python artwork/encode.py win` 重新合成，时长与 [win_sweep.gd](../client/ui/win_sweep.gd) 一致。

运行 `python artwork/encode.py menu` 可以重新合成题字落印和选卡两段短音。题字只在游戏第一次进入主菜单时播放。发牌沿用牌落桌的采样，随可见手牌的落点播放，海克斯提示从选卡音降调得到。

运行 `python artwork/encode.py tile_slide` 可重新合成自己出牌时的滑牌声。滑牌声随出手动画开始，落桌时仍播放原来的 `tile_land.wav`。

编码时还会生成鉴赏页的 WebP 封面。只更新封面可运行 `python artwork/encode.py lotus --poster-only`。

《一色四同顺》和《一色四节高》正片使用 `--samples 28`。如果编码后报 `unpack_block_qpis`，可用 `--ffmpeg` 指定 `imageio-ffmpeg==0.6.0` 在 Windows 提供的 FFmpeg 7.1。保留完整解码检查。

在有显示设备的机器上运行 `godot --path client --fixed-fps 12 --script res://tests/film_test.gd` 可在引擎内分组连播十五部，核对帧内容、尺寸、暂停、重播和退出行为。`--headless` 只检查控制逻辑，跳过实际解码画面对比。

画幅统一为 1440 × 900。88 番全屏播放 4.25 秒，画面上部留给主角，番名和本局手牌由 [limit_opening.gd](../client/ui/limit_opening.gd) 在播放时叠加，底部约 40% 的区域需留有余地。64 番与 48 番占用 [short_film.gd](../client/ui/short_film.gd) 定义的 2.25 秒，由 [fan_cinematic.gd](../client/ui/fan_cinematic.gd) 在手牌下方等比播放，文字在画面外。

## 桌景与角色

技能动画复用每人一张 640 × 640 的出手图。[portrait_parts.gd](../client/ui/portrait_parts.gd) 用原图像素坐标描述手、道具和随身饰物的轮廓，以及动作露出部分的衬底。[portrait_motion.gd](../client/ui/portrait_motion.gd) 缓存分层网格，按回放进度计算关节角度。更换原图时一起检查轮廓、握点、挂穗和线头位置。

原画、生成说明和贴图导出参数见 [牌桌与角色提示词](../docs/美术/牌桌与角色提示词.md)。在根目录运行下列命令可检查桌景设置、技能、四家得分和多高番结算。后两条命令在 `build/art-qa/` 下保存桌面和横屏模拟截图。

```sh
godot --headless --path client --script res://tests/art_test.gd
godot --path client --fixed-fps 30 --resolution 1440x900 --script res://tests/art_test.gd -- --captures
godot --path client --fixed-fps 30 --resolution 1600x720 --script res://tests/art_test.gd -- --captures --phone
```
