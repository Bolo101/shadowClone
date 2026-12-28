# Construction de l'ISO de shadowClone (à lancer depuis la racine)
# sudo seulement si l'on n'est pas déjà root
SUDO := $(if $(filter 0,$(shell id -u)),,sudo)

.PHONY: all clean help

all:
	cd iso && $(SUDO) bash forgeIso.sh

clean:
	$(SUDO) rm -rf iso/debian-live-build

help:
	@echo "make        ISO 64 bits"
	@echo "make clean  supprime le dossier de construction"

.DEFAULT:
	@echo "Commande inconnue : '$@'"
	@$(MAKE) help
	@false