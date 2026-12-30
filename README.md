# GPT 6.3 Astra - три танковые игры / Three tank games

[Русский](#ru) · [English](#en) · [YouTube - Cryptopiy](https://www.youtube.com/@cryptopiy_) · [Все сборки / All downloads](https://github.com/Cryptopiy/GPT-6.3-ASTRA-WOT/releases/tag/v1.0.0)

<a id="ru"></a>
## Как начать играть

Выберите время разработки и скачайте **один файл**. Для Windows 10/11 x64 нажмите на название EXE. Для браузерной версии первой игры скачайте HTML. Редактор, программирование и аккаунт для игры не нужны.

| Время и проект | Скачать игру | Полигон в меню | Инструкция |
| --- | --- | --- | --- |
| [10 минут - Спринт](10min/) | [RiverSprint-RU.exe](https://github.com/Cryptopiy/GPT-6.3-ASTRA-WOT/releases/download/v1.0.0/RiverSprint-RU.exe) · [HTML для браузера](https://github.com/Cryptopiy/GPT-6.3-ASTRA-WOT/releases/download/v1.0.0/RiverSprint-RU.html) | 4 → Enter | [Управление](10min/docs/Controls.ru.txt) |
| [1 час - Стальной рубеж](1h/) | [IronVale-RU.exe](https://github.com/Cryptopiy/GPT-6.3-ASTRA-WOT/releases/download/v1.0.0/IronVale-RU.exe) | 3 → Enter | [Управление](1h/docs/Controls.ru.txt) |
| [24 часа - Гром за рекой](24h/) | [ThunderFord-RU.exe](https://github.com/Cryptopiy/GPT-6.3-ASTRA-WOT/releases/download/v1.0.0/ThunderFord-RU.exe) | 4 → Enter | [Управление](24h/docs/Controls.ru.txt) |

1. Откройте «Загрузки» и дважды щёлкните по скачанному файлу. В первой игре HTML открывается в Edge или Chrome с WebGL. Для её EXE нужны [.NET 10 Desktop Runtime x64](https://dotnet.microsoft.com/download/dotnet/10.0) и [WebView2 Runtime](https://developer.microsoft.com/microsoft-edge/webview2/). Если их нет, проще выбрать HTML.
2. В гараже нажмите Tab для смены танка. Выберите полигон по таблице или другую задачу и нажмите Enter. В игре за час клавиши Q и E меняют район в гараже.
3. WASD управляют танком, мышь наводит орудие, левая кнопка стреляет. M открывает карту, Esc ставит игру на паузу. В версиях на Godot прицел включается правой кнопкой мыши, в первой игре можно нажать Q.
4. Если скачали проект через **Code → Download ZIP**, распакуйте его. В папке `10min`, `1h` или `24h` выберите архив с окончанием `-RU.zip` и нажмите «Извлечь всё». Запустите единственный EXE внутри. Отдельный файл PCK не нужен.

Сборки Windows без цифровой подписи. Проверяйте источник и [контрольные суммы](SHA256SUMS.txt). Если защита Windows предупреждает об угрозе, не отключайте её. Игровые данные хранятся локально. Первая игра в браузере и Windows немного различается по управлению и звуку.

**Для разработки** откройте [три задания на русском](PROMPTS.ru.md), [порядок работы с ИИ](WORKFLOW.md#ru) и [инструкции по сборке](BUILD.md#ru). В каждой папке есть `src` с полным проектом. Версия за сутки обновлена до 0.3.0. В [инструкции](BUILD.md#legacy) описано восстановление исходников 0.2.0 из раннего выпуска.

<a id="en"></a>
## How to play

Choose a time budget and download **one file**. On Windows 10/11 x64 use an EXE. The first game also runs in a desktop browser. No editor, account or programming required.

| Project | Download | Practice in the garage | Guide |
| --- | --- | --- | --- |
| [10 minutes - River Sprint](10min/) | [RiverSprint-EN.exe](https://github.com/Cryptopiy/GPT-6.3-ASTRA-WOT/releases/download/v1.0.0/RiverSprint-EN.exe) · [Offline HTML](https://github.com/Cryptopiy/GPT-6.3-ASTRA-WOT/releases/download/v1.0.0/RiverSprint-EN.html) | 4 → Enter | [Controls](10min/docs/Controls.en.txt) |
| [1 hour - Iron Vale](1h/) | [IronVale-EN.exe](https://github.com/Cryptopiy/GPT-6.3-ASTRA-WOT/releases/download/v1.0.0/IronVale-EN.exe) | 3 → Enter | [Controls](1h/docs/Controls.en.txt) |
| [24 hours - Thunder Ford](24h/) | [ThunderFord-EN.exe](https://github.com/Cryptopiy/GPT-6.3-ASTRA-WOT/releases/download/v1.0.0/ThunderFord-EN.exe) | 4 → Enter | [Controls](24h/docs/Controls.en.txt) |

1. Open Downloads and double-click the file. The HTML version works in Edge or Chrome with WebGL. The River Sprint EXE requires [.NET 10 Desktop Runtime x64](https://dotnet.microsoft.com/download/dotnet/10.0) and [WebView2 Runtime](https://developer.microsoft.com/microsoft-edge/webview2/). The other two games have the engine and data embedded.
2. Press Tab to switch tanks. Use the practice key above or select a mission, then press Enter. In Iron Vale, Q and E cycle through areas in the garage.
3. Use WASD to drive, the mouse to aim and left click to fire. M opens the map. Esc pauses. Use right click for sights in the Godot games or Q in River Sprint.
4. If you used **Code → Download ZIP**, extract the repository first. Open `10min`, `1h` or `24h`, extract the `-EN.zip` archive there and double-click the single EXE. No separate PCK is needed.

Windows builds are unsigned. Check the source and [checksums](SHA256SUMS.txt). Do not disable your security software. Progress stays local. Controls and audio differ slightly between the first game's browser and Windows editions.

**For developers** read the [three English briefs](PROMPTS.en.md), [AI workflow](WORKFLOW.md#en) and [build guide](BUILD.md#en). Full project files are in each `src` folder. Thunder Ford is updated to 0.3.0. A [recovery patch](BUILD.md#legacy) restores the earlier 0.2.0 source.

## Авторы и лицензия / Credits and license

Cryptopiy - https://www.youtube.com/@cryptopiy_

Спасибо Арсению за помощь с играми. / Thanks to Arseniy for helping create the games. [Исходный проект / Original project - Arsdragon](https://github.com/Arsdragon/tank-games/tree/54c23eaafa43272e983b3eaf887b09472ec1ca51)

Использовать и изменять игры можно в том числе в коммерческих целях. Укажите канал автора вместе со ссылкой выше и сохраните [лицензию](LICENSE) и [уведомления о сторонних компонентах](NOTICES.md).

Commercial use and modifications are allowed. Credit the channel with the full link above and retain the [license](LICENSE) and [third-party notices](NOTICES.md).

Независимые игры. Официальных материалов World of Tanks в комплекте нет. / Independent projects, unaffiliated with World of Tanks.
