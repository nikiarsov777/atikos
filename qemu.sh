qemu-system-x86_64 \
  -enable-kvm \
  -m 4G \
  -vga virtio \
  -cdrom build/bgos-live.iso \
  -boot order=d \
  -snapshot