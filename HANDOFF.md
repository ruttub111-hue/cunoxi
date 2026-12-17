# Handoff v4

Текущий запрос: вкладка «Пасскод» с предпросмотром экрана ввода кода, фото и
круглыми крутилками; «Применить» должно давать кастомный пасскод, а не обои
PosterBoard. Вариант v3 (hotd0g + PosterBoard) отклонён пользователем и удалён.

Ограничение: на обычном iOS из приложения нельзя заменить системный экран кода
или изменить системный пасскод; для этого нужен джейлбрейк и твик/инъекция в
SpringBoard. Реализована собственная блокировка TendiesMaker (кастомный экран
ввода кода приложения на выбранном фото).

Что сделано:
- `Models/PasscodeLockStore.swift` — `PasscodeCode` (цифры 0–9, длина 4/6, соль,
  SHA-256) и хранилище: хеш в UserDefaults, фон в Application Support/Passcode.
- `Models/PasscodeLockController.swift` — `ObservableObject` состояния блокировки
  (enabled, codeLength, locked, background), применение, блокировка из фона,
  разблокировка, отключение только по текущему коду.
- `Views/PasscodeLockScreen.swift` — полноэкранный экран блокировки: фон, часы/дата,
  точки, клавиатура, ошибка с покачиванием, LocalAuthentication
  (`.deviceOwnerAuthentication`).
- `Views/PasscodeView.swift` — вкладка: превью, выбор фото, крутилки, жесты,
  выбор 4/6 цифр, новый код + подтверждение, «Применить», «Запереть сейчас»,
  отключение по текущему коду; явно указано, что системный экран не меняется.
- `Views/AppRootView.swift` — контроллер блокировки в окружении, оверлей
  `PasscodeLockScreen`, запирание при уходе в фон, refresh при возврате,
  отключение касаний/доступности под оверлеем.
- `Views/SettingsView.swift`, `ProjectsListView.swift`, `EditorView.swift`,
  `CollectionsView.swift`, `PasscodeView.swift` — при блокировке закрываются
  открытые листы/покрытия/импортёры/диалоги/алерты, чтобы модальное окно не
  оказалось поверх экрана блокировки.
- `project.yml` — LocalAuthentication.framework, NSFaceIDUsageDescription,
  версия 1.2.0 / 4, удалены FileProvider.framework, бриджинг и Objective-C.
- `TendiesMakerTests/CoreTests.swift` — 16 XCTest (удалён тест PosterBoard,
  добавлены 3 теста кода/хранилища/контроллера, тест рендера сохранён).
- Удалены `Hotd0g/`, бриджинг-заголовок, `Hotd0gBridge.swift`,
  `PasscodePosterBuilder.swift`, `UPDATE-v3.txt`.
- Документация: `README.md`, `UPDATE-v4.txt`, этот файл.

Проверено локально только: tree-sitter-swift 35 файлов — 0 ошибок разбора;
3 YAML разобраны; проверки project.yml, удалённых символов, 16 тестов и закрытия
модальных окон; `scripts/check-resources.py` — код 0. Компиляции, проверки типов,
XCTest и запуска на устройстве НЕ было (Windows без Xcode/swift/clang).

Следующий проверяемый шаг: Codemagic `tendies-maker-unsigned` на новом commit;
проверить сборку, 16 XCTest и `build/test-ios.log`/`.xcresult`. Затем на
симуляторе/iPhone: фото, крутилки/жесты, код 4/6, «Применить», экран блокировки,
разблокировка кодом и устройством, неверный код, возврат из фона с открытым листом,
«Запереть сейчас», отключение по коду.
Не заявлять, что системный пасскод iPhone изменён или что сборка/тесты/устройство проверены.
