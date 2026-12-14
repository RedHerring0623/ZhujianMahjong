# 竹间麻将美术源文件

客户端只读 `client/assets/` 下的成品。运行游戏无需安装 Blender、Python 或 FFmpeg。本目录用于复刻牌身转面、三维短片和配乐。菜单、桌布、海克斯与远景原画的来源和生成提示词见 [prompts.md](prompts.md)。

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

编码脚本使用 Python 3、NumPy 和带 libtheora、libvorbis 的 FFmpeg，可传 `--ffmpeg` 指定程序路径。脚本检查全部 102 张 PNG，合成 48 kHz 立体声，编码后做一遍完整解码，再写入 `client/assets/settlement/limit/`。原始帧、中间音频、预览均留在被 Git 忽略的 `build/films/`。

普通胡牌的翻面和金光在引擎内完成，音效用 `python artwork/encode.py win` 重新合成，时长与 [win_sweep.gd](../client/ui/win_sweep.gd) 一致。

运行 `python artwork/encode.py menu` 可以重新合成题字落印和选卡两段短音。题字只在游戏第一次进入主菜单时播放。发牌沿用牌落桌的采样，随可见手牌的落点播放，海克斯提示从选卡音降调得到。

编码时还会从第 87 帧生成鉴赏页的 WebP 封面。只更新封面可运行 `python artwork/encode.py lotus --poster-only`。

在有显示设备的机器上运行 `godot --path client --fixed-fps 12 --script res://tests/film_test.gd` 可在引擎内连播七部，核对帧内容、尺寸、暂停、重播和退出行为。`--headless` 只检查控制逻辑，跳过实际解码画面对比。

正片为 1440 × 900、24 帧/秒、4.25 秒。画面上部留给主角，番名和本局手牌由 [limit_opening.gd](../client/ui/limit_opening.gd) 在播放时叠加，底部约 40% 的区域需留有余地。片长与脚本的 `FILM_TIME` 保持一致。
