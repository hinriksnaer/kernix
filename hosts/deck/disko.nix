# Disk layout for the Deck's internal NVMe: one ESP and one ext4 root.
# Consumed by disko, both at install time (nixos-anywhere partitions and
# formats from this) and at runtime (it generates fileSystems.*).
{
  disko.devices.disk.main = {
    type = "disk";
    device = "/dev/disk/by-id/nvme-SAMSUNG_MZ9L41T0HBLB-00AVL_S7EXNA0Y312121";
    content = {
      type = "gpt";
      partitions = {
        ESP = {
          size = "1G";
          type = "EF00";
          content = {
            type = "filesystem";
            format = "vfat";
            mountpoint = "/boot";
            mountOptions = ["fmask=0077" "dmask=0077"];
          };
        };
        root = {
          size = "100%";
          content = {
            type = "filesystem";
            format = "ext4";
            mountpoint = "/";
          };
        };
      };
    };
  };
}
