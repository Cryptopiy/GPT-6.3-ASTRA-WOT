# Как повторить разработку / Recreate the workflow

[Русский](#ru) · [English](#en) · [Промпты](PROMPTS.ru.md) · [Prompts](PROMPTS.en.md) · [Сборка / Build](BUILD.md)

<a id="ru"></a>
## Что передать агенту

1. Скачайте проект или дайте агенту ссылку на репозиторий. Для работы без GitHub приложите папку `src` выбранной игры, её `docs/Prompt.ru.txt`, эту инструкцию, `build.py` и `locales`. Архивы с EXE для разработки не нужны. Код запускайте только после просмотра.
2. Выберите объём. Спринт - небольшой HTML/WebGL, один бой на одной местности с четырьмя задачами. Час - Godot, пять районов на общей карте. Сутки - Godot, баллистика, разрушаемые объекты, звук, задания и 3D-разбор. Исходные задания собраны после испытаний. Ниже практический порядок повторения проекта, а не стенограмма работы модели.
3. Откройте [26 исходных визуальных ориентиров](24h/src/References/). Для спринта использовали 22, без 1J, 2J, 4K и 5J. Для часовой игры важны масштаб деревни, колея, железная дорога и каменные мосты. Для суточной сначала делали собственный референс каждого нового объекта. Выберите читаемый силуэт машины, высоту камеры и линию горизонта. Для новой игры меняйте окружение и технику, сохраняйте масштаб.
4. Создайте пустую рабочую папку. Если цель - независимый эксперимент, не давайте агенту готовый код до первой играбельной версии. Для модификации этих игр работайте с копией выбранного src. Замените в задании тему, язык и ограничения. Добавьте к нему текст ниже.

~~~text
Начни с управляемого прототипа. Опиши, что должно быть видно и как проверить результат. Сначала собери один законченный бой с движением, противником, попаданием, победой, поражением и повторным запуском. Покажи тестовый проход. Сохрани рабочую версию перед усложнением. Дальше добавляй только те механики, которые успеешь проверить. Последнюю часть времени оставь на проверку чистой сборки. Запиши команды, зависимости, изменения после тестов и известные ограничения. Отдай исходники, игровые данные, инструкции и автономный файл. Не отправляй ключи, настройки учётных записей, сохранения или логи.
~~~

## Как довести прототип до игры

- **10 минут.** Начните с [одного HTML](10min/src/Browser/index.html). Разделите обновление движения, отрисовку, попадания и условия завершения. Добавьте выбор машины и четыре задачи на одной карте. В браузере проверьте захват мыши, паузу, перезапуск и победу. [Вариант Windows](10min/src/Windows/src/) содержит отдельную страницу с дополнительными функциями. При изменениях проверяйте обе.
- **1 час.** Начните с [battle.gd](1h/src/battle.gd). Разделите [симуляцию](1h/src/sim/), [отрисовку](1h/src/view/) и [генерацию данных](1h/src/tools/). Сначала проверьте дорогу между районами в обоих направлениях, потом добавьте противников, экипаж, пробитие брони и приказы союзнику. Используйте [тесты](1h/src/tests/) для проверки выстрела, гусениц и ремонта.
- **24 часа.** Начните с [command.gd](24h/src/ThunderFord/command.gd). Зафиксируйте единицы мира, состояние танка и состав события попадания. Дайте отдельным исполнителям карту, модели, физику попаданий, интерфейс и звук. Один исполнитель объединяет изменения и проверяет каждую задачу целиком. Используйте [valley](24h/src/ThunderFord/valley/), [garage](24h/src/ThunderFord/garage/), [forces](24h/src/ThunderFord/forces/), [interface](24h/src/ThunderFord/interface/) и [audio](24h/src/ThunderFord/audio/). Повторяйте один маршрут для сравнения камеры. Кольцо должно показывать фактическую ось пушки при повороте. Дальний выстрел должен слышаться с задержкой, хвост взрыва должен доигрывать.
- **Приёмка.** Проверьте каждую миссию на обеих машинах. Сопоставьте направление выстрела, место попадания и повреждённый узел. Проверьте рестарт, выход, повторный запуск и частоту кадров. Распакуйте сборку в пустой каталог, запустите без проекта и отключите сеть для проверки автономности. После каждой ошибки сохраните шаги, исправьте и повторите тест. Сверьте обе локализации.

<a id="en"></a>
## What to give your AI agent

1. Share this repository or supply the chosen game's src folder, its docs/Prompt.en.txt, this guide, build.py and locales. Skip binary downloads when developing. Inspect code before execution.
2. Choose your scope. The sprint uses HTML/WebGL, one map and four objectives. The hour project uses Godot with five connected areas. The day project adds ballistics, destructible scenery, sound and a 3D hit viewer. The published briefs consolidate revisions after testing. The steps here are a reusable workflow, not a verbatim transcript.
3. Review the [26 visual references](24h/src/References/). The sprint used 22 of them, excluding 1J, 2J, 4K and 5J. For the hour project focus on village scale, wheel ruts, railway and stone bridges. For the day project make an original visual reference for each new object before modeling it. Choose a readable vehicle silhouette, camera height and horizon.
4. For an independent experiment start in an empty folder and withhold existing code until a prototype works. To modify these games use a copy of the selected src folder. Adapt the theme, language and constraints in the [brief](PROMPTS.en.md), then append the following.

~~~text
Start with a playable prototype. State the expected result and the test for it. First deliver one complete battle with movement, a live opponent, a hit, win and loss states and a restart. Demonstrate a playthrough. Save a working checkpoint before expanding. Only add mechanics you can test. Reserve the final part of the budget for testing a clean build. Record commands, dependencies, revisions after tests and remaining limitations. Deliver source, assets, instructions and one playable file. Exclude credentials, account settings, save data and logs.
~~~

## Iteration plan

- **10 minutes.** Begin with [one HTML page](10min/src/Browser/index.html). Separate simulation, rendering, hit detection and mission completion. Add two vehicles and four objectives. Test pointer lock, pause, restart and victory. The [Windows variant](10min/src/Windows/src/) embeds a separate enhanced page. Test changes in both.
- **1 hour.** Start at [battle.gd](1h/src/battle.gd). Separate [simulation](1h/src/sim/), [rendering](1h/src/view/) and [asset generation](1h/src/tools/). Drive each route both ways before adding enemies, crew, penetration and ally orders. Use the [tests](1h/src/tests/) for shots, mobility and repairs.
- **24 hours.** Start at [command.gd](24h/src/ThunderFord/command.gd). Agree on units, vehicle state and hit events. Separate work on valley, garage, forces, interface and audio. Have one integrator run complete missions. Compare camera stability on the same route. Check the actual gun axis against the aiming ring. Verify delayed distant fire and explosion tails at defeat.
- **Acceptance.** Play every mission with both tanks. Check aim, impact and actual module damage. Check restart, exit, relaunch and frame times. Test a clean extracted build offline outside the source directory. Record reproduction steps, fix and retest. Check both languages.

## Затраты по исходной оценке / Original estimates

| Игра / Game | Время работы / Work | Токены / Tokens | Оценка API / Estimated API |
| --- | --- | --- | --- |
| River Sprint | ~10 min | нет данных / unknown | нет данных / unknown |
| Iron Vale | ~1 h | ~20.6 M | ~$11 |
| Thunder Ford | 24 h 00 min 09 s | 237.9 M локально / local | ~$124 локально / local |

Для суточной игры сложено время координатора (10:31:56) и пяти параллельных исполнителей (13:28:13 суммарно). Счётчики удалённых исполнителей недоступны. Если принять тот же расход в час, что у координатора, на всех вместе получилось бы около $283, а на спринт около $2. Это не счёт за подписку. Картинки, сервер и обновления не учтены.

The day project sums coordinator time (10:31:56) and five remote workers (13:28:13 combined). Remote usage was unavailable. The extrapolations of ~$283 for the team and ~$2 for the sprint assume the same hourly usage as the coordinator. These estimates exclude images, servers and later updates. [Источник / Source](https://github.com/Arsdragon/tank-games/blob/54c23eaafa43272e983b3eaf887b09472ec1ca51/README.md).
