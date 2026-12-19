# Third-Party Notices / Уведомления о сторонних компонентах

TendiesMaker распространяется по **GNU Affero General Public License v3.0**
(`LICENSE`), поскольку включает код и производные работы из перечисленных ниже
проектов. Этот файл сохраняет атрибуцию и уведомления об их лицензиях.

| Компонент | Автор / правообладатель | Лицензия | Где используется в TendiesMaker |
| --- | --- | --- | --- |
| **swiss-knife** | © werpon2k16 (Werpon) и участники, https://github.com/werpon2k16/swiss-knife | AGPL-3.0 | Порт `Utils/Hotd0gEngine.swift` (из `Hotd0gEngine.swift`), `Hotd0g/Hotd0gShim.h` и `Hotd0g/Hotd0gShim.m` (из `Hotd0gShim.h/.m`), логика применения/восстановления темы и имён TelephonyUI (`Features/Passcode/...`), формат `.tendies`/CAML (`Features/Wallpapers/Editor/TendiesExporter.swift`), поиск хранилища PosterBoard (`PosterManager+Hotd0g.swift`). |
| **hotd0g** | © 2026 Simon Münch (lostfnm), https://github.com/lostfnm | GPL-3.0-or-later | Sandbox escape и низкоуровневый shim, входящие в состав swiss-knife `Hotd0gShim.m` и портированные в `TendiesMaker/Hotd0g/`. Полный текст GPL-3.0 — `LICENSES/GPL-3.0.txt`. |
| **PosterLab** | © 2026 gerdaroot (MIT) | MIT | Подход к генерации CAML/ParameterizedCA и `NSKeyedArchiver`-метаданных для обоев PosterBoard (использован в swiss-knife `TendiesExporter.swift` и в `Utils/PasscodePosterBuilder.swift`). |
| **LARA** | © rooootdev и участники, https://github.com/rooootdev/lara | AGPL-3.0 | Проект, из которого произошёл swiss-knife (косвенная производная база). |

## Кредиты из swiss-knife

Согласно README swiss-knife, в его основе и в используемых подходах участвовали:
opa334 (ChOma, XPF, Fugu15/Dopamine primitives), Ian Beer / Google Project Zero
(MacDirtyCow), felix-pb (libkfd), forcequitOS (`worse_query`/`pathleak`),
leminlimez (Pocket-Poster / PosterRestore и др.), JJTech0130 (SparseRestore),
khanhduytran0 (SparseBox), jkcoxson (idevice/backup2), alfiecg24
(libgrabkernel2), jailbreakdotparty (Erosion, PartyUI), htrowii
(`grant_full_disk_access`, `funVnodeOverwrite2`). В TendiesMaker из перечисленного
напрямую задействованы только hotd0g и подход PosterLab к CAML; остальное —
контекст лицензионной цепочки swiss-knife.

## Системные фреймворки

Приложение использует только системные фреймворки Apple (SwiftUI, UIKit,
Foundation, CoreImage, CoreGraphics, PhotosUI, AVKit, FileProvider и др.); они не
входят в исходники и архив проекта.

## Оговорка

TendiesMaker не связан с Apple Inc. и авторами перечисленных проектов и не
одобряется ими. Все названия и товарные знаки принадлежат их владельцам.


## v8 editor/archive/animation references
The native inline editor was implemented after studying the user-supplied screen recording of Swiss Knife.
The .passthm directory and filename layout is based on `buildPassthmFile` in
https://github.com/werpon2k16/swiss-knife/blob/main/Swiss%20Knife/Features/Passcode/Editor/PasscodeView%2BExportApply.swift
(AGPL-3.0; project attribution retained). No additional exploit engines were imported.
The contents CAKeyframeAnimation CAML layout was adapted from VideoHandler.swift in Pocket Poster,
https://github.com/leminlimez/Pocket-Poster/blob/main/Pocket%20Poster/Controllers/VideoHandler.swift
(GPL-3.0, leminlimez and contributors). The existing GPL-3.0 text is in LICENSES/GPL-3.0.txt.
The aggregate remains distributed under the project's existing AGPL-3.0 license with full corresponding source.
Device cutouts were edited using the built-in image_gen tool; source-photo attribution remains in Resources/Devices/catalog.json.

## v9 .tendies interoperability reference
Descriptor directory layouts and identifier fields were checked against PosterManager+Tendies.swift in Swiss Knife (AGPL-3.0):
https://github.com/werpon2k16/swiss-knife/blob/main/Swiss%20Knife/Features/Wallpapers/Core/PosterManager%2BTendies.swift
Native menu wording and arrangement follow the user-supplied reference screenshots. Existing license texts and corresponding source are retained.

## v13 menu artwork
ForgeBlue.png was generated with built-in image_gen for the native menu wallpaper card. The prompt is preserved in Design/ForgeBlue-prompt.txt. Device photographs and icon-12 licensing/attribution are retained from user v12.

## v16 respring window
ToolRespringService uses the retained-window approach of RespringService in Swiss Knife (AGPL-3.0), https://github.com/werpon2k16/swiss-knife/blob/main/Swiss%20Knife/Core/System/Respring.swift . It hosts the existing unmodified RespringView and adds a bounded lifetime and scoped error reporting. Existing licenses are retained.
