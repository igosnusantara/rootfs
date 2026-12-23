# ign26 rootfs: package manager bawaannya microdnf.
# Supaya kebiasaan mengetik "dnf" tetap jalan, arahkan ke microdnf
# selama paket dnf yang asli belum terinstall.
if [ ! -x /usr/bin/dnf ] && [ -x /usr/bin/microdnf ]; then
  alias dnf='microdnf'
fi
