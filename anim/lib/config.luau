-- Единый источник правды настроек виджетов mono-ascii (disk/ram/cpu/gpu/system/net/nixos/github/clock).
-- Аналог общего `mono_ascii_prefs` в zen-dix/mono-ascii.
-- Правка этого файла перезагружает все загруженные виджеты (hot-reload модуля).
-- Все комментарии — на русском; подписи виджетов ( английский uppercase ) — как в mono-ascii.
return {
  appearance = {
    font = "FiraCode Nerd Font Mono",
    accent = "primary",        -- "primary" | "#rrggbb" | "#rrggbbaa"
    transparency = 30,         -- 0..100: 0 = сплошной чёрный, 100 = полностью прозрачный
    bar = "segments",          -- "segments" | "ascii"
    glyphs = "blocks",         -- имя банка из glyph_banks или { fill = "...", empty = "..." }
    width = 260,
    radius = 16,
    segments = 16,
    ascii_cells = 18,
    min_height = 0,            -- 0 = авто (высота под контент); >0 = минимум
  },

  -- Замена символов: банки можно менять или добавлять свои; виджет выбирает по имени.
  glyph_banks = {
    blocks = { fill = "█", empty = "░" },
    chars  = { fill = "#", empty = "·" },
    dots   = { fill = "●", empty = "·" },
    shade  = { fill = "▓", empty = "░" },
  },
  sparkline = { "▁", "▂", "▃", "▄", "▅", "▆", "▇", "█" },

  -- Любой ключ appearance можно переопределить в секции виджета;
  -- отсутствующий ключ в секции наследует значение из appearance.
  disk = {
    update_ms = 10000,
    path = "/",
    model = "",                -- "" = авто из sysfs
  },
  ram = {
    update_ms = 2000,
    show_swap = true,
    model = "",                -- "" = не показывать; можно указать модель вручную
  },
  cpu = {
    update_ms = 2000,
    show_temp = true,
    show_freq = true,
    show_load = true,
    cores = "sparkline",       -- "sparkline" | "bars" | "off"
    model = "",                -- "" = авто из /proc/cpuinfo
  },
  gpu = {
    update_ms = 5000,
    show_temp = true,
    show_vram = true,
    model = "",                -- "" = авто из sysfs/udev; можно указать модель вручную
  },
  system = {
    update_ms = 3000,
    disk_path = "/",
    rows = { "cpu", "ram", "disk", "gpu" }, -- порядок и состав строк (ещё: "swap")
    show_uptime = true,
    show_net = true,
    show_load = true,
    min_height = 0,            -- авто: карточка растёт под содержимое (выше остальных)
  },
  nixos = {
    update_ms = 30000,         -- readlink/stat метаданных генерации раз в 30 с
    store_refresh_ms = 300000, -- как часто пересчитывать du /nix/store (кэш между сканами)
    show_version = true,
    show_kernel = true,
    show_closure = true,
    show_fs = true,
  },
  github = {
    username = "",             -- GitHub-логин; пусто = git config --global github.user
    update_ms = 180000,        -- фоновое обновление раз в 3 мин (40 REST/ч из лимита 60 без токена)
    graph_weeks = 16,          -- недель в heatmap (8..26)
    show_graph = true,
    show_events = true,
    show_profile = true,
    animate = true,            -- пульс заголовка, волна heatmap, тикер событий
    fps = 4,                   -- частота кадров анимации (1..30)
  },
  net = {
    update_ms = 1000,          -- локальный расчёт по /proc/net/dev раз в секунду
    interface = "",            -- "" = авто: интерфейс с максимальным трафиком (без lo)
  },
  clock = {
    show_date = true,
    show_seconds = false,
    use_24h = true,
    animate = true,
  },
  saver = {
    width = 560,               -- ширина карточки (заставка игнорирует); больше остальных карточек
    timeout_min = 10,          -- простой в минутах до показа заставки (0 = только карточка, 1..240)
    show_stats = true,         -- системная строка в футере (заставка и карточка)
    animate = true,            -- волна DAY/HOUR, пульс маркера, двоеточие
  },
  rain = {
    font = "Noto Sans Mono CJK JP", -- половина/полная ширина и катаканы; FiraCode не имеет катакан
    width = 320,               -- ширина карточки дождя
    timeout_min = 10,          -- простой в минутах до заставки (0 = только карточка)
    animate = true,            -- анимация дождя и сборки часов
    fps = 6,                   -- кадров в секунду (1..30)
    show_clock = true,         -- часы из символов по центру заставки (сборка падающими клетками)
    show_header = true,        -- заголовок карточки
    rain_alphabet = "classic", -- classic | japanese | chinese | latin | russian | terminal | mixed
    rain_glyphs = "all",       -- letters | symbols | all
    rain_color = "classic",    -- classic | accent
  },
  anim = {
    fps = 4,                   -- 12 кадров при 4 fps = спокойный цикл 3 с
    animate = true,
    snow = true,
    show_header = true,
    tree_style = "classic",    -- "classic" | "cyber" | "blizzard"
    snowman_style = "chill",   -- "chill" | "waving" | "blizzard"
  },
}
