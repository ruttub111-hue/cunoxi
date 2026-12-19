# v15 — реальное применение Status Bar, Therminal и Dynamic Island

- **Status Bar**: кнопка «Применить» реально применяет опцию.
  - Переключатель включён: текст оператора (до 99 символов, буквы/символы/эмоджи) записывается в бинарный файл `/private/var/mobile/Library/SpringBoard/statusBarOverrides` через hotd0g. Используется структура `StatusBarOverrideData` из Nugget (GPL-3.0), обновляются `overrideServiceString`, `serviceString` и `serviceCrossfadeString`; остальные поля файла сохраняются. После записи перезапускается SpringBoard.
  - Переключатель выключен: возвращается сохранённый оригинальный `statusBarOverrides` (или файл удаляется, если его не было), затем перезапуск SpringBoard.
- **Therminal**: теперь это встроенный терминал приложения, а не отключение Dynamic Island.
  - Переключатель «Therminal on» + «Применить» включает терминал: появляется консоль с приглашением `mobile:~/...$`, историей вывода и полем ввода команды.
  - Выполняются команды: `help`, `clear`, `echo`, `date`, `whoami`/`id`, `uname`, `pwd`, `cd`, `ls`, `cat`, `respring`, `exit`. Файловые команды (`cd`, `ls`, `cat`) идут через hotd0g в разрешённых путях `/private/var/mobile/Library`, `/private/var/mobile/Media`, `/private/var/mobile/Containers`; поддерживаются относительные пути, `~`, `..`, кавычки в аргументах.
  - Выключение переключателя + «Применить» выключает терминал и завершает сессию (история и рабочая папка сбрасываются). Состояние хранится в `UserDefaults` (`draft.therminal.applied`).
- **Dynamic Island** — новая отдельная функция в «Инструментах» (плитка «Dynamic Island»).
  - Переключатель «Отключить Dynamic Island» включён + «Применить»: в `/private/var/mobile/Library/Preferences/com.apple.springboard.plist` записывается `SBSuppressDynamicIslandCompletely = true`, оригинал сохраняется в контейнере приложения, SpringBoard перезапускается.
  - Переключатель выключен + «Применить»: оригинальный `com.apple.springboard.plist` восстанавливается, SpringBoard перезапускается.
  - Красное предупреждение о риске бутлупа сохранено под кнопкой.
- C-хелперы для `statusBarOverrides` добавлены в `Hotd0g/Hotd0gShim.h/.m`. Менеджеры: `Utils/StatusBarManager.swift`, `Utils/TherminalManager.swift`, `Utils/DynamicIslandManager.swift`. В `ResolutionManager` добавлен `restartSpringBoard`.
- Сборка 17, версия 2.4.0. Остальные функции и интерфейс v14 сохранены.

Проверено: синтаксис Swift, ресурсы/zip. Не проверено на устройстве: запись `statusBarOverrides`, `com.apple.springboard.plist`, команды терминала через hotd0g и перезапуск SpringBoard. Риск: возможен бутлуп/сбой строки состояния.
