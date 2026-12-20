# EdgeLauncher

EdgeLauncher — выдвижная панель для Windows, в которой можно группировать и запускать приложения, игры и папки. Панель появляется при наведении мыши на выбранный край экрана.

![Темы оформления EdgeLauncher](outputs/EdgeLauncher-themes.png)

[Все версии](https://github.com/Ghost-jpg-exe/EdgeLauncher/releases) · [История изменений](CHANGELOG.md)

## Возможности

- Собственные разделы для приложений, игр и папок.
- Добавление ярлыков и папок перетаскиванием или через кнопки панели.
- Перемещение верхних вкладок мышью и изменение их порядка через контекстное меню.
- Выбор монитора и любой из четырёх сторон экрана.
- Четыре темы оформления и настройка автозапуска.
- Сохранение разделов и настроек между запусками.

## Установка и запуск

1. Скачай [EdgeLauncher.zip](https://github.com/Ghost-jpg-exe/EdgeLauncher/releases/latest/download/EdgeLauncher.zip).
2. Распакуй архив в отдельную папку, оставив `EdgeLauncher.exe` и `EdgeLauncher.ps1` вместе.
3. Запусти `EdgeLauncher.exe` и подведи мышь к левому краю экрана.
4. Выбери нужный раздел или создай новый. Перетащи в него ярлыки и папки.

Оформление, монитор, край экрана и автозапуск можно изменить в настройках панели (кнопка с шестерёнкой). Для работы требуется Windows с .NET Framework и Windows PowerShell 5.1.

## Исходный код и сборка

Основная логика и интерфейс находятся в [EdgeLauncher.ps1](outputs/EdgeLauncher.ps1), а [Launcher.cs](work/Launcher.cs) отвечает за запуск без дополнительного окна консоли.

Из корня репозитория в PowerShell:

```powershell
& "$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319\csc.exe" /nologo /target:winexe /codepage:65001 /reference:System.Windows.Forms.dll /out:outputs/EdgeLauncher.exe work/Launcher.cs
Compress-Archive -LiteralPath outputs/EdgeLauncher.exe,outputs/EdgeLauncher.ps1 -DestinationPath outputs/EdgeLauncher.zip -Force
```

Настройки хранятся локально в `%LOCALAPPDATA%\EdgeLauncher\panels.json`.
