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
    patches = [ ./patches/kbd-effect.patch ];

    # m18 R2 per-key keyboard: Darfon 0d62:aab1, same AlienFX APIv5 interface
    # (vendor page 0xff89, 64-byte feature report 0xcc) as the x15 R2's
    # 0d62:babc that upstream supports. Fall back to it when babc is absent.
    # The wire key map is upstream's x15 one; per-key positions on the m18
    # still need mapping with `alienwarectl kbd identify <idx>`.
    postPatch = ''
      substituteInPlace helper/internal/kbd/discover.go \
        --replace-fail 'info, err := findDevice(DefaultVendorID, DefaultProductID)
	if err != nil {' 'info, err := findDevice(DefaultVendorID, DefaultProductID)
	if err != nil {
		info, err = findDevice(DefaultVendorID, 0xaab1)
	}
	if err != nil {'
    '';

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
in
{
  environment.systemPackages = [ alienwarectl ];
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
