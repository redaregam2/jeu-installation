#!/bin/bash
# Sauvegarde des données du jeu : comptes, album photo, questions proposées, bugs.
#  1. une archive datée sur le serveur (/var/backups/jeu-saint-cere, les 14 dernières)
#  2. une copie dans le dépôt GitHub privé jeu-saint-cere-sauvegardes (avec tout l'historique : on peut revenir à n'importe quel jour)
set -uo pipefail
CFG="${JEU_CFG:-/usr/local/lib/jeu-saint-cere/config}"; . "$CFG"
ETAT="${JEU_ETAT:-/opt/jeu-saint-cere/etat}"
LOC="${JEU_LOC:-/var/backups/jeu-saint-cere}"
B="${JEU_BDIR:-/opt/jeu-saint-cere-sauvegardes}"
LOG="${JEU_SLOG:-/var/log/jeu-saint-cere-sauvegarde.log}"
LOCK="${JEU_SLOCK:-/run/jeu-sauv.lock}"
exec 9>"$LOCK"; flock -n 9 || exit 0
mkdir -p "$ETAT" "$LOC"
[ -z "${JEU_SSH_OFF:-}" ] && export GIT_SSH_COMMAND="ssh -i /root/.ssh/jeu_sauv -o IdentitiesOnly=yes -o StrictHostKeyChecking=accept-new -o UserKnownHostsFile=/root/.ssh/known_hosts_github -o ConnectTimeout=15 -o BatchMode=yes"
now() { date +%s%3N; }
etat() {   # etat <code> <texte> <github: ok|attente|erreur>
  printf '{"etat":"%s","texte":"%s","github":"%s","locales":%s,"taille":"%s","at":%s}\n' "$1" "$(printf '%s' "$2" | tr -d '"\\\r' | tr '\n' ' ' | cut -c1-200)" "$3" "${N:-0}" "${SZ:-?}" "$(now)" > "$ETAT/sauvegarde.json.tmp" && mv "$ETAT/sauvegarde.json.tmp" "$ETAT/sauvegarde.json"
}
if [ -f "$LOG" ] && [ "$(stat -c%s "$LOG")" -gt 1000000 ]; then tail -c 500000 "$LOG" > "$LOG.tmp" && mv "$LOG.tmp" "$LOG"; fi
VOL="${JEU_VOL:-$(docker volume inspect jeu-saint-cere-data -f '{{.Mountpoint}}' 2>/dev/null || true)}"
if [ -z "$VOL" ] || [ ! -d "$VOL" ]; then etat erreur "Données du jeu introuvables (volume Docker jeu-saint-cere-data)." erreur; exit 1; fi
F="$LOC/donnees-$(date +%F).tar.gz"
if ! tar czf "$F.tmp" -C "$VOL" --exclude='*.tmp' --exclude='.sauvegarde-demandee' . 2>>"$LOG"; then rm -f "$F.tmp"; etat erreur "L'archive sur le serveur a échoué (disque plein ?)." erreur; exit 1; fi
mv "$F.tmp" "$F"
ls -1t "$LOC"/donnees-*.tar.gz 2>/dev/null | tail -n +15 | xargs -r rm -f
N="$(ls -1 "$LOC"/donnees-*.tar.gz 2>/dev/null | wc -l)"; SZ="$(du -sh "$F" | cut -f1)"

if [ ! -d "$B/.git" ]; then
  rm -rf "$B"
  if ! git clone -q "$REPO_SAUV" "$B" >>"$LOG" 2>&1; then rm -rf "$B"; etat ok "Copie sur le serveur faite. Copie sur GitHub : en attente de la clé du dépôt jeu-saint-cere-sauvegardes." attente; exit 0; fi
fi
cd "$B" || exit 1
git config user.name "Sauvegarde du VPS"; git config user.email "sauvegarde@aderabi.fr"
if ! rsync -a --delete --include='accounts.json' --include='questions.json' --include='bugs.json' --include='album/***' --include='qphotos/***' --exclude='*' "$VOL"/ "$B"/ >>"$LOG" 2>&1; then
  etat ok "Copie sur le serveur faite. La copie vers GitHub n'a pas pu être préparée (voir $LOG)." erreur; exit 1
fi
[ -f LISEZMOI.md ] || printf '# Sauvegardes de « Tous chez Maury ! »\n\nCopie automatique (chaque nuit) des données du jeu en ligne : comptes (codes chiffrés), album photo, questions proposées, journal des bugs.\nChaque sauvegarde est un commit : on peut revenir à n importe quel jour.\n' > LISEZMOI.md
git add -A
git diff --cached --quiet || git commit -qm "Sauvegarde du $(date '+%d/%m/%Y à %H:%M')" >>"$LOG" 2>&1
if git push -q origin HEAD:main >>"$LOG" 2>&1; then etat ok "Copie sur le serveur et sur GitHub faites." ok
elif tail -5 "$LOG" | grep -qi "denied\|not allowed\|write access"; then etat ok "Copie sur le serveur faite. GitHub refuse l'écriture : coche « Allow write access » sur la clé du dépôt de sauvegardes." erreur
else etat ok "Copie sur le serveur faite. L'envoi sur GitHub a échoué, nouvel essai plus tard." erreur; fi
