#!/usr/bin/env bash
# make-rootfs-c2.sh - Tahap 2: bersih-bersih + packing rootfs
# Jalankan SETELAH make-rootfs-c1.sh dan kustomisasi manual selesai.
#
# Cara pakai:
#   ./make-rootfs-c2.sh
#   RC=rc4 ./make-rootfs-c2.sh   # RC harus sama dengan saat c1
set -euo pipefail

# ---------------- Konfigurasi (harus sama dengan c1) ----------------
RC="${RC:-rc3}"
NAME="ign26-rootfs-${RC}"
WORK="${WORK:-$HOME/work/rootfs-build-${RC}}"
OUT_DIR="${OUT_DIR:-$PWD}"
ROOTFS="$WORK/rootfs"
STATE_FILE="$WORK/.c1-selesai"

command -v xz >/dev/null || { echo "ERROR: xz belum terinstall."; exit 1; }

# ---------------- Cek c1 sudah jalan ----------------
if [[ ! -f "$STATE_FILE" || ! -d "$ROOTFS/etc" ]]; then
  echo "ERROR: c1 belum dijalankan, atau rootfs tidak ditemukan di:"
  echo "       $ROOTFS"
  echo "Jalankan dulu: RC=$RC ./make-rootfs-c1.sh"
  exit 1
fi
# shellcheck disable=SC1090
source "$STATE_FILE"
echo "==> C2: packing $NAME"
echo "    Rootfs  : $ROOTFS"
echo "    Output  : $OUT_DIR/$NAME.tar.xz"

# Ringkasan hasil kustomisasi manual, untuk cek terakhir
echo "==> Repo yang akan ikut di rootfs:"
ls -1 "$ROOTFS/etc/yum.repos.d/" || true
echo
grep -E 'PRETTY_NAME|VERSION=' "$ROOTFS/etc/os-release" || true
echo "    Paket terinstall: $(rpm --root "$ROOTFS" -qa | wc -l)"
echo "    Ukuran rootfs   : $(sudo du -sh "$ROOTFS" | cut -f1)"
echo "    Cek dnf ringan  : $(rpm --root "$ROOTFS" -qa | grep -E '^(microdnf|dnf|python3)' | tr '\n' ' ')"
echo
read -r -p "Sudah yakin dengan kustomisasi manualnya? Packing sekarang? [y/N] " jawab
[[ "$jawab" =~ ^[Yy]$ ]] || { echo "Dibatalkan. Rootfs tidak diubah, silakan edit lagi."; exit 1; }

# ---------------- 1. Bersihkan rootfs ----------------
echo "==> Bersihkan cache, log, dan identitas mesin"
sudo dnf5 --installroot "$ROOTFS" clean all 2>/dev/null || \
  sudo dnf --installroot "$ROOTFS" clean all 2>/dev/null || true
sudo rm -rf "$ROOTFS"/var/cache/dnf/* "$ROOTFS"/var/cache/libdnf5/* \
            "$ROOTFS"/var/lib/dnf/history* "$ROOTFS"/var/lib/dnf5/* \
            "$ROOTFS"/var/log/* \
            "$ROOTFS"/tmp/* "$ROOTFS"/var/tmp/* \
            "$ROOTFS"/root/.bash_history "$ROOTFS"/root/.cache \
            "$ROOTFS"/home/*/.bash_history
sudo rm -f "$ROOTFS/etc/machine-id" "$ROOTFS/var/lib/dbus/machine-id"
sudo touch "$ROOTFS/etc/machine-id"
sudo rm -f "$ROOTFS/etc/resolv.conf"; sudo touch "$ROOTFS/etc/resolv.conf"
sudo find "$ROOTFS/etc" -name '*.rpmnew' -o -name '*.rpmsave' -o -name '*~' -o -name '*.swp' | \
  while read -r f; do echo "    hapus sisa: $f"; sudo rm -f "$f"; done

# ---------------- 2. Packing ----------------
mkdir -p "$OUT_DIR"
echo "==> Packing $NAME.tar.xz (ini agak lama)"
sudo tar --numeric-owner -cJpf "$OUT_DIR/$NAME.tar.xz" -C "$ROOTFS" .
sudo chown "$(id -u):$(id -g)" "$OUT_DIR/$NAME.tar.xz"
( cd "$OUT_DIR" && sha256sum "$NAME.tar.xz" > "$NAME.tar.xz.sha256" )
ls -lh "$OUT_DIR/$NAME.tar.xz"
cat "$OUT_DIR/$NAME.tar.xz.sha256"

cat <<EOF

Selesai. Rootfs di $ROOTFS masih utuh.
Kalau hasil tes kurang pas: edit lagi manual, lalu jalankan c2 lagi.
Tidak perlu ulang c1.

Tes di WSL (PowerShell):
  wsl -d ign2026 -- bash -c "cp -v /home/$NAME.tar.xz /mnt/c/WSL/"
  wsl --terminate ign26-rootfs-rc
  wsl --unregister ign26-rootfs-rc
  wsl --import ign26-rootfs-rc C:\\WSL\\ign26-rootfs-rc C:\\WSL\\$NAME.tar.xz --version 2
  wsl -d ign26-rootfs-rc

Di dalam distro baru:
  cat /etc/os-release
  microdnf repolist
  microdnf check-update
  tmux -V; ping -c 3 repo.igos-nusantara.or.id; nslookup repo.igos-nusantara.or.id

Upload:
  scp $NAME.tar.xz $NAME.tar.xz.sha256 user@repo.igos-nusantara.or.id:/path/cloud/container/
EOF
