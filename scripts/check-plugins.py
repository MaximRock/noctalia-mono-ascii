#!/usr/bin/env python3
"""Validate plugin manifests, catalog.toml, shared config keys and translations.

Checks performed:
  * catalog.toml exists, lists every plugin directory and matches each plugin.toml;
  * every plugin.toml has valid top-level fields and a valid [[setting]] schema
    (key/label_key/description_key, no literal label/description, typed defaults,
    select options, int/double bounds);
  * every declared entry script exists;
  * shared/config.luau section keys + shared appearance keys cover exactly the
    keys declared in each plugin.toml (the runtime reads only declared keys);
  * translations/en.json and translations/ru.json are valid JSON objects with
    identical, non-empty key sets;
  * every label_key/description_key/option label_key and every static
    mono.tr("...") / noctalia.tr("...") call resolves in both languages;
  * no translation key is left unused.
"""

from __future__ import annotations

import json
import re
import sys
from pathlib import Path

try:
    import tomllib
except ModuleNotFoundError:  # Python < 3.11
    import tomli as tomllib  # type: ignore[no-redef]

ROOT = Path(__file__).resolve().parent.parent

SETTING_TYPES = {
    "string",
    "string_list",
    "string_map",
    "bool",
    "int",
    "double",
    "select",
    "file",
    "folder",
    "glyph",
    "color",
}
SETTING_FIELDS = {
    "key",
    "type",
    "label_key",
    "description_key",
    "default",
    "min",
    "max",
    "step",
    "options",
    "advanced",
    "secret",
    "extensions",
    "visible_when",
}

# Appearance keys declared by non-anim plugins and by anim (subset).
PLUGIN_APPEARANCE_KEYS = [
    "font",
    "accent",
    "transparency",
    "bar",
    "glyphs",
    "width",
    "radius",
    "segments",
    "ascii_cells",
    "min_height",
    "justify",
]
ANIM_APPEARANCE_KEYS = [
    "font",
    "accent",
    "transparency",
    "width",
    "radius",
    "min_height",
    "justify",
]

errors: list[str] = []
warnings: list[str] = []


def error(where: str, message: str) -> None:
    errors.append(f"{where}: {message}")


def load_toml(path: Path, where: str) -> dict | None:
    try:
        with path.open("rb") as fh:
            return tomllib.load(fh)
    except Exception as exc:  # noqa: BLE001
        error(where, f"failed to parse TOML: {exc}")
        return None


def is_int(value: object) -> bool:
    return isinstance(value, int) and not isinstance(value, bool)


def is_number(value: object) -> bool:
    return isinstance(value, (int, float)) and not isinstance(value, bool)


def validate_setting(where: str, setting: object, seen: set[str]) -> list[str]:
    """Validate one [[setting]] block; return referenced translation keys."""
    refs: list[str] = []
    if not isinstance(setting, dict):
        error(where, "setting must be a table")
        return refs

    for field in ("label", "description", "id"):
        if field in setting:
            error(where, f"forbidden field '{field}' (use key/label_key/description_key)")

    unknown = sorted(set(setting) - SETTING_FIELDS)
    if unknown:
        error(where, f"unknown setting field(s): {', '.join(unknown)}")

    key = setting.get("key")
    if not isinstance(key, str) or not key:
        error(where, "missing non-empty string 'key'")
        key = "<missing>"
    elif key in seen:
        error(where, f"duplicate setting key '{key}'")
    else:
        seen.add(key)
    where = f"{where} (key={key})"

    stype = setting.get("type")
    if stype not in SETTING_TYPES:
        error(where, f"invalid type {stype!r}; expected one of {sorted(SETTING_TYPES)}")

    label_key = setting.get("label_key")
    if not isinstance(label_key, str) or not label_key:
        error(where, "missing non-empty string 'label_key'")
    else:
        refs.append(label_key)

    if "description_key" in setting:
        desc_key = setting["description_key"]
        if not isinstance(desc_key, str) or not desc_key:
            error(where, "description_key must be a non-empty string")
        else:
            refs.append(desc_key)

    if "default" not in setting:
        error(where, "missing 'default'")
        default = None
    else:
        default = setting["default"]

    if "advanced" in setting and not isinstance(setting["advanced"], bool):
        error(where, "advanced must be a bool")
    if "secret" in setting and not isinstance(setting["secret"], bool):
        error(where, "secret must be a bool")

    options = setting.get("options")
    option_values: list[str] = []
    if options is not None:
        if not isinstance(options, list) or not options:
            error(where, "options must be a non-empty array")
        else:
            for index, option in enumerate(options):
                owhere = f"{where} option[{index}]"
                if not isinstance(option, dict):
                    error(owhere, "option must be a table with value and label_key")
                    continue
                if "label" in option:
                    error(owhere, "option uses 'label'; use 'label_key'")
                value = option.get("value")
                if not isinstance(value, str) or not value:
                    error(owhere, "option is missing non-empty 'value'")
                elif value in option_values:
                    error(owhere, f"duplicate option value '{value}'")
                else:
                    option_values.append(value)
                olabel = option.get("label_key")
                if not isinstance(olabel, str) or not olabel:
                    error(owhere, "option is missing non-empty 'label_key'")
                else:
                    refs.append(olabel)
                extra = sorted(set(option) - {"value", "label_key", "label"})
                if extra:
                    error(owhere, f"unknown option field(s): {', '.join(extra)}")

    if stype == "select":
        if options is None:
            error(where, "select setting requires 'options'")
        elif isinstance(default, str) and option_values and default not in option_values:
            error(where, f"default {default!r} is not one of the option values")

    if "min" in setting or "max" in setting or "step" in setting:
        if stype not in ("int", "double"):
            error(where, "min/max/step are only valid for int or double settings")
        for bound in ("min", "max", "step"):
            if bound not in setting:
                continue
            value = setting[bound]
            if stype == "int" and not is_int(value):
                error(where, f"{bound} must be an integer")
            elif stype == "double" and not is_number(value):
                error(where, f"{bound} must be a number")
        if "min" in setting and "max" in setting:
            if is_number(setting["min"]) and is_number(setting["max"]) and setting["min"] > setting["max"]:
                error(where, "min must be less than or equal to max")
        if "step" in setting and is_number(setting["step"]) and setting["step"] <= 0:
            error(where, "step must be greater than zero")

    if stype == "bool":
        if not isinstance(default, bool):
            error(where, "bool default must be a boolean")
    elif stype == "int":
        if not is_int(default):
            error(where, "int default must be an integer")
        elif is_int(setting.get("min")) and default < setting["min"]:
            error(where, "default is less than min")
        elif is_int(setting.get("max")) and default > setting["max"]:
            error(where, "default is greater than max")
    elif stype == "double":
        if not is_number(default):
            error(where, "double default must be a number")
        elif is_number(setting.get("min")) and default < setting["min"]:
            error(where, "default is less than min")
        elif is_number(setting.get("max")) and default > setting["max"]:
            error(where, "default is greater than max")
    elif stype == "string_list":
        if not isinstance(default, list) or not all(isinstance(v, str) for v in default):
            error(where, "string_list default must be an array of strings")
    elif stype == "string_map":
        if not isinstance(default, dict) or not all(
            isinstance(k, str) and isinstance(v, str) for k, v in default.items()
        ):
            error(where, "string_map default must be a table of strings")
    elif isinstance(stype, str):
        if not isinstance(default, str):
            error(where, f"{stype} default must be a string")

    return refs


def parse_config_sections(text: str) -> dict[str, list[str]]:
    """Extract top-level keys of each `  name = {` block in shared/config.luau."""
    sections: dict[str, list[str]] = {}
    current: str | None = None
    for line in text.splitlines():
        start = re.match(r"^  ([A-Za-z_][A-Za-z0-9_]*) = \{\s*$", line)
        if start:
            current = start.group(1)
            sections[current] = []
            continue
        if current is not None:
            if re.match(r"^  \},?\s*$", line):
                current = None
                continue
            key = re.match(r"^    ([a-z_][a-z0-9_]*) = ", line)
            if key:
                sections[current].append(key.group(1))
    return sections


def scan_tr_keys(plugin_dir: Path) -> list[tuple[str, str]]:
    """Return (key, file) for static mono.tr("key") / noctalia.tr("key") calls."""
    found: list[tuple[str, str]] = []
    pattern = re.compile(r"(?:mono|noctalia)\.tr\(\s*[\"']([^\"']+)[\"']")
    for path in sorted(plugin_dir.rglob("*.luau")):
        text = path.read_text(encoding="utf-8")
        for match in pattern.finditer(text):
            found.append((match.group(1), str(path.relative_to(ROOT))))
    return found


def main() -> int:
    if sys.version_info < (3, 11):
        # tomllib fallback handles older versions if tomli is installed.
        pass

    plugin_dirs = sorted(p.parent for p in ROOT.glob("*/plugin.toml"))
    if not plugin_dirs:
        error(".", "no plugin directories found")
        return 1

    # --- catalog.toml -----------------------------------------------------
    catalog_path = ROOT / "catalog.toml"
    catalog_entries: dict[str, dict] = {}
    catalog = load_toml(catalog_path, "catalog.toml") if catalog_path.exists() else None
    if catalog is None:
        if not catalog_path.exists():
            error("catalog.toml", "file is missing (required for Noctalia git sources)")
    else:
        plugins = catalog.get("plugin")
        if not isinstance(plugins, list) or not plugins:
            error("catalog.toml", "missing [[plugin]] rows")
        else:
            for index, row in enumerate(plugins):
                where = f"catalog.toml plugin[{index}]"
                if not isinstance(row, dict):
                    error(where, "row must be a table")
                    continue
                pid = row.get("id")
                if not isinstance(pid, str) or not pid:
                    error(where, "missing 'id'")
                    continue
                if pid in catalog_entries:
                    error(where, f"duplicate id '{pid}'")
                else:
                    catalog_entries[pid] = row

    # --- shared/config.luau sections --------------------------------------
    config_path = ROOT / "shared" / "config.luau"
    config_sections: dict[str, list[str]] = {}
    if not config_path.exists():
        error("shared/config.luau", "file is missing")
    else:
        config_sections = parse_config_sections(config_path.read_text(encoding="utf-8"))

    # --- per-plugin checks ------------------------------------------------
    seen_ids: set[str] = set()
    for plugin_dir in plugin_dirs:
        name = plugin_dir.name
        toml_rel = str((plugin_dir / "plugin.toml").relative_to(ROOT))
        manifest = load_toml(plugin_dir / "plugin.toml", toml_rel)
        if manifest is None:
            continue

        for field in ("id", "name", "version", "author", "license", "icon", "description"):
            if not isinstance(manifest.get(field), str) or not manifest.get(field):
                error(toml_rel, f"missing non-empty top-level '{field}'")
        plugin_api = manifest.get("plugin_api")
        if not is_int(plugin_api) or plugin_api <= 0:
            error(toml_rel, "plugin_api must be a positive integer")
        tags = manifest.get("tags")
        if not isinstance(tags, list) or not all(isinstance(t, str) and t for t in tags):
            error(toml_rel, "tags must be an array of strings")
        deps = manifest.get("dependencies", [])
        if not isinstance(deps, list) or not all(isinstance(d, str) for d in deps):
            error(toml_rel, "dependencies must be an array of strings")

        pid = manifest.get("id", "")
        if isinstance(pid, str):
            if not re.fullmatch(r"[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+", pid):
                error(toml_rel, f"invalid id '{pid}'; expected author/plugin")
            elif pid.split("/", 1)[1] != name:
                error(toml_rel, f"id '{pid}' must end with '/{name}' to match directory name")
            if pid in seen_ids:
                error(toml_rel, f"duplicate plugin id '{pid}'")
            seen_ids.add(pid)

        version = manifest.get("version")
        if isinstance(version, str) and not re.fullmatch(r"\d+\.\d+\.\d+", version):
            error(toml_rel, f"invalid version '{version}'; expected MAJOR.MINOR.PATCH")

        # catalog consistency
        if isinstance(pid, str):
            row = catalog_entries.get(pid)
            if row is None:
                error("catalog.toml", f"missing row for '{pid}' ({toml_rel})")
            else:
                for field in (
                    "name",
                    "version",
                    "author",
                    "license",
                    "icon",
                    "description",
                    "plugin_api",
                    "tags",
                    "dependencies",
                ):
                    expected = manifest.get(field, [] if field == "dependencies" else None)
                    if row.get(field, [] if field == "dependencies" else None) != expected:
                        error(
                            f"catalog.toml ({pid})",
                            f"'{field}' differs from {toml_rel}: "
                            f"{row.get(field)!r} != {expected!r}",
                        )

        # entries
        entry_files: list[tuple[str, str]] = []
        for kind in ("desktop_widget", "widget", "panel", "shortcut", "launcher_provider", "service", "layer"):
            entries = manifest.get(kind)
            if entries is None:
                continue
            if not isinstance(entries, list):
                error(toml_rel, f"{kind} must be an array of tables")
                continue
            entry_ids: set[str] = set()
            for index, entry in enumerate(entries):
                where = f"{toml_rel} {kind}[{index}]"
                if not isinstance(entry, dict):
                    error(where, "entry must be a table")
                    continue
                eid = entry.get("id")
                efile = entry.get("entry")
                if not isinstance(eid, str) or not eid:
                    error(where, "missing 'id'")
                elif eid in entry_ids:
                    error(where, f"duplicate entry id '{eid}'")
                else:
                    entry_ids.add(eid)
                if not isinstance(efile, str) or not efile:
                    error(where, "missing 'entry'")
                else:
                    entry_files.append((eid if isinstance(eid, str) else "?", efile))
                    if not (plugin_dir / efile).is_file():
                        error(where, f"entry file '{efile}' does not exist")
        if not entry_files:
            error(toml_rel, "no entries declared (expected [[desktop_widget]] etc.)")

        # settings
        settings = manifest.get("setting", [])
        if not isinstance(settings, list):
            error(toml_rel, "setting must be an array of tables")
            settings = []
        refs: list[str] = []
        seen_keys: set[str] = set()
        keys: list[str] = []
        for index, setting in enumerate(settings):
            where = f"{toml_rel} setting[{index}]"
            refs.extend(validate_setting(where, setting, seen_keys))
            if isinstance(setting, dict) and isinstance(setting.get("key"), str):
                keys.append(setting["key"])

        # runtime reads: appearance keys + section keys from shared/config.luau
        app_keys = (
            ANIM_APPEARANCE_KEYS
            if name in ("anim", "github", "clock", "saver", "rain")
            else PLUGIN_APPEARANCE_KEYS
        )
        section_keys = config_sections.get(name, [])
        runtime_keys = list(dict.fromkeys(app_keys + section_keys))
        missing_runtime = sorted(set(keys) - set(runtime_keys))
        extra_runtime = sorted(set(runtime_keys) - set(keys))
        if missing_runtime:
            error(
                toml_rel,
                "setting key(s) not read at runtime (add to shared/config.luau section "
                f"and/or appearance list): {', '.join(missing_runtime)}",
            )
        if extra_runtime:
            error(
                f"shared/config.luau ({name})",
                "runtime key(s) not declared in plugin.toml (getConfig would warn): "
                f"{', '.join(extra_runtime)}",
            )

        # translations
        en_path = plugin_dir / "translations" / "en.json"
        ru_path = plugin_dir / "translations" / "ru.json"
        translations: dict[str, dict[str, str]] = {}
        for lang, path in (("en", en_path), ("ru", ru_path)):
            rel = str(path.relative_to(ROOT))
            if not path.is_file():
                error(rel, "file is missing")
                continue
            try:
                data = json.loads(path.read_text(encoding="utf-8"))
            except json.JSONDecodeError as exc:
                error(rel, f"invalid JSON: {exc}")
                continue
            if not isinstance(data, dict):
                error(rel, "translations must be a JSON object")
                continue
            bad = [
                k
                for k, v in data.items()
                if not isinstance(k, str) or not isinstance(v, str) or not k or not v.strip()
            ]
            if bad:
                error(rel, f"keys/values must be non-empty strings: {bad[:5]}")
            translations[lang] = {k: v for k, v in data.items() if isinstance(k, str) and isinstance(v, str)}

        if "en" in translations and "ru" in translations:
            en, ru = translations["en"], translations["ru"]
            only_en = sorted(set(en) - set(ru))
            only_ru = sorted(set(ru) - set(en))
            if only_en:
                error(str(en_path.relative_to(ROOT)), f"keys missing in ru.json: {', '.join(only_en)}")
            if only_ru:
                error(str(ru_path.relative_to(ROOT)), f"keys missing in en.json: {', '.join(only_ru)}")

        tr_keys = scan_tr_keys(plugin_dir)
        refs.extend(key for key, _ in tr_keys)
        referenced = set(refs)
        for lang, data in translations.items():
            for key in sorted(referenced):
                if key not in data:
                    error(
                        str((plugin_dir / "translations" / f"{lang}.json").relative_to(ROOT)),
                        f"missing translation key '{key}'",
                    )
        unused = sorted(set(translations.get("en", {})) - referenced)
        if unused:
            error(str(en_path.relative_to(ROOT)), f"unused translation key(s): {', '.join(unused)}")

        print(
            f"  {name}: {len(settings)} settings, {len(entry_files)} entries, "
            f"{len(translations.get('en', {}))} translation keys"
        )

    # catalog rows without plugin directory
    for pid in sorted(set(catalog_entries) - seen_ids):
        error("catalog.toml", f"row '{pid}' has no matching plugin directory")

    if warnings:
        for warning in warnings:
            print(f"warning: {warning}", file=sys.stderr)
    if errors:
        print(f"\nFAILED: {len(errors)} error(s):", file=sys.stderr)
        for message in errors:
            print(f"  - {message}", file=sys.stderr)
        return 1

    print(
        f"OK: {len(plugin_dirs)} plugins, catalog, shared config keys and translations are consistent."
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
