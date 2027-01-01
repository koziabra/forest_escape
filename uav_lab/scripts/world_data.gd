extends Resource
## Заранее посчитанная карта полигона (её делает tools/bake_world.gd).

@export var h := PackedFloat32Array()        # высоты N×N, делённые на размер клетки
@export var mask: Image                      # R — расстояние до дороги, G — поля, B — лес
@export var map: Image                       # картинка для карты на экране
@export var trees := PackedFloat32Array()    # x, z, поворот, размер (у сосен плюс, у лиственных минус), по кускам
@export var first := PackedInt32Array()      # с какого дерева начинается кусок; 64×64 куска по 128 м
