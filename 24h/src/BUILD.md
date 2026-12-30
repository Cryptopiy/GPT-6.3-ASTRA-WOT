# Гром за рекой · исходники

Откройте `ThunderFord/project.godot` в Godot 4.7.2 Standard. Игра использует GDScript и рендерер GL Compatibility. Все необходимые игровые данные уже лежат в проекте. Сеть, компилятор C++ и повторная генерация моделей или звука для запуска не нужны.

В редакторе нажмите F5. Для первого знакомства выберите полигон клавишей 4 и нажмите Enter. В гараже Tab меняет машину. Условия задач и остальные клавиши перечислены в `ThunderFord/README.txt`.

## Быстрая проверка исходников

Архив содержит проект, проверочную программу `verify.py` и эту инструкцию. Для обычной игры достаточно распаковать архив Windows и открыть `ThunderFord.exe`. Запускать проверку для игры не требуется.

Для проверки установите Python 3.9 или новее и откройте PowerShell в каталоге рядом с `verify.py`. В первой строке укажите свой путь к консольной версии Godot. Дополнительных пакетов Python для этой программы не нужно.

```powershell
$godot = (Get-Command godot).Source
python verify.py $godot
```

Проверка импортирует проект и запускает стенды без окна и звука. Она использует временную папку профиля и сохраняет журналы в отдельном подкаталоге `checks`. Ненулевой код возврата, сообщение об ошибке движка или отсутствие итоговой строки теста означают сбой. Не запускайте одновременно с импортом этого же проекта в редакторе.

Ключ `--full` добавляет проверку журнала попаданий, карт, состояния машин, эффектов, звука и профиля. Ключ `--drive` дополнительно разыгрывает бои на всех трёх уровнях сложности и сравнивает варианты управления. Полный прогон может занять несколько десятков минут.

```powershell
python verify.py $godot --full --drive
```

С ключом `--drive` выполняется 79 боёв в симуляции без отрисовки. Вначале один тестовый водитель проходит 18 сочетаний задачи, машины и уровня сложности. Ещё пять боёв используют другие способы управления. В конце запускаются 56 вариантов с разным временем старта и разными приказами ведомому. Все бои должны закончиться, и в каждом из 18 сочетаний нужна хотя бы одна победа за всю серию. В журнале `result=1` означает победу, `result=2` означает поражение. Результаты влияют только на проверку.

Для проверки звука используется игровой банк `audio/field.bin` и виртуальный аудиодрайвер Dummy. Стенд `release.gd` проверяет переходы микшера. В `esc_input.gd` те же измерения выполняются через игровой обработчик клавиатуры. Стенд передаёт нажатие, автоповтор и отпускание Esc внутри игры. Другим приложениям он клавиши не отправляет. В журналах обоих тестов должны быть 20 пар сравнений, 26 дополнительных сценариев, 698 границ команд и ноль потерянных кадров. Проверка не оценивает задержку физической звуковой карты.

## Отдельные проверки

В командах ниже `godot` обозначает исполняемый файл Godot 4.7.2. В Windows для вывода результатов удобна консольная версия движка. Рабочий каталог для команд — папка `ThunderFord`, рядом с `project.godot`.

```text
godot --headless --path . --import
godot --headless --audio-driver Dummy --path . -s res://lab/flow.gd -- --qa
godot --headless --audio-driver Dummy --path . -s res://lab/input_test.gd -- --qa --test-logic
godot --headless --audio-driver Dummy --path . -s res://lab/observer_test.gd -- --qa --test-logic --survey
godot --headless --audio-driver Dummy --path . -s res://lab/career.gd -- --qa
godot --headless --audio-driver Dummy --path . -s res://lab/first_run.gd -- --qa
godot --headless --audio-driver Dummy --path . -s res://lab/engage.gd -- --qa
godot --headless --audio-driver Dummy --path . -s res://lab/timing.gd -- --qa
godot --headless --audio-driver Dummy --path . -s res://lab/map_test.gd -- --qa
godot --headless --audio-driver Dummy --path . -s res://lab/map_labels.gd -- --qa
godot --headless --audio-driver Dummy --path . -s res://lab/routes.gd -- --qa --test-logic --survey
godot --headless --audio-driver Dummy --path . -s res://lab/markers.gd -- --qa
godot --headless --audio-driver Dummy --path . -s res://lab/zone_clip.gd -- --qa --stress
godot --headless --audio-driver Dummy --path . -s res://lab/event_record.gd -- --qa
godot --headless --audio-driver Dummy --path . -s res://lab/particles.gd -- --qa
godot --headless --audio-driver Dummy --path . -s res://lab/projections.gd -- --qa
godot --headless --audio-driver Dummy --path . -s res://forces/lab/escort.gd -- --qa all
godot --headless --audio-driver Dummy --path . -s res://forces/lab/escort.gd -- --qa synthetic all
godot --headless --audio-driver Dummy --path . -s res://forces/lab/formation.gd -- --qa valley
godot --headless --audio-driver Dummy --path . -s res://forces/lab/crossings.gd -- --qa valley checks
godot --headless --audio-driver Dummy --path . -s res://forces/lab/crossings.gd -- --qa valley assault
godot --headless --audio-driver Dummy --path . -s res://garage/lab/finish.gd -- --qa
godot --headless --audio-driver Dummy --path . -s res://valley/lab/tracks.gd -- --qa
godot --headless --audio-driver Dummy --path . -s res://valley/lab/depth.gd -- --qa --full
godot --headless --audio-driver Dummy --path . -s res://audio/lab/lifecycle.gd -- --qa --test-logic --require-bank
godot --headless --audio-driver Dummy --path . -s res://audio/lab/transitions.gd -- --require-bank
godot --headless --audio-driver Dummy --path . -s res://audio/lab/release.gd -- --require-bank
godot --headless --audio-driver Dummy --path . -s res://audio/lab/esc_input.gd -- --require-bank
godot --headless --audio-driver Dummy --path . -s res://lab/emblem.gd -- --check
```

Повторяемая проверка трёх задач задействует обе машины. Параметр `metrics` выводит длительность, выстрелы и попадания, пройденный путь и события урона своим. Строка `FRIEND 0→1` с отметкой времени означает, что игрок задел ведомого. Счётчик `friendly` включает также другие случаи, в том числе попадания противников по своим. Победа и поражение обозначены как `result=1` и `result=2`. Значение `result=0` означает, что к концу отведённой симуляции бой ещё продолжался.

```text
godot --headless --audio-driver Dummy --path . -s res://forces/lab/exercise.gd -- --qa mode=0,1,2 model=0,1 level=0,1,2 driver=tactical seed=172 adapt metrics
```

При запуске через `verify.py --drive` основной тестовый водитель использует параметр `adapt`. После двух одинаковых отметок об ударе по одной цели он меняет точку наведения. Если на рубеже рейда остаётся противник, но из-за препятствия его долго не видно, водитель ищет другую позицию в круге. Он пользуется штатным управлением. Без `adapt` сохраняется первоначальный способ вождения для сопоставления записей. Этот тестовый код не входит в исполняемую игру.

Сложные для тестового водителя случаи отдельно проверяются в `forces/lab/alternatives.gd`. Стенд запускает восемь стартов Т-52 на переправе и 24 варианта обороны на М-36 при высокой сложности. Параметр `both` добавляет те же 24 варианта на Т-52. Параметр `required` требует хотя бы одной победы в каждом сценарии.

```text
godot --headless --audio-driver Dummy --path . -s res://forces/lab/alternatives.gd -- --qa seed=172 both required
```

## Проверка изображения

Первый графический стенд сохраняет снимки обеих машин на грунте и у воды и выводит путь в журнал. Второй показывает работу эффектов на упрощённой площадке. Третий проверяет гусеницы, окраску и тени обеих машин в 44 ракурсах на полной карте. Его кадры сохраняются в `user://tf4c/after`. Ключ `--valley` можно убрать для проверки на нейтральном фоне. В этих показах отключён звук.

```text
godot --path . --audio-driver Dummy --rendering-method gl_compatibility --rendering-driver opengl3 --resolution 1440x810 --fixed-fps 30 --script res://valley/lab/tracks.gd -- --shots --full
godot --path . --audio-driver Dummy --rendering-method gl_compatibility --rendering-driver opengl3 --resolution 1280x720 --script res://lab/particles.gd -- --view
godot --path . --audio-driver Dummy --rendering-method gl_compatibility --rendering-driver opengl3 --resolution 1440x810 --fixed-fps 30 --script res://garage/lab/finish.gd -- --shots --valley
```

## Сборка Windows x64

Установите шаблоны экспорта Godot 4.7.2 Stable. Рядом с папкой `ThunderFord` создайте папку `build`. Из `ThunderFord` выполните команду

```text
godot --headless --path . --export-release "Windows Desktop" ../build/ThunderFord.exe
```

Скопируйте `README.txt` и `THIRD-PARTY.txt` из проекта в `build`. Храните `ThunderFord.exe` и `ThunderFord.pck` вместе. Папки `lab` содержат стенды проверки и средства подготовки ресурсов. В игровом пакете их нет. Версия настроек и статистики хранится отдельно от установки игры в `%APPDATA%\ThunderFord\crossing.ini`.

## Окно запуска для Windows

Исходник отдельного окна находится в `Launcher/Launcher.cs`. Для сборки нужен компилятор C# из .NET Framework 4.8. Откройте PowerShell в папке с этим документом.

```powershell
$csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
& $csc /nologo /target:winexe /platform:anycpu /langversion:5 /optimize+ /codepage:65001 /reference:System.dll /reference:System.Drawing.dll /reference:System.Windows.Forms.dll /win32icon:ThunderFord\interface\start\emblem.ico '/out:Гром за рекой.exe' Launcher\Launcher.cs
```

Поместите программу рядом с папкой `ThunderFord-0.3.0` на локальном диске. Внутри папки версии должна лежать подпапка `ThunderFord` с файлами EXE и PCK. После проверки сборки последним создайте файл `READY.txt` в корне папки версии. Перед обновлением или заменой файлов уберите отметку готовности. Используйте каталог, доступный для записи только доверенным пользователям.

Окно выбирает старшую готовую версию по трём числам. Примером служит порядок от 0.2.9 к 0.2.10. Клавиша F5 обновляет список. Игра запускается кнопкой «Запуск». Программе не нужен сетевой доступ. Сама игра может запускаться отдельно через `ThunderFord.exe`.
