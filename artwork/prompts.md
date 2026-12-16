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

## 第 29 至 58 张海克斯的选卡插画

这 30 幅插画用内置 imagegen 生成，按 WebP 质量 93 编码。`cards8` 至 `cards14` 按左上、右上、左下、右下排列，`cards15` 按上、下排列。每幅插画的 `ink` 编号与初始官方卡片 ID 相同。[官方清单](../modding/官方海克斯.md)记录当前卡面与插画的对应关系。

前七张图集共用以下提示词，再分别追加场景描述。

```text
Use case: stylized-concept. Create ONE game texture atlas for a premium original Chinese fantasy mahjong game. A LANDSCAPE 3:2 image consisting of exactly FOUR breathtaking independent scene paintings, in a perfectly uniform 2 by 2 contact sheet. The FOUR equal rectangular landscape panels meet precisely halfway horizontally and vertically, packed edge to edge, no grid lines, no borders, no margins, no gutters. Each quadrant is a separate full bleed hand-painted work with its own scene and background extending to the edges, absolutely no content crossing from one quadrant into another. Same cohesive art direction in all four: mystical Chinese xianxia, exquisite gongbi and expressive ink wash with mineral colors on silk, luminous gold dust streaks and fine gold leaf details, strong sweeping brushwork, layered atmospheric perspective, auspicious cloud swirls, midnight petrol and jade teal at outer edges, pale warm ivory mist, dramatic backlight, contrasting gemstone palettes. One big, clearly readable central silhouette in the middle of EACH quadrant, crisply outlined, rich painterly textures, distinct color accents per scene. Keep all important details away from the outer 10 percent of each panel. No writing, calligraphy, text, letters, numerals, characters, seals, logos, UI, borders, decorative frames or watermark anywhere. Not 3D or photography.
```

### [cards8.webp](../client/assets/ink/cards8.webp)

双喜临门、三门报喜、连环扣、差一口气

```text
TOP LEFT — Double Joy. A pair of joyful black, white and iridescent indigo Chinese magpies facing one another, perched above a festive red lacquer courtyard door on an arch of flowering plum. Two glowing scarlet silk lanterns and tiny gold petals, snowy turquoise dawn in the distance. The two birds and two lanterns form lively matching pairs.
TOP RIGHT — Tidings from three gates. Three majestic Chinese paifang archways standing side by side on a floating marble terrace in a sea of glowing ivory and golden clouds. Vermilion, jade, and deep lapis roofs, respectively; a golden sun behind the taller central gate. Rich gold architectural details and tiny fluttering ribbons, blank lintels, no inscriptions.
BOTTOM LEFT — Interlocked rings. A spectacular close view of exactly four thick, interlocked, luminous carved jade rings forming a gently curving chain from lower left to upper right, each ring lit a subtly different shade of emerald, turquoise, sapphire or amethyst, gilded cloud engraving. They float above a dark pine valley with iridescent mountain mist, gold sparks and a single elegant silk tassel.
BOTTOM RIGHT — A breath away. A single magnificent vermilion and ivory koi frozen mid-leap up a roaring dark cyan waterfall; its whiskered nose just a hair's breadth from a radiant gold pearl, both clearly visible. Sweeping fin and tail, dynamic diagonal burst of pale gold spray against blue-green rocks, no other fish.
```

### [cards9.webp](../client/assets/ink/cards9.webp)

移花接木、如意算盘、后悔药、顺水推舟

```text
TOP LEFT — Graft. A single thick gnarled, dark pine bough has been neatly grafted with a blooming peach twig. The conspicuous junction in the center is wrapped with bright vermilion silk and fine gold thread; from that seam jade leaves, long pine needles and a spray of large blush coral blossoms erupt together. A swirling golden arc carries loose petals over misty malachite cliffs in the distance.
TOP RIGHT — The heavenly abacus. A large antique Chinese suanpan, viewed in flattering three-quarter view, fills the middle of this panel. Lacquered dark rosewood rectangular frame, luminous gold dividing bar, rows of chunky round emerald and honey-amber beads on parallel brass rods; several beads gliding in a shower of golden sparks. Indigo-violet cloud vortex and distant mountain pavilions behind, incredibly intricate corners. Absolutely no numbers or markings.
BOTTOM LEFT — Elixir of second chances. A single squat translucent cobalt glass Chinese medicine flask, bound by fine silver filigree and red knotted cord, glowing with pale blue magical liquid, levitating above a dark lily pond under a crescent moon. A small silver-blue droplet impossibly rises back up towards the bottle opening along a shining curving trail. Lotus leaves and ripples. No label, no writing.
BOTTOM RIGHT — Following the current. One elegant Chinese river junk with a single billowing golden ochre battened sail and red pennant, surging towards the viewer down a curving jade river with swift dramatic brushstroke waves. Steep dark ink mountains and a few autumn maples under apricot sunset light. The sail and prow dominate the center.
```

### [cards10.webp](../client/assets/ink/cards10.webp)

百川归海、花红、借花献佛、满城花雨

```text
TOP LEFT — All rivers reach the sea. From an elevated perspective, many sinuous jade and bright turquoise rivers thread through misty dark ink mountains and join in a rich deep ultramarine estuary near the center, spiraling into a broad luminous golden whirlpool of crested white waves. A great scope of land and water under pale golden dawn, with jade pine-covered islands. No boats, no architecture.
TOP RIGHT — Crimson dividend. An exquisite close-up of one spectacular lush fully open scarlet red Chinese peony, with heavy silken ruffled petals dusted with dewdrops, glowing golden pollen, a few glistening dark green leaves in luminous midnight teal fog, gold butterflies in the air. The single flower dominates the center. Sumptuous vermilion and gold.
BOTTOM LEFT — Presenting a borrowed flower. A tranquil monumental stone Buddha head with closed downcast eyes in profile and gilded details fills the central rear of the composition, golden halo of sunlight behind, against distant dark teal temple eaves. In front of it a single pristine white lotus flower with a warm pink center is offered up on a delicate golden pedestal amid curling incense smoke and golden dusk. The white lotus and kind face form one powerful central silhouette.
BOTTOM RIGHT — Rain of flowers on the whole city. A magnificent traditional Chinese walled city of upturned blue tiled rooftops glowing with countless tiny golden lanterns, with one splendid pagoda in center. A shower of rose pink blossom petals pours from pearly lilac clouds into the city, a huge sweeping spiral of luminous petals glowing in the moonlight. Surround with a few close, sharply detailed peach blossom sprays at foreground corners, panorama under lavender and violet night.
```

### [cards11.webp](../client/assets/ink/cards11.webp)

荤素搭配、隔桌夹菜、流水席、杠上添彩

```text
TOP LEFT — Meat and greens in harmony. Close-up of a single beautiful round blue and white porcelain platter on a dark lacquered table piled with appetizing glossy ruby caramelized cubes of Chinese red-braised pork AND vibrant jade baby bok choy. The meats and the greens each occupy half the plate, curved into a striking balanced yin-yang composition. A beautiful curl of steam becomes golden cloud wisps, misty cultivated terraces in the distance.
TOP RIGHT — A long reach. Exactly TWO long parallel red lacquer chopsticks with gold trim coming in diagonally from the upper right, pinching and lifting a plump golden pleated crescent dumpling high above an open circular bamboo steamer on the far side of a table. Big readable hero dumpling with warm steam rising around it, more smaller dumplings in the basket below. A pavilion in warm golden backlight, teal atmosphere. No hands.
BOTTOM LEFT — Flowing banquet. A winding blue brook in an exquisite old Chinese garden at twilight, carrying many floating red lacquer trays of sumptuous tiny traditional dishes and small white porcelain wine cups. One tray is large and brimming with delicacies near center foreground. The trail of red trays curves into the distance under a slender arched stone bridge, glowing gold lanterns hanging in willows in the moonlight, lavish festival atmosphere.
BOTTOM RIGHT — Splendid four of a kind. Exactly FOUR matching upright ivory Chinese mahjong tiles, each has one red round disk inlaid in the face, standing touching side by side in a straight horizontal row on an ornate gilded jade dais. All four clearly visible, same height, large, perfectly centered. A burst of spectacular multicolored fireworks and prismatic rainbow silk ribbons overhead in the midnight sky, confetti of cascading gold leaf. No other tiles anywhere, no inscriptions.
```

### [cards12.webp](../client/assets/ink/cards12.webp)

三缺一、杠开两路、一言为定、回心转意

```text
TOP LEFT — Waiting for the fourth tile. A close-up of a beautiful dark bronze puzzle tray with four matching rectangular tile recesses in a single row. Exactly three ivory mahjong tiles with circular turquoise jade inlays lie fitted in the first three sockets, side by side. The last empty slot is illuminated, and just above it a levitating matching fourth glowing tile of radiant amber is descending. Golden beams, dark blue haze, embossed cloud motifs, no glyphs.
TOP RIGHT — Two roads after a kong. Dramatic symmetrical landscape seen over FOUR small golden mahjong tiles at the base of a crystal mountain. Two streams of glowing winding steps fork out to left and right like a letter Y, a sunlit gold path to a vermilion temple on the left, a cool turquoise path to a moonlit sapphire temple on the right. Sunset and moonrise meet in a magnificent misty sky. Make the two diverging luminous paths the main subject.
BOTTOM LEFT — A promise sealed. A monumental ornate cuboid vermilion-red stone stamp with carved gold cloud reliefs, crowned with an intricate little golden guardian qilin sculpture, resting on a partially rolled blank silk scroll tied with a red ribbon on a dark green scholar's desk. Golden window light and floating red maple leaves, radiant warm dust around the stamp. No writing or seal impressions anywhere.
BOTTOM RIGHT — Change of heart. A gorgeous elegant ivory egret with wings in motion abruptly turning back in flight, long neck curved back to look over its shoulder. Soft white plumage and flowing tail feathers along a spectacular loop of fine gold wind that traces the reversal. Rich plum violet twilight and blush sunset over distant ink silhouette hills. One unmistakable bird in a dramatic mid-air turn.
```

### [cards13.webp](../client/assets/ink/cards13.webp)

等的就是你、风声紧、试水温、空城计

```text
TOP LEFT — The long awaited tile. One large radiant white ivory mahjong tile with a single round red coral jewel inlaid on its face, suspended just above a waiting open palm extended from a beautifully embroidered blue Chinese sleeve. A vertical streak of exactly three brilliant falling stars leaves trailing amber particles above the falling tile. Behind them is a starry dark blue sky over distant peaks. Focus on the glowing tile and elegantly cupped hand, correct anatomy, no lettering.
TOP RIGHT — Sound of urgent wind. Close-up of a single swinging antique Chinese bronze wind bell hanging from upturned tiled eaves. The bell has a catching highlight and a long vivid scarlet tassel which streams sideways in the gust. Flying bamboo leaves, sweeping gusts of silver rain, a distant flash of lightning silhouetting ink mountains in the cold teal storm. Dynamic strong diagonal.
BOTTOM LEFT — Testing the waters. Close-up detailed view of a single exquisite amber dragonfly skimming the glass-still surface of a moonlit silver-blue pond with the tip of its tail just touching the water. Two luminous golden concentric ripples spreading from that point, reflected wings. Emerald lotus leaves to one side, quiet and restrained, with luminous blue-green mist.
BOTTOM RIGHT — The empty city stratagem. A huge ancient Chinese city gate strangely left wide open in a tall stone fortress wall among mountains, a traditional two-tier gatehouse above it. A small lone scholar calmly playing a guqin zither on the balcony above the gateway. Both red doors wide open onto glowing, mysterious golden mist. An empty stone road leads up from the foreground, several red pennants above the empty ramparts. Dramatic atmospheric light and vastness, no other people.
```

### [cards14.webp](../client/assets/ink/cards14.webp)

小顺风、三路出击、九宫连珠、存点本钱

```text
TOP LEFT — A small favorable breeze. One large traditional hand-painted Chinese swallow-shaped paper kite, with painted red, gold and indigo plumage and brilliant split tail, flying diagonally up into a fresh pale jade spring sky over emerald rice terraces. A clearly visible taut golden kite string with three red bows, curling ribbons of wind and floating willow leaves. Warm morning sun, joyous sense of lift.
TOP RIGHT — Three paths forward. Exactly three grand silk banners flying in parallel in the wind above three distinct winding mountain trails emerging from a sea of clouds. One vermilion, one cyan, one golden yellow. Each embroidered with the same swirling gold cloud motif, each at the crest of its own peak on a slender flagpole, standing proudly together in strong sunrise light. The three banners are large and clearly separated, the trails catching the wind, no writing or glyphs.
BOTTOM LEFT — Nine connected pearls. Front view of a SQUARE constellation of exactly NINE large iridescent luminous pearls. Three perfectly straight horizontal rows of three shining pearls each, evenly spaced, with the central pearl especially bright. Thin glowing gold lines connecting the orbs horizontally, vertically, and diagonally to trace a neat three by three square lattice. A halo of magical gold stardust, deep indigo and violet celestial clouds. The NINE pearls in a 3 by 3 arrangement are critical. No extra orbs.
BOTTOM RIGHT — Savings. Beautiful round smiling antique Chinese celadon ceramic piggy bank in three-quarter view, green with delicate gold swirl decoration, small ruby silk knot on its neck. A big glowing golden cash coin with a square hole is about to drop into the slot on its back. Strings of gold coins and gold ingots piled around it, warm honey lantern light. Blank, uninscribed coins.
```

### [cards15.webp](../client/assets/ink/cards15.webp)

东山再起、岁寒三友

```text
Use case: stylized-concept. Create ONE game texture atlas for a premium original Chinese fantasy mahjong game. A PORTRAIT image with 3:4 aspect ratio, a diptych of exactly TWO independent horizontal landscape paintings, one stacked directly on top of the other. One column by two rows, with each image occupying the FULL width and exactly HALF the height of the canvas. Two separate full bleed panels meet at the exact horizontal halfway point, no lines, borders, margins, frames or gutters. No overlap between the two horizontal scenes. Same cohesive art direction in both: mystical Chinese xianxia, exquisite gongbi and expressive ink wash with mineral colors on silk, luminous gold dust streaks and fine gold leaf details, strong sweeping brushwork, layered atmospheric perspective, auspicious cloud swirls, midnight petrol and jade teal at outer edges, pale warm ivory mist, dramatic backlight, contrasting gemstone palettes. One big, clearly readable central silhouette in the middle of EACH half, crisply outlined, rich painterly textures, distinct color accents per scene. Keep all important details away from the outer 10 percent of each panel. No writing, calligraphy, text, letters, numerals, characters, seals, logos, UI, borders, decorative frames or watermark anywhere. Not 3D or photography.

TOP HALF — Rising again in the east. A great golden eagle with dark gold-edged feathers rises triumphantly with both wings spread wide directly in front of a massive fiery amber rising sun. Below it stands a majestic pinnacle of the eastern mountains bursting from a sea of luminous apricot clouds, with a windswept pine on a crag. Brilliant gold radiance, dramatic brush strokes sweeping upwards, sublime hope after adversity. Center the eagle and sun, well clear of all edges.
BOTTOM HALF — Three friends of winter. An elegant luminous wintry still life of three equally distinct entwined plants. A snow-laden dark pine branch with abundant clusters of long needles at left, tall emerald green jointed bamboo stalks with graceful pointed leaves in the middle, and a rich spray of brilliant scarlet five-petal plum blossoms with golden stamens growing on a twisting black bough at right. They gather closely at center over an icy stream, framed by distant misty blue snowy mountains. Delicate falling snowflakes and pale silver sunlight, peaceful and exquisite. All three plants equally prominent. No animals.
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

## 第 59 至 100 张海克斯的选卡插画

用内置 imagegen 生成七张方形图集，按 WebP 质量 93 编码。每张按两列三行、从上到下逐行排列。每组使用下列提示词，再按顺序附上六个画面要求。

```text
Use case: stylized-concept. One SQUARE 1:1 texture atlas for an original Chinese fantasy mahjong game, exactly SIX independent full-bleed paintings arranged perfectly as TWO columns by THREE rows. Six equal horizontal landscape 3:2 panels meet precisely at 50 percent of width and 33.33 and 66.67 percent of height. NO grid lines, margins, gaps, borders, lettering, seals, characters, numerals, text, logos, watermarks or UI. Each painting has its own background to all edges, no crossing from panel to panel. Luxurious Chinese xianxia ink wash and fine gongbi on silk, dramatic flowing brush strokes, mineral colors, gold leaf and glowing gold motes, curling clouds, midnight petrol and deep jade at edges, soft ivory mist, dramatic backlight, jewel tone accents. One bold well defined central subject framed by airy expressive brushwork in each scene. Keep focal points inside central 70% of each cell, legible at small scale. Rich painterly texture, no photography or 3D. The six separate scenes in exact reading order:
```

### [cards16.webp](../client/assets/ink/cards16.webp)　59～64

```text
Top left: Small vermilion sailboat passing under one arch of a jade stone bridge, sunlit river.
Top right: Two magpies and pink flowering plum forming a brilliant arch over a starry stream.
Middle left: A warmly glowing mountain tavern under a dome of stars surrounded by a circle of glowing ancient standing stones under an eclipse.
Middle right: Bustling festival of brilliant lanterns of five colors centered over a night market.
Bottom left: Black stone ink well and single large calligraphy brush conjuring a blue ink mountain in mid air.
Bottom right: Enormous luminous jade eastern dragon surges up through swirling gold and turquoise clouds.
```

### [cards17.webp](../client/assets/ink/cards17.webp)　65～70

```text
Top left: Hanging bronze wind chime with long vermilion ribbons stirred by green bamboo breeze.
Top right: Three gleaming polished spheres, ruby emerald and pearl, orbiting a golden lotus.
Middle left: Four white celestial tigers of wind racing together within a blue sky vortex.
Middle right: Closed red wooden double doors on a quiet courtyard in jade rain.
Bottom left: A white porcelain wine cup on a rocky ledge beneath enormous amber full moon.
Bottom right: A lone cloaked traveler carrying a warm lantern up a snowy mountain path through pines.
```

### [cards18.webp](../client/assets/ink/cards18.webp)　71～76

```text
Top left: Crystal clear spring pouring from mossy stones into a transparent turquoise pool.
Top right: Rough dark geode cracks open to reveal a heart of flawless glowing green jade.
Middle left: Regal shimmering white circular jade disc with pure white center repelling black ink waves.
Middle right: A large wooden mallet strikes a bronze bell with golden sound waves.
Bottom left: A red clay brick transforming in midair into a delicate pale jade pendant.
Bottom right: Towering red and gold lion dance head leaping between clouds and fireworks.
```

### [cards19.webp](../client/assets/ink/cards19.webp)　77～82

```text
Top left: Bright kingfisher bursting through golden dawn above reeds.
Top right: A lone black-sailed junk boat racing over an enormous blue wave at dusk.
Middle left: One crimson die with gold pips tumbling above a narrow high rope over a deep canyon.
Middle right: Grand welcoming red mansion doors open on a warm banquet, two glowing lanterns.
Bottom left: A young guest in dark blue robes crossing a moon gate into a jade courtyard.
Bottom right: A magnificent glowing golden sun wheel above a Chinese imperial palace roof with richly textured tiles.
```

### [cards20.webp](../client/assets/ink/cards20.webp)　83～88

```text
Top left: White long-necked egret catching a fish in a turquoise stream.
Top right: A luminous feather carried on a sweeping gust of wind through bamboo.
Middle left: Two hands exchanging a lacquered red gift box tied with a gold bow.
Middle right: A pair of craft tools and a carved jade seal on a carpenters bench, blank surfaces.
Bottom left: Two gleaming interlocking golden rings among swirling red silk.
Bottom right: An intricate mechanical globe of jade and gold with rainbow light spilling out.
```

### [cards21.webp](../client/assets/ink/cards21.webp)　89～94

```text
Top left: Ascending staircase of pale stone climbing between clouds towards morning light.
Top right: Ancient ceramic wine jar with red cloth cap under flowering yellow osmanthus.
Middle left: Mythical money tree loaded with gold coins, roots on a floating island.
Middle right: Bright orange embers leaping off a glowing forge with anvil.
Bottom left: A single red koi jumping up a high thundering waterfall.
Bottom right: Glorious scarlet phoenix rising from glowing ashes with outstretched wings.
```

### [cards22.webp](../client/assets/ink/cards22.webp)　95～100

```text
Top left: A pair of blooming pink lotuses side by side over still water.
Top right: A richly embroidered turquoise silk pouch overflowing with multicolored flower petals.
Middle left: Fantastical giant bouquet of many glowing peonies in an ornate golden vase, royal purple mist.
Middle right: A single golden eye with a pearl iris in a brilliant peacock feather floating on ripples.
Bottom left: Three luminous ribbons of silver gold and violet becoming a single braided knot at night.
Bottom right: A blue robed immortal on a high peak reaching to pluck a blazing golden star from a whirlpool galaxy.
```
