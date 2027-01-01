{ config, lib, pkgs, unstablePkgs, inputs, ... }:

let
  # Noctalia v4 recipes from 26.05, built against the current system (fixes the EGL/OpenGL error)
  oldPkgs = "${inputs.nixpkgs-noctalia}/pkgs/by-name/no";
  noctalia-qs = (pkgs.callPackage "${oldPkgs}/noctalia-qs/package.nix" { }).overrideAttrs (o:
    let
      oldQt = "    bool PointerIsSuitableForMetaTypeHelper =\n" +
              "            IsPointerDeclaredOpaque<T>::value\n" +
              "            || is_complete<std::remove_pointer_t<T>>::value;";
      newQt = "    bool PointerIsSuitableForMetaTypeHelper = []() {\n" +
              "        if constexpr (IsPointerDeclaredOpaque<T>::value) {\n" +
              "            return true;\n" +
              "        } else {\n" +
              "            return is_complete<std::remove_pointer_t<T>>::value;\n" +
              "        }\n" +
              "    }();";
    in {
    cmakeFlags = (o.cmakeFlags or [ ]) ++ [
      # Shadow Qt 6.12's qmetatype.h with a build-local copy that does not cache
      # incomplete opaque pointer targets as permanently incomplete.
      "-DCMAKE_CXX_FLAGS=-I../qt-patch"
    ];
    # Qt 6.12's moc rejects incomplete I3 workspace/monitor meta types
    patches = (o.patches or [ ]) ++ [ ./noctalia-qs-qt612.patch ];
    postPatch = (o.postPatch or "") + ''
      mkdir -p qt-patch/QtCore
      for f in ${pkgs.qt6.qtbase}/include/QtCore/*; do
        ln -s "$f" qt-patch/QtCore/
      done
      rm qt-patch/QtCore/qmetatype.h
      cp ${pkgs.qt6.qtbase}/include/QtCore/qmetatype.h qt-patch/QtCore/qmetatype.h
      chmod u+w qt-patch/QtCore/qmetatype.h
      ln -s QtCore/qmetatype.h qt-patch/qmetatype.h
    '' + "substituteInPlace qt-patch/QtCore/qmetatype.h --replace-fail ${lib.escapeShellArg oldQt} ${lib.escapeShellArg newQt}\n";
  });
  # Niri 26.04 accepts Enter already, but its screenshot UI hint says Space and
  # Space also confirms. Patch it to show and use Enter as the save key.
  niri = pkgs.niri.overrideAttrs (o: {
    patches = (o.patches or [ ]) ++ [ ./niri-screenshot-enter.patch ];
  });
  noctalia-v4 = (pkgs.callPackage "${oldPkgs}/noctalia-shell/package.nix" {
    inherit noctalia-qs;
  }).overrideAttrs (o: {
    postInstall = (o.postInstall or "") + ''
      # Qt 6.12 added a built-in QtQuick.Color singleton, which shadows
      # Noctalia's qs.Commons Color singleton. Rename ours so it resolves.
      mv "$out/share/noctalia-shell/Commons/Color.qml" \
        "$out/share/noctalia-shell/Commons/NoctaliaColor.qml"
      ${pkgs.python3}/bin/python3 - "$out/share/noctalia-shell" <<'PY'
import pathlib, re, sys
root = pathlib.Path(sys.argv[1])
pattern = re.compile(r'\bColor\.')
for path in root.rglob('*.qml'):
    text = path.read_text()
    new_text = pattern.sub('NoctaliaColor.', text)
    if new_text != text:
        path.write_text(new_text)
PY
    '';
  });
  # Ambxst upstream ships a buildEnv of its whole runtime closure, including
  # its own newer Mesa stack. Exposing that package verbatim through
  # environment.systemPackages puts its Vulkan/EGL/drirc configs in
  # /run/current-system/sw/share, which makes SDDM's KWin greeter load the
  # newer Mesa against the system Mesa and crash on boot. Keep those bundled
  # graphics configs out of the global system profile; Ambxst's wrapper still
  # reaches them inside its bundled environment when needed.
  ambxstClean = let
    ambxst = inputs.ambxst.packages.${pkgs.stdenv.hostPlatform.system}.default;
  in pkgs.symlinkJoin {
    name = "ambxst-no-global-graphics";
    paths = [ ambxst ];
    postBuild = ''
      rm -rf $out/share/vulkan $out/share/glvnd $out/share/drirc.d $out/share/egl
    '';
  };
  # Mesa 26.3.x broke GLX with Xwayland on this Intel GPU (glXChooseVisual
  # fails); keep the working 26.1.8 from the 26.05 package set for now.
  noctaliaPkgs = inputs.nixpkgs-noctalia.legacyPackages.${pkgs.stdenv.hostPlatform.system};
  mesaWorking = noctaliaPkgs.mesa;
  mesaWorking32 = noctaliaPkgs.pkgsi686Linux.mesa;
  # nixpkgs 26.11 ships Millennium 3.6.3, whose frontend breaks on Steam
  # client build 1797911173; use 3.10.0 until nixpkgs catches up.
  millenniumLatest = pkgs.callPackage ./millennium.nix { };
in
{
  imports = [
    ./hardware-configuration.nix
  ];

  system.stateVersion = "26.11";

  # NIX DAEMON & SYSTEM CONFIG
  nix.settings = {
    auto-optimise-store = true;
    experimental-features = [ "nix-command" "flakes" ];
  };

  nixpkgs.config = {
    allowUnfree = true;
  };

  # USER CONFIGURATION
  users.users."snail" = {
    description = "Snail";
    extraGroups = [ "networkmanager" "wheel" ];
    isNormalUser = true;
    packages = with pkgs; [ ];
  };
  # SYSTEM-WIDE PACKAGES
  environment.systemPackages = with pkgs; [
    localsend
    alacritty
    libreoffice
    appimage-run
    kitty
    bubblewrap
    cmatrix
    dwarfs
    fastfetch
    file
    fuse-overlayfs
    opencode
    fuse3
    gearlever
    krita
    grim
    git
    gnome-tweaks
    heroic
    nodejs
    python3
    ffmpeg
    chromium
    iptables
    audacity
    kdePackages.breeze
    kdePackages.breeze-icons
    kdePackages.dolphin
    kdePackages.filelight
    kdePackages.kate
    qt6.qtsvg
    pkgs.canon-capt
    woeusb-ng
    varia
    qt6.qtwayland
    wl-clipboard
    cliphist
    libnotify
    wf-recorder
    hyprpicker
    hyprsunset
    brightnessctl
    inotify-tools
    zenity
    papirus-icon-theme
    curl
    gnutar
    kdePackages.partitionmanager
    kdePackages.plasma-integration
    kdePackages.polkit-kde-agent-1
    kdePackages.qt6ct
    discord
    epiphany
    komikku
    protonup-qt
    pysolfc
    psmisc
    pywal
    pywalfox-native
    qbittorrent
    quickshell
    qt6.qtshadertools
    qt6.qtmultimedia
    # MacShell (Hyprland shell): wallpaper daemon, lock/idle helpers, screenshots, media keys
    awww
    hyprlock
    hypridle
    slurp
    playerctl
    jq
    mpvpaper
    wtype
    imagemagick
    scrcpy
    snapshot
    spicetify-cli
    bottles
    squashfuse
    steam-run
    gnome-extension-manager
    en-croissant
    stockfish
    vscodium
    swayidle
    telegram-desktop
    unrar
    unzip
    vesktop
    vlc
    wineWow64Packages.stable
    xwayland-satellite
    zapzap
    noctalia-v4
    inputs.fetch.packages.${pkgs.system}.default
    # DEPLOYMENT GIT
    (writeShellScriptBin "nixos-deploy" ''
      set -e

      FLAKE_DIR="/etc/nixos"

      git config --global --add safe.directory "$FLAKE_DIR" 2>/dev/null || true

      echo "Staging configuration changes..."
      # Flakes require tracked files to evaluate; staging is essential
      git -C "$FLAKE_DIR" add -A

      echo "Rebuilding NixOS Flake..."
      if ! sudo nixos-rebuild switch --flake "$FLAKE_DIR" "$@"; then
      echo "Rebuild failed! Aborting git commit."
      exit 1
      fi

      # Get current generation number
      GEN=$(readlink /nix/var/nix/profiles/system | sed -n 's/.*-\([0-9]*\)-link$/\1/p')
      BUILD_DATE=$(date +"%Y-%m-%d %H:%M:%S")

      echo "Committing and pushing Generation $GEN..."
      if git -C "$FLAKE_DIR" diff-index --quiet HEAD --; then
      echo "No changes detected in Git repository."
      else
      git -C "$FLAKE_DIR" commit -m "Generation $GEN ($BUILD_DATE)"
      git -C "$FLAKE_DIR" push origin main
      fi
      '')
  (pkgs.writeShellApplication {
      name = "free-pi-cli";
      runtimeInputs = with pkgs; [ nodejs_24 ripgrep fd git ];
      text = ''
        exec npx --yes free-pi-cli@0.4.10 "$@"
      '';
    })
  ];

  # FONTS
  fonts.packages = with pkgs; [
    inter
    nerd-fonts.geist-mono
    nerd-fonts.jetbrains-mono
    overpass
    fira-code
  ];

  # PROGRAMS
  programs.fish.enable = true;
  programs.nix-ld.enable = true;
  programs.nix-ld.libraries = with pkgs; [
  openssl icu zlib libkrb5 stdenv.cc.cc.lib
  nss nspr atk cups dbus libdrm mesa libxkbcommon
  xorg.libX11 xorg.libXcomposite xorg.libXdamage xorg.libXext
  xorg.libXfixes xorg.libXrandr xorg.libxcb
  pango cairo alsa-lib at-spi2-atk gtk3 glib
  ];
  programs.kdeconnect.enable = true;
  programs.hyprland.enable = true;
  programs.zsh.enable = true;
  #virtualisation.waydroid.enable = true;
  programs.appimage = {
    binfmt = true;
    enable = true;
  };
  programs.dconf.enable = true;
  programs.firefox.enable = true;
  programs.gamemode.enable = true;
  programs.gpu-screen-recorder.enable = true;
  programs.niri.enable = true;
  programs.niri.package = niri;
  # Noctalia v5 shell (`noctalia` binary and IPC), installed from nixpkgs 26.11.
  programs.noctalia.enable = true;
  # Extra desktop shells, installed without touching niri's autostart/keybinds.
  programs.serpantinum.enable = true;
  programs.ambxst.enable = true;
  programs.ambxst.package = ambxstClean;
  programs.obs-studio = {
    enable = true;
    plugins = with pkgs.obs-studio-plugins; [
      obs-pipewire-audio-capture
      obs-vkcapture
      wlrobs
    ];
  };
  programs.steam = {
    dedicatedServer.openFirewall = true;
    enable = true;
    gamescopeSession.enable = true;
    package = pkgs.steamWithMillennium.override {
      millennium = millenniumLatest;
      # SteamRT3's pressure-vessel picks the host libstdc++ for its overrides.
      # Pin GCC 16's libstdc++ (needed by Millennium's client library) and the
      # working Mesa so pressure-vessel doesn't select the older gcc-15 one
      # pulled in by Mesa 26.1.8's closure.
      extraEnv = {
        LD_LIBRARY_PATH = lib.makeLibraryPath [ pkgs.gcc.cc.lib mesaWorking ];
      };
    };
    remotePlay.openFirewall = true;
  };

  # DESKTOP ENVIRONMENT, DISPLAY MANAGER & XDG PORTALS
  environment.etc."xdg/menus/applications.menu".source = "${pkgs.kdePackages.plasma-workspace}/etc/xdg/menus/plasma-applications.menu";
  environment.pathsToLink = [ "/libexec" ];
  environment.sessionVariables = {
    NIXOS_OZONE_WL = "1";
    QT_QPA_PLATFORMTHEME = "kde";
    XDG_MENU_PREFIX = "plasma-";
  };

  security.polkit.enable = true;
  # PAM stack for MacLock (/etc/pam.d/hyprlock). hypridle itself is started by MacShell.
  security.pam.services.hyprlock = { };
  programs.ssh.askPassword = lib.mkForce "${pkgs.seahorse}/libexec/seahorse/ssh-askpass";
  #services.desktopManager.gnome.enable = true;
  services.displayManager.defaultSession = lib.mkForce "hyprland";  # or "niri" / "plasma"
  services.desktopManager.plasma6.enable = true;
  services.displayManager.sddm = {
    enable = true;
    wayland.enable = true;
  };
  services.flatpak.enable = true;
  services.gvfs = {
    enable = true;
    package = pkgs.gvfs;
  };
  services.power-profiles-daemon.enable = true;
  services.upower.enable = true;
  services.xserver.enable = true;

  xdg.portal = {
    config = {
      Plasma = {
        default = [ "kde" "gtk" ];
      };
      common = {
        default = [ "gtk" ];
      };
      niri = {
        default = [ "gnome" "gtk" ];
      };
      hyprland = {
        default = [ "hyprland" "gtk" ];
      };
    };
    enable = true;
    extraPortals = [
      pkgs.kdePackages.xdg-desktop-portal-kde
      pkgs.xdg-desktop-portal-gnome
      pkgs.xdg-desktop-portal-gtk
    ];
  };

  # INPUT & POWER MANAGEMENT
  console.keyMap = "fr";
  services.logind.settings.Login = {
    HandleLidSwitch = "suspend";
    HandleLidSwitchDocked = "suspend";
    HandleLidSwitchExternalPower = "suspend";
  };
  services.xserver.xkb = {
    layout = "fr";
    variant = "";
  };

  # Remap the internal laptop keyboard's Right Ctrl to Space (physical
  # spacebar is broken). Left Ctrl and external keyboards are untouched.
  services.keyd = {
    enable = true;
    keyboards.default = {
      ids = [ "0001:0001" ];
      settings.main.rightcontrol = "space";
    };
  };

  # Keep libinput treating keyd's virtual keyboard as an internal keyboard,
  # so touchpad disable-while-typing keeps working.
  environment.etc."libinput/local-overrides.quirks".text = ''
    [Serial Keyboards]
    MatchUdevType=keyboard
    MatchName=keyd*keyboard
    AttrKeyboardIntegration=internal
  '';

  # HARDWARE & GRAPHICS
  hardware.bluetooth = {
    enable = true;
    powerOnBoot = true;
  };
  hardware.enableRedistributableFirmware = true;
  hardware.graphics = {
    enable = true;
    enable32Bit = true;
    package = mesaWorking;
    package32 = mesaWorking32;
    extraPackages = with pkgs; [ intel-media-driver ];
    extraPackages32 = with pkgs.pkgsi686Linux; [ intel-media-driver ];
  };

  # AUDIO
  security.rtkit.enable = true;
  services.pipewire = {
    alsa.enable = true;
    alsa.support32Bit = true;
    enable = true;
    pulse.enable = true;
  };

  # NETWORKING & PRINTING
  networking.nameservers = [ "1.1.1.1" "8.8.8.8" ];
  networking.networkmanager.dns = "none";
  networking.firewall.enable = true;
  networking.hostName = "nixos";
  networking.networkmanager.enable = true;
  networking.nftables.enable = true;
  services.printing.enable = true;

  # TIMEZONE & LOCALE
  i18n.defaultLocale = "en_GB.UTF-8";
  i18n.extraLocaleSettings = {
    LC_ADDRESS = "fr_FR.UTF-8";
    LC_IDENTIFICATION = "fr_FR.UTF-8";
    LC_MEASUREMENT = "fr_FR.UTF-8";
    LC_MONETARY = "fr_FR.UTF-8";
    LC_NAME = "fr_FR.UTF-8";
    LC_NUMERIC = "fr_FR.UTF-8";
    LC_PAPER = "fr_FR.UTF-8";
    LC_TELEPHONE = "fr_FR.UTF-8";
    LC_TIME = "fr_FR.UTF-8";
  };
  time.timeZone = "Africa/Algiers";

  # SWAP & STORAGE
  boot.supportedFilesystems = [ "ntfs" ];
  swapDevices = [ {
    device = "/var/lib/swapfile";
    size = 8192;
  } ];

  # BOOTLOADER & KERNEL
  boot.kernelPackages = pkgs.linuxPackages;
  boot.loader.efi.canTouchEfiVariables = true;
  boot.loader.systemd-boot.configurationLimit = 35;
  boot.loader.systemd-boot.enable = true;
}
