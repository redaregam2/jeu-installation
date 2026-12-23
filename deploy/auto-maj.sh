#!/bin/bash
# Chaque minute : y a-t-il une nouvelle version du jeu sur GitHub ? Si oui, on l'installe ;
# si elle ne répond pas, on remet la précédente. L'état est écrit dans etat/maj.json (lu par l'admin du jeu).
set -uo pipefail
CFG="${JEU_CFG:-/usr/local/lib/jeu-saint-cere/config}"; . "$CFG"
SRC="${JEU_SRC:-/opt/jeu-saint-cere-src}"
ETAT="${JEU_ETAT:-/opt/jeu-saint-cere/etat}"
LOG="${JEU_LOG:-/var/log/jeu-saint-cere-maj.log}"
LOCK="${JEU_LOCK:-/run/jeu-maj.lock}"
exec 9>"$LOCK"; flock -n 9 || exit 0
mkdir -p "$ETAT"
[ -z "${JEU_SSH_OFF:-}" ] && export GIT_SSH_COMMAND="ssh -i /root/.ssh/jeu_maj -o IdentitiesOnly=yes -o StrictHostKeyChecking=accept-new -o UserKnownHostsFile=/root/.ssh/known_hosts_github -o ConnectTimeout=15 -o BatchMode=yes"
now() { date +%s%3N; }
clean() { tr -d '"\\\r' | tr '\n' ' ' | sed 's/ *$//' | cut -c1-160; }
etat() {   # etat <code> <texte>
  local v; v="$(cat "$ETAT/version" 2>/dev/null || true)"
  printf '{"etat":"%s","texte":"%s","version":"%s","at":%s,"verifie":%s}\n' "$1" "$(printf '%s' "$2" | clean)" "${v:0:7}" "$(cat "$ETAT/.maj_at" 2>/dev/null || echo 0)" "$(now)" > "$ETAT/maj.json.tmp" && mv "$ETAT/maj.json.tmp" "$ETAT/maj.json"
}
journal() { echo "$(date '+%F %T') $*" >> "$LOG"; }
# journal : on garde le dernier demi-mégaoctet
if [ -f "$LOG" ] && [ "$(stat -c%s "$LOG")" -gt 1000000 ]; then tail -c 500000 "$LOG" > "$LOG.tmp" && mv "$LOG.tmp" "$LOG"; fi

# sauvegarde demandée depuis l'admin (bouton), ou première copie GitHub pas encore réussie : on la lance à côté
VOL="$(docker volume inspect jeu-saint-cere-data -f '{{.Mountpoint}}' 2>/dev/null || true)"
SV="$(cat "$ETAT/sauvegarde.json" 2>/dev/null || true)"
if [ -z "${JEU_TEST:-}" ] && { [ -n "$VOL" ] && [ -f "$VOL/.sauvegarde-demandee" ] || { ! printf '%s' "$SV" | grep -q '"github":"ok"' && [ "$(( $(date +%s) - $(stat -c%Y "$ETAT/sauvegarde.json" 2>/dev/null || echo 0) ))" -gt 600 ]; }; }; then
  [ -n "$VOL" ] && rm -f "$VOL/.sauvegarde-demandee"
  setsid "$(dirname "$(readlink -f "$0")")/sauvegarde.sh" >/dev/null 2>&1 < /dev/null &
fi

ERR="$(mktemp)"
NEW="$(git ls-remote "$REPO_CODE" refs/heads/main 2>"$ERR" | cut -f1)"; RC=$?
if [ $RC -ne 0 ]; then
  if grep -qiE "could not resolve|timed out|network is unreachable|connection refused|temporary failure" "$ERR"; then etat injoignable "GitHub ne répond pas pour l'instant ; on réessaie chaque minute."
  elif grep -qiE "permission denied|repository not found|could not read from remote" "$ERR"; then etat attente-cle "GitHub refuse l'accès : ajoute la clé sur le dépôt jeu-saint-cere (ou crée le dépôt)."
  else etat injoignable "GitHub ne répond pas pour l'instant ; on réessaie chaque minute."; fi
  rm -f "$ERR"; exit 0
fi
rm -f "$ERR"
if [ -z "$NEW" ]; then etat attente-version "Le dépôt est encore vide : la première version arrive bientôt."; exit 0; fi
CUR="$(cat "$ETAT/version" 2>/dev/null || true)"; BAD="$(cat "$ETAT/echec" 2>/dev/null || true)"
TXT="$(cat "$ETAT/.texte" 2>/dev/null || echo 'À jour')"
if [ "$NEW" = "$CUR" ]; then
  if [ "$(cat "$ETAT/.dernier" 2>/dev/null)" = "retour" ]; then etat retour "$TXT"; else etat ok "$TXT"; fi; exit 0
fi
if [ "$NEW" = "$BAD" ]; then etat echec "La version ${NEW:0:7} ne démarrait pas : la précédente est restée en ligne."; exit 0; fi

if [ ! -d "$SRC/.git" ]; then rm -rf "$SRC"; git clone -q --single-branch --branch main "$REPO_CODE" "$SRC" >>"$LOG" 2>&1 || { etat erreur "Impossible de récupérer le dépôt (voir $LOG)."; exit 1; }; fi
cd "$SRC" || exit 1
if ! git fetch -q origin main >>"$LOG" 2>&1 || ! git checkout -q -f "$NEW" >>"$LOG" 2>&1; then etat erreur "Impossible de récupérer la version ${NEW:0:7} (voir $LOG)."; exit 1; fi
git clean -fdq
MSG="$(git log -1 --format=%s | clean)"
if [ ! -f "$SRC/install.sh" ]; then etat attente-version "Le dépôt ne contient pas encore le jeu."; exit 0; fi
journal "installation de ${NEW:0:7} : $MSG"
if bash "$SRC/install.sh" >>"$LOG" 2>&1; then
  echo "$NEW" > "$ETAT/version"; rm -f "$ETAT/echec"; now > "$ETAT/.maj_at"; echo "$MSG" > "$ETAT/.texte"; echo ok > "$ETAT/.dernier"
  journal "en ligne : ${NEW:0:7}"; etat ok "$MSG"
else
  echo "$NEW" > "$ETAT/echec"; now > "$ETAT/.maj_at"; journal "ÉCHEC de ${NEW:0:7}"
  if [ -n "$CUR" ] && git checkout -q -f "$CUR" >>"$LOG" 2>&1 && bash "$SRC/install.sh" >>"$LOG" 2>&1; then
    echo retour > "$ETAT/.dernier"; echo "La nouvelle version (${NEW:0:7}) ne démarrait pas : la précédente a été remise." > "$ETAT/.texte"
    journal "retour à ${CUR:0:7}"; etat retour "La nouvelle version (${NEW:0:7}) ne démarrait pas : la précédente a été remise."
  else
    journal "retour impossible"; etat erreur "La nouvelle version ne démarrait pas et le retour en arrière a échoué : il faut regarder le serveur."
  fi
fi
