# Forge

Скрипты, из которых собраны модели людей, животных и природы и доработаны постройки. В игру эта папка не попадает: Godot пропускает её из-за `.gdignore`.

| Файл | Что делает |
| --- | --- |
| `textures.py` | Общие карты ткани, кожи, металла, кольчуги, волос, дерева, камня, штукатурки и окон в `art/ash/fabric` |
| `people.py` | Герои, жители, противники и тело без одежды в `art/ash/people` |
| `animals.py` | Свинья и курица в `art/ash/animals` |
| `buildings.py` | Фаски, фактуры и мягкие тени построек в `art/ash/buildings` |
| `leaves.py` | Рисунок листьев, хвои, папоротника и травы `art/ash/nature/foliage.png` |
| `plants.py` | Деревья, кусты, папоротник, цветы и высокая трава в `art/ash/nature` |
| `scans.py` | Земля в `art/nature`, кора, камни, руда, пень и ветка в `art/ash/nature`, дерево, камень и штукатурка построек в `art/ash/fabric` |
| `sounds.py` | Рог набега и вспышка огня в `art/audio` |
| `tools.py` | Инструменты, оружие и ноша в руках `art/ash/tools` |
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

Приёмы вождей поставлены вручную и записи не требуют: `python3 moves.py leaders` заменит в `clips.npz` только их, затем нужен `people.py`.

Остальные движения пересобирать нужно, только если вы правите `moves.py`. Для этого нужны `h5py` и файл с записями:

```
curl -O https://storage.googleapis.com/dm_control/cmu_2020_dfe3e9e0.h5
CMU_MOCAP=$PWD/cmu_2020_dfe3e9e0.h5 python3 moves.py && python3 people.py
```

Постройки дорабатываются из прежних моделей, поэтому сначала достаньте их из истории. Повторно запускать скрипт на готовых файлах нельзя.

```
mkdir /tmp/old && git -C ../.. archive 73cb815 art/ash/buildings | tar -x -C /tmp/old --strip-components=3
python3 buildings.py /tmp/old
```

Природа собирается отдельно. `scans.py` читает папку со сканами Poly Haven в разрешении 1k. Запускайте его после `textures.py`: он заменяет карты `timber`, `stone` и `plaster` более чёткими.

```
python3 leaves.py
python3 plants.py
python3 scans.py /папка/со/сканами
```

Нужны текстуры forest_leaves_02, forest_ground_04, ganges_river_pebbles, rock_boulder_dry, park_dirt, bark_brown_02, rough_wood, rough_plaster_broken и модели rock_moss_set_01, tree_stump_01, dry_branches_medium_01.

## Источник и лицензия

Форма тела основана на базовой сетке, целях деформации и весах MakeHuman / MPFB2. Их авторы передали данные в общественное достояние по CC0 1.0, поэтому их можно использовать в игре, в том числе платной. Сами данные в репозиторий не добавлены. Одежда, броня, волосы, животные и карты материалов созданы этими скриптами.

Ходьба, бег и стойка сделаны по записям живых людей из [CMU Graphics Lab Motion Capture Database](http://mocap.cs.cmu.edu) (записи 035_01, 009_01 и 015_04). Создатели базы пишут: «The motion capture data may be copied, modified, or redistributed without permission». Файл с пересчитанными записями взят из [dm_control](https://github.com/google-deepmind/dm_control). База создана при поддержке NSF EIA-0196217. Удары, работа, защита, стрельба и падение поставлены вручную в `moves.py`.

Сканы земли, коры, камня, дерева и штукатурки взяты с [Poly Haven](https://polyhaven.com), лицензия CC0 1.0. В репозитории лежат только готовые карты и модели игры. Листья и растения нарисованы скриптами.
