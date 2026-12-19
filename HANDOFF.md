# Current handoff: v18

Selected icon family 08 now implemented with native scalable Path/Canvas in ForgeActionIcon.swift and wired to ten wallpaper/passcode menu actions. Includes v17 blue creator badge. System behavior unchanged from v16. Build 20. Read UPDATE-v18.md. Native build/UI validation pending.

---

# Current handoff: v17

Blue creator badge on home hero: by tg @velykodnna. Icon family exploration is preview-only, waiting for user selection. All system behavior and existing icons unchanged from v16. Build 19. Read UPDATE-v17.md.

---

# Current handoff: v16

Based on user v15. Tool-only respring uses a retained UIWindow containing the existing unmodified RespringView. Therminal apply is connected too. No respring added to wallpaper/passcode/Editor; CustomDisplay path unchanged. Attempt bounded to 8 seconds; no verified-device success claim. Build 18; see UPDATE-v16.md. Native validation pending.

---

﻿# Current handoff: v15

Status Bar Apply writes carrier text to /private/var/mobile/Library/SpringBoard/statusBarOverrides; Therminal Apply toggles SBSuppressDynamicIslandCompletely in com.apple.springboard.plist. Both restart SpringBoard via hotd0g. Build 16, version 2.3.0. See UPDATE-v15.md.

---

# Current handoff: v14

Two presentation-only tools: Status Bar and Therminal. Apply buttons deliberately do nothing. Local draft settings only. All v13 system logic preserved. Build 15. See UPDATE-v14.md.

---

# Current handoff: v13

Based on USER v12 source. Read UPDATE-v13.md first. New native menu + Custom Display visual layer. Runtime resolution model/system code and tests preserved. Only DisplayPreset.catalog sort changed in backend file to fix the reported XCTest. Build 14, version 2.2.0, bundle ID unchanged, display name PocketForge. Xcode/device validation pending.

---

# Current handoff: v12

Custom Display now has the resolution editor (presets, manual width/height, aspect lock, apply/restore via hotd0g). Build 13, version 2.1.0. See UPDATE-v12.md. Native build/device validation pending; see the warning about black screen risk.

---

# Current handoff: v11

Selected icon concept 12 is connected via Assets.xcassets/AppIcon. Build 12. Name unchanged. See UPDATE-v11.md. Native build/device validation pending.

---

# Current handoff: v10

Custom Display is an empty native screen reached from the home menu. Build number 11. PocketForge is a proposed identity; the app name and bundled icon are not changed. See UPDATE-v10.md.

---

# Current handoff: v9

Read README.md and UPDATE-v9.md first. Build number 10. Native build/device validation is pending CI and an iPhone; local checks are syntax and resources only. Wallpaper hub, real descriptor import/export, managed poster registry, and home-menu background fix are in v9.

---

# Handoff v5

## Что это

TendiesMaker v5 (2.0.0, сборка 5) применяет пользовательскую тему к **настоящему
системному экрану код-пароля iPhone** на iOS 26–27 без джейлбрейка и TrollStore:

- PNG-кружки клавиш (с фото внутри) и подписи — в кэш `TelephonyUI` через sandbox
  escape **hotd0g** (порт движка и low-level shim из swiss-knife; hotd0g © Simon
  Münch / lostfnm, GPL-3.0-or-later; swiss-knife © werpon2k16, AGPL-3.0);
- обои — новый descriptor «Tendies Maker» в хранилище **PosterBoard**
  (`ParameterizedCA`, `.tendies`-формат swiss-knife / подход PosterLab, MIT ©
  gerdaroot);
- вкладка «Пасскод» — редактор фото (8 фильтров, цветокоррекция, зум, fit/fill,
  поворот 90°, отражение, 4 крутилки, жесты) и живой предпросмотр макета.

Собственная блокировка приложения из v4 удалена: она системный экран не меняла.

## Состояние кода

Новые/переработанные файлы:

- `TendiesMaker/Hotd0g/Hotd0gShim.h`, `Hotd0gShim.m` — shim hotd0g + добавленные
  примитивы `hd_mkdir`, `hd_write`, `hd_delete`, `hd_open_posterboard`.
- `TendiesMaker/TendiesMaker-Bridging-Header.h` — импортирует `Hotd0g/Hotd0gShim.h`.
- `TendiesMaker/Utils/Hotd0gEngine.swift` — порт движка: `withAccess`, `prepare`,
  `findContainer`, кэш грантов/контейнеров, маршруты PhotosFileProvider → bookmark → fid.
- `TendiesMaker/Models/PasscodeThemeSettings.swift` — `PasscodeKeypadLayout`,
  `PasscodePhotoFilter` (8), `PasscodePhotoFit`, `PasscodePhotoSettings`,
  `PasscodeTelephony`, `PasscodeBackupRecord`, `PasscodeThemeManifest`.
- `TendiesMaker/Utils/PasscodePhotoRenderer.swift` — Core Image (цвет/фильтры) +
  UIKit-геометрия, рендер обоев, 10 PNG-клавиш, `keypadCanvasSize`.
- `TendiesMaker/Utils/PasscodePosterBuilder.swift` — `.tendies`-дескриптор
  (`Wallpaper.plist`, `userInfo`, CAML `main.caml`/`index.xml`/`assetManifest.caml`,
  `assets/lock.png`/`home.png`, `NSKeyedArchiver`-plist'ы).
- `TendiesMaker/Utils/PasscodeWallpaperInstaller.swift` — поиск
  `PRBPosterExtensionDataStore/<версия>/Extensions/CollectionsPoster/descriptors`,
  установка папки UUID, проверка чтением, чистка кэша и открытие PosterBoard.
- `TendiesMaker/Utils/PasscodeThemeEngine.swift` — `@MainActor ObservableObject`,
  `runApply`/`runRestore` на фоновой очереди: рендер, поиск целей (общий grant
  на Caches → fallback по каталогам), бэкапы, запись, read-back, манифест;
  восстановление оригиналов, удаление созданных файлов (через доступ к
  родительскому каталогу), удаление обоев.
- `TendiesMaker/Views/PasscodeView.swift` — превью, фильтры, цвет, геометрия,
  применение/восстановление, прогресс, лог, сводка, ошибки, кредиты.
- `TendiesMakerTests/CoreTests.swift` — 19 XCTest (12 прежних + 7 новых v5).
- `project.yml` — 2.0.0 / 5, bridging header, `FileProvider.framework`, без
  `LocalAuthentication`; `README.md`, `NOTICE.md`, `UPDATE-v5.txt`, `LICENSE`
  (AGPL-3.0), `LICENSES/GPL-3.0.txt`.

Удалены: `Models/PasscodeLockStore.swift`, `Models/PasscodeLockController.swift`,
`Views/PasscodeLockScreen.swift`, `Utils/PasscodeRenderer.swift`.

## Исправление после первой сборки в Codemagic

Первая сборка симулятора упала на `PasscodePosterBuilder.swift`: внутри
`PasscodePosterBuilder` вложенный тип `File` из `PasscodePoster` не виден без
квалификации (`cannot find 'File' in scope`). Добавлен
`private typealias File = PasscodePoster.File`. После этого
`PasscodePosterBuilder.swift` (с заглушкой `CGSize`) проходит `swiftc -typecheck
-swift-version 5` (Swift 6.4.2) без ошибок.

## Что проверено

Статические проверки на Windows (`python verify_v5.py`,
`python scripts/check-resources.py`): синтаксис Swift через tree-sitter-swift
(0 ошибок), YAML, состав `project.yml`, отсутствие символов v4, наличие
`hd_*` и баланс скобок в `Hotd0gShim.m`, 19 тестовых методов.

Дополнительно после ошибки Codemagic: `swiftc -typecheck -swift-version 5`
(Swift 6.4.2, Linux, через Compiler Explorer) с заглушками `UIKit`/`Combine`/
`Hotd0gEngine`/`PasscodePhotoRenderer` — `PasscodeThemeSettings.swift`,
`PasscodePosterBuilder.swift`, `PasscodeWallpaperInstaller.swift` и
`PasscodeThemeEngine.swift` проходят без ошибок (2 предупреждения о `weak self`
в `@Sendable`-замыканиях, которые станут ошибками только в Swift 6 mode).
`PasscodeView.swift` и `PasscodePhotoRenderer.swift` требуют SwiftUI/UIKit и
через этот компилятор не проверялись.

Полной сборки Xcode, проверки SwiftUI-кода, линковки, запуска XCTest и
проверки на устройстве **не было**.

## Что не проверено и риски

- Сборка Xcode/Codemagic, SwiftUI/ObjC bridging, `@MainActor`-изоляция движка,
  компиляция `Hotd0gShim.m` под симулятор и устройство.
- Работа hotd0g на конкретной iOS 26/27 (версия и сборка неизвестны; на iOS
  27.2+ Apple может отклонять grant на `Library/Caches` — движок пробует
  каталоги TelephonyUI по отдельности и пишет ошибку в лог).
- Совместимость формата `.tendies`/PosterBoard с конкретной версией iOS.
- Маршрут PhotosFileProvider через «Быстрые команды»/Shortcuts на устройстве.
- Что системный экран код-пароля подхватит новые PNG (кэш должен существовать;
  заголовок, точки, SOS и «Отменить» рисует сама iOS).

## Следующие шаги

1. Запушить архив в GitHub, прогнать Codemagic `tendies-maker-unsigned`
   (Xcode latest). При ошибке сборки прислать лог Xcode (файл/строка/сообщение).
2. Добиться зелёных 19 XCTest в `scripts/test-ios.sh`.
3. На iPhone: открыть системный экран ввода кода один раз → выбрать фото →
   «Применить тему» → посмотреть лог → Настройки → Обои → выбрать «Tendies
   Maker» → проверить клавиши и обои → «Восстановить оригиналы».
4. При проблеме на устройстве прислать версию/сборку iOS и лог из приложения.

