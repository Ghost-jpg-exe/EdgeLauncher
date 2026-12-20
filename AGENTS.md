# Работа с EdgeLauncher

## Публикация новых версий

Пользователь просит оформлять каждое опубликованное обновление приложения отдельной версией на GitHub.

- Используй семантическое версионирование: PATCH для исправлений и оформления, MINOR для новых возможностей, MAJOR для несовместимых изменений. Отталкивайся от последнего опубликованного тега.
- Обновляй `AssemblyVersion`, `AssemblyFileVersion` и `AssemblyInformationalVersion` в `work/Launcher.cs` и добавляй описание изменений в `CHANGELOG.md`.
- Проверяй изменение, собирай `outputs/EdgeLauncher.exe` из `work/Launcher.cs` и пересоздавай `outputs/EdgeLauncher.zip` с актуальными `EdgeLauncher.exe` и `EdgeLauncher.ps1` по командам из README.
- Публикуй коммит в `main`, создавай аннотированный тег `vMAJOR.MINOR.PATCH` на этом коммите и отправляй тег на GitHub.
- Создавай GitHub Release с описанием этой версии и прикрепляй готовый `EdgeLauncher.zip`. Проверяй, что релиз и архив доступны. Сохраняй историю предыдущих релизов.
