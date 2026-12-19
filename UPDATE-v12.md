# TendiesMaker v12 — Custom Display (сборка 13, версия 2.1.0)

Функция «Custom Display» наполнена внутри существующего пункта главного меню.
Название, иконка (`display`, индиго), дизайн главного экрана и все остальные
функции приложения не менялись.

## Что умеет Custom Display

- Показывает устройство, iOS, нативное разрешение в пикселях, активное
  разрешение, соотношение сторон и выбранный пресет.
- Готовые пресеты iPhone (12 уникальных размеров, от iPhone SE до 17 Pro Max) —
  нажатие подставляет ширину и высоту.
- Ручной ввод ширины (320–4096 px) и высоты (480–4096 px) с цифровой
  клавиатурой и блокировкой соотношения сторон.
- «Применить разрешение» — запускает hotd0g, сохраняет бэкап нативного размера,
  пишет `canvas_width`/`canvas_height` в
  `/private/var/mobile/Library/Preferences/com.apple.iokit.IOMobileGraphicsFamily.plist`,
  синхронизирует CFPreferences, сбрасывает cfprefsd, перезапускает службы
  дисплея/Backboard, завершает SpringBoard и показывает respring-оверлей.
- «Восстановить оригинал системы» — удаляет пользовательский plist и бэкап,
  сбрасывает ключи CFPreferences и тем же способом перезапускает интерфейс.
- Прогресс, статус, ошибки и раскрываемый лог операций.

DPI/плотность в iOS отдельным ключом не задаются: система вычисляет их из
нового размера холста, о чём написано в редакторе.

## Новые и изменённые файлы

- `TendiesMaker/Utils/ResolutionManager.swift` — новый: модель разрешения,
  пресеты, ошибки, запись/сброс plist, перезапуск стека дисплея.
- `TendiesMaker/Views/CustomDisplayView.swift` — новый: модель экрана и
  SwiftUI-интерфейс в стиле приложения.
- `TendiesMaker/Views/RespringView.swift` — новый: WKWebView respring-оверлей.
- `TendiesMaker/Hotd0g/Hotd0gShim.h`, `Hotd0gShim.m` — добавлены
  `hd_xpc_crash_service` и `hd_kill_process` (порт `xpc_crasher` из
  swiss-knife); существующие функции hotd0g не изменены.
- `TendiesMaker/Views/ReferenceHomeView.swift` — только ветка
  `case .customDisplay`: заглушка заменена на `CustomDisplayView()`.
- `TendiesMakerTests/CoreTests.swift` — 3 новых XCTest (границы ResolutionSize,
  каталог пресетов, константы/ошибки ResolutionManager).
- `project.yml` — версия 2.1.0, сборка 13.

## Проверка

- Все Swift-файлы (54) разобраны tree-sitter-swift без синтаксических ошибок.
- `scripts/check-resources.py` — успешно.
- `ResolutionManager.swift` проверен `swiftc -typecheck -swift-version 5` на
  Linux-компиляторе с заглушками; единственные замечания — мост
  `String as CFString`, который существует только на Darwin.
- `CustomDisplayView.swift` и `RespringView.swift` требуют SwiftUI/UIKit/WebKit,
  поэтому локально не типизировались; XCTest и проверка на iPhone — через
  Codemagic и устройство.

## Риски

- Смена разрешения меняет системный холст: возможны чёрный экран или смещение
  изображения; восстановление — перезагрузка устройства или кнопка
  «Восстановить оригинал системы».
- Совместимость plist и перезапуск служб на конкретной сборке iOS 26/27 не
  проверены на устройстве.
- Перед применением закрой важные дела: respring завершит все приложения.
