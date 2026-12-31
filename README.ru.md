# noctalia-mono-ascii

[![CI](https://github.com/MaximRock/noctalia-mono-ascii/actions/workflows/ci.yml/badge.svg)](https://github.com/MaximRock/noctalia-mono-ascii/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

**Mono-ascii** desktop-виджеты, полноэкранная заставка «ночное табло» и заставка «дождь из символов» для
оболочки [Noctalia](https://github.com/noctalia-dev/noctalia): системные метрики, активность GitHub,
часы-«линейка дня», анимированный декор, крупная карточка ночного табло и матричный дождь — по мотивам
[`zen-dix/mono-ascii`](https://github.com/zen-dix/mono-ascii).

> English version: [README.md](README.md).

Большинство плагинов — **desktop-виджеты** на декларативных `ui.*`-деревьях Noctalia; `saver` и `rain`
также несут полноэкранные слои по простою (`service` + `layer`) вместе со своими карточками. Каждый
плагин несёт `plugin.toml`, скрипты и `translations/{en,ru}.json`, поэтому подписи настроек и надписи
на экране следуют языку Noctalia.

## Плагины

| Плагин | Записи | Показывает | API | Семейство |
|---|---|---|---|---|
| [`cpu`](cpu/) | `usage` | загрузка CPU (бар), частота, температура, load average, спарклайн по ядрам | 22 | system |
| [`disk`](disk/) | `usage` | занято / свободно / всего на файловой системе, модель диска | 22 | system |
| [`ram`](ram/) | `usage` | RAM занято / свободно / всего, своп | 22 | system |
| [`gpu`](gpu/) | `usage` | загрузка GPU (бар), температура, VRAM, автоопределяемая модель GPU | 46 | system |
| [`system`](system/) | `usage` | сводка телеметрии: строки CPU / RAM / DSK / GPU / SWP + аптайм, load, сеть | 46 | system |
| [`nixos`](nixos/) | `usage` | поколение NixOS, размер `/nix/store`, дата последней сборки, замыкание, занятость `/nix`, перезагрузка | 24 | system |
| [`net`](net/) | `usage` | скорость скачивания / отдачи и накопленный трафик | 22 | system |
| [`github`](github/) | `activity` | тепловая карта вкладов GitHub, серии, публичные репозитории/подписчики и последние события | 24 | integration |
| [`clock`](clock/) | `time` | крупное время, анимированная линейка суток на 24 часа и линейка текущего часа, дата и остаток до полуночи | 22 | info |
| [`anim`](anim/) | `tree`, `snowman` | анимированная ёлка (мигающая звезда, игрушки, снег) и подмигивающий снеговик | 22 | anim |
| [`saver`](saver/) | `watch`, `board`, `card` | полноэкранное ночное табло по простою (блочные часы, анимированные линейки DAY/HOUR, системный футер) и крупная карточка на рабочий стол | 36 | anim |
| [`rain`](rain/) | `watch`, `screen`, `card` | полноэкранный классический матричный дождь по простою с крупными часами `HH:MM:SS` по центру из ячеек-символов, сквозь которые падают и в них остаются символы, и карточка дождя с алфавитами, фильтрами и цветами | 36 | anim |

Примечания:

- **`maximrock/net` — только desktop-виджет.** В верхнем баре остаётся встроенный `network`;
  этот плагин рисует mono-ascii-карточку трафика на рабочем столе.
- Клик по карточке переключает **обзор** ↔ **детальный вид**; клик по карточке `anim`
  меняет стиль. Карточки `clock` и `saver` информационные, клик ничего не делает.
- `gpu` и `system` требуют plugin API 46 (включают мониторинг GPU через
  `noctalia.setGpuMonitoring`); `saver` и `rain` требуют plugin API 36 (`[[layer]]` +
  `noctalia.idle.watch`); `nixos` и `github` требуют plugin API 24 для argv-вызовов
  `noctalia.runAsync`. Noctalia 5.6.0 поддерживает API до 56.
- **`maximrock/saver` — одновременно заставка и карточка.** При включении плагина запускается
  сервис `watch`: после `timeout_min` минут бездействия он показывает полноэкранный слой `board`
  на всех выходах, а движение указателя или нажатие клавиши скрывает его. Карточка на рабочий стол
  `card` (`maximrock/saver:card`) необязательна и по умолчанию имеет ширину **560 px** (420..2000) —
  больше остальных карточек. Слой лежит выше обычных окон, но ниже lockscreen; idle-инхибиторы
  (видео, caffeine) уважаются. Если заменяете собственную idle-заставку Noctalia (например,
  `matrix` с `foot -e neo` в `.dotfiles`), отключите её и поставьте `saver.timeout_min = 2`.
- **`maximrock/rain` — отдельный плагин классического матричного дождя.** Заставка сделана в
  стиле тонких матричных часов из цифрового дождя: мелкая плотная сетка потоков в духе `neo` с
  мелкими символами и часы `HH:MM:SS` по центру, форма цифр которых взята из обычного начертания
  (DejaVu Sans Regular) и заполнена обычными (не жирными) ячейками-символами матрицы. Полоса часов
  очищена от фонового дождя, чтобы тонкие цифры читались; падающие символы проходят сквозь часы,
  покачиваются, долетают и остаются в клетках их маски. Клетки глитчат и вспыхивают, убранные
  клетки вылетают и гаснут, двоеточие при мигании рассыпается и снова падает, а локализованная
  дата под часами декодируется из случайных символов. Секунды показываются, поэтому изменившиеся
  цифры пересобираются постоянно. На заставке палитра neo приглушена для контраста; карточка
  (`maximrock/rain:card`) не изменилась и сохраняет прежний яркий neo-стиль. `rain_alphabet`
  выбирает `classic`, `japanese`, `chinese`, `latin`, `russian`, `terminal` или `mixed`;
  `rain_glyphs` фильтрует `letters`, `symbols` или `all`; `rain_color` — классический зелёный Matrix
  (палитра neo) или акцент темы `accent`. `timeout_min = 0` оставляет только карточку без заставки;
  это работает и в `saver`, и в `rain`, чтобы две карточки могли жить вместе, а заставка была одна.
- **`maximrock/github` использует только публичные данные GitHub** (без токена и `gh`): календарь
  вкладов разбирается с публичной страницы contributions, профиль и события — из
  неаутентифицированного REST API; результаты кэшируются в `pluginDataDir()/github-cache.json`.

## Скриншоты

Все карточки показаны при ширине по умолчанию 260 px. Клик по карточке переключает
детальный вид (у `net` **обзор** ниже сменяется полосами скорости).

| [`cpu`](cpu/) | [`ram`](ram/) | [`disk`](disk/) |
|---|---|---|
| ![Карточка CPU](screenshots/cpu-overview.png) | ![Карточка RAM](screenshots/ram-overview.png) | ![Карточка диска](screenshots/disk-overview.png) |
| [`gpu`](gpu/) | [`system`](system/) | [`net`](net/) |
| ![Карточка GPU](screenshots/gpu-overview.png) | ![Карточка телеметрии](screenshots/system-overview.png) | ![Карточка сетевого трафика](screenshots/net-overview.png) |

**Интеграции** — [`github`](github/): публичная тепловая карта вкладов и недавняя активность:

| Обзор | Детальный вид |
|---|---|
| ![Обзор активности GitHub](screenshots/github-overview.png) | ![Детальный вид активности GitHub](screenshots/github-detail.png) |

**Информация** — [`clock`](clock/): часы-«линейка дня» с символьными линейками суток и текущего часа:

| Обзор |
|---|
| ![Карточка часов-линейки](screenshots/clock-overview.png) |

**Анимации** — [`anim`](anim/): ёлка с мигающей звездой и подмигивающий снеговик, у обоих идёт снег:

| Ёлка | Снеговик |
|---|---|
| ![Анимированная ёлка](screenshots/anim-tree.png) | ![Анимированный снеговик](screenshots/anim-snowman.png) |

**Ночное табло** — [`saver`](saver/): полноэкранная заставка по простою (превью 1280×720) и крупная
карточка на рабочий стол (560×464):

| Заставка | Карточка |
|---|---|
| ![Полноэкранная заставка «ночное табло»](screenshots/saver.png) | ![Карточка «ночное табло»](screenshots/saver-card.png) |

**Дождь из символов** — [`rain`](rain/): полноэкранная заставка с крупными часами `HH:MM:SS` из
символов матрицы, собираемыми падающими символами (превью 1280×720), и неизменная карточка дождя
(320×262):

| Заставка | Карточка |
|---|---|
| ![Заставка «дождь из символов»](screenshots/rain-screen.png) | ![Карточка «дождь из символов»](screenshots/rain-card.png) |

## Установка

### Git-источник (рекомендуется)

**GUI:** *Settings → Plugins → Add source* → тип **git**, location
`https://github.com/MaximRock/noctalia-mono-ascii` — затем включите нужные плагины.

**CLI:**

```sh
noctalia msg plugins source add mono-ascii git https://github.com/MaximRock/noctalia-mono-ascii
noctalia msg plugins enable maximrock/cpu
noctalia msg plugins enable maximrock/anim
noctalia msg plugins enable maximrock/saver
noctalia msg plugins enable maximrock/rain
```

В корне репозитория есть [`catalog.toml`](catalog.toml), поэтому источник виден и проверяется на
совместимость без полного клона. Включение плагина экспортирует из кэша источника только каталог
этого плагина. Для `saver` и `rain` достаточно включить плагин — заставка по простою заработает сама; карточки
`maximrock/saver:card` и `maximrock/rain:card` ставьте на рабочий стол отдельно, если они нужны.
Показать или скрыть заставку `rain` сразу, не дожидаясь простоя (работает и при `timeout_min = 0`). Показанная вручную заставка закрывается кликом в любом месте или началом ввода / Enter; `hide` закрывает её сразу:

```sh
noctalia msg plugin maximrock/rain:watch all show
noctalia msg plugin maximrock/rain:watch all hide
```

### Локальный path-источник (разработка)

```sh
noctalia msg plugins source add mono-ascii-dev path /path/to/noctalia-mono-ascii
```

Path-источник для Noctalia read-only; правки `.luau` подхватываются hot-reload. Идентификатор плагина
каноничен — побеждает копия с наибольшим приоритетом, поэтому dev-источник (или плагин, положенный в
`~/.local/share/noctalia/plugins/`) перекрывает тот же плагин из другого источника.

### Nix (Home Manager)

Флейк предоставляет Home Manager-модуль: репозиторий подключается как **path-источник** (пинится
вашим `flake.lock`), модуль пишет `plugins.enabled` и `plugin_settings`:

```nix
# flake.nix
{
  inputs = {
    noctalia.url = "github:noctalia-dev/noctalia";
    noctalia-mono-ascii.url = "github:MaximRock/noctalia-mono-ascii";
  };
}
```

```nix
# конфигурация home
{ inputs, ... }:
{
  imports = [
    inputs.noctalia.homeModules.default
    inputs.noctalia-mono-ascii.homeManagerModules.default
  ];

  noctalia-mono-ascii = {
    enable = true;
    # plugins = [ "cpu" "ram" "gpu" "system" "nixos" "net" "github" "clock" "disk" "anim" "saver" "rain" ];  # по умолчанию: все
    settings = {
      cpu.update_ms = 1000;
      anim.fps = 12;
      anim.tree_style = "cyber";
      saver.timeout_min = 0;
      rain.timeout_min = 2;
    };
  };
}
```

Опции модуля:

| Опция | Тип | По умолчанию | Описание |
|---|---|---|---|
| `enable` | bool | `false` | Включить модуль. |
| `plugins` | список enum | все | Короткие имена плагинов (`cpu`, `disk`, …); идентификаторы `maximrock/<name>`. |
| `settings` | attrs of attrs | `{}` | Настройки по плагинам, пишутся в `[plugin_settings."maximrock/<name>"]`; только для включённых. |
| `sourceName` | string | `"mono-ascii"` | Имя источника плагинов в Noctalia. |
| `addDefaultSources` | bool | `true` | Также объявить встроенные git-источники Noctalia `official` и `community`. Явный список `plugins.source` вытесняет встроенные дефолты, поэтому модуль их повторно объявляет; выключите, чтобы вести список источников полностью самостоятельно. |

Тот же модуль доступен и как `homeModules.{default,noctalia-mono-ascii}` (алиас под имя выхода
флейка самой Noctalia).

## Настройка

Настройки объявлены в `plugin.toml` каждого плагина блоками `[[setting]]` и читаются через
`noctalia.getConfig(key)`; рантайм проверяет типы и ограничивает числовые значения.

- **GUI:** *Settings → Plugins* — шестерёнка на строке плагина.
- **Декларативный конфиг:** `[plugin_settings."maximrock/<name>"]` в `~/.config/noctalia/*.toml`:

```toml
[plugin_settings."maximrock/cpu"]
update_ms = 1000
cores = "bars"

[plugin_settings."maximrock/anim"]
fps = 12
tree_style = "cyber"
snow = true

[plugin_settings."maximrock/saver"]
timeout_min = 0
width = 560
show_stats = true
animate = true

[plugin_settings."maximrock/rain"]
timeout_min = 2
rain_alphabet = "classic"
rain_glyphs = "all"
rain_color = "classic"
show_clock = true
```

Настройки `saver` и `rain` действуют и на заставку, и на карточку; `width` и `transparency` влияют
только на карточку (заставка всегда непрозрачная). Карточки необязательны и размещаются как обычные
desktop-виджеты (`type = "maximrock/saver:card"` / `"maximrock/rain:card"`). `timeout_min = 0` отключает
заставку плагина и оставляет только его карточку.

**Размещение** карточек (позиция, размер, поворот) управляется оболочкой: режим редактирования
desktop-виджетов или декларативно:

```toml
[desktop_widgets]
enabled = true

[desktop_widgets.widget.mono_cpu]
type = "maximrock/cpu:usage"
output = "DP-1"
cx = 300.0
cy = 300.0
```

### Общие настройки (все системные плагины)

| Ключ | Тип | По умолчанию | Описание |
|---|---|---|---|
| `font` | string | `FiraCode Nerd Font Mono` | Моноширинный шрифт карточки. |
| `accent` | string | `primary` | Акцентный цвет: `primary` (роль темы), `#rrggbb` или `#rrggbbaa`. |
| `transparency` | int 0..100 | `30` | Прозрачность фона (0 = сплошной чёрный). |
| `bar` | select | `segments` | Стиль бара: `segments` (блоки) или `ascii` (символьная строка). |
| `glyphs` | select | `blocks` | Банк глифов для ASCII-баров: `blocks`, `chars`, `dots`, `shade`. |
| `width` | int 120..2000 | `260` | Ширина карточки в px. |
| `radius` | int 0..128 | `16` | Радиус скругления углов. |
| `segments` | int 4..64 | `16` | Число сегментов при `bar = "segments"`. |
| `ascii_cells` | int 8..64 | `18` | Число ячеек при `bar = "ascii"`. |
| `min_height` | int 0..4000 | `0` | Минимальная высота карточки (0 = авто). |
| `justify` | string | `""` | Выравнивание содержимого: `start`, `center`, `end`, `space_between`, … |

Настройки конкретных плагинов (`update_ms`, `show_temp`, `cores`, `path`, `interface`, `rows`, …)
перечислены в README каждого плагина. У `anim`, `github`, `clock`, `saver` и `rain` общий набор меньше
(`font`, `accent`, `transparency`, `width`, `radius`, `min_height`, `justify`): `anim` добавляет `fps`,
`animate`, `snow`, `show_header`, `tree_style`, `snowman_style`; `github` — `username`, `update_ms`,
`graph_weeks`, `show_graph`, `show_events`, `show_profile`, `animate`, `fps`; `clock` — `show_date`,
`show_seconds`, `use_24h`, `animate`; `saver` — `timeout_min`, `show_stats`, `animate`, ширина карточки
`560` (`420..2000`); `rain` — `timeout_min`, `animate`, `fps`, `show_clock`, `show_header`,
`rain_alphabet`, `rain_glyphs`, `rain_color`, ширина карточки `320` (`160..2000`), шрифт по умолчанию
`Noto Sans Mono CJK JP` (ровные полуширинные/CJK клетки; для `russian`/`terminal` автоматически
берётся `FiraCode Nerd Font Mono`).

## Разработка

```sh
scripts/sync-shared.sh          # скопировать shared/*.luau во все <plugin>/lib/
scripts/sync-shared.sh --check  # режим CI: ошибка при расхождении
scripts/check-plugins.py        # манифесты, catalog.toml, общие ключи, переводы
scripts/check.sh                # всё перечисленное + noctalia plugins lint .
```

- `shared/` — единственный источник правды общих Luau-модулей (`mono_ascii.luau`, `config.luau`);
  `scripts/sync-shared.sh` копирует их в `lib/` каждого плагина, копии коммитятся, чтобы экспорт
  git-источника был самодостаточным.
- `scripts/check-plugins.py` сверяет `plugin.toml` с `catalog.toml`, с ключами, которые рантайм
  реально читает (секции `shared/config.luau` + appearance-ключи), и с
  `translations/{en,ru}.json` (одинаковые наборы ключей, каждый `label_key` / ключ `mono.tr()`
  существует, нет неиспользуемых ключей).
- CI выполняет те же проверки в Arch-контейнере плюс `nix flake check` — см.
  [.github/workflows/ci.yml](.github/workflows/ci.yml).

Чтобы добавить плагин: создайте `<name>/plugin.toml` (id `maximrock/<name>`, `plugin_api`), добавьте
секцию в `shared/config.luau`, объявьте `[[setting]]` только по существующим там ключам, добавьте
`translations/{en,ru}.json`, допишите `[[plugin]]` в `catalog.toml`, запустите `scripts/check.sh`.

## Благодарности

- **Вдохновение:** [`zen-dix/mono-ascii`](https://github.com/zen-dix/mono-ascii) (MIT) — идея
  моноширинных ASCII/TUI-виджетов и их визуальный язык. Код на Luau и ASCII-арт в этом репозитории —
  оригинальные работы для Noctalia; см. [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
- **Noctalia:** [noctalia-dev/noctalia](https://github.com/noctalia-dev/noctalia) и её платформа
  плагинов.

## Лицензия

[MIT](LICENSE) © MaximRock
