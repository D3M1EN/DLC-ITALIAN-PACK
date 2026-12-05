# Changelog

Формат: [Keep a Changelog](https://keepachangelog.com/uk/1.1.0/), версії — за
SemVer-ish схемою `major.minor.patch`, де `minor` і `patch` ніколи не
перевищують 99 (це вимога `version_id = major*10000 + minor*100 + patch`,
який читає `PLAY.cmd`).

## [Unreleased] — підготовка репозиторію

### Added
- `install/INSTALL.cmd` — інсталятор: перевірка інструментів Windows, перевірка
  цілісності пейлоада **до** будь-яких змін, автовизначення папки гри, перевірка
  «гра не запущена», write-once бекап, встановлення, повторна перевірка SHA-256,
  відкат при будь-якій помилці.
- `install/PLAY.cmd` — лаунчер із тихою перевіркою версії, діалогом
  «оновити? так/ні», застосуванням **лише патча** та запуском гри.
- `install/lib/common.cmd` — спільні підпрограми: SHA-256 через `certutil`,
  завантаження через `curl.exe`, бекап, питання так/ні, визначення адміна.
- `tools/build_release.py` — детермінована збірка повного пакета, патча,
  `manifest.json`, `latest.txt`, `SHA256SUMS.txt`.
- `tools/verify_pack.py` — перевірка репозиторію, пейлоада й готових артефактів.
- Документація `docs/*` включно з критикою початкового плану.
- CI: перевірка інваріантів на кожен push і PR.

### Changed
- Репозиторій очищено: файли `V17` і placeholder `Data` видалено, історія
  лишилась у Git. Джерело істини — Google Drive / `AgentV8`.
- README переписано під модель «код у git, активи в Releases».

## [14.4.0] — 2026-12-01 (кандидат, не опубліковано)

Джерело: Google Drive `AgentV8/AGENTV8_ITALIAN_PACK_v14.4.zip` (443 572 B).

### Fixed (за записами AgentV8)
- Чорний екран на завантаженні гонки: прибрано інжект `UIROOT_CAT_REF` у
  `UI.sb → hudgraphbundle → _c4/ui/flow/screen/hud`; `WidgetHudNitrous_01` і
  `WidgetHudDraftMeter_01` повернуто до нейтральних `{"DataCategory": None, "DataKey": 0}`.
- `ApplyV141RenderAndHudState` більше не викликається лише при перемиканні меню —
  кожні 250 мс у `Stage32RuntimeThread`, бо Frostbite 2 перезаписує render
  containers при завантаженні гонки.
- Екран `Cheat Code [72]`: перекомутовано на `Enter Cheat Code ActionNode`
  (`0x9E46175B`), Win32-діалог через `Hook46 @ 0x0247ACAC`.

### Known issues
- Геймплей на нативній Windows не підтверджено власником.
- Не перенесені власні фізика й звук частини автомобілів (див. `AGENTV8_MEMORY_STATE.md`).

## [14.3.0] і раніше
Див. історію `AgentV8` у Google Drive (`AGENTV8_MEMORY_STATE.md`, розділ 3).
У цьому репозиторії релізів до 14.4.0 не було.
