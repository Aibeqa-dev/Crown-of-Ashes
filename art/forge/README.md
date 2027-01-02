# Forge

Скрипты, из которых собраны модели людей, животных и природы и доработаны постройки. В игру эта папка не попадает: Godot пропускает её из-за `.gdignore`.

| Файл | Что делает |
| --- | --- |
| `textures.py` | Общие карты ткани, кожи, металла, кольчуги, волос, дерева, камня, штукатурки и окон в `art/ash/fabric` |
| `people.py` | Герои, жители, противники и тело без одежды в `art/ash/people` |
| `animals.py` | Свинья, курица, волк, олень и медведь в `art/ash/animals`, куча меха `fur_heap` в `art/ash/places` |
| `siege.py` | Таран и катапульта в `art/ash/siege` |
| `village.py` | Все постройки, стены, ворота и ловушки в `art/ash/buildings`, кроме костров и грядки |
| `masonry.py` | Набор для построек: стены, фахверк, крыши, окна, двери, бочки, фонари, плющ |
| `buildings.py` | Износ кромок, запечённая тень и чистка невидимых граней. Им же доработаны костры и грядка |
| `leaves.py` | Атласы листвы из снятых с натуры веток: `art/ash/nature/foliage.png` для подлеска и `GraphicsOverhaul/Vegetation/models/foliage.png` для деревьев |
| `plants.py` | Кусты, крапива, молодая ёлка, папоротник, цветы и высокая трава в `art/ash/nature`. Деревья собирает `GraphicsOverhaul/Vegetation/make_trees.py` |
| `ground.py` | Земля `art/nature/ground_color.jpg` и `ground_normal.jpg`: восемь слоёв из сканов |
| `scans.py` | Кора, камни, руда, пни, упавшие стволы и ветка в `art/ash/nature`, дерево, камень и штукатурка построек в `art/ash/fabric` |
| `sounds.py` | Рог набега, вспышка огня, удар тарана, выстрел катапульты, выстрел лучника, удар о щит, лёд и ловушки в `art/audio`. Игра их больше не использует: с SOUNDS-001 их заменили записи из `art/sounds` |
| `alarm_music.py` | Тревожная музыка перед набегом `art/audio/alarm-theme.ogg`: ноты и сборка бесшовной петли. Нужны `fluidsynth`, `ffmpeg` и `fluid-soundfont-gm` |
| `tools.py` | Инструменты, оружие и ноша в руках `art/ash/tools` |
| `loot.py` | Сырая и жареная курица, яичница, оленина и шкуры оленя и волка в `art/ash/loot` |
| `backpack.py` | Рюкзак погибшего героя `art/ash/loot/death_backpack.glb` |
| `gear.py` | Броня, амулеты и кольца: слои на героя в `art/ash/gear` и предметы в `art/ash/loot` |
| `relief.gd` | Значки инвентаря и ловушек из этих моделей в `art/royal/relief`, запускается в Godot |
| `moves.py` | 16 клипов движения, включая 4 приёма вождей (`leaders`), готовый результат в `clips.npz` |
| `rig.py` | Пропорции, суставы и веса скелета |
| `human.py`, `figure.py`, `wear.py`, `glb.py` | Основа тела, гардероб, работа с сеткой и запись GLB |

`people.py` записывает и общий скелет с клипами `art/motion_models/player.glb`. На нём двигаются все люди игры. Гардероб строится на коренастой заготовке, а `rig.lengthen` переводит её в итоговые пропорции: длинные ноги, меньшая голова. У скелета есть цепочки `Skirt0..7` и `Cloak0..2` для ткани. Клипы уже укладывают ткань поверх ног, а игра добавляет ей вес и запаздывание.

Правая рука персонажа находится на стороне -X, лицо смотрит в +Z. Рукоять инструмента лежит в начале координат модели, древко идёт вдоль +Y, лезвие смотрит в +Z.

## Сборка

```
pip install bpy numpy scipy scikit-image pillow
pip download anny==0.6.2 --no-deps && unzip anny-0.6.2-py3-none-any.whl -d anny
export MPFB_DATA=$PWD/anny/anny/data/mpfb2
python3 textures.py ../ash/fabric
python3 people.py            # или, например, python3 people.py guard medic
python3 tools.py
python3 animals.py
```

Работу и бой пересобирает `CMU_BVH=папка_с_BVH python3 recorded.py`, затем `python3 reclip.py Mine,Build,Attack,Block,Hit,Death ../motion_models/player.glb` переносит их в игру: все люди двигаются по клипам этого файла. `moves.py` без аргументов ставит прежние версии этих движений.

Приёмы вождей поставлены вручную и записи не требуют: `python3 moves.py leaders` заменит в `clips.npz` только их, затем нужен `people.py`.

Остальные движения пересобирать нужно, только если вы правите `moves.py`. Для этого нужны `h5py` и файл с записями:

```
curl -O https://storage.googleapis.com/dm_control/cmu_2020_dfe3e9e0.h5
CMU_MOCAP=$PWD/cmu_2020_dfe3e9e0.h5 python3 moves.py && python3 people.py
```

Постройки собираются целиком из кода, исходные модели им не нужны:

```
python3 village.py              # все, меньше минуты
python3 village.py house gate   # только названные
```

`village.py` берёт из готовых `gate.glb`, `gate_wide.glb` и `torch.glb` прежние клипы и пламя, поэтому не удаляйте эти файлы перед сборкой. Модель должна уместиться в свою клетку: игра сожмёт по ширине всё, что шире. Полная высота дома с трубой около 1.8, рост героя 0.9. Перед смотрит в +Z. Только `spike_pit_open` уходит ниже земли: игра опускает под ней рельеф.

Значки ловушек: `relief.gd -- spike_pit_open --light=7`, `jaw_trap --light=14`, `tar_patch --light=34`, первый из них сохранён под именем `spike_pit.png`.

Редкие места, логово медведя, жаровню и баллисту собирает `python3 places.py` в `art/ash/places/`. У баллисты отдельные узлы `Turret` и `Bolt`, их двигает `scripts/ballista_3d.gd`. Рассветный клинок собирает `tools.py`. Значки: `relief.gd -- ballista --light=6` и `dawn_blade`.

Костры и грядка доработаны из прежних моделей. Чтобы пересобрать их, достаньте исходные из истории. Скрипт без имён перезапишет и новые постройки, поэтому имена указывайте всегда:

```
mkdir /tmp/old && git -C ../.. archive 73cb815 art/ash/buildings | tar -x -C /tmp/old --strip-components=3
python3 buildings.py /tmp/old campfire bonfire field
```

Природа собирается отдельно. `scans.py` читает папку со сканами Poly Haven в разрешении 1k. Запускайте его после `textures.py`: он заменяет карты `timber`, `stone` и `plaster` более чёткими.

```
python3 leaves.py /папка/с/моделями
python3 plants.py
python3 ../../GraphicsOverhaul/Vegetation/make_trees.py
python3 ground.py /папка/со/сканами
python3 scans.py /папка/со/сканами
python3 scans.py /папка/со/сканами courses   # только кладка и солома построек
python3 scans.py /папка/со/сканами windfall  # только старый пень и упавшие стволы
python3 scans.py /папка/со/сканами crags     # только крупные валуны и речные камни
```

Для `ground.py` нужны текстуры forrest_ground_01, forest_leaves_03, brown_mud_03, ganges_river_pebbles, rock_boulder_dry, stony_dirt_path, forest_ground_04 и withered_grass в разрешении 2k: в папке с именем скана файлы `Diffuse.jpg`, `nor_gl.jpg` и `Displacement.jpg`. Порядок слоёв тот же, что в `overhaul_ground.gdshader`; если их число меняется, исправьте `slices/vertical` в обоих `.import`.

Для `scans.py` нужны текстуры rock_boulder_dry, bark_brown_02, rough_wood, rough_plaster_broken, castle_wall_slates, thatch_roof_angled и модели rock_moss_set_01, rock_moss_set_02, boulder_01, namaqualand_boulder_03, namaqualand_boulder_04, tree_stump_01, tree_stump_02, dead_tree_trunk, dead_tree_trunk_02, dry_branches_medium_01. Модель лежит так, как её отдаёт Poly Haven: `имя/имя.gltf` и карты в `имя/textures`.

Для `leaves.py` нужны карты `diff` и `alpha` в разрешении 2k из моделей fir_tree_01, pine_tree_01, shrub_03, shrub_04, island_tree_02 и fern_02. Лист дуба вырезан по контуру из листа shrub_03.

## Источник и лицензия

Форма тела основана на базовой сетке, целях деформации и весах MakeHuman / MPFB2. Их авторы передали данные в общественное достояние по CC0 1.0, поэтому их можно использовать в игре, в том числе платной. Сами данные в репозиторий не добавлены. Одежда, броня, волосы, животные и карты материалов созданы этими скриптами.

Ходьба, бег и стойка сделаны по записям живых людей из [CMU Graphics Lab Motion Capture Database](http://mocap.cs.cmu.edu) (записи 035_01, 009_01 и 015_04). Создатели базы пишут: «The motion capture data may be copied, modified, or redistributed without permission». Файл с пересчитанными записями взят из [dm_control](https://github.com/google-deepmind/dm_control). База создана при поддержке NSF EIA-0196217. Кирка, молоток, удар, стойка со щитом и падение сделаны в `recorded.py` по записям той же базы (80_71, 62_07, 02_08, 77_03 и 90_18, [версия BVH](https://github.com/una-dinosauria/cmu-mocap)); хват, замах молотка и ноги в ударе и падении поправлены вручную. Рубка, полученный удар, стрельба и приёмы вождей поставлены вручную.

Сканы земли, коры, камня, дерева и штукатурки взяты с [Poly Haven](https://polyhaven.com), лицензия CC0 1.0. В репозитории лежат только готовые карты и модели игры. Листья и хвоя вырезаны из фотографий тех же авторов, травинки, рогоз и цветы нарисованы скриптами.

Снаряжение: `python3 gear.py` (данные MPFB нужны), затем импорт и `relief.gd -- iron_helmet … --light=1.6`. Каждая вещь подгоняется поверх того, что записано для неё в `ARMOUR`. После правки `rig.py`, `wear.py` или `figure.py` запустите `gear.py` вместе с `people.py`, чтобы броня осталась по фигуре.
