# Сборка RiverSprint

Для Windows x64 нужен .NET Framework 4.8. Распакуй официальный пакет NuGet Microsoft.Web.WebView2 1.0.4370.26 в папку sdk рядом с папкой src и запусти в PowerShell из папки src команду `./build.ps1`. Игра появится в папке Windows. Команда `./RiverSprint.exe --self-test` проверяет бой и пишет снимки в SprintTest.
