# Handoff v3

Текущий запрос: добавить вкладку «Пасскод» — предпросмотр экрана ввода кода с выбранным
фото, настройка фото круглыми крутилками и кнопка «Применить», которая ставит обои
пасскода из фото через sandbox-escape hotd0g (https://github.com/lostfnm/hotd0g).

Что сделано:
- `Views/PasscodeView.swift` — вкладка: превью экрана пасскода (часы, дата, шесть точек,
  клавиатура), выбор фото через `PhotoPicker`, жесты на превью, журнал и статус.
- `Views/PasscodeDial.swift` — круглая крутилка (дуга 270°, перетаскивание бегунка,
  сброс двойным касанием, VoiceOver adjustable).
- `Utils/PasscodeRenderer.swift` — отрисовка фото в разрешении экрана с теми же
  преобразованиями, что в превью.
- `Utils/PasscodePosterBuilder.swift` — сборка дескриптора PosterBoard по шаблону
  VideoCAML из Pocket Poster (со случайным id).
- `Utils/Hotd0gBridge.swift` — установщик (поиск хранилища PosterBoard, grant, запись,
  проверка размеров, открытие PosterBoard) и `PasscodeApplyEngine` (фоновая работа,
  сохранение копии в «Фото»).
- `Hotd0g/Hotd0gShim.{h,m}` — shim hotd0g (GPL-3.0) с добавленными `hd_mkdir`, `hd_write`,
  `hd_delete`, `hd_open_posterboard` и dlsym-резолвом sandbox-символов.
- `TendiesMaker/TendiesMaker-Bridging-Header.h`, изменения в `project.yml`
  (`SWIFT_OBJC_BRIDGING_HEADER`, `FileProvider.framework`, версия 1.1.0 / сборка 3),
  новая вкладка в `Views/AppRootView.swift`, 2 новых XCTest в `TendiesMakerTests/CoreTests.swift`
  (всего 14), документация в `UPDATE-v3.txt` и `README.md`.

Подробности, ограничения и результаты локальных проверок — в `UPDATE-v3.txt`.
Код не компилировался (на машине нет Xcode/clang), XCTest не запускались, на iPhone
ничего не проверялось. Запись в PosterBoard и появление обоев в системной галерее —
непроверенная часть.

Следующий проверяемый шаг: workflow tendies-maker-unsigned на новом commit; посмотреть
сборку симулятора и устройства (Objective-C shim + Swift), результаты 14 тестов и
`build/test-ios.log` / `.xcresult`. Затем на iPhone: выбор фото, крутилки/жесты,
«Применить», журнал и наличие новых обоев в галерее PosterBoard.
Не заявлять, что установка в PosterBoard или совместимость .tendies проверены.
