# 水墨原画

以下素材由内置 imagegen 工具生成，游戏贴图保存在 [client/assets/ink](../client/assets/ink)。标题与笔触使用透明底。游戏内的文字、动效、指示和按钮由 Godot 单独绘制。

## summit.png

```text
Use case: stylized-concept. Asset type: final background painting for the main menu of an original Chinese mahjong game. Landscape 16:10 composition, high fidelity 2400x1500, full bleed image alone NO text, NO logo, NO UI, NO lettering, no seals.
Paint an arrestingly beautiful Chinese fantasy ink-and-mineral painting, ancient shanshui with modern premium game key art composition. Left 40 percent should be essentially empty warm ivory xuan paper sky / very faint fog throughout for menu text I add later. Put the detailed scene and all visual weight on the RIGHT. A magnificent, graceful, anatomically correct red crowned white crane with black-tipped wings, elegant long neck and slim legs trails a few flowing gold wisps, gliding towards the open sky on the middle-right, seen clearly against a vast luminous round pale antique gold moon disk behind it, around (70%,32%). Below, in lower right, a finely detailed traditional Chinese mountain pavilion with swept up roof, glowing tiny amber windows and red silk banners nestled among gnarled black pine trees and bamboo on a spectacular steep floating jade cliff above a rushing waterfall. Around the cliff, layered distant slender peaks recede into swirling pale mist. Accents of delicate gilded cloud contours, splattered flecks of gold leaf, and dramatic pools of deep dark petrol teal ink broken by calligraphic dry-brush and watercolor texture, subtle turquoise and azurite. A few bold ink bamboo leaves reach in at extreme upper right. Bottom edge dark teal ocean of ink mountain shadows fades away into light fog on the left. Mystical, ethereal, atmospheric perspective, art directed and painterly with crisp deliberate brush marks and expressive texture, refined fine linework. Dramatic contrast between pale parchment and dense blue-green inks, sparing cinnabar accents. No people, no game pieces, no typography, no frame or border, NOT 3D, not photograph, not generic vector art.
```

## title.png

```text
Use case: logo-brand. Create an isolated black Chinese ink calligraphy game title logo on a truly transparent background. A very wide panoramic 3:1 high resolution transparent PNG, cropped fairly close around the calligraphy but with all strokes included. Text exactly "竹间麻将", simplified Chinese. Just four LARGE balanced, brilliantly legible Chinese written characters arranged all in one horizontal row from left to right, 竹 then 间 then 麻 then 将. Strong dramatic rhythmic handwritten brush calligraphy in the expressive xingkai style, energetic slightly slanted sweeps, rich ink-black wet ink, varied thickness, detailed dry brush white space and a few ink flecks. A master calligrapher's brushwork, unique mark for a gorgeous ancient fantasy Chinese game. All four characters of similar visual weight, no extra text, no roman letters, no background, no seal, no underlines, no frame, NO shadow or outline. No illustration and no objects besides the four black calligraphic characters.
```

## brush.png

```text
Use case: stylized-concept. A single straight thick, broad, solid horizontal brushstroke in deeply saturated dark peacock teal ink, fine sparse golden glints and traces of gold leaf along top and bottom edges only. 3:1 wide horizontal transparent canvas. This will be used as a button backdrop, so a very dense filled center, rich natural nearly black blue-green wash ink across the entire shape. Only slightly irregular handmade feathered bristle edges, ends trailing dry brush, left end fuller than right, dramatically tapered tips though mostly rectangular. Mostly straight with very little curve. Width of the shape 4.5x its height. Aligned horizontally, NOT diagonal. No big splashes, no drips, no other objects, no words, no symbols, no writing, no frame, no UI details, isolated brush mark on a TRULY TRANSPARENT BACKGROUND.
```

## lake.png

```text
Use case: stylized-concept. An original Chinese fantasy ink wash landscape, extra wide atmospheric wallpaper at night, high resolution 2.35:1 widescreen, 2352x1008. For a premium tabletop mahjong game PLAY SURFACE. Flat full bleed illustration only. Balanced dim palette throughout, rich and gently luminous, detailed but extremely peaceful.
Composition: dark ink turquoise teal silk paper occupies most of the entire picture, almost blank with a subtle calligraphic wash and grain of paper visible. The middle 65% must stay unobstructed: an expanse of completely open dark jade space, no central subject. Around the edges only: along the far LEFT and RIGHT margins, glimpses of a wondrous fantasy world in moonlight, painted with meticulous teal-on-teal washes of dark ink. On far left a tall slender tiered ancient Chinese pagoda with a few tiny glimmers of gold in windows, pine trees and bamboo on a very tall mist-shrouded karst crag above a waterfall; on far right a graceful small crane in flight, distant steep peaks and delicate fine gold cloud linework and ink bamboo leaves. At bottom corners, many layers of turquoise mountain silhouettes dissolve through ethereal mist, light touches of gilded pigment in the contours. Some thin trailing eddies of wispy mist and sparing grains of gold dust. The fantastical brushwork should be designed into the negative spaces at the four extreme corners and borders, flowing organically into the wash of precious dark malachite and blue spruce ink in the empty center. Celadon green glimmers, reserved gold details, luminous indigo shadows. No people, no bright sky, no white paper, no distracting central shapes, no writing, no calligraphy, no symbols, no border lines, no UI, no tables or objects, no game pieces or icons, no round moon. Full bleed, elegant premium illustration intended as a playmat surface.
```

## compass.png

```text
Use case: stylized-concept. A single exquisite, refined circular Chinese xianxia luopan compass game piece, PNG on truly transparent background. An exact overhead, front-on round emblem, precisely circular, centered in a square. Completely empty deep dark translucent teal-jade center round disk, perfectly clean area occupying 58% of the diameter, bounded by a thin pristine polished gold ring. Surround it with beautiful concentric layered bevels of inlaid antique brushed luminous fine gold filigree, cloud motifs, delicate engraved arcs, thin precise brass tick marks, stylized gilt bamboo leaves, and four tiny symmetrical leaf-shaped turquoise gemstones in the diagonal directions, with the 4 cardinal positions left free for wind directions I will add. The outer edge of the ring is perfectly smooth and round, no protruding points. Fine, readable, high contrast, crisp polished reflections, dimensional 3D gold relief on dark petrol-jade enamel with very subtle grain. A ceremonial instrument for a premium Chinese fantasy mahjong tabletop. The center MUST be empty plain very dark teal. No symbols, no text, no numbers, no letters, no arrows or pointer, no hands, no gradients outside the circular object. Use transparent background, no scene or drop shadow behind it. Almost fills the full image, only 3 percent clear border.
```

## 海克斯刷新图标

[refresh.png](../client/assets/augments/refresh.png) 由内置 image_gen 生成，勾选透明背景。Godot 导入时限制长边为 160 像素并生成多级纹理，按钮底板和旋转由 [augment_reroll.gd](../client/ui/augment_reroll.gd) 绘制。

> 为中国水墨风麻将游戏绘制一枚正方形透明底的刷新按钮图标。两支饱满的金色弯箭头沿同一圆周顺时针首尾相接，箭头尖端辨识度高，箭身像两道遒劲的金粉毛笔弧线，边缘少量清晰飞白，内部淡金高光与琥珀金阴影。透明的圆心，轮廓简练，居中占画布的 88%，在深墨青色界面上缩至 32 像素仍易读。只画双箭头，不要文字、背景色、按钮底板、圆框、外发光、投影或其他装饰。

## 海克斯选卡插画

七张图集按存档 ID 排列，每张依次为左上、右上、左下、右下。使用内置 imagegen 分别生成，再以 WebP 质量 93 编码。以下公共提示词与每行的场景描述组合使用。

```text
Use case: stylized-concept. For a premium original Chinese fantasy mahjong game. A LANDSCAPE 3:2 atlas image consisting of exactly FOUR breathtaking independent scene paintings, in a perfectly uniform 2 by 2 contact sheet. The four equal rectangular landscape panels meet precisely halfway horizontally and vertically, packed edge to edge, no grid lines, no frame, borders, margins, gutters, titles, writing, numerals, text, symbols, UI or watermark. Each quadrant is a separate full bleed hand-painted work of art with its own backgrounds extending to the edges, absolutely no content crossing from one quadrant into another. Same cohesive art direction in all four. Mystical Chinese xianxia mythology, exquisite hand-painted ink and mineral colors on silk, luminous gold dust streaks and fine gold leaf details, strong, wild calligraphic brush strokes, layered atmospheric perspective, calligraphic swirls of auspicious clouds, dark deep petrol and midnight teal at outer edges, pale warm ivory mist, dramatic backlight, beautiful contrasting gemstone palette. Central hero object large in each image, readable at thumbnail size. Strong central silhouette in the middle of EACH quadrant. No borders, no typography, no frame.
```

### cards1.webp

```text
TOP LEFT: exactly three coiling majestic East Asian dragons, one vermilion-red, one emerald, one white, side-by-side reaching toward a golden pearl. TOP RIGHT: a breathtakingly elegant adult Chinese celestial dancer in long blue silk hanfu, with long flowing silk ribbons billowing around her in a moonlit dance. BOTTOM LEFT: floating over an alchemist's workbench a jade cube splitting and transforming into glowing golden geometric shards suspended in mid air. BOTTOM RIGHT: Casket of secrets, a small mysterious black lacquer ornate Chinese treasure chest inlaid with gold, flung open radiating violet and cyan streams of smoke and motes.
```

### cards2.webp

```text
TOP LEFT: three little auspicious spirits, a jade sparrow, a gold coin, a vermilion silk knot floating together in the air. TOP RIGHT: three magnificent chestnut horses racing forward out of sweeping black ink and warm golden dust. BOTTOM LEFT: a winding path of glowing golden stone steps climbing through mountain mist to a remote temple at dawn. BOTTOM RIGHT: a divine white crane ascending to the heavens through bright shafts of golden sunlight, dark jagged cliffs below.
```

### cards3.webp

```text
TOP LEFT: emerald green embroidered Chinese fortune bag spilling luminous pearls, gold ingots, and gold coins. TOP RIGHT: a huge crimson lacquered Chinese calligraphy brush sweeping red gold ink in a circle, with red silk and falling red maple leaves. No writing. BOTTOM LEFT: an exquisitely carved celestial blue bi disk, round luminous blue jade with central hole and intricate gold inlay, suspended above waves. BOTTOM RIGHT: a closeup of three tall fresh jade bamboo stems and sweeping bold green bamboo leaves in a magical glowing sunlit bamboo grove.
```

### cards4.webp

```text
TOP LEFT: delicate golden antique hourglass with flowing luminous gold sand in a misty shadowy pavilion as a single pale lotus blooms beside it. TOP RIGHT: a mischievous white spirit fox half-hidden behind an ornate purple drawstring pouch that glows with magical purple butterflies. BOTTOM LEFT: an elegant bronze Chinese armillary sphere floating amidst glowing blue constellations over an ink mountain. BOTTOM RIGHT: a lone adult black-robed cultivator standing heroically on a sharp cliff peak, rising through an incandescent golden vortex in the clouds, red scarf trailing in the wind.
```

### cards5.webp

```text
TOP LEFT: a large radiant transparent quartz prism, dividing shafts of white light into rainbow rays, cliffs and clouds. TOP RIGHT: two majestic Chinese phoenix birds rising together, one is red and gold, one blue and white, wings spread and long spectacular tails. BOTTOM LEFT: a huge ornate dark bronze ancient Taotie ritual cauldron with a large carved face and huge mouth swallowing a vortex of orange energy. BOTTOM RIGHT: a single exquisitely embroidered green silk and gold magical glove, open palm up holding a lucky four leaf clover glowing with enchanted light.
```

### cards6.webp

```text
TOP LEFT: a small luminous sapling erupting into a huge magnificent ancient golden tree, leaves and light exploding upwards from cracked stone. TOP RIGHT: an ancient Chinese blacksmith's furnace with bright coals, an anvil and a golden blacksmith hammer in a shower of sparks. BOTTOM LEFT: a golden Chinese cooking spatula over a steaming wok, a swirl of orange flame and delicious vegetables flies up magically. BOTTOM RIGHT: an upright beautiful ornate bronze magic mirror reflecting an identical glowing pale cyan butterfly to the one hovering in front of it, illuminated gems.
```

### cards7.webp

```text
TOP LEFT: a vivid scarlet ink calligraphy brush transforming into a flight of glowing golden butterflies, red autumn leaves. No writing. TOP RIGHT: a magical round blue jade disk splitting into tiny golden flying butterflies against dark indigo waves. BOTTOM LEFT: a sheaf of green bamboo transforming into a cloud of glowing golden butterflies and emerald green leaves. BOTTOM RIGHT: a gigantic translucent golden apparition of a wise ancient Chinese immortal with a long beard and flowing robes, manifesting behind a seated adult male disciple viewed from behind in meditation above a sea of clouds and purple stars.
```

## [night.webp](night.webp)

用于 Blender 的远景，游戏仅播放成片。

```text
Use case: stylized-concept. Extra wide panoramic 2:1 original matte painting for a 3D animated Chinese fantasy film. An awe-inspiring mythical mountain lake at blue hour, seen from a camera just above the water. Still water level at the very bottom (bottom 12 percent), horizon horizontally level. Breathtaking steep jagged mountain ranges carpeted with ancient pine forests, receding into glowing pale mist, dark temple silhouettes with little glowing amber lanterns high on the steep cliffs on the left and right third. Just a sliver of their reflection in the bottom edge of the frame. Middle is open distant mist and mountain silhouettes visible far behind. A large but distant golden full moon hovers roughly a third from the top, slightly right of center, cutting intensely luminous golden light through twisting fog. Streaks of thin gold cloud wisps and distant stars in a rich indigo and deep bluegreen night sky. A dreamy, divine world with grand scale, filmic lighting, subtle watercolor black ink strokes and fine delicate fine linework, premium xianxia worldbuilding concept art. Rich contrast. Color palette deep ink teal, midnight blue, warm gold moonlight and sky reflections. The image is the distant background only, clear panorama with no foreground objects, no closeups, no lotus, no flowers, no people or animals, no titles, no writing or numbers, no typography, no UI. Full bleed, no borders, 2:1 landscape.
```

## calls.png

```text
Use case: typography. Produce a precise 1024x1024 square transparent PNG game sprite sheet with exactly FOUR separate, magnificent Chinese single-character gold calligraphy glyphs on full alpha. Two equal columns, two equal rows, four perfectly separate regions with invisible dividing lines and at least 12 percent clear transparent margin within each cell on all sides. No frames or lines. One bold character per quadrant, optically centered. The exact Simplified Chinese characters are
吃   碰
杠   胡
Top left: 吃 (口 乞). Top right: 碰 (石 並). Bottom left: 杠 (木 工). Bottom right: 胡 (古 月). Write every character correctly and very legibly. Do not draw the radicals separately. Authentic bold semi-cursive xingkai, thick sweeping energetic hand-brushed strokes with a tapered flying-white dry-brush finish. Subtle amber and brilliant pale warm gold leaf texture, high value luminous, dimensional matte metal silk. A few tiny golden ink splatters extremely close to brush strokes, no outer shadows, no black anywhere, no effects or medallions. The game will place a dark jade background later. No seals, no explanation, no captions, no repeating, no other calligraphy. Leave transparent space between characters, preserve each whole character uncut and independent.
```

## [dawn.webp](dawn.webp)

用于 Blender 的远景，游戏仅播放成片。

```text
Use case: stylized-concept. A 2:1 ultra wide full bleed panoramic background painting for a 3D cinematic, an elevated open place above an ocean of clouds, a celestial fairy mountain palace realm at sunrise. Rich classical Chinese ink painting with mineral color pigments, inspired by gold leaf screens and xianxia. Compose the landscape in three bands. Upper 42 percent a gradient from a deep warm vermilion red sky fading to glowing antique pale gold near horizon, wispy streaks of cirrus touched by gold, very faint decorative golden linework reminiscent of auspicious Chinese ruyi clouds. Middle 30 percent: fantastically tall, thin, layered floating stone karst mountains with gnarled pines and beautifully detailed traditional Chinese temple roofs silhouetted on the far left and far right. Edge lighting from an ivory sun peeking over the cloud tops at the left third. The middle is open golden mist and distant mountains in ethereal light. Bottom quarter: a luminous thick ocean of soft rippling billowing blue-gray clouds seen from above, with golden touches. Dramatically beautiful with exceptional detail, realistic atmospheric perspective and painterly ink brushwork. It is a distant background plate. No characters, no creatures, no human-sized objects, no foreground architecture, no foreground objects or ground, no typography or text, no borders, no UI, no game symbols, no tiles, no water. Wide panoramic landscape.
```

## [stars.webp](stars.webp)

用于 Blender 的远景，游戏仅播放成片。

```text
Use case: stylized-concept. An original celestial sky for a Chinese fantasy cinematic. Extra wide 2:1 panorama full bleed entirely hand-painted matte painting. A vast and otherworldly expanse of deep dark indigo-blue ink night. From bottom left to upper right of the painting a magnificent painterly, diffuse Milky Way, like a stroke of glowing turquoise and pale violet watercolor and splatters of finely powdered antique gold. A high contrast epic star field and a few exceptionally tiny distant falling meteor streaks. Keep the very center of the painting dark and spacious for a magical object that I will place myself. The bottom 18 percent of the painting is a dark sea of thin mist with layers of distant blue ink karst peaks, flowing silk-like silver and gold Chinese auspicious cloud contours lifting at lower left and right corners. Vibrant mineral colors, refined crisp brushwork, shimmering subtle highlights. Peaceful, mythical, noble. This is a distant sky background for a 3D scene. No central object, no circles, no moon, no planets, no constellation diagrams, no people, no animals, no typography, no text, no Chinese characters or glyphs, no game pieces, no frames, no UI. Wide landscape aspect ratio.
```

## [storm.webp](storm.webp)

用于 Blender 的远景，游戏仅播放成片。

```text
Use case: stylized-concept. Cinematic extra wide 2:1 panoramic painting for the distant matte background of a 3D animated xianxia fantasy. A dramatic dark turquoise thunderstorm seen from a mythic Chinese mountain lake. Almost all of the picture is a spectacular rolling storm in towering masses of calligraphic ink, atmospheric blue black, emerald turquoise and deep green. Two thin jagged pale gold lightning bolts striking in the far left and right thirds, diffuse backlit light illuminating clouds from within. Wild craggy karst mountain silhouettes softened by layers of dark teal mist along the bottom quarter, tiny traditional Chinese temples and tips of pines at the far left and right. Very low shore and thin horizontal glimmering line of water only at the bottom edge. The central area is open sky with chiaroscuro through the dark storm clouds. Celestial sense of scale and suppressed power. Artwork alone, no foreground subject, no pillars, no dragon, no game tiles, no ruins, no people, no typography, no borders, no interface. Dramatic otherworldly scene with the detail of a feature film matte painting and the rich texture of a Chinese ink scroll. Extra wide panoramic.
```

## [hall.webp](hall.webp)

用于 Blender 的远景，游戏仅播放成片。

```text
Use case: stylized-concept. Wide 2:1 cinematic painted backdrop of the inside of an ancient Chinese celestial palace hall, atmospheric and grand. Centered on the vanishing point with a view toward a huge softly glowing, deep lacquered vermilion red silk wall hanging in the distant middle, dark antique red on red gold auspicious cloud embroidery fine and subtle. At either side two receding rows of dark wooden red columns and carved rafters with fine dark gold embellishment and hanging silk strips. Rows of many tiny traditional silk lanterns giving warm orange light, incense smoke creeping low, warm deep reds and a few sparks. The central third vertically is a blank crimson background, open all the way from high ceiling to floor, no throne. Floor occupies only the very bottom strip of the image, set the perspective for a low camera looking into the great hall. The visual weight is around the edges, the center remains dark. Elegant Chinese fantasy production design. Exquisitely detailed atmospheric ink and mineral color painting. Inky shadows and gold and red accents, dramatic and moody. This is a distant environment behind a modeled 3D set. No foreground subject, no people, no creatures, no statues, no writing anywhere, no calligraphy, no game elements, no frames, no text, no borders. Extra-wide landscape.
```

## [grove.webp](grove.webp)

用于 Blender 的远景，游戏仅播放成片。

```text
Use case: stylized-concept. Make a beautiful wide 2:1 panoramic landscape background for an original 3D cinematic. A remote jade-green bamboo grove above a tranquil pool, in classical Chinese ink and watercolor with mineral pigments. Layer on layer of thin towering bamboo stalks receding into luminous emerald mist, distant bamboo and a few calligraphic branches and leaves at the edges, intense yellow-green sunlight filtering from the top right through the canopy. There is a small traditional Chinese pavilion with green-gray tiled roof and curved eaves far in the background on the left bank of the pool. Fine brushwork in black green, intricate bamboo leaves, glowing green mist. On the bottom edge a horizontal far bank of mossy rocks in deep shadow, and a few centimeters of still green water at their foot. Very low horizon. Mystical and calming. All color stays within a beautiful monochrome range of greens, from deep black-green to luminous pale yellow-green celadon light. It is only the distant background, leave the center open. No foreground objects, no human beings, no animals, no red, no orange, no typography or lettering, no borders, no UI, no game pieces. Wide 2:1 landscape.
```
