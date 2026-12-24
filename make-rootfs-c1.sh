#!/usr/bin/env bash
# make-rootfs-c1.sh - Tahap 1: siapkan konfigurasi + install paket ke rootfs
# Basis: AlmaLinux 10.3 | Target ditentukan oleh RC (packing di c2)
# TIDAK download dan TIDAK membaca rootfs rc2. Daftar paket tertanam di bawah,
# hasil informasi yang sudah diperoleh dari rc2.
#
# Alur:
#   1. ./make-rootfs-c1.sh     <- script ini
#   2. kustomisasi manual di $WORK/rootfs/etc/ dll
#   3. ./make-rootfs-c2.sh     <- bersih-bersih + packing
#
# Cara pakai:
#   chmod +x make-rootfs-c1.sh make-rootfs-c2.sh
#   ./make-rootfs-c1.sh
#   RC=rc4 ./make-rootfs-c1.sh
#
# Syarat: host AlmaLinux 10 / ign26 dengan dnf5, sudo
set -euo pipefail

# ---------------- Konfigurasi (harus sama dengan c2) ----------------
RC="${RC:-rc3}"
NAME="ign26-rootfs-${RC}"
RELEASEVER="${RELEASEVER:-10}"
WORK="${WORK:-$HOME/work/rootfs-build-${RC}}"
OUT_DIR="${OUT_DIR:-$PWD}"
ROOTFS="$WORK/rootfs"
PKG_FILE="$WORK/packages.txt"
STATE_FILE="$WORK/.c1-selesai"

# ---------------- Repository (mirror IGOS sendiri) ----------------
# Hanya lima repo ini yang dipakai, baik saat build maupun di dalam rootfs.
# Repo host build TIDAK dipakai (--disablerepo='*'), supaya hasil build
# sama di mesin mana pun.
# Ganti URL cukup edit baris ini, atau override saat menjalankan:
#   r5=https://contoh/ign/ ./make-rootfs-c1.sh
repo1="${r1:-https://repo.igos-nusantara.or.id/26/AppStream/}"
repo2="${r2:-https://repo.igos-nusantara.or.id/26/BaseOS/}"
repo3="${r3:-https://repo.igos-nusantara.or.id/26/epel/}"
repo4="${r4:-https://repo.igos-nusantara.or.id/26/elrepo/}"
repo5="${r5:-https://repo.igos-nusantara.or.id/26/ign/}"

# ---------------- Daftar paket ----------------
# Paket tingkat atas saja; dependensi ditarik resolver.
# Sengaja TIDAK ada: dnf, dnf5, dnf5-plugins, python3, libdnf5, libdnf5-cli,
# sdbus-cpp, yyjson (sisa COPR di rc2). Package manager cukup microdnf
# dari BaseOS, yang menarik libdnf sendiri.
PACKAGES=(
  # identitas distro
  ign-release ign-repos
  # dasar
  basesystem bash coreutils util-linux filesystem
  glibc glibc-langpack-en tzdata
  # package manager ringan
  microdnf rpm
  # jaringan: ping, nslookup/dig, ip, hostname
  iproute iputils net-tools bind-utils hostname
  # alat sehari-hari
  procps-ng psmisc findutils grep sed gawk diffutils
  vim-minimal less ncurses tar xz gzip tmux fastfetch
  bash-completion
  ca-certificates curl-minimal
  shadow-utils passwd sudo
)

# ---------------- Persiapan ----------------
command -v dnf5 >/dev/null || { echo "ERROR: dnf5 belum terinstall di host build."; exit 1; }

if [[ -d "$ROOTFS/etc" ]]; then
  echo "PERINGATAN: $ROOTFS sudah ada dan akan dihapus total,"
  echo "termasuk kustomisasi manual yang ada di dalamnya."
  read -r -p "Lanjutkan? [y/N] " jawab
  [[ "$jawab" =~ ^[Yy]$ ]] || { echo "Dibatalkan."; exit 1; }
fi

mkdir -p "$WORK" "$OUT_DIR"
rm -f "$STATE_FILE"
echo "==> C1: build $NAME (AlmaLinux $RELEASEVER)"
echo "    Rootfs  : $ROOTFS"
echo "    Output  : nanti di c2 -> $OUT_DIR/$NAME.tar.xz"

printf '%s\n' "${PACKAGES[@]}" | sort -u > "$PKG_FILE"
cp "$PKG_FILE" "$OUT_DIR/packages-${RC}.txt"
echo "    Daftar paket: $(wc -l < "$PKG_FILE") paket tingkat atas (packages-${RC}.txt)"

# ---------------- 1. Install paket ke rootfs ----------------
echo "==> Install paket ke $ROOTFS"
echo "    hapus rootfs lama ..."
sudo rm -rf "$ROOTFS"; mkdir -p "$ROOTFS"

DNF_ARGS=(
  --installroot "$ROOTFS"
  --releasever "$RELEASEVER"
  --setopt=install_weak_deps=False
  --exclude='python3*'
  --exclude='dnf'
  --exclude='dnf5'
  --nodocs
  --disablerepo='*'
  --repofrompath="repo1,$repo1" --setopt=repo1.gpgcheck=0
  --repofrompath="repo2,$repo2" --setopt=repo2.gpgcheck=0
  --repofrompath="repo3,$repo3" --setopt=repo3.gpgcheck=0
  --repofrompath="repo4,$repo4" --setopt=repo4.gpgcheck=0
  --repofrompath="repo5,$repo5" --setopt=repo5.gpgcheck=0
  -y
)

echo "==> Repository yang dipakai untuk build:"
sudo dnf5 "${DNF_ARGS[@]}" repolist
echo "==> Cek paket kunci:"
sudo dnf5 "${DNF_ARGS[@]}" list --available \
  microdnf libdnf fastfetch ign-release ign-repos tmux iputils net-tools bind-utils bash-completion ncurses || true

# shellcheck disable=SC2046
sudo dnf5 "${DNF_ARGS[@]}" install $(cat "$PKG_FILE")

# ---------------- 2. Penyiapan konfigurasi ----------------
echo "==> Tulis konfigurasi awal ke $ROOTFS/etc/"

# 2a. Repository di dalam rootfs: lima repo IGOS, sama dengan saat build.
# File repo bawaan AlmaLinux/EPEL dari paket dimatikan supaya tidak dobel
# dan tidak menunjuk ke mirror luar.
sudo mkdir -p "$ROOTFS/etc/yum.repos.d"
for f in "$ROOTFS"/etc/yum.repos.d/*.repo; do
  [[ -e "$f" ]] || continue
  echo "    matikan repo bawaan paket: $(basename "$f")"
  sudo mv "$f" "$f.disabled"
done
sudo tee "$ROOTFS/etc/yum.repos.d/ign26.repo" >/dev/null <<REPOEOF
[repo1]
name=IGOS Nusantara 26 - AppStream
baseurl=$repo1
enabled=1
gpgcheck=0

[repo2]
name=IGOS Nusantara 26 - BaseOS
baseurl=$repo2
enabled=1
gpgcheck=0

[repo3]
name=IGOS Nusantara 26 - EPEL
baseurl=$repo3
enabled=1
gpgcheck=0

[repo4]
name=IGOS Nusantara 26 - ELRepo
baseurl=$repo4
enabled=1
gpgcheck=0

[repo5]
name=IGOS Nusantara 26 - ign
baseurl=$repo5
enabled=1
gpgcheck=0
REPOEOF
echo "    repo: etc/yum.repos.d/ign26.repo (repo1..repo5)"

# 2b. Locale dan zona waktu
printf 'LANG=en_US.UTF-8\n' | sudo tee "$ROOTFS/etc/locale.conf" >/dev/null
sudo ln -sf /usr/share/zoneinfo/Asia/Jakarta "$ROOTFS/etc/localtime"
echo "    locale: en_US.UTF-8, zona waktu: Asia/Jakarta"

# 2c. Hostname awal
printf 'ign26\n' | sudo tee "$ROOTFS/etc/hostname" >/dev/null

# 2d. Alias dnf -> microdnf, HANYA selama paket dnf belum terinstall.
# Alias polos akan terus menutupi /usr/bin/dnf setelah user install dnf,
# karena alias menang atas binary di PATH. Dicek ulang tiap login.
sudo mkdir -p "$ROOTFS/etc/profile.d"
sudo tee "$ROOTFS/etc/profile.d/ign26-dnf.sh" >/dev/null <<'ALIASOF'
# ign26 rootfs: package manager bawaannya microdnf.
# Supaya kebiasaan mengetik "dnf" tetap jalan, arahkan ke microdnf
# selama paket dnf yang asli belum terinstall.
if [ ! -x /usr/bin/dnf ] && [ -x /usr/bin/microdnf ]; then
  alias dnf='microdnf'
fi
ALIASOF
echo "    alias: dnf -> microdnf (selama paket dnf belum terinstall)"

# 2e. Banner saat login. Tanpa file penanda, jadi tampil setiap login,
# bukan hanya pertama kali. /etc/profile.d hanya dibaca shell login
# interaktif, jadi tidak mengganggu script dan perintah non-interaktif.
sudo tee "$ROOTFS/etc/profile.d/ign26-banner.sh" >/dev/null <<'BANNEROF'
case $- in
  *i*)
    echo "---"
    echo "IGOS Nusantara 26 rootfs"
    echo
    ;;
esac
BANNEROF
echo "    banner: IGOS Nusantara 26 rootfs (setiap login)"

# 2f. Identitas mesin kosong, dibuat ulang saat container/WSL pertama jalan
sudo rm -f "$ROOTFS/etc/machine-id" "$ROOTFS/var/lib/dbus/machine-id"
sudo touch "$ROOTFS/etc/machine-id"
sudo rm -f "$ROOTFS/etc/resolv.conf"; sudo touch "$ROOTFS/etc/resolv.conf"

# ---------------- 3. Tandai selesai, berhenti di sini ----------------
grep -E 'PRETTY_NAME|VERSION=' "$ROOTFS/etc/os-release" || true
echo "    Paket terinstall: $(rpm --root "$ROOTFS" -qa | wc -l)"
echo "    Ukuran rootfs   : $(sudo du -sh "$ROOTFS" | cut -f1)"
echo "    Cek dnf ringan  : $(rpm --root "$ROOTFS" -qa | grep -E '^(microdnf|dnf|python3)' | tr '\n' ' ')"
printf 'RC=%s\nNAME=%s\nROOTFS=%s\n' "$RC" "$NAME" "$ROOTFS" > "$STATE_FILE"

cat <<EOF

================================================================
C1 SELESAI. Rootfs belum dibersihkan dan belum di-packing.

Sekarang lakukan kustomisasi manual, contoh:
  ls -l $ROOTFS/etc/yum.repos.d/
  sudo vi $ROOTFS/etc/yum.repos.d/ign26.repo   # gpgcheck, enabled, dll
  sudo vi $ROOTFS/etc/os-release
  sudo vi $ROOTFS/etc/motd
  sudo vi $ROOTFS/etc/skel/
  sudo chroot $ROOTFS /bin/bash   # tes microdnf, tmux, ping, nslookup

Kalau sudah puas, lanjutkan:
  RC=$RC ./make-rootfs-c2.sh
================================================================
EOF
