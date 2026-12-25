# Alienware/Dell controls (tested on an Alienware m18 R2, 2026-12-21).
#
# alienwarectl (github.com/chr0nzz/omarchy-alienware, MIT): the helper behind
# Omarchy's `omarchy-alienware-bin` package on Arch.
# A root daemon on the system bus (org.xyzlab.Alienware1) for thermal profiles,
# fan boost/curves, power and AW-ELC keyboard/chassis lighting; the person at
# the laptop may use it without a password (polkit allow_active), anyone else
# needs admin. Upstream tests the x15 R2 (AW-ELC 187c:0550); the m18 R2's
# controller is 187c:0551, which the code and udev rule list as an alternate.
# Fans/profiles use the kernel's alienware_wmi + dell_smm hwmon. Only the
# Omarchy bar widget is left out (Ryoku's Orpheus bar can't host it).
# Don't run OpenRGB on the AW-ELC at the same time: two openers wedge it.
#
#   alienwarectl status        alienwarectl --help
#
# fwupd: firmware updates from LVFS (BIOS/EC if Dell publishes them, NVMe,
# docks...) and BIOS settings through dell-wmi-sysman:
#   fwupdmgr get-updates       fwupdmgr get-bios-settings
{ config, pkgs, lib, ... }:

let
  alienwarectl = pkgs.buildGoModule rec {
    pname = "alienwarectl";
    version = "0.3.7";
    src = pkgs.fetchFromGitHub {
      owner = "chr0nzz";
      repo = "omarchy-alienware";
      rev = "v${version}";
      hash = "sha256-VStz9c9gEFNWddKFqYdoM4YvOfv74AD0rHZnePx6F2g=";
    };
    modRoot = "helper";
    subPackages = [ "cmd/alienwarectl" ];
    vendorHash = "sha256-7tiSwNhq6e4LEh4lUkfh2i4tEdWWL6TxQpYYwYKsfog=";
    ldflags = [ "-s" "-w" ];

    # `kbd effect <name> <tempo> [c1 [c2]]`: AlienFX APIv5 firmware effects
    # (breathing, wave, dual-wave, pulse, mixed-pulse, night-rider, laser),
    # frame layout from T-Troll/alien-tools; through the root daemon with the
    # set-keyboard polkit action, like the other keyboard writes.
    #
    # kbd-discover-v5: find any Darfon AlienFX APIv5 keyboard by its report
    # descriptor (vendor page + feature report 0xcc), as alien-tools does,
    # instead of only the x15 R2's 0d62:babc (the m18 R2 is 0d62:aab1).
    # It requires the 64-byte report: the x14's Darfon (0d62:3740) has a
    # 7-byte 0xcc feature and ignores APIv5 frames.
    #
    # elc-model-regions: AW-ELC zone table per model (DMI product name). The
    # Alienware x14's keyboard is one AW-ELC zone (2), not a Darfon APIv5
    # keyboard; it has power 0 and logo 1 and no ring. The m18 R2's lid logo is
    # zone 2 (power and ring as the x15 R2).
    #
    # dell-smm-fallback: without the alienware_wmi hwmon (x14), read CPU/GPU
    # temperatures and fan RPM from dell_smm_hwmon by label (read only).
    patches = [ ./patches/kbd-effect.patch ./patches/kbd-discover-v5.patch ./patches/elc-model-regions.patch ./patches/dell-smm-fallback.patch ];


    postInstall = ''
      cd "$src/packaging"
      install -Dm644 systemd/alienwarectl.service $out/lib/systemd/system/alienwarectl.service
      install -Dm644 dbus/org.xyzlab.Alienware1.conf $out/share/dbus-1/system.d/org.xyzlab.Alienware1.conf
      install -Dm644 dbus/org.xyzlab.Alienware1.service $out/share/dbus-1/system-services/org.xyzlab.Alienware1.service
      install -Dm644 polkit/org.xyzlab.alienware.policy $out/share/polkit-1/actions/org.xyzlab.alienware.policy
      install -Dm644 polkit/49-alienware.rules $out/share/polkit-1/rules.d/49-alienware.rules
      install -Dm644 udev/71-alienware-aw-elc.rules $out/lib/udev/rules.d/71-alienware-aw-elc.rules
      substituteInPlace $out/lib/systemd/system/alienwarectl.service \
        $out/share/dbus-1/system-services/org.xyzlab.Alienware1.service \
        --replace-fail /usr/bin/alienwarectl $out/bin/alienwarectl
    '';

    meta = {
      description = "Alienware fan, thermal, power and RGB control daemon";
      homepage = "https://github.com/chr0nzz/omarchy-alienware";
      license = lib.licenses.mit;
      mainProgram = "alienwarectl";
    };
  };

  # Replays the card's last keyboard/chassis lighting at login and after each
  # resume (the controllers forget it). Reads ~/.config/ryoku/plugins.json.
  lightingRestore = pkgs.writeShellApplication {
    name = "alienware-lighting-restore";
    runtimeInputs = [ pkgs.python3 pkgs.glib alienwarectl ];
    text = ''exec python3 -I ${../bin/alienware-lighting-restore} "$@"'';
  };

  kbdRainbow = pkgs.writeShellApplication {
    name = "alienware-kbd-rainbow";
    runtimeInputs = [ pkgs.python3 alienwarectl ];
    text = ''exec python3 -I ${../bin/alienware-kbd-rainbow} "$@"'';
  };
in
{
  options.services.alienware-lighting-restore.enable = lib.mkOption {
    type = lib.types.bool;
    default = true;
    description = "Restore the Alienware card's keyboard and chassis lighting at login and after resume.";
  };

  config = lib.mkMerge [ {
  environment.systemPackages = [ alienwarectl lightingRestore kbdRainbow ];
  services.dbus.packages = [ alienwarectl ];
  services.udev.packages = [ alienwarectl ];
  systemd.packages = [ alienwarectl ];
  systemd.services.alienwarectl.wantedBy = [ "multi-user.target" ];
  # GPU power telemetry: the daemon looks up nvidia-smi on its PATH. It reads
  # the dGPU's runtime_status first and skips nvidia-smi while it's suspended,
  # so this doesn't keep the RTX awake on battery.
  systemd.services.alienwarectl.path = lib.optional (config.hardware.nvidia.package ? bin)
    config.hardware.nvidia.package.bin;

  services.fwupd.enable = true;
  }
  {
    # Software rainbow for the keyboard, started and stopped by the card.
    systemd.user.services."alienware-kbd-rainbow@" = {
      description = "Alienware keyboard rainbow (%i)";
      partOf = [ "graphical-session.target" ];
      serviceConfig = {
        ExecStart = "${kbdRainbow}/bin/alienware-kbd-rainbow %i";
        Restart = "on-failure";
        RestartSec = 5;
        Nice = 10;
      };
    };
  }
  (lib.mkIf config.services.alienware-lighting-restore.enable {
    systemd.user.services.alienware-lighting-restore = {
      description = "Restore Alienware keyboard and chassis lighting after login and resume";
      wantedBy = [ "graphical-session.target" ];
      partOf = [ "graphical-session.target" ];
      after = [ "graphical-session.target" ];
      serviceConfig = {
        ExecStart = "${lightingRestore}/bin/alienware-lighting-restore --watch";
        Restart = "on-failure";
        RestartSec = 10;
      };
    };
  }) ];
}
