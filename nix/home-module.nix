# Home Manager module for MaximRock/noctalia-mono-ascii.
#
# `source` is the path to the repository root (passed by flake.nix via
# `self.outPath`). It becomes a Noctalia `path` plugin source, so Noctalia
# discovers the plugin directories (cpu/, disk/, ram/, gpu/, system/, nixos/,
# net/, github/, anim/, clock/, saver/, rain/) directly from the Nix store.
{ source }:
{ config, lib, ... }:
let
  cfg = config.noctalia-mono-ascii;

  allPlugins = [
    "cpu"
    "disk"
    "ram"
    "gpu"
    "system"
    "nixos"
    "net"
    "github"
    "clock"
    "anim"
    "saver"
    "rain"
  ];

  # Only write plugin_settings for plugins that are actually enabled.
  enabledSettings = lib.filterAttrs (name: _: builtins.elem name cfg.plugins) cfg.settings;

  pluginSettings = lib.mapAttrs' (
    name: values: lib.nameValuePair "maximrock/${name}" values
  ) enabledSettings;

  monoSource = {
    name = cfg.sourceName;
    kind = "path";
    location = "${source}";
    enabled = true;
  };

  # Noctalia's built-in official/community sources are only seeded when
  # [plugins] declares no [[plugins.source]] entries. As soon as a source list
  # is written (which this module does), the defaults would disappear, so the
  # module re-declares them unless the user turns that off.
  defaultSources = [
    {
      name = "official";
      kind = "git";
      location = "https://github.com/noctalia-dev/official-plugins";
      enabled = true;
    }
    {
      name = "community";
      kind = "git";
      location = "https://github.com/noctalia-dev/community-plugins";
      enabled = true;
    }
  ];
in
{
  options.noctalia-mono-ascii = {
    enable = lib.mkEnableOption "MaximRock/noctalia-mono-ascii Noctalia plugins";

    plugins = lib.mkOption {
      type = lib.types.listOf (lib.types.enum allPlugins);
      default = allPlugins;
      description = ''
        Short names of the plugins from this repository to enable
        (manifest ids are `maximrock/<name>`).
      '';
    };

    settings = lib.mkOption {
      type = lib.types.attrsOf (lib.types.attrsOf lib.types.anything);
      default = { };
      example = {
        cpu.update_ms = 1000;
        anim.fps = 12;
      };
      description = ''
        Per-plugin settings, keyed by short plugin name. Written to
        `[plugin_settings."maximrock/<name>"]` in Noctalia's declarative
        config; keys are the `[[setting]]` keys from that plugin's
        `plugin.toml`. Only plugins listed in `plugins` are written.
      '';
    };

    sourceName = lib.mkOption {
      type = lib.types.str;
      default = "mono-ascii";
      description = "Name of the Noctalia plugin source for this repository.";
    };

    addDefaultSources = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        Also declare Noctalia's built-in `official` and `community` git
        sources. An explicit `plugins.source` list replaces the built-in
        defaults, so this keeps them available. Set to `false` if you manage
        the full source list yourself (for example to add other sources or
        keep only `mono-ascii`). Any sources you set in
        `programs.noctalia.settings.plugins.source` are merged with the ones
        from this module; duplicate source names are rejected by Noctalia.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    programs.noctalia = {
      enable = true;
      settings = {
        plugins = {
          enabled = map (name: "maximrock/${name}") cfg.plugins;
          source = lib.optionals cfg.addDefaultSources defaultSources ++ [ monoSource ];
        };
      }
      // lib.optionalAttrs (pluginSettings != { }) {
        plugin_settings = pluginSettings;
      };
    };
  };
}
