# Обновление контента при выходе нового APK

Работает без изменения кода/бинарников (контент отделён от рантайма):

1. Расшифровать новый APK (KPACK):
   - ключ/рецепт — `defixdev/df-decrypted` (REPORT.md);
   - batch: zip-entry → len=u64@16, iv=raw[24:40] → AES-256-CFB128(KEY, iv)
     → путь = by_md5[md5(plaintext)].
2. Заменить содержимое контент-каталогов в этом репозитории:
   `assets/ data/ ui/ world/ game/ translations/ legal/ *.import icon.* splash.*`
   **не трогая**: `addons/` (нативные библиотеки), `DroneFlames.x86_64`,
   `project.binary` (если не вышла новая официальная сборка), `setup.sh`.
3. Если вышла новая официальная PC-сборка (droneflames.fun):
   - забрать её `DroneFlames.x86_64`, `libdf_game_pc_bridge.so` (разрезать:
     `split -b 90m -d -a 2 … bridge.part_`), гостевые образы и webrtc;
   - при изменении `data_compatibility` — обновить и `project.binary`.
4. Проверка: `sh setup.sh && ./DroneFlames.x86_64 --headless --quit-after 500`.
5. Коммит и пуш в ветку `v0.41`.
