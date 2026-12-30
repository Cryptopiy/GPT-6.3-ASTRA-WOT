# Сборка / Build

<a id="ru"></a>
## Русский

Для игры используйте [готовые файлы](README.md#ru). Для разработки скачайте весь проект. Команды ниже выполняются в его корне на Windows x64. Путь может содержать пробелы. Python 3.10+ использует только стандартную библиотеку для сборки. Во время экспорта скрипт работает с временной копией и не меняет исходники.

- **10min**. `10min/src/Browser/index.html` самодостаточен. Для Windows установите .NET 10 SDK. При первом запуске dotnet скачает Microsoft.Web.WebView2 1.0.4370.26 из NuGet. Данные страницы встроены в программу. В папке Windows также сохранён старый вариант для .NET Framework с отдельными DLL.
- **1h и 24h**. Установите Godot 4.7.2 Standard и шаблоны экспорта той же версии. Используйте консольный EXE Godot. Укажите его реальный путь вместо `godot`, если движок не в PATH. Проекты используют GL Compatibility. Для запуска в редакторе откройте нужный project.godot и нажмите F5.
- Ключ `--lang ru` выбирает русский интерфейс, `--lang en` английский. Без ключей собираются обе версии всех трёх игр. Выходная папка по умолчанию - `build`. Измените `--out`, если нужно сохранить предыдущую сборку. Данные PCK встроены. Оригинальные инструкции внутри src могут описывать более раннюю упаковку.

<a id="en"></a>
## English

For ready-to-play downloads see [Quick start](README.md#en). To rebuild, open PowerShell in the repository root on Windows x64. Use Python 3.10+ with its standard library. The script builds in a temporary directory, keeping the source intact.

- **10min**. Open `10min/src/Browser/index.html` directly. For the EXE install the .NET 10 SDK. The first restore downloads Microsoft.Web.WebView2 1.0.4370.26 from NuGet. The legacy .NET Framework package with separate DLLs is also documented in Windows/src.
- **1h and 24h**. Install Godot 4.7.2 Standard with matching export templates. Replace `godot` with the path to the console executable if needed. Open the desired project.godot and press F5 to run in the editor. Both games use GL Compatibility.
- Select `--lang en` or `--lang ru`. Omit options for both languages and all three games. Files go to `build` unless you specify another output directory with `--out`. Each exported EXE embeds its game pack. Historical notes under src may refer to a separate pack.

## Команды / Commands

~~~powershell
python build.py --game 10min --lang en
python build.py --game 1h 24h --godot godot --lang ru en
python build.py --godot godot --out build-all
~~~

| Проект / Project | Вход / Entry | Проверка / Test |
| --- | --- | --- |
| River Sprint | [Browser](10min/src/Browser/index.html), [Windows](10min/src/Windows/src/) | `.\build\RiverSprint-EN.exe --self-test` |
| Iron Vale | [project.godot](1h/src/project.godot) | `godot --headless --path 1h/src --editor --import` then `godot --headless --path 1h/src -s res://tests/simulation.gd` |
| Thunder Ford | [project.godot](24h/src/ThunderFord/project.godot) | `cd 24h/src` then `python verify.py (Get-Command godot).Source` |

[Переводы / Translations](locales/) содержат пары RU → EN. Сохраняйте подстановки формата. Для генерации новых ресурсов смотрите импорты в tools и lab. Готовые данные уже включены. / Keep format placeholders intact when changing translations. Check imports in tools and lab if regenerating assets. Prebuilt data is included.

<a id="legacy"></a>
## Thunder Ford 0.2.0

В новой копии репозитория запустите команду ниже для возврата к раннему проекту. Открывайте полученный проект напрямую в Godot. Это оригинальная русская редакция со старой упаковкой. / Run this command in a fresh copy to recover the earlier Russian project with its original packaging. Open the restored project directly in Godot.

~~~powershell
git apply --directory=24h/src --whitespace=nowarn 24h/docs/restore-0.2.0.patch
~~~
