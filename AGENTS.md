# Работа с EdgeLauncher

## Публикация новых версий

Пользователь просит оформлять каждое опубликованное обновление приложения отдельной версией на GitHub.

- Используй семантическое версионирование: PATCH для исправлений и оформления, MINOR для новых возможностей, MAJOR для несовместимых изменений. Отталкивайся от последнего опубликованного тега.
- Обновляй `AssemblyVersion`, `AssemblyFileVersion` и `AssemblyInformationalVersion` в `work/Launcher.cs` и `work/Installer.cs` и `$appVersion` в `outputs/EdgeLauncher.ps1`, добавляй описание изменений в `CHANGELOG.md`.
- Проверяй изменение, запускай `build.ps1`, чтобы собрать `outputs/EdgeLauncher.exe`, `outputs/EdgeLauncherSetup.exe` и актуальный `outputs/EdgeLauncher.zip`.
- Публикуй коммит в `main`, создавай аннотированный тег `vMAJOR.MINOR.PATCH` на этом коммите и отправляй тег на GitHub.
- Создавай GitHub Release с описанием этой версии и прикрепляй готовые `EdgeLauncherSetup.exe` и `EdgeLauncher.zip`. Проверяй, что релиз, установщик и архив доступны. Сохраняй историю предыдущих релизов.
- Начиная с v1.4.0 публикуй описание каждого GitHub Release и запись в CHANGELOG на русском и английском (используй только жирные подписи **RU** и **EN**, без флагов и полных названий языков).
