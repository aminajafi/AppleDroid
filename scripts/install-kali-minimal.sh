#!/system/bin/sh
# RABOTEC AppleDroid — Kali Linux (Minimal) Chroot Installer for Android Guest
# Requires Root (Magisk). Runs inside the Android guest via `su`.
set -eu

KALI_URL="${KALI_URL:-https://kali.download/nethunter-images/current/rootfs/kalifs-arm64-minimal.tar.xz}"
NH_DIR="/data/local/nhsystem"
KALI_ROOT="$NH_DIR/kali-arm64"
ARCHIVE="$NH_DIR/kalifs-arm64-minimal.tar.xz"
LAUNCHER="/data/local/bin/kali"

if [ "$(id -u)" -ne 0 ]; then
    echo "Error: run this installer as root (su)." >&2
    exit 1
fi

BUSYBOX=""
for candidate in /data/adb/magisk/busybox /debug_ramdisk/.magisk/busybox/busybox /system/bin/busybox; do
    if [ -x "$candidate" ]; then
        BUSYBOX="$candidate"
        break
    fi
done

download_file() {
    url="$1"
    dest="$2"
    if command -v curl >/dev/null 2>&1; then
        curl -fL --retry 3 "$url" -o "$dest"
    elif [ -n "$BUSYBOX" ]; then
        "$BUSYBOX" wget -O "$dest" "$url"
    else
        echo "Error: neither curl nor busybox wget is available." >&2
        exit 1
    fi
}

extract_tar_xz() {
    src="$1"
    dest="$2"
    if command -v xz >/dev/null 2>&1; then
        xz -dc "$src" | tar -xf - -C "$dest"
    elif [ -n "$BUSYBOX" ]; then
        "$BUSYBOX" xzcat "$src" | "$BUSYBOX" tar -xf - -C "$dest"
    elif command -v toybox >/dev/null 2>&1; then
        toybox xzcat "$src" | tar -xf - -C "$dest"
    else
        echo "Error: no xz/xzcat decompressor found." >&2
        exit 1
    fi
}

mkdir -p "$NH_DIR" /data/local/bin

if [ ! -d "$KALI_ROOT/bin" ]; then
    echo "[1/3] Downloading Kali ARM64 minimal rootfs..."
    download_file "$KALI_URL" "$ARCHIVE"

    echo "[2/3] Extracting rootfs into $KALI_ROOT..."
    mkdir -p "$KALI_ROOT"
    extract_tar_xz "$ARCHIVE" "$KALI_ROOT"
    rm -f "$ARCHIVE"
else
    echo "[1/3] Kali rootfs already present at $KALI_ROOT."
fi

echo "[3/3] Configuring DNS and launcher at $LAUNCHER..."
mkdir -p "$KALI_ROOT/etc" "$KALI_ROOT/dev/pts" "$KALI_ROOT/proc" "$KALI_ROOT/sys"
cat > "$KALI_ROOT/etc/resolv.conf" <<'EOF'
nameserver 1.1.1.1
nameserver 8.8.8.8
EOF

cat > "$LAUNCHER" <<'EOF'
#!/system/bin/sh
set -eu
KALI_ROOT="/data/local/nhsystem/kali-arm64"
if [ "$(id -u)" -ne 0 ]; then
    exec su -c "/data/local/bin/kali $*"
fi
mountpoint -q "$KALI_ROOT/proc" || mount -t proc proc "$KALI_ROOT/proc"
mountpoint -q "$KALI_ROOT/sys" || mount -t sysfs sysfs "$KALI_ROOT/sys"
mountpoint -q "$KALI_ROOT/dev" || mount -o bind /dev "$KALI_ROOT/dev"
mountpoint -q "$KALI_ROOT/dev/pts" || mount -o bind /dev/pts "$KALI_ROOT/dev/pts"
if [ "$#" -gt 0 ]; then
    exec chroot "$KALI_ROOT" /usr/bin/env -i HOME=/root TERM="${TERM:-xterm-256color}" PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin /bin/bash -lc "$*"
fi
exec chroot "$KALI_ROOT" /usr/bin/env -i HOME=/root TERM="${TERM:-xterm-256color}" PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin /bin/bash --login
EOF
chmod 0755 "$LAUNCHER"

echo "Done! Launch Kali anytime with: su -c /data/local/bin/kali"
