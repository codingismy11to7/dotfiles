{
  config,
  inputs,
  lib,
  osConfig,
  pkgs,
  ...
}:
let
  cfg = osConfig.dotfiles;
  inherit (lib)
    getExe
    mkDefault
    mkIf
    mkMerge
    ;
  inherit (cfg)
    dotfilesPath
    headless
    keyboardLayout
    keyboardVariant
    ;
  inherit (pkgs.stdenv.hostPlatform) system;
  browserPkg = pkgs.unstable.${cfg.browser};

  hostname = osConfig.networking.hostName;
  grep = getExe pkgs.gnugrep;
  gum = getExe pkgs.gum;
  sed = getExe pkgs.gnused;

  themeSetScript = pkgs.writeShellScriptBin "dotfiles-theme-set" ''
    THEME="$1"
    if [[ -z $THEME ]]; then
      echo "Usage: dotfiles-theme-set <theme-name>"
      exit 1
    fi

    CONFIG="${dotfilesPath}/hosts/${hostname}/config.nix"

    if ! [[ -f $CONFIG ]]; then
      echo "Host config not found: $CONFIG"
      exit 1
    fi

    choice=$(${gum} choose "Test (revert on reboot)" "Switch (permanent)" "Cancel")
    case "$choice" in
      Test*|Switch*) ;;
      *) echo "Cancelled"; exit 0 ;;
    esac

    if ${grep} -q 'omarchyTheme' "$CONFIG"; then
      ${sed} -i 's/omarchyTheme = "[^"]*"/omarchyTheme = "'"$THEME"'"/' "$CONFIG"
    else
      ${sed} -i '/dotfiles = {/a\    omarchyTheme = "'"$THEME"'";' "$CONFIG"
    fi

    echo "Theme set to $THEME in $CONFIG"
    echo

    case "$choice" in
      Test*) nh os test "${dotfilesPath}" ;;
      Switch*) nh os switch "${dotfilesPath}" ;;
    esac
  '';

  # Desktop file each supported browser ships, used to make it the xdg default
  browserDesktopFile =
    {
      brave = "com.brave.Browser.desktop";
      chromium = "chromium-browser.desktop";
      google-chrome = "google-chrome.desktop";
      microsoft-edge = "microsoft-edge.desktop";
    }
    .${cfg.browser};

  themeSetWrapper = pkgs.writeShellScriptBin "dotfiles-theme-set-menu" ''
    exec omarchy-launch-floating-terminal-with-presentation "${getExe themeSetScript} $1"
  '';
in
{
  imports = [
    inputs.omarchy.homeManagerModules.default
    ./personal-home.nix
  ];

  home.packages = [
    themeSetScript
    themeSetWrapper
  ];

  # Without an explicit default, xdg-settings picks whichever installed browser
  # it finds first (e.g. the chromium kept around for chrome-devtools-mcp)
  xdg.mimeApps.defaultApplications = mkIf (!headless) {
    "text/html" = browserDesktopFile;
    "x-scheme-handler/http" = browserDesktopFile;
    "x-scheme-handler/https" = browserDesktopFile;
    "x-scheme-handler/about" = browserDesktopFile;
    "x-scheme-handler/unknown" = browserDesktopFile;
  };

  # Plexamp replaces this link with its own file whenever it starts, and Home Manager stops the switch if a
  # backup from last time is still there
  xdg.configFile."mimeapps.list" = mkIf (!headless) { force = true; };

  omarchy = {
    git = {
      userName = mkDefault cfg.personal.fullName;
      userEmail = mkDefault cfg.personal.gitEmail;
    };

    hyprland.enable = !headless;
    terminal = if headless then null else mkDefault "ghostty";

    theme = mkDefault cfg.omarchyTheme;
    themeSetCommand = mkDefault "${getExe themeSetWrapper}";
    packages = mkMerge [
      { inherit (pkgs.unstable) fzf git; }
      (mkIf headless {
        imv = null;
        mpv = null;
        swayosd = null;
      })
    ];
    browser.webapp = mkIf (!headless) (mkDefault (config.omarchy.browser.wrapWithExtension browserPkg));
    keyboard = {
      layout = mkDefault keyboardLayout;
      variant = mkDefault keyboardVariant;
    };
    hyprland.package = mkDefault inputs.hyprland.packages.${system}.hyprland;
  };
}
