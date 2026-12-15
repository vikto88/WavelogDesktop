# Wavelog Desktop

Кроссплатформенный десктоп-клиент для журнала [Wavelog](https://www.wavelog.org/): Windows XP … Windows 11 и Linux, один и тот же интерфейс везде.

*Cross-platform desktop logging client for [Wavelog](https://www.wavelog.org/): Windows XP … 11 and Linux. Interface in Russian and English.*

![Wavelog Desktop: тёмная и светлая темы](docs/screenshot.png)

Free Pascal + Lazarus, интерфейс нарисован самой программой (`src/uControls.pas`), внешних пакетов нет.

## Скачать и установить

Готовые сборки — на странице [Releases](https://github.com/vikto88/WavelogDesktop/releases).

**Windows (XP … 11).** Два варианта:

- **Установщик** `WavelogDesktop_x.x.x_setup.exe` — ставит программу в Program Files, добавляет значки в меню «Пуск» (и, если хотите, на рабочий стол), удаляется через «Программы и компоненты». Новую версию ставьте прямо поверх старой. Настройки и журнал при обновлении и удалении программы остаются на месте.
- **Архив** `WavelogDesktop_x.x.x_win32.zip` — без установки: распакуйте в любую папку и запустите `WavelogDesktop.exe`.

Установщик и программа не подписаны цифровой подписью, поэтому Windows 10/11 может показать «Windows защитила ваш компьютер»: нажмите «Подробнее» → «Выполнить в любом случае».

Портативный режим (только архив): если положить рядом с exe пустой файл `settings.ini`, программа станет «портативной» и будет хранить настройки и данные в своей папке (удобно для флешки). Иначе настройки лежат в `%LOCALAPPDATA%\WavelogDesktop`.

На Windows XP нужен SP3. Всё нужное для XP (`sqlite3.dll`, OpenSSL) уже в установщике и в архиве.

**Linux (x86_64).** Скачайте `WavelogDesktop_x.x.x_linux-x86_64.tar.gz`, распакуйте и запустите `WavelogDesktop`. Чтобы программа появилась в меню приложений: `sh install-linux.sh` в распакованной папке. Нужны GTK2, SQLite и OpenSSL:

- Ubuntu, Mint, Debian: `sudo apt install libgtk2.0-0 libsqlite3-0 libssl-dev`
- Arch, Manjaro: `sudo pacman -S gtk2 sqlite openssl`

Сборка сделана на Ubuntu 22.04 и запускается на дистрибутивах того же возраста и новее. На более старых соберите программу сами.

Собрать из исходников: см. [BUILD.md](BUILD.md). Что нового в версиях: [CHANGELOG.md](CHANGELOG.md).

## Возможности (v0.9.0)

**Журнал и связь с Wavelog**
- Два режима: с сервером Wavelog (API v1 и v2, версия определяется по ключу: `wl2_…` — v2) или локальный журнал без сервера (SQLite, страна по позывному из файла Club Log)
- Связь не теряется: если Wavelog не отвечает, она ждёт в очереди (`outbox.adi`) и уходит сама, когда сервер снова на связи
- Локальный журнал отправляется в Wavelog одной кнопкой («Журнал → Отправить в Wavelog»), уже отправленные связи второй раз не уходят
- Журнал докачивает только новые связи; удалённые в Wavelog связи пропадают и из программы
- Вкладка «Журнал»: поиск, фильтры (диапазон, режим, период, без подтверждений), сортировка по любому столбцу, выделение нескольких связей (удалить, экспорт ADIF/CSV), столбец QSL (L — LoTW, E — eQSL, P — бумажная), правка и удаление (API v2 или локально), импорт ADIF
- Ежедневная копия локального журнала (10 последних), проверка часов ПК по серверу (важно для FT8)

**Ввод связи**
- Подсказки под формой: уже работали / дубль, новая страна, диапазон, локатор, подтверждено ли на этом диапазоне, азимут и расстояние, время и день/ночь у корреспондента
- Позывные из журнала по мере ввода (↓ — выбрать), история позывных (↑ / ↓)
- Свой список режимов (JS8, Q65, MSK144, SSTV, DMR, C4FM …) с RST по умолчанию; FT4, JS8, PSK31, DMR уходят в ADIF как подвиды (SUBMODE)
- Шаблоны на клавишах (по умолчанию Shift+F1…F8): RST и комментарий одним нажатием
- Диапазоны 160m … 23cm, 13cm и 3cm; спутники (PROP_MODE, SAT_NAME): для QO-100 программа сама записывает частоты приёма и передачи
- Режим контеста: порядковые номера и обмен (STX/SRX), повторы в контесте подсвечиваются

**Трансивер и цифровые режимы**
- CAT: hamlib rigctld (Windows и Linux), OmniRig (Windows) или CI-V напрямую через COM-порт (Icom IC-7300, IC-705, IC-706MkIIG …) — частота и режим берутся из трансивера, кнопки диапазонов и режимов перестраивают его; частота уходит и в Wavelog (`api/radio`)
- WSJT-X, JTDX, MSHV по UDP: позывной корреспондента — в форму, записанная там связь сразу записывается и здесь

**DX-кластер, дипломы, карта**
- DX-кластер (telnet: DXSpider, CC Cluster, Reverse Beacon Network): новая страна — красным, новый диапазон — оранжевым, уже работали — серым; двойной щелчок — в форму и на трансивер; свежие споты — точками на карте серой линии
- Статистика, таблицы дипломов по диапазонам: DXCC, зоны CQ и ITU, префиксы WPX, квадраты VUCC (W — работали, C — подтверждено)
- Карта серой линии рядом с формой (день, сумерки, ночь, солнце, корреспондент, короткий путь) и прохождение по диапазонам (hamqsl.com); вкладка «Карта»: страны, локаторы, города

**Интерфейс**
- Тёмная и светлая темы, русский и английский языки (перевод — в `lang/*.txt`), масштаб 100–150 %
- Компактный режим поверх всех окон с прозрачностью, запоминание окна, автозапуск, одна копия программы
- Горячие клавиши настраиваются (F1 — список), звуки при новой стране и дубле, проверка обновлений
- Ключ API не хранится открытым текстом: в установленной программе на Windows он зашифрован средствами Windows (DPAPI); в портативной копии (флешка) и на Linux скрыт так, чтобы работать на любом ПК (на Linux `settings.ini` к тому же доступен только владельцу)

Автор: Виктор, [UK8APK](https://www.qrz.ru/db/UK8APK). Лицензия — [MIT](LICENSE).

Иконка — логотип проекта [Wavelog](https://github.com/wavelog/wavelog) (лицензия MIT, текст в `icons/LICENSE-Wavelog.txt`).
Данные карты программа скачивает сама при первом запуске и хранит рядом с настройками (папка `mapdata`): границы стран — [Natural Earth](https://www.naturalearthdata.com) (общественное достояние), города — [GeoNames](https://www.geonames.org) (CC BY 4.0), спутниковый слой с рельефом — NASA Blue Marble: Next Generation (NASA Earth Observatory).

Значки QRZ.com, HamQTH, eQSL и Club Log на кнопках профилей — значки этих сайтов (`icons/services`), принадлежат их владельцам и служат только ссылками на их страницы.
Прохождение по диапазонам и солнечные индексы — [hamqsl.com](https://www.hamqsl.com/solar.html), Paul Herrman, N0NBH.
Страна по позывному в локальном режиме и в DX-кластере — файл Club Log cty.xml из [wavelog/dxcc_data](https://github.com/wavelog/dxcc_data).
Споты скиммеров — [Reverse Beacon Network](https://www.reversebeacon.net).
`sqlite3.dll` — [SQLite](https://www.sqlite.org) (общественное достояние), собрана для работы на Windows XP, см. `sqlite-xp/README.md`.
OpenSSL в сборке для Windows — [OpenSSL 1.0.2u](https://www.openssl.org), лицензия OpenSSL (текст в `OpenSSL-LICENSE.txt` в архиве).

## English

Wavelog Desktop is a desktop logging client for [Wavelog](https://www.wavelog.org/). One program and one interface for Windows XP … 11 (32-bit build) and Linux. Written in Free Pascal / Lazarus; no external packages.

**Install.** Download a build from [Releases](https://github.com/vikto88/WavelogDesktop/releases):
- Windows: the installer `WavelogDesktop_x.x.x_setup.exe` (Program Files, Start menu; install a new version over the old one, settings and the logbook stay), or `WavelogDesktop_x.x.x_win32.zip` — unzip anywhere and run `WavelogDesktop.exe`; an empty `settings.ini` next to the exe makes it portable. XP needs SP3; `sqlite3.dll` and OpenSSL are included. The files are not code-signed, so Windows 10/11 may show "Windows protected your PC": More info → Run anyway.
- Linux (x86_64): `WavelogDesktop_x.x.x_linux-x86_64.tar.gz` — unpack and run `WavelogDesktop`; `sh install-linux.sh` adds it to the menu. Needs GTK2, SQLite and OpenSSL (`sudo apt install libgtk2.0-0 libsqlite3-0 libssl-dev`, or `sudo pacman -S gtk2 sqlite openssl`).

The interface language is chosen in Settings → Interface (English and Russian; more languages are text files in `lang/`).

**Features (0.9.0)**
- Wavelog API v1 and v2 (detected from the key), or a local SQLite logbook without a server; the local logbook can be uploaded to Wavelog later
- QSOs are never lost: when Wavelog does not answer they wait in a queue and are sent automatically
- Incremental log download, deletions in Wavelog are noticed
- Log tab: search, filters, sorting, multi-select, QSL column (LoTW / eQSL / paper), edit / delete, ADIF and CSV export, ADIF import
- Entry form hints: worked before / dupe, new DXCC / band / grid, confirmed on this band, bearing and distance, his local time
- Callsign suggestions from the log and callsign history, custom mode list with default RST, key templates (RST + comment)
- 160m … 3cm, satellites (QO-100 uplink / downlink filled in automatically), contest mode (serial numbers, exchange, contest dupes)
- CAT: hamlib rigctld, OmniRig (Windows) or direct Icom CI-V over a COM port; the rig frequency is also sent to Wavelog (`api/radio`)
- WSJT-X / JTDX / MSHV over UDP: the DX call goes to the form, logged QSOs are logged here too
- DX cluster (DXSpider, CC Cluster, Reverse Beacon Network) with new-country / new-band colours; double click fills the form and tunes the rig
- Award tables per band: DXCC, CQ and ITU zones, WPX, VUCC; statistics; world map; grey line map with band conditions
- Dark and light themes, scaling 100–150 %, compact always-on-top window, configurable hot keys
- The API key is never stored as plain text: Windows DPAPI for the installed program; hidden (works on any PC) in a portable copy and on Linux, where `settings.ini` is also readable by its owner only

Building from source: [BUILD.md](BUILD.md) (in Russian; in short: Lazarus 2.2.6 32-bit + `build.bat`, or `sudo apt install lazarus && sh build.sh`). Changes: [CHANGELOG.md](CHANGELOG.md).

Author: Victor, [UK8APK](https://www.qrz.com/db/UK8APK). License: [MIT](LICENSE).
