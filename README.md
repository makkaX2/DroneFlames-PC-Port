# DroneFlames 0.41 — PC Port (Linux x86_64)

Настоящий порт последней расшифрованной версии игры на PC.

## Состав

- **Контент-исходники** (`assets/ data/ ui/ world/ game/ translations/ …`) — расшифрованы
  из APK 0.41.79 (KPACK, AES-256-CFB128; рецепт и полный дамп: репозиторий
  [defixdev/df-decrypted](https://github.com/defixdev/df-decrypted)).
- **`project.binary`** — официальные настройки проекта (восстановлены из ECFG APK).
- **Нативный рантайм PC** — официальная сборка 0.41.80.1 с droneflames.fun:
  - `DroneFlames.x86_64` — движок Godot 4.7.2 (x86_64);
  - `addons/df_game/lib/bridge.part_*` — `libdf_game_pc_bridge.so` (464 МБ, сплит
    из-за лимита GitHub 100 МБ) — мост с эмулятором ARM64-гостя: запускает
    `libdf_game.android…so` как «guest image»;
  - `addons/df_game/images/` — гостевые образы (libdf_game, libdf_net, libc++ arm64);
  - `addons/webrtc_native/lib/` — WebRTC x86_64.

## Запуск (Linux x86_64, glibc 2.35+)

```sh
sh setup.sh                 # склеивает bridge.part_* → .so
./DroneFlames.x86_64        # окно игры
./DroneFlames.x86_64 --headless --quit-after 500   # проверка
```

Проверено: WorldGen 512×512, Terrain/Flora/Road/Strat/Workshop — OK, exit 0.

## Windows

Официальный установщик 0.41.80.1:
`https://droneflames.fun/downloads/0.41.80.1/DroneFlames_0.41.80.1_Windows_x64_Setup.exe`
(нативные DLL из его payload планируется добавить в этот репозиторий).

## Обновление

См. `UPDATE.md` — новый APK → расшифровка → замена контента без правки источников.
