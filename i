#!/bin/bash
# « Tous chez Maury ! » : installe sur le VPS la mise à jour automatique depuis GitHub et les sauvegardes.
# À lancer une seule fois, en root :  curl -sL raw.githubusercontent.com/redaregam2/jeu-installation/main/i|bash
set -euo pipefail
U=https://raw.githubusercontent.com/redaregam2/jeu-installation/main
T="$(mktemp -d)"; cd "$T"
for f in mise-en-place.sh auto-maj.sh sauvegarde.sh; do curl -fsSL "$U/deploy/$f" -o "$f"; done
bash mise-en-place.sh
K1="$(cut -d' ' -f1,2 /root/.ssh/jeu_sauv.pub)"; K2="$(cut -d' ' -f1,2 /root/.ssh/jeu_maj.pub)"
P=/opt/jeu-saint-cere/public/cles-serveur.html
# page provisoire avec les 2 clés PUBLIQUES (elle disparaît toute seule à la première mise à jour automatique)
cat > "$P" <<HTML
<!doctype html><html lang="fr"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>Clés du serveur</title>
<style>body{margin:0;padding:18px;background:#1a2160;color:#fff;font:16px/1.45 system-ui,sans-serif}h1{font-size:22px;margin:4px 0 14px}
.k{background:#0d1240;border-radius:14px;padding:14px;margin:0 0 16px}code{display:block;margin:10px 0;padding:10px;border-radius:8px;background:#000;color:#c9f;font:12px/1.4 monospace;word-break:break-all;user-select:all;-webkit-user-select:all}
button,a.b{display:inline-block;margin:4px 8px 4px 0;padding:11px 14px;border-radius:12px;border:0;background:#ffd23f;color:#1c1b3a;font-weight:800;font-size:15px;text-decoration:none}
small{color:#cdd3ff}</style></head><body>
<h1>Dernière étape : 2 clés à ajouter sur GitHub</h1>
<p>Pour chaque clé : <b>Copier</b>, <b>Ouvrir GitHub</b>, puis <b>Add deploy key</b> : un titre au choix, colle la clé, coche ou non « Allow write access » comme indiqué, puis <b>Add key</b>.</p>
<div class="k"><b>1. Dépôt jeu-saint-cere-sauvegardes</b><br><small>COCHE « Allow write access »</small><code id="k1">$K1</code>
<button onclick="cp('k1',this)">Copier la clé</button><a class="b" href="https://github.com/redaregam2/jeu-saint-cere-sauvegardes/settings/keys/new" target="_blank" rel="noopener">Ouvrir GitHub</a></div>
<div class="k"><b>2. Dépôt jeu-saint-cere</b><br><small>NE coche PAS « Allow write access »</small><code id="k2">$K2</code>
<button onclick="cp('k2',this)">Copier la clé</button><a class="b" href="https://github.com/redaregam2/jeu-saint-cere/settings/keys/new" target="_blank" rel="noopener">Ouvrir GitHub</a></div>
<p><small>Ce sont des clés publiques : leur partie secrète reste sur le serveur. Fais bien la 1 avant la 2 : dès que la 2 est ajoutée, le serveur installe la nouvelle version dans la minute et cette page disparaît. Ensuite, tout se suit dans l'admin du jeu, onglet « Serveur ».</small></p>
<script>function cp(id,b){var t=document.getElementById(id).textContent;(navigator.clipboard?navigator.clipboard.writeText(t):Promise.reject()).then(function(){b.textContent='Copiée ✓'},function(){var r=document.createRange();r.selectNodeContents(document.getElementById(id));var s=getSelection();s.removeAllRanges();s.addRange(r);b.textContent='Sélectionnée : copie-la'});}</script>
</body></html>
HTML
chmod 644 "$P"
echo
echo "C'est fait. Sur ton téléphone, ouvre : https://jeu.aderabi.fr/cles-serveur.html"
