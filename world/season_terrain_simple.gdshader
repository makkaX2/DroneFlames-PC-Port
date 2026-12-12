shader_type canvas_item;
render_mode unshaded;
// K1119R19c «ПРОСТАЯ ВОДА» (GameConfig::simple_water: weak / old GPUs, 32-bit, < 3 GB RAM, a launch that died at the menu
// world, or the player's pick): the terrain material WITHOUT the live water - DF_SIMPLE_WATER compiles every line of
// world/water_live.gdshaderinc out (uint hashes, const array tables, ripple loops), so the driver never sees it. The water
// looks as in 0.41.10 (the old bake + the season ice / floods). Must stay before the include.
#define DF_SIMPLE_WATER

#include "res://world/season_terrain.gdshaderinc"
