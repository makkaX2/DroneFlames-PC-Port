shader_type canvas_item;
render_mode unshaded;
// K1119R19c: the full terrain material (seasons + «ЖИВАЯ ВОДА»); the code is in world/season_terrain.gdshaderinc.
// world/season_terrain_simple.gdshader = the same without the live water (GameConfig::simple_water).

#include "res://world/season_terrain.gdshaderinc"
