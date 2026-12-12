#!/bin/sh
# DroneFlames 0.41 PC port — assemble native libs (bridge is split: GitHub 100MB limit)
set -e
cd "$(dirname "$0")"
BR=addons/df_game/lib
cat $BR/bridge.part_* > $BR/libdf_game.linux.template_release.x86_64.so
cp $BR/libdf_game.linux.template_release.x86_64.so $BR/libdf_game.linux.template_debug.x86_64.so
chmod +x $BR/libdf_game.linux.template_*.x86_64.so DroneFlames.x86_64
echo "OK. Run: ./DroneFlames.x86_64 --headless   (or without --headless for windowed)"
