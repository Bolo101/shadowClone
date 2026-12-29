#!/bin/bash
# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  forgeIsoCloner64.sh – ISO dual-boot Cloneur de disque (64-bit)                ║
# ║                                                                                ║
# ║  Entrée 1 : Live       → OpenBox kiosque  (code/)                             ║
# ║  Entrée 2 : Installer  → copie sur disque + XFCE kiosque                      ║
# ║  Entrée 3 : Live Safe  → Live + nomodeset                                     ║
# ║                                                                                ║
# ║  Adapté du script e-Broyeur pour le projet "Cloneur de disque" :              ║
# ║  gui_interface.py / admin_interface.py / clone.py / port_detector.py /       ║
# ║  config_manager.py / log_handler.py / utils.py / main.py                     ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

set -e

# Mot de passe GRUB aléatoire, haché puis oublié : le menu n'est pas modifiable
GRUB_PWHASH="$(python3 -c 'import hashlib,os; s=os.urandom(64); h=hashlib.pbkdf2_hmac("sha512", os.urandom(48).hex().encode(), s, 10000); print("grub.pbkdf2.sha512.10000."+s.hex().upper()+"."+h.hex().upper())')"

# ── Variables ──────────────────────────────────────────────────────────────────
ISO_NAME="$(pwd)/Cloneur-Disque-v1.0-64bits.iso"
WORK_DIR="$(pwd)/debian-live-build"
# code/           : mode LIVE (cle USB) — panneau Administration en ACCES LIBRE,
#                   sans mot de passe (usage rapide sur poste de confiance).
# code_installer/ : mode INSTALLE (borne definitive) — panneau Administration
#                   PROTEGE PAR MOT DE PASSE (défini au premier accès admin).
# Les deux dossiers contiennent le même jeu de fichiers (main.py, gui_interface.py,
# clone.py, port_detector.py, config_manager.py, log_handler.py, utils.py) et ne
# diffèrent que par admin_interface.py.
PROJECT_DIR="$(pwd)/.."   # racine du dépôt : code/, code_installer/, build-deb.sh

# Paramètres de boot communs (réutilisés dans tous les menus)
BOOT_PARAMS="boot=live components config hostname=disk-cloner username=user locales=fr_FR.UTF-8 keyboard-layouts=fr"

echo "=== Installation des dépendances ==="
sudo apt update
sudo apt install -y live-build python3 syslinux isolinux xorriso rsync

echo "=== Mise en place du workspace live-build ==="
rm -rf "$WORK_DIR"
mkdir -p "$WORK_DIR"
cd "$WORK_DIR"

sudo lb clean --purge || true

# ── Configuration live-build ───────────────────────────────────────────────────
# --bootloaders="syslinux,grub-efi" :
#   syslinux  → boot BIOS / legacy MBR
#   grub-efi  → boot UEFI
echo "=== Configuration live-build (Debian Trixie amd64) ==="
lb config \
  --distribution=trixie \
  --architectures=amd64 \
  --linux-packages=linux-image \
  --debian-installer=none \
  --bootappend-live="${BOOT_PARAMS}" \
  --bootloaders="syslinux,grub-efi" \
  --binary-images=iso-hybrid

# ── Dépôts ─────────────────────────────────────────────────────────────────────
mkdir -p config/archives
cat << 'EOF' > config/archives/debian.list.chroot
deb http://deb.debian.org/debian trixie main contrib non-free non-free-firmware
deb-src http://deb.debian.org/debian trixie main contrib non-free non-free-firmware
deb http://security.debian.org/debian-security trixie-security main contrib non-free non-free-firmware
deb-src http://security.debian.org/debian-security trixie-security main contrib non-free non-free-firmware
EOF

# ── Paquets ────────────────────────────────────────────────────────────────────
# ntfs-3g et cryptsetup ne sont pas nécessaires (le cloneur clone des disques
# bruts en dd, sans formater ni chiffrer). En revanche parted et dosfstools
# SONT nécessaires : ce n'est pas l'application de clonage qui les utilise,
# mais install-to-disk.sh (partitionnement/formatage du disque INTERNE de la
# borne elle-même lors de l'installation définitive).
echo "=== Déclaration des paquets ==="
mkdir -p config/package-lists/
cat << 'EOF' > config/package-lists/custom.list.chroot
coreutils
diffutils
util-linux
parted
dosfstools
udev
pciutils
usbutils
acpi
sudo
rsync
python3
python3-tk
grub-common
grub-pc-bin
grub-efi-amd64-bin
grub-pc
os-prober
whiptail
firmware-linux-free
firmware-linux-nonfree
xorg
xserver-xorg-video-all
xserver-xorg-video-intel
xserver-xorg-video-ati
xserver-xorg-video-nouveau
xserver-xorg-video-vesa
xserver-xorg-video-fbdev
xserver-xorg-input-all
openbox
lightdm
xterm
xfce4-session
xfwm4
live-boot
live-config
live-tools
squashfs-tools
console-setup
keyboard-configuration
systemd
evince
network-manager
EOF

# ── Locale française AZERTY ────────────────────────────────────────────────────
echo "=== Configuration AZERTY fr_FR ==="
mkdir -p config/includes.chroot/etc/default/

cat << 'EOF' > config/includes.chroot/etc/default/locale
LANG=fr_FR.UTF-8
LC_ALL=fr_FR.UTF-8
EOF

cat << 'EOF' > config/includes.chroot/etc/default/keyboard
XKBMODEL="pc105"
XKBLAYOUT="fr"
XKBVARIANT="azerty"
XKBOPTIONS=""
EOF

cat << 'EOF' > config/includes.chroot/etc/default/console-setup
ACTIVE_CONSOLES="/dev/tty[1-6]"
CHARMAP="UTF-8"
CODESET="Lat15"
XKBLAYOUT="fr"
XKBVARIANT="azerty"
EOF

# ── Anti-veille ────────────────────────────────────────────────────────────────
echo "=== Désactivation de la mise en veille ==="
mkdir -p config/includes.chroot/etc/systemd/logind.conf.d/
cat << 'EOF' > config/includes.chroot/etc/systemd/logind.conf.d/no-suspend.conf
[Login]
HandleSuspendKey=ignore
HandleHibernateKey=ignore
HandleLidSwitch=ignore
HandleLidSwitchExternalPower=ignore
HandleLidSwitchDocked=ignore
IdleAction=ignore
EOF

mkdir -p config/includes.chroot/etc/systemd/sleep.conf.d/
cat << 'EOF' > config/includes.chroot/etc/systemd/sleep.conf.d/no-sleep.conf
[Sleep]
AllowSuspend=no
AllowHibernation=no
AllowSuspendThenHibernate=no
AllowHybridSleep=no
EOF

for target in sleep suspend hibernate hybrid-sleep; do
  mkdir -p "config/includes.chroot/etc/systemd/system/${target}.target.d/"
  cat << EOF > "config/includes.chroot/etc/systemd/system/${target}.target.d/override.conf"
[Unit]
ConditionPathExists=/dev/null
EOF
done

mkdir -p config/includes.chroot/etc/X11/xorg.conf.d/
cat << 'EOF' > config/includes.chroot/etc/X11/xorg.conf.d/10-monitor.conf
Section "ServerFlags"
  Option "DontVTSwitch" "true"
  Option "DontZap" "true"
  Option "BlankTime" "0"
  Option "StandbyTime" "0"
  Option "SuspendTime" "0"
  Option "OffTime" "0"
EndSection
Section "Monitor"
  Identifier "LVDS0"
  Option "DPMS" "false"
EndSection
EOF

# ── Aucune console texte (Ctrl+Alt+Fx, port série, shell de débogage) ─────────
mkdir -p config/includes.chroot/etc/systemd/system/
for unit in getty@.service autovt@.service serial-getty@.service \
            console-getty.service container-getty@.service debug-shell.service; do
    ln -sf /dev/null "config/includes.chroot/etc/systemd/system/${unit}"
done

# ── Code du cloneur (paquet .deb) ─────────────────────────────────────────────
# live-build installe les .deb de config/packages.chroot/ et leurs dépendances
echo "=== Construction du paquet disk-cloner ==="
mkdir -p config/packages.chroot/
bash "${PROJECT_DIR}/build-deb.sh" "${WORK_DIR}/config/packages.chroot"

# Accueille les scripts de session et d'installation écrits plus bas
mkdir -p config/includes.chroot/usr/local/bin/

mkdir -p config/includes.chroot/var/log/disk_cloner/pdf/
mkdir -p config/includes.chroot/etc/disk_cloner/

# ── Sudo ──────────────────────────────────────────────────────────────────────
mkdir -p config/includes.chroot/etc/sudoers.d/
echo "user ALL=(ALL) NOPASSWD: ALL" > config/includes.chroot/etc/sudoers.d/passwordless
chmod 0440 config/includes.chroot/etc/sudoers.d/passwordless

# ── udev USB ──────────────────────────────────────────────────────────────────
mkdir -p config/includes.chroot/etc/udev/rules.d/
cat << 'EOF' > config/includes.chroot/etc/udev/rules.d/usb-flash.rules
ATTR{queue/rotational}=="0", GOTO="skip"
ATTRS{queue_type}!="none", GOTO="skip"
ATTR{removable}=="1", SUBSYSTEM=="block", SUBSYSTEMS=="usb", ACTION=="add", ATTR{queue/rotational}="0"
LABEL="skip"
EOF

# ════════════════════════════════════════════════════════════════════════════════
# SESSION OPENBOX – dispatcher live / installer
# ════════════════════════════════════════════════════════════════════════════════
echo "=== Configuration OpenBox kiosque ==="

mkdir -p config/includes.chroot/etc/xdg/openbox/
cat << 'EOF' > config/includes.chroot/etc/xdg/openbox/rc.xml
<?xml version="1.0" encoding="UTF-8"?>
<openbox_config xmlns="http://openbox.org/3.4/rc"
                xmlns:xi="http://www.w3.org/2001/XInclude">
  <applications>
    <!-- Pas de fullscreen/maximized global : la fenetre principale gere
         elle-meme son plein ecran ; les fenetres secondaires (pop-ups)
         conservent ainsi leur taille naturelle. -->
  </applications>
  <keyboard>
    <keybind key="A-F4"><action name="Close"/></keybind>
  </keyboard>
</openbox_config>
EOF

# Script dispatcher : LightDM appelle toujours ce script.
# Il lit /proc/cmdline pour choisir live ou installateur.
cat << 'WRAPPEREOF' > config/includes.chroot/usr/local/bin/install-wrapper.sh
#!/bin/bash
# Encapsule install-to-disk.sh pour ne JAMAIS refermer silencieusement le
# terminal : que l'installation réussisse ou échoue, un message clair reste
# affiché et attend une touche avant de revenir à l'écran de démarrage.
sudo /usr/local/bin/install-to-disk.sh
ec=$?
echo
if [ "$ec" -eq 0 ]; then
    echo "--- Script d'installation terminé normalement ---"
    echo "(si le système ne redémarre pas de lui-même dans les secondes qui"
    echo " suivent, l'installation a probablement été annulée par l'utilisateur)"
else
    echo "--- ÉCHEC DE L'INSTALLATION (code retour : $ec) ---"
    echo "Aucun système n'a été installé/finalisé sur le disque cible."
fi
echo "Fermez cette fenêtre (ou appuyez sur Entrée) pour revenir à l'écran de démarrage."
read -p "Appuyez sur Entrée pour continuer..." _
WRAPPEREOF
chmod +x config/includes.chroot/usr/local/bin/install-wrapper.sh

cat << 'EOF' > config/includes.chroot/usr/local/bin/cloner-session-live.sh
#!/bin/bash
xset s off -dpms 2>/dev/null || true
xset s noblank   2>/dev/null || true
openbox &
sleep 1

if grep -q "installer=1" /proc/cmdline; then
    xterm -title "Cloneur de disque - Installateur" -fa "Monospace" -fs 12 \
          -e /usr/local/bin/install-wrapper.sh
fi

# Kiosque : l'application est relancée si elle se ferme, la session ne se termine pas
while true; do
    sudo /usr/bin/disk-cloner
    sleep 1
done
EOF
chmod +x config/includes.chroot/usr/local/bin/cloner-session-live.sh

mkdir -p config/includes.chroot/usr/share/xsessions/
cat << 'EOF' > config/includes.chroot/usr/share/xsessions/DiskCloner-live.desktop
[Desktop Entry]
Name=Cloneur de disque - Live
Comment=Borne de clonage (mode live)
Exec=/usr/local/bin/cloner-session-live.sh
Type=Application
EOF

# ════════════════════════════════════════════════════════════════════════════════
# SESSION XFCE – système installé
# ════════════════════════════════════════════════════════════════════════════════
echo "=== Configuration XFCE kiosque (installer) ==="

cat << 'EOF' > config/includes.chroot/usr/local/bin/cloner-session-installer.sh
#!/bin/bash
xset s off -dpms 2>/dev/null || true
xset s noblank   2>/dev/null || true
xfwm4 --compositor=off &
sleep 1
while true; do
    sudo /usr/bin/disk-cloner-installer
    sleep 1
done
EOF
chmod +x config/includes.chroot/usr/local/bin/cloner-session-installer.sh

cat << 'EOF' > config/includes.chroot/usr/share/xsessions/DiskCloner-installer.desktop
[Desktop Entry]
Name=Cloneur de disque - Borne installee
Comment=Borne de clonage (mode installe, kiosque XFCE)
Exec=/usr/local/bin/cloner-session-installer.sh
Type=Application
EOF

# ── LightDM autologin ─────────────────────────────────────────────────────────
mkdir -p config/includes.chroot/etc/lightdm/lightdm.conf.d/
cat << 'EOF' > config/includes.chroot/etc/lightdm/lightdm.conf.d/50-autologin.conf
[Seat:*]
autologin-user=user
autologin-session=DiskCloner-live
autologin-user-timeout=0
EOF

mkdir -p config/includes.chroot/etc/skel/
cat << 'EOF' > config/includes.chroot/etc/skel/.dmrc
[Desktop]
Session=DiskCloner-live
EOF

cat << 'EOF' > config/includes.chroot/etc/skel/.bashrc
if [ -f /etc/bashrc ]; then . /etc/bashrc; fi
echo "Borne de clonage de disque (64-bit)"
echo "  sudo disk-cloner   -> lance l'interface de clonage"
EOF

# ════════════════════════════════════════════════════════════════════════════════
# SCRIPT D'INSTALLATION SUR DISQUE
# ════════════════════════════════════════════════════════════════════════════════
echo "=== Ecriture du script d'installation ==="
# Empreinte reprise par l'installateur
mkdir -p config/includes.chroot/etc
echo "$GRUB_PWHASH" > config/includes.chroot/etc/kiosk-grub.pwhash

cat << 'INSTALLER' > config/includes.chroot/usr/local/bin/install-to-disk.sh
#!/bin/bash
set -e

TITLE="Cloneur de disque - Installation"
TARGET_MNT="/mnt/target"

# En cas d'échec d'une commande quelconque (parted, mkfs, rsync, chroot,
# grub-install...), affiche clairement l'étape en cause au lieu de laisser
# le script s'arrêter silencieusement (ce qui, auparavant, refermait juste
# le terminal et ramenait à l'écran de connexion sans aucune explication,
# en laissant croire à tort qu'une installation avait eu lieu).
_on_error() {
    local exit_code=$?
    local failed_cmd="$BASH_COMMAND"
    whiptail --title "$TITLE" --msgbox \
"ÉCHEC DE L'INSTALLATION

Commande en échec :
  $failed_cmd

Code de retour : $exit_code

AUCUN système n'a été installé sur le disque cible (ou l'installation
est incomplète) : ne redémarrez pas en pensant que la borne est prête,
recommencez l'installation. Fermez cette fenêtre pour revenir au menu." \
18 76
    exit "$exit_code"
}
trap _on_error ERR

part() {
    case "$1" in
        *nvme*|*mmcblk*) echo "${1}p${2}" ;;
        *)               echo "${1}${2}"  ;;
    esac
}

DISKS=$(lsblk -d -o NAME,SIZE,MODEL -n | grep -v "^loop" || true)
if [ -z "$DISKS" ]; then
    whiptail --title "$TITLE" --msgbox "Aucun disque detecte." 8 50
    exit 1
fi

MENU_ARGS=()
while IFS= read -r line; do
    name=$(echo "$line" | awk '{print $1}')
    rest=$(echo "$line" | awk '{$1=""; print $0}' | xargs)
    MENU_ARGS+=("/dev/$name" "$rest")
done <<< "$DISKS"

TARGET=$(whiptail --title "$TITLE" --menu \
    "Choisir le disque d'installation - TOUTES LES DONNEES SERONT EFFACEES" \
    20 70 10 \
    "${MENU_ARGS[@]}" \
    3>&1 1>&2 2>&3) || { echo "Installation annulee."; exit 0; }

whiptail --title "$TITLE" --yesno \
"AVERTISSEMENT FINAL

Toutes les donnees sur $TARGET seront definitivement effacees.
Le systeme sera configure en borne de clonage (kiosque XFCE).

ATTENTION : ce disque devient le disque SYSTEME de la borne. Ce n'est
PAS un port de clonage source/destination (ceux-ci se configurent
ensuite depuis le panneau Administration de l'application).

Confirmer l'installation ?" \
14 70 || { echo "Installation annulee."; exit 0; }

UEFI=0
[ -d /sys/firmware/efi ] && UEFI=1

whiptail --title "$TITLE" --infobox "Partitionnement de $TARGET..." 5 56
wipefs -a "$TARGET"

if [ "$UEFI" -eq 1 ]; then
    parted -s "$TARGET" mklabel gpt
    parted -s "$TARGET" mkpart ESP  fat32 1MiB 513MiB
    parted -s "$TARGET" set 1 esp on
    parted -s "$TARGET" mkpart root ext4 513MiB 100%
    EFI_PART="$(part "$TARGET" 1)"
    ROOT_PART="$(part "$TARGET" 2)"
else
    parted -s "$TARGET" mklabel msdos
    parted -s "$TARGET" mkpart primary ext4 1MiB 100%
    parted -s "$TARGET" set 1 boot on
    ROOT_PART="$(part "$TARGET" 1)"
fi

whiptail --title "$TITLE" --infobox "Formatage des partitions..." 5 50
mkfs.ext4 -F "$ROOT_PART"
[ "$UEFI" -eq 1 ] && mkfs.fat -F32 "$EFI_PART"

whiptail --title "$TITLE" --infobox "Montage du systeme de fichiers cible..." 5 56
mkdir -p "$TARGET_MNT"
mount "$ROOT_PART" "$TARGET_MNT"
[ "$UEFI" -eq 1 ] && { mkdir -p "$TARGET_MNT/boot/efi"; mount "$EFI_PART" "$TARGET_MNT/boot/efi"; }

whiptail --title "$TITLE" --infobox "Copie du systeme (quelques minutes)..." 5 60
rsync -aHAX \
    --exclude=/proc   --exclude=/sys    --exclude=/dev  \
    --exclude=/run    --exclude=/mnt    --exclude=/media \
    --exclude=/tmp    --exclude=/live   \
    / "$TARGET_MNT"/

mkdir -p "$TARGET_MNT"/{proc,sys,dev,run,mnt,media,tmp}
chmod 1777 "$TARGET_MNT/tmp"

# Marqueur lu par /usr/bin/disk-cloner pour utiliser code_installer
mkdir -p "$TARGET_MNT/etc/disk_cloner/"
touch "$TARGET_MNT/etc/disk_cloner/installed"

ROOT_UUID=$(blkid -s UUID -o value "$ROOT_PART")
{
    echo "UUID=$ROOT_UUID  /          ext4  errors=remount-ro  0  1"
    if [ "$UEFI" -eq 1 ]; then
        EFI_UUID=$(blkid -s UUID -o value "$EFI_PART")
        echo "UUID=$EFI_UUID  /boot/efi  vfat  umask=0077         0  1"
    fi
    echo "tmpfs  /tmp  tmpfs  defaults,nosuid,nodev  0  0"
} > "$TARGET_MNT/etc/fstab"

for svc in live-boot live-config live-tools; do
    chroot "$TARGET_MNT" systemctl mask "$svc" 2>/dev/null || true
done
rm -f "$TARGET_MNT/etc/live/boot.conf" 2>/dev/null || true

cat > "$TARGET_MNT/etc/lightdm/lightdm.conf.d/50-autologin.conf" << 'LIGHTDM_EOF'
[Seat:*]
autologin-user=user
autologin-session=DiskCloner-installer
autologin-user-timeout=0
LIGHTDM_EOF

cat > "$TARGET_MNT/etc/skel/.dmrc" << 'DMRC_EOF'
[Desktop]
Session=DiskCloner-installer
DMRC_EOF

[ -f "$TARGET_MNT/home/user/.dmrc" ] && \
cat > "$TARGET_MNT/home/user/.dmrc" << 'DMRC_EOF'
[Desktop]
Session=DiskCloner-installer
DMRC_EOF

mkdir -p "$TARGET_MNT/var/log/disk_cloner/pdf/"
mkdir -p "$TARGET_MNT/etc/disk_cloner/"
chmod 750 "$TARGET_MNT/var/log/disk_cloner/" \
          "$TARGET_MNT/etc/disk_cloner/"

cat > "$TARGET_MNT/etc/default/grub" << 'GRUBCFG'
GRUB_DEFAULT=0
GRUB_TIMEOUT=3
GRUB_DISABLE_RECOVERY=true
GRUB_DISTRIBUTOR="Cloneur de disque - Borne autonome"
GRUB_CMDLINE_LINUX_DEFAULT="quiet splash"
GRUB_CMDLINE_LINUX=""
GRUBCFG

cat > "$TARGET_MNT/etc/grub.d/01_password" << GPW
#!/bin/sh
cat << 'PWEOF'
set superusers="maintenance"
password_pbkdf2 maintenance $(cat "$TARGET_MNT/etc/kiosk-grub.pwhash")
PWEOF
GPW
chmod 755 "$TARGET_MNT/etc/grub.d/01_password"
# Démarrage normal sans mot de passe
sed -i 's/^CLASS="/CLASS="--unrestricted /' "$TARGET_MNT/etc/grub.d/10_linux"

whiptail --title "$TITLE" --infobox "Installation du chargeur d'amorcage..." 5 54
mount --bind /dev  "$TARGET_MNT/dev"
mount --bind /proc "$TARGET_MNT/proc"
mount --bind /sys  "$TARGET_MNT/sys"
[ "$UEFI" -eq 1 ] && \
    mount --bind /sys/firmware/efi/efivars \
                 "$TARGET_MNT/sys/firmware/efi/efivars" 2>/dev/null || true

if [ "$UEFI" -eq 1 ]; then
    chroot "$TARGET_MNT" grub-install \
        --target=x86_64-efi \
        --efi-directory=/boot/efi \
        --bootloader-id=DiskCloner \
        --recheck
else
    chroot "$TARGET_MNT" grub-install --target=i386-pc --recheck "$TARGET"
fi
chroot "$TARGET_MNT" update-grub

umount "$TARGET_MNT/sys/firmware/efi/efivars" 2>/dev/null || true
umount "$TARGET_MNT/sys"
umount "$TARGET_MNT/proc"
umount "$TARGET_MNT/dev"
[ "$UEFI" -eq 1 ] && umount "$TARGET_MNT/boot/efi"
umount "$TARGET_MNT"

whiptail --title "$TITLE" --msgbox \
"Installation terminee !

Le systeme Cloneur de disque a ete installe sur $TARGET
en mode kiosque XFCE.

Au demarrage :
  - L'interface de clonage se lance automatiquement.
  - Le panneau Administration permet de configurer les ports
    source/destination, generer les rapports PDF et gerer le systeme.

Pensez a configurer les ports source et destination depuis
le panneau Administration avant le premier clonage.

Retirez la cle USB / le CD et appuyez sur OK pour redemarrer." \
18 70

reboot
INSTALLER
chmod +x config/includes.chroot/usr/local/bin/install-to-disk.sh

# ════════════════════════════════════════════════════════════════════════════════
# MENUS DE BOOT
#
# PROBLEME RACINE (résolu ici) :
#   Les machines UEFI ignorent syslinux/isolinux et bootent directement via
#   le binaire GRUB EFI présent dans la partition EFI de l'ISO. Le GRUB
#   génère son propre grub.cfg avec "Live system (amd64)" — nos patches
#   syslinux précédents ne le touchaient pas du tout.
#
# SOLUTION :
#   1. --bootloaders="syslinux,grub-efi" : live-build génère PROPREMENT les
#      deux bootloaders et leurs configs dans binary/
#   2. hook .hook.binary : s'exécute APRES la phase binary de live-build,
#      écrase isolinux.cfg + live.cfg (BIOS) ET boot/grub/grub.cfg (UEFI)
#   3. xorriso post-build : filet de sécurité final sur l'ISO scellée,
#      patche également les deux configs
# ════════════════════════════════════════════════════════════════════════════════

echo ""
echo "=== Ecriture du hook de menu de boot ==="
mkdir -p config/hooks/normal/

cat << 'HOOK' > config/hooks/normal/9999-bootmenu.hook.binary
#!/bin/bash
# ── Hook binary – s'exécute APRÈS la génération des fichiers boot par live-build
# Patche syslinux (BIOS) ET grub (UEFI) en une seule passe.
set -e

BOOT_PARAMS="boot=live components config hostname=disk-cloner username=user locales=fr_FR.UTF-8 keyboard-layouts=fr"

# ── 1. Syslinux / isolinux (BIOS legacy) ─────────────────────────────────────
write_syslinux() {
    local DIR="$1"
    [ -d "$DIR" ] || return 0
    cat > "$DIR/isolinux.cfg" << SYSLINUX
UI vesamenu.c32
DEFAULT live
TIMEOUT 150
PROMPT 0
NOESCAPE 1
ALLOWOPTIONS 0

MENU TITLE Cloneur de disque v1.0 (64-bit) - Menu de demarrage

LABEL live
  MENU LABEL > Demarrer en mode Live (OpenBox kiosque)
  MENU DEFAULT
  KERNEL /live/vmlinuz
  APPEND initrd=/live/initrd.img ${BOOT_PARAMS}

LABEL install
  MENU LABEL > Installer la borne sur le disque dur
  KERNEL /live/vmlinuz
  APPEND initrd=/live/initrd.img ${BOOT_PARAMS} installer=1

LABEL live-safe
  MENU LABEL > Demarrer en mode Live - Sans echec (nomodeset)
  KERNEL /live/vmlinuz
  APPEND initrd=/live/initrd.img ${BOOT_PARAMS} nomodeset
SYSLINUX
    # Neutralise live.cfg pour supprimer les entrées par défaut de live-build
    echo "# replaced by custom boot menu" > "$DIR/live.cfg"
    echo "[hook] syslinux patche dans $DIR"
}

for DIR in binary/isolinux binary/boot/isolinux; do
    write_syslinux "$DIR"
done

# ── 2. GRUB EFI (UEFI) ────────────────────────────────────────────────────────
write_grub() {
    local CFG="$1"
    [ -f "$CFG" ] || { echo "[hook] $CFG absent, ignore"; return 0; }
    cat > "$CFG" << GRUBMENU
set default=0
set timeout=15
set superusers="maintenance"
password_pbkdf2 maintenance __GRUB_PWHASH__

if [ x\$feature_all_video_module = xy ]; then
  insmod all_video
fi

menuentry "Demarrer en mode Live (OpenBox kiosque)" --unrestricted {
  linux /live/vmlinuz ${BOOT_PARAMS}
  initrd /live/initrd.img
}

menuentry "Installer la borne sur le disque dur" --unrestricted {
  linux /live/vmlinuz ${BOOT_PARAMS} installer=1
  initrd /live/initrd.img
}

menuentry "Demarrer en mode Live - Sans echec (nomodeset)" --unrestricted {
  linux /live/vmlinuz ${BOOT_PARAMS} nomodeset
  initrd /live/initrd.img
}
GRUBMENU
    echo "[hook] grub patche dans $CFG"
}

for CFG in binary/boot/grub/grub.cfg \
           binary/EFI/boot/grub.cfg  \
           binary/boot/grub/x86_64-efi/grub.cfg; do
    write_grub "$CFG"
done
HOOK
chmod +x config/hooks/normal/9999-bootmenu.hook.binary
sed -i "s|__GRUB_PWHASH__|$GRUB_PWHASH|g" config/hooks/normal/9999-bootmenu.hook.binary

echo "  --> hook 9999-bootmenu.hook.binary ecrit"

# ════════════════════════════════════════════════════════════════════════════════
# BUILD ISO
# ════════════════════════════════════════════════════════════════════════════════
echo ""
echo "=== Construction de l'ISO (plusieurs minutes)... ==="
sudo lb build

# ════════════════════════════════════════════════════════════════════════════════
# PATCH POST-BUILD VIA XORRISO (filet de sécurité)
# Patche isolinux.cfg, live.cfg ET grub.cfg dans l'ISO finale scellée.
# ════════════════════════════════════════════════════════════════════════════════
echo ""
echo "=== Patch post-build via xorriso ==="

BUILT_ISO=""
if   [ -f "live-image-amd64.hybrid.iso" ]; then BUILT_ISO="live-image-amd64.hybrid.iso"
elif [ -f "live-image-amd64.iso" ];        then BUILT_ISO="live-image-amd64.iso"
else
    echo "ERREUR : ISO introuvable apres lb build"
    ls -lh ./*.iso 2>/dev/null || true
    exit 1
fi
echo "ISO source : $BUILT_ISO ($(du -h "$BUILT_ISO" | cut -f1))"

PATCH_DIR=$(mktemp -d)
trap 'rm -rf "$PATCH_DIR"' EXIT

BOOT_PARAMS="boot=live components config hostname=disk-cloner username=user locales=fr_FR.UTF-8 keyboard-layouts=fr"

# ── Génération des fichiers de remplacement ────────────────────────────────────
cat > "$PATCH_DIR/isolinux.cfg" << SYSLINUX
UI vesamenu.c32
DEFAULT live
TIMEOUT 150
PROMPT 0
NOESCAPE 1
ALLOWOPTIONS 0

MENU TITLE Cloneur de disque v1.0 (64-bit) - Menu de demarrage

LABEL live
  MENU LABEL > Demarrer en mode Live (OpenBox kiosque)
  MENU DEFAULT
  KERNEL /live/vmlinuz
  APPEND initrd=/live/initrd.img ${BOOT_PARAMS}

LABEL install
  MENU LABEL > Installer la borne sur le disque dur
  KERNEL /live/vmlinuz
  APPEND initrd=/live/initrd.img ${BOOT_PARAMS} installer=1

LABEL live-safe
  MENU LABEL > Demarrer en mode Live - Sans echec (nomodeset)
  KERNEL /live/vmlinuz
  APPEND initrd=/live/initrd.img ${BOOT_PARAMS} nomodeset
SYSLINUX

echo "# replaced by custom boot menu" > "$PATCH_DIR/live.cfg"

cat > "$PATCH_DIR/grub.cfg" << GRUBMENU
set default=0
set timeout=15
set superusers="maintenance"
password_pbkdf2 maintenance ${GRUB_PWHASH}

if [ x\$feature_all_video_module = xy ]; then
  insmod all_video
fi

menuentry "Demarrer en mode Live (OpenBox kiosque)" --unrestricted {
  linux /live/vmlinuz ${BOOT_PARAMS}
  initrd /live/initrd.img
}

menuentry "Installer la borne sur le disque dur" --unrestricted {
  linux /live/vmlinuz ${BOOT_PARAMS} installer=1
  initrd /live/initrd.img
}

menuentry "Demarrer en mode Live - Sans echec (nomodeset)" --unrestricted {
  linux /live/vmlinuz ${BOOT_PARAMS} nomodeset
  initrd /live/initrd.img
}
GRUBMENU

# ── Inventaire des fichiers dans l'ISO ────────────────────────────────────────
echo "Inspection de l'ISO..."
ISO_FILES=$(xorriso -indev "$BUILT_ISO" -find / -type f 2>/dev/null | grep '^/' || true)

ISO_ISOL_CFG=$(echo "$ISO_FILES" | grep -i 'isolinux\.cfg$' | head -1)
ISO_LIVE_CFG=$(echo "$ISO_FILES" | grep -i '/isolinux/live\.cfg$' | head -1)
ISO_GRUB_CFG=$(echo "$ISO_FILES" | grep -i 'boot/grub/grub\.cfg$' | head -1)

[ -z "$ISO_ISOL_CFG" ] && ISO_ISOL_CFG="/isolinux/isolinux.cfg"
[ -z "$ISO_LIVE_CFG" ] && ISO_LIVE_CFG="/isolinux/live.cfg"
[ -z "$ISO_GRUB_CFG" ] && ISO_GRUB_CFG="/boot/grub/grub.cfg"

echo "  isolinux.cfg : $ISO_ISOL_CFG"
echo "  live.cfg     : $ISO_LIVE_CFG"
echo "  grub.cfg     : $ISO_GRUB_CFG"

# ── Application du patch ───────────────────────────────────────────────────────
PATCHED_ISO="$PATCH_DIR/patched.iso"
echo "Application du patch xorriso..."

xorriso \
    -indev  "$BUILT_ISO" \
    -outdev "$PATCHED_ISO" \
    -boot_image any replay \
    -map "$PATCH_DIR/isolinux.cfg" "$ISO_ISOL_CFG" \
    -map "$PATCH_DIR/live.cfg"     "$ISO_LIVE_CFG" \
    -map "$PATCH_DIR/grub.cfg"     "$ISO_GRUB_CFG"

# ── Vérification ──────────────────────────────────────────────────────────────
ORIG_SIZE=$(stat -c%s "$BUILT_ISO")
PATCH_SIZE=$(stat -c%s "$PATCHED_ISO" 2>/dev/null || echo 0)

if [ "$PATCH_SIZE" -lt $(( ORIG_SIZE / 2 )) ]; then
    echo "ERREUR : ISO patchee anormalement petite ($PATCH_SIZE vs $ORIG_SIZE octets)"
    exit 1
fi
echo "Taille : $ORIG_SIZE -> $PATCH_SIZE octets"

# Vérification grub.cfg
VERIFY_GRUB="$PATCH_DIR/verify_grub.cfg"
xorriso -indev "$PATCHED_ISO" -osirrox on \
    -extract "$ISO_GRUB_CFG" "$VERIFY_GRUB" 2>/dev/null || true
if [ -f "$VERIFY_GRUB" ] && grep -q "installer=1" "$VERIFY_GRUB"; then
    echo "  --> grub.cfg : entree installer=1 confirmee"
else
    echo "  [!] grub.cfg : entree installer=1 non trouvee (le hook binary suffit)"
fi

# Vérification isolinux.cfg
VERIFY_ISOL="$PATCH_DIR/verify_isolinux.cfg"
xorriso -indev "$PATCHED_ISO" -osirrox on \
    -extract "$ISO_ISOL_CFG" "$VERIFY_ISOL" 2>/dev/null || true
if [ -f "$VERIFY_ISOL" ] && grep -q "installer=1" "$VERIFY_ISOL"; then
    echo "  --> isolinux.cfg : entree installer=1 confirmee"
else
    echo "  [!] isolinux.cfg : entree installer=1 non trouvee (le hook binary suffit)"
fi

mv "$PATCHED_ISO" "$BUILT_ISO"
echo "=== Patch xorriso applique ==="

# ── Finalisation ───────────────────────────────────────────────────────────────
if   [ -f "live-image-amd64.hybrid.iso" ]; then mv "live-image-amd64.hybrid.iso" "$ISO_NAME"
elif [ -f "live-image-amd64.iso" ];        then mv "live-image-amd64.iso"        "$ISO_NAME"
else echo "ERREUR : ISO introuvable pour le renommage final"; exit 1
fi

sudo lb clean
echo ""
echo "╔══════════════════════════════════════════════════════════════╗"
echo "║  ISO creee : $ISO_NAME"
echo "║"
echo "║  Menu de demarrage (BIOS syslinux ET UEFI GRUB) :"
echo "║    1. Live       --> OpenBox kiosque  (code/)"
echo "║    2. Installer  --> Copie sur disque + XFCE kiosque"
echo "║    3. Live Safe  --> Live + nomodeset"
echo "║"
echo "║  Pensez a configurer les ports source/destination depuis le"
echo "║  panneau Administration au premier lancement."
echo "╚══════════════════════════════════════════════════════════════╝"