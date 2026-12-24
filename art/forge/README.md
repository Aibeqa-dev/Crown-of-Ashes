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
| `human.py`, `figure.py`, `wear.py`, `glb.py` | Основа тела, гардероб, работа с сеткой и запись GLB |

Скелет, имена костей и 12 клипов берутся без изменений из `art/motion_models/player.glb`. Меняется только сетка.

## Сборка

```
pip install bpy numpy scipy scikit-image pillow
pip download anny==0.6.2 --no-deps && unzip anny-0.6.2-py3-none-any.whl -d anny
export MPFB_DATA=$PWD/anny/anny/data/mpfb2
python3 textures.py ../ash/fabric
python3 people.py            # или, например, python3 people.py guard medic
python3 animals.py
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

Сканы земли, коры, камня, дерева и штукатурки взяты с [Poly Haven](https://polyhaven.com), лицензия CC0 1.0. В репозитории лежат только готовые карты и модели игры. Листья и растения нарисованы скриптами.
