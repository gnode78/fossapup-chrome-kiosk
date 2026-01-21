#!/bin/bash
set -e

# -------- CONFIG --------
FOSSA_ISO_URL="https://distro.ibiblio.org/puppylinux/puppy-fossa/fossapup64-9.5.iso"
CHROME_DEB_URL="https://dl.google.com/linux/direct/google-chrome-stable_current_amd64.deb"
WORKDIR="$HOME/fossa-remaster"
OUTPUT_ISO="ChromeKiosk-FossaPup64.iso"

# -------- DEPENDENCIES --------
sudo apt update
sudo apt install -y \
  squashfs-tools \
  xorriso \
  isolinux \
  syslinux-utils \
  wget \
  rsync

# -------- DOWNLOAD BASE ISO --------
mkdir -p "$WORKDIR"
cd "$WORKDIR"

if [ ! -f fossapup64-9.5.iso ]; then
  wget "$FOSSA_ISO_URL"
fi

if [ ! -f google-chrome.deb ]; then
  wget -O google-chrome.deb "$CHROME_DEB_URL"
fi

# -------- EXTRACT ISO --------
mkdir -p iso mount squashfs-root
sudo mount -o loop fossapup64-9.5.iso mount
rsync -a mount/ iso/
sudo umount mount

# -------- UNSQUASH ROOT FS --------
SFS_FILE=$(ls iso/puppy_*.sfs | head -n 1)
echo "Detected main Puppy SFS: $SFS_FILE"
unsquashfs -d squashfs-root "$SFS_FILE"


# -------- INSTALL CHROME INTO ROOT --------
sudo cp google-chrome.deb squashfs-root/root/

cat << 'EOF' | sudo tee squashfs-root/root/start-chrome.sh
#!/bin/sh

# Network tuning (edit freely)
sysctl -w net.ipv4.tcp_congestion_control=bbr
sysctl -w net.core.default_qdisc=fq

# RAM cache
mkdir -p /dev/shm/chrome
mount -t tmpfs -o size=16G tmpfs /dev/shm/chrome

# Disable screen blanking
xset s off
xset -dpms
xset s noblank

# Install Chrome (RAM-only)
dpkg -i /root/google-chrome.deb || true

exec google-chrome \
  --no-first-run \
  --disable-background-networking \
  --disable-sync \
  --disk-cache-dir=/dev/shm/chrome \
  --incognito \
  --kiosk
EOF

sudo chmod +x squashfs-root/root/start-chrome.sh

# -------- AUTO START X + CHROME --------
cat << 'EOF' | sudo tee squashfs-root/root/.profile
[ -z "$DISPLAY" ] && exec startx
EOF

cat << 'EOF' | sudo tee squashfs-root/root/.xinitrc
exec /root/start-chrome.sh
EOF

# -------- REPACK SQUASHFS --------
mksquashfs squashfs-root "$SFS_FILE" -noappend -comp xz -b 1M -Xdict-size 100%

# -------- REBUILD ISO --------
xorriso -as mkisofs \
  -iso-level 3 \
  -volid "ChromeKiosk" \
  -eltorito-boot isolinux.bin \
  -no-emul-boot \
  -boot-load-size 4 \
  -boot-info-table \
  -output ChromeKiosk-FossaPup64.iso \
  iso


echo
echo "SUCCESS:"
echo "$OUTPUT_ISO"
echo "Location: $WORKDIR"
