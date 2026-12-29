#!/bin/bash
# Construit disk-cloner_<version>_all.deb.
# Usage : ./build_deb.sh [dossier_de_sortie]   (à placer à côté de code/ et code_installer/)
set -e
OUT=$(realpath "${1:-$(dirname "$0")}")
cd "$(dirname "$0")"
VERSION=1.0

for d in code code_installer; do
    for f in main.py admin_interface.py; do
        [ -f "$d/$f" ] || { echo "ERREUR : $PWD/$d/$f introuvable" >&2; exit 1; }
    done
done

B=$(mktemp -d)
trap 'rm -rf "$B"' EXIT
mkdir -p "$B/DEBIAN" "$B/usr/bin" "$B/usr/lib/disk-cloner/live" "$B/usr/lib/disk-cloner/installer" \
         "$B/usr/share/applications" "$B/usr/share/polkit-1/actions"

cp code/*.py "$B/usr/lib/disk-cloner/live/"
cp code_installer/*.py "$B/usr/lib/disk-cloner/installer/"

# disk-cloner : code live, ou code installer si le système a été installé sur disque
cat > "$B/usr/bin/disk-cloner" << 'EOF'
#!/bin/sh
MODE=live
[ -f /etc/disk_cloner/installed ] && MODE=installer
exec python3 -B /usr/lib/disk-cloner/$MODE/main.py "$@"
EOF
printf '#!/bin/sh\nexec python3 -B /usr/lib/disk-cloner/installer/main.py "$@"\n' > "$B/usr/bin/disk-cloner-installer"

cat > "$B/DEBIAN/control" << EOF
Package: disk-cloner
Version: $VERSION
Architecture: all
Maintainer: zkBolo
Depends: python3, python3-tk, pkexec, util-linux, mount, udev, coreutils, diffutils
Description: Borne de clonage de disques USB
EOF

cat > "$B/usr/share/applications/disk-cloner.desktop" << 'EOF'
[Desktop Entry]
Type=Application
Name=Cloneur de disque
Comment=Clonage bit-à-bit de disques USB
Exec=pkexec /usr/bin/disk-cloner
Categories=System;
EOF

cat > "$B/usr/share/polkit-1/actions/local.disk-cloner.policy" << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<policyconfig>
  <action id="local.disk-cloner.run">
    <message>Authentification requise pour lancer le cloneur de disque</message>
    <defaults>
      <allow_any>auth_admin</allow_any>
      <allow_inactive>auth_admin</allow_inactive>
      <allow_active>auth_admin</allow_active>
    </defaults>
    <annotate key="org.freedesktop.policykit.exec.path">/usr/bin/disk-cloner</annotate>
    <annotate key="org.freedesktop.policykit.exec.allow_gui">true</annotate>
  </action>
</policyconfig>
EOF

chmod -R u=rwX,go=rX "$B"
chmod 755 "$B/usr/bin/"*

dpkg-deb --build --root-owner-group "$B" "$OUT/disk-cloner_${VERSION}_all.deb"