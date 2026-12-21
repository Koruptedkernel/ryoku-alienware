{
  description = "Alienware controls for NixOS + Ryoku: alienwarectl (fans, thermal modes, power, AW-ELC lighting) and a Quick settings card";

  outputs = { self }: {
    # Import into a nixosSystem. Uses the consumer's pkgs; adds alienwarectl,
    # its daemon/D-Bus/polkit/udev files and fwupd.
    nixosModules.default = import ./nixos/alienware.nix;
    nixosModules.alienware = self.nixosModules.default;
  };
}
