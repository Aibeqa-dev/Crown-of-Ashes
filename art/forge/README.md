# Forge

Скрипты, из которых собраны модели людей и животных и доработаны постройки. В игру эта папка не попадает: Godot пропускает её из-за `.gdignore`.

| Файл | Что делает |
| --- | --- |
| `textures.py` | Общие карты ткани, кожи, металла, кольчуги, волос, дерева, камня, штукатурки и окон в `art/ash/fabric` |
| `people.py` | Герои, жители, противники и тело без одежды в `art/ash/people` |
| `animals.py` | Свинья и курица в `art/ash/animals` |
| `buildings.py` | Фаски, фактуры и мягкие тени построек в `art/ash/buildings` |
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

## Источник и лицензия

Форма тела основана на базовой сетке, целях деформации и весах MakeHuman / MPFB2. Их авторы передали данные в общественное достояние по CC0 1.0, поэтому их можно использовать в игре, в том числе платной. Сами данные в репозиторий не добавлены. Одежда, броня, волосы, животные и карты материалов созданы этими скриптами.
