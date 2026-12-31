# shadowClone : cloneur de disque

Borne de clonage bit-à-bit d’un disque USB vers un autre (Debian 13).

## Principe de fonctionnement

Le clone est la copie exacte du disque : système, logiciels, fichiers et partitions, octet par octet.

```mermaid
flowchart LR
    S[Disque branché sur le port SOURCE] -->|dd| D[Disque branché sur le port DESTINATION]
    D -.option.-> V[Vérification par comparaison]
```

- **Des ports, pas des lettres.** L’administrateur désigne une fois le port physique « source » et le port « destination ». L’outil les reconnaît par leur identifiant udev (`ID_PATH`), même si `/dev/sdX` change. Seuls les disques USB sont proposés.
- **Copie exacte.** `dd` copie les blocs entiers puis le reliquat, et n’écrit jamais au-delà de la taille de la source.
- **Secteurs illisibles.** Ils sont remplacés par des zéros (jusqu’à un bloc entier) et le clonage est signalé en échec. Pour un disque très abîmé, préférez `ddrescue`.

## Comment utiliser l’outil

### Réglage initial (administrateur)
1. Ouvrez **Administration**.
2. **Détecter / reconfigurer le port source** : suivez les instructions de débranchement puis de branchement.
3. Faites de même pour le port **destination**.
4. Au besoin, réglez la taille de bloc et la **vérification après clonage**.

### Cloner un disque
1. Branchez le disque à copier sur le port **source**.
2. Branchez un disque au moins aussi grand sur le port **destination**. **Tout son contenu sera effacé.**
3. Cliquez sur **Démarrer le clonage**, confirmez et tapez `EFFACER`.
4. Suivez la progression. **Annuler** interrompt l’opération : la destination est alors inutilisable en l’état.
5. Attendez le message de fin avant de débrancher.

## Deux variantes

| | `code/` (live) | `code_installer/` (installé) |
|---|---|---|
| Administration | Accès libre | Protégée par mot de passe |
| Premier accès | — | `0000`, à remplacer immédiatement |

## Installation

### Par l’ISO (recommandé)

#### A construire
```bash
git clone https://github.com/Bolo101/shadowClone.git
cd shadowClone
```

```bash
make          # depuis la racine du dépôt
make clean    # supprime le dossier de construction
```
```bash
# /dev/sdX : la clé USB (vérifiez avec lsblk, son contenu sera effacé)
sudo dd if=Cloneur-Disque-v1.0-64bits.iso of=/dev/sdX bs=4M status=progress conv=fsync
```

#### À télécharger

[**Télécharger Cloneur-Disque-v1.0-64bits.iso**](https://archive.org/download/Bolo101softwares/Cloneur-Disque-v1.0-64bits.iso) (archive.org)

Empreintes SHA-256 :

```text
Cloneur-Disque-v1.0-64bits.iso : 9e25aec4884424f88d30041d155850d46a693219359d7e2a8c48a6cbfaf86708
```

**Vérification.** Avant de copier une image sur une clé, vérifiez qu’elle n’a été ni altérée ni tronquée pendant le téléchargement. Lancez la commande dans le dossier où se trouve le fichier.

Sous Linux, la réponse attendue est `OK` :

```bash
echo "9e25aec4884424f88d30041d155850d46a693219359d7e2a8c48a6cbfaf86708  Cloneur-Disque-v1.0-64bits.iso" | sha256sum -c
```

Sous Windows (PowerShell), la réponse attendue est `True` :

```powershell
(Get-FileHash Cloneur-Disque-v1.0-64bits.iso -Algorithm SHA256).Hash -eq "9e25aec4884424f88d30041d155850d46a693219359d7e2a8c48a6cbfaf86708"
```

Si la vérification échoue, n’utilisez pas l’image et téléchargez-la de nouveau.

Le menu de démarrage propose le mode live, l’installation sur disque (le disque choisi est effacé) et un mode sans échec. Les images 64 bits protègent le menu GRUB : le démarrage normal est libre, mais toute modification des options demande un mot de passe aléatoire, généré à la construction et conservé nulle part.

### Par le paquet Debian
```bash
./build-deb.sh
sudo apt install ./disk-cloner_1.0_all.deb
```

| Commande | Variante |
|---|---|
| `sudo disk-cloner-installer` | Protégée (conseillée sur un système existant) |
| `sudo disk-cloner` | Live, **administration sans mot de passe** |

L’entrée du menu des applications lance la variante live. Le paquet seul n’apporte pas le mode kiosque, fourni par l’ISO.

## Journaux et matériel

Les journaux sont dans `/var/log/disk_cloner/` (rotation à 10 Mo, 10 fichiers). L’administrateur peut les exporter en PDF ou les purger. Matériel conseillé : un hub USB alimenté et deux adaptateurs USB-SATA ou NVMe.

## Structure

Le `makefile` à la racine construit l’ISO à partir de `iso/forgeIso.sh`.

| Fichier | Rôle |
|---|---|
| `gui_interface.py` | Fenêtre principale et progression |
| `admin_interface.py` | Ports, réglages, journaux, alimentation |
| `clone.py` | Copie `dd` et vérification |
| `port_detector.py`, `utils.py` | Détection des disques et des ports |
| `config_manager.py`, `secure_credentials.py` | Configuration et mot de passe |
| `log_handler.py` | Journaux et PDF |

## Licence

Copyright © Bolo101

Ce projet est un logiciel libre distribué sous la [GNU General Public License](https://www.gnu.org/licenses/gpl-3.0.fr.html), version 3 ou toute version ultérieure (`GPL-3.0-or-later`). Vous pouvez l'utiliser, l'étudier, le modifier, le redistribuer et le vendre. Toute version modifiée que vous distribuez doit rester sous la même licence, avec son code source. Ce logiciel est fourni sans aucune garantie. Voir le fichier `LICENSE`.

Les logiciels tiers conservent leur propre licence.

![GPL v3](https://www.gnu.org/graphics/gplv3-88x31.png)