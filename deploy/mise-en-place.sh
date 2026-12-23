#!/bin/bash
# « Tous chez Maury ! » : met en place, sur le VPS, la mise à jour automatique et les sauvegardes.
# Lancé tout seul par install.sh (à chaque installation, sans rien casser : il ne fait que ce qui manque ou a changé).
#  - mise à jour automatique : chaque minute, le serveur regarde le dépôt GitHub privé redaregam2/jeu-saint-cere ;
#    s'il y a une nouvelle version, il l'installe ; si elle ne répond pas, il remet la précédente tout seul.
#  - sauvegardes : chaque nuit, une copie datée des données sur le serveur (14 jours) + une copie dans le dépôt
#    GitHub privé redaregam2/jeu-saint-cere-sauvegardes (comptes, album photo, questions proposées, bugs).
#  - deux clés SSH créées ici, une par dépôt : leur partie secrète ne quitte jamais le serveur.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
LIB=/usr/local/lib/jeu-saint-cere
ETAT=/opt/jeu-saint-cere/etat
mkdir -p "$LIB" "$ETAT" /root/.ssh; chmod 700 /root/.ssh; chmod 755 "$ETAT"
need=""; command -v git >/dev/null || need="$need git"; command -v rsync >/dev/null || need="$need rsync"
if [ -n "$need" ]; then echo "Installation de :$need"; apt-get update -qq >/dev/null && DEBIAN_FRONTEND=noninteractive apt-get install -y -qq $need >/dev/null; fi
install -m 755 "$HERE/auto-maj.sh" "$LIB/auto-maj.sh"
install -m 755 "$HERE/sauvegarde.sh" "$LIB/sauvegarde.sh"
cat > "$LIB/config" <<CFG
REPO_CODE=git@github.com:redaregam2/jeu-saint-cere.git
REPO_SAUV=git@github.com:redaregam2/jeu-saint-cere-sauvegardes.git
CFG
for k in jeu_maj jeu_sauv; do [ -f "/root/.ssh/$k" ] || ssh-keygen -q -t ed25519 -N '' -C "$k@vps-aderabi" -f "/root/.ssh/$k"; done
printf '{"maj":"%s","sauvegarde":"%s"}\n' "$(cut -d' ' -f1,2 /root/.ssh/jeu_maj.pub)" "$(cut -d' ' -f1,2 /root/.ssh/jeu_sauv.pub)" > "$ETAT/cles.json"
chmod 644 "$ETAT/cles.json"

cat > /etc/systemd/system/jeu-maj.service <<UNIT
[Unit]
Description=Tous chez Maury : mise à jour automatique depuis GitHub
After=network-online.target docker.service
[Service]
Type=oneshot
ExecStart=$LIB/auto-maj.sh
UNIT
cat > /etc/systemd/system/jeu-maj.timer <<'UNIT'
[Unit]
Description=Tous chez Maury : regarde GitHub chaque minute
[Timer]
OnBootSec=1min
OnUnitActiveSec=1min
AccuracySec=5s
[Install]
WantedBy=timers.target
UNIT
cat > /etc/systemd/system/jeu-sauvegarde.service <<UNIT
[Unit]
Description=Tous chez Maury : sauvegarde des données (serveur + GitHub)
After=network-online.target docker.service
[Service]
Type=oneshot
ExecStart=$LIB/sauvegarde.sh
UNIT
cat > /etc/systemd/system/jeu-sauvegarde.timer <<'UNIT'
[Unit]
Description=Tous chez Maury : sauvegarde chaque nuit
[Timer]
OnCalendar=*-*-* 04:30:00
RandomizedDelaySec=10min
Persistent=true
[Install]
WantedBy=timers.target
UNIT
systemctl daemon-reload
systemctl enable --now jeu-maj.timer jeu-sauvegarde.timer >/dev/null 2>&1
echo "Mise à jour automatique et sauvegardes : en place."
if [ ! -f "$ETAT/version" ]; then
  echo
  echo "Dernière étape (une seule fois, possible depuis ton téléphone) : ouvre l'admin du jeu, onglet « Serveur »,"
  echo "et ajoute les 2 clés sur GitHub. Les voici aussi :"
  echo "  dépôt jeu-saint-cere (sans « Allow write access ») :"
  echo "    $(cut -d' ' -f1,2 /root/.ssh/jeu_maj.pub)"
  echo "  dépôt jeu-saint-cere-sauvegardes (AVEC « Allow write access ») :"
  echo "    $(cut -d' ' -f1,2 /root/.ssh/jeu_sauv.pub)"
fi
