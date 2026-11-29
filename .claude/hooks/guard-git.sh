#!/usr/bin/env bash
# Hook PreToolUse (Bash|PowerShell) : garde-fou des commandes git et Firebase.
# Bloque (code 2, motif renvoyé à l'agent) ce que le skill git-workflow interdit ;
# demande confirmation au mainteneur pour ce qui publie, réécrit l'historique ou
# efface du travail non commité. Les messages entre guillemets et les corps de
# heredoc sont ignorés : un message de commit qui cite « git push » ne déclenche
# rien. Un commit sans verdict passe seulement sur autorisation venue du message
# du mainteneur (gate-override.sh, trailer Gate-Override). Auto-test :
# bash .claude/hooks/test-guard-git.sh
#
# Limite : le garde-fou de commit protège contre l'oubli, pas contre un
# contournement délibéré (git revert, cherry-pick, commit-tree, `bash -c`, un
# autre outil que git en ligne de commande, un chemin cité vers anki-checks ou
# record-review.sh…).

input=$(cat)
cmd=$(printf '%s' "$input" |
  sed -n 's/.*"command"[[:space:]]*:[[:space:]]*"\(\([^"\\]\|\\.\)*\)".*/\1/p' |
  head -n 1)
# Commande brute (texte JSON, retours à la ligne en \n) : le trailer
# Gate-Override s'y lit avant que les chaînes citées ne soient effacées.
raw_cmd=$cmd
# Dossier du dépôt : le cwd de l'appel, à défaut le dossier du projet.
cwd=$(printf '%s' "$input" |
  sed -n 's/.*"cwd"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' |
  head -n 1 | sed 's/\\\\/\\/g')
dir=${cwd:-${CLAUDE_PROJECT_DIR:-.}}

deny() {
  printf 'Bloqué par .claude/hooks/guard-git.sh : %s\n' "$1" >&2
  exit 2
}
ask() {
  # Motif échappé pour le JSON : un chemin cité (guillemet, barre) ne doit pas
  # rendre la réponse invalide, ce qui laisserait passer l'appel.
  local r=${1//\\/\\\\}
  r=${r//\"/\\\"}
  printf '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"ask","permissionDecisionReason":"%s"}}\n' "$r"
  exit 0
}

# Texte JSON → commande : guillemets dé-échappés, heredoc retiré, chaînes
# remplacées par _ (un argument cité reste un mot : `git -C "x" merge`). Une
# chaîne qui cite anki-checks devient le mot anki-checks : un chemin cité vers
# les marqueurs reste visible.
cmd=${cmd//\\\"/\"}
# Heredoc : seul son corps est retiré ; le reste de la ligne de l'opérateur et
# ce qui suit la ligne du délimiteur restent examinés (un `git merge` après un
# commit en heredoc n'échappe pas à la garde). `<<<` est une here-string. Un
# `<<` sans ligne de fin (dans une chaîne citée, un décalage `$((1 << 2))`)
# n'ouvre rien : tout ce qui suit reste examiné.
strip_heredocs() {
  # Un \\ du JSON est une barre littérale, pas le début d'un \n : mis de côté.
  local s=${1//\\\\/$'\001'} out='' rest delim line lines found ctl=$'\001'
  while :; do
    case $s in *'<<'*) ;; *) break ;; esac
    out+=${s%%<<*}
    rest=${s#*<<}
    # Here-string : son mot (cité ou non) part avec l'opérateur.
    case $rest in
      '<'*)
        rest=${rest#<}
        rest=${rest#"${rest%%[![:space:]]*}"}
        case $rest in
          \'*) rest=${rest#\'}; rest=${rest#*\'} ;;
          \"*) rest=${rest#\"}; rest=${rest#*\"} ;;
          *) rest=${rest#"${rest%%[[:space:];&|)\\]*}"} ;;
        esac
        s=$rest
        continue
        ;;
    esac
    rest=${rest#-}
    rest=${rest#"${rest%%[![:space:]]*}"}
    # Délimiteur cité ('EOF', "EOF") ou protégé par une barre (\EOF).
    delim=${rest#[\'\"$ctl]}
    delim=${delim%%[!A-Za-z0-9_]*}
    if [ -z "$delim" ]; then s=$rest; continue; fi
    rest=${rest#*"$delim"}
    rest=${rest#[\'\"]}
    case $rest in *'\n'*) ;; *) out+=$rest; s=''; break ;; esac
    out+=${rest%%\\n*}
    lines=${rest#*\\n}
    lines=${lines//\\n/$'\n'}
    # Fin du corps : une ligne faite du seul délimiteur (tabulations de <<- comprises).
    s='' found=''
    while IFS= read -r line; do
      if [ -n "$found" ]; then s+="\\n$line"; continue; fi
      while [ "${line#\\t}" != "$line" ]; do line=${line#\\t}; done
      [ "$line" = "$delim" ] && found=1
    done <<<"$lines"
    [ -n "$found" ] || s="\\n${lines//$'\n'/\\n}"
  done
  out+=$s
  printf '%s' "${out//$'\001'/\\\\}"
}
cmd=$(strip_heredocs "$cmd")
# Les here-strings PowerShell (@' … '@, @" … "@, sur plusieurs lignes échappées en
# \n) deviennent _ d'abord : une apostrophe dans le message ne casse pas la suite.
hs_single="s/@'([^']|'[^@])*'@/_/g"
hs_double='s/@"([^"]|"[^@])*"@/_/g'
cmd=$(printf '%s' "$cmd" | sed -E -e "$hs_single" -e "$hs_double")
cmd=$(printf '%s' "$cmd" | sed -E "s/'[^']*anki-checks[^']*'/anki-checks/g; s/\"[^\"]*anki-checks[^\"]*\"/anki-checks/g; s/'[^']*'/_/g; s/\"[^\"]*\"/_/g")

# Commandes simples, une par ligne (séparées par ; & | ( ) ` ou un retour à la
# ligne), débarrassées de ce qui précède le vrai premier mot : mots-clés,
# affectations, préfixes (npx et ses options, timeout, env…). Une règle ne vise
# que les commandes dont ce premier mot est git ou firebase : le mot en argument
# (dossier, fichier, texte cherché, echo) n'en est pas un.
simple_commands() {
  printf '%s' "$cmd" | sed 's/\\n/\n/g' | tr ';&|()`' '\n\n\n\n\n\n' |
    sed -E 's/^[[:space:]]+//' |
    sed -E 's/^(((do|then|else|!|npx|exec|command|nohup|env)|[A-Za-z_][A-Za-z0-9_]*=[^[:space:]]*|-[^[:space:]]+|timeout[[:space:]]+[^[:space:]]+)[[:space:]]+)+//'
}

# Les verdicts ne s'écrivent que par les vérifications elles-mêmes :
# verify-index.sh (vérifications) et record-review.sh (reviewer). Une commande
# simple qui écrit dans anki-checks (commande d'écriture ou redirection) est
# refusée ; les lectures (ls, cat, grep) passent.
markers_only="les marqueurs anki-checks ne s'écrivent que par verify-index.sh et record-review.sh (reviewer) : lancer les vérifications et le reviewer."
if printf '%s' "$cmd" | grep -q 'anki-checks'; then
  writers='touch|cp|mv|mkdir|rm|tee|New-Item|Set-Content|Add-Content|Out-File|Copy-Item|Move-Item|Remove-Item'
  if simple_commands | grep -E 'anki-checks' |
    grep -Eiq "^([^[:space:]]*[/\\\\])?($writers)(\\.exe)?([[:space:]]|$)"; then
    deny "$markers_only"
  fi
  if printf '%s' "$cmd" | sed 's/\\n/\n/g' | grep -Eq '>>?[[:space:]]*[^[:space:]]*anki-checks'; then
    deny "$markers_only"
  fi
fi
# L'autorisation de commit forcé vient du message du mainteneur
# (gate-override.sh) : une session claude lancée par l'agent avec la formule
# se la donnerait elle-même.
if simple_commands | grep -Eiq '^([^[:space:]]*[/\\])?claude(\.exe|\.cmd)?([[:space:]]|$)' &&
  printf '%s' "$raw_cmd" | grep -Eiq 'forcer? le commit'; then
  deny "l'autorisation de commit forcé ne vient que du message du mainteneur : ne pas lancer claude avec cette formule."
fi
# Seul le reviewer enregistre sa revue : agent_id n'existe que dans un sous-agent
# (agent_type existe aussi au fil principal d'une session --agent), le fil
# principal ou un autre agent sont refusés. `bash -n` (syntaxe) n'exécute rien.
if simple_commands |
  grep -Eq '^((ba)?sh(\.exe)?([[:space:]]+-[^[:space:]n]+)*[[:space:]]+)?[^[:space:]]*record-review\.sh([[:space:]]|$)'; then
  field() {
    printf '%s' "$input" |
      sed -n 's/.*"'"$1"'"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n 1
  }
  [ -n "$(field agent_id)" ] && [ "$(field agent_type)" = reviewer ] ||
    deny "seul le reviewer enregistre sa revue (record-review.sh, à la fin de sa revue du diff indexé) : lancer le reviewer."
fi

case "$cmd" in
  *git*|*firebase*) ;;
  *) exit 0 ;;
esac

git_cmds=$(simple_commands | grep -E '^([^[:space:]]*[/\\])?git(\.exe)?([[:space:]]|$)')

# Vrai si un appel git correspond au motif (ancré au début de l'appel).
has() { printf '%s' "$git_cmds" | grep -Eq -- "$1"; }

# Options globales de git avant la sous-commande : -c x, -C x, --git-dir[= ]x,
# --work-tree[= ]x, --namespace[= ]x, et les options sans valeur (--no-pager, -p,
# --paginate, --bare, --no-replace-objects, --literal-pathspecs…).
gopt='(-[cC][[:space:]]+[^[:space:]]+|--(git-dir|work-tree|namespace|exec-path|super-prefix|config-env)(=[^[:space:]]*|[[:space:]]+[^[:space:]]+)|--[a-z][a-z-]*|-[pP])'
git="^([^[:space:]]*[/\\\\])?git(\\.exe)?([[:space:]]+${gopt})*[[:space:]]+"
end='([[:space:]]|[;&|)]|$)'

# Interdit (skill git-workflow), appel par appel : une option permise ailleurs
# dans la commande n'excuse pas l'appel fautif. git merge seul : merge-base,
# merge-tree et merge-file ne créent aucun commit.
if printf '%s\n' "$git_cmds" | grep -E -- "${git}merge${end}" | grep -Evq -- '--(ff-only|abort)'; then
  deny "pas de commit de fusion : rebaser la branche puis git merge --ff-only."
fi
if printf '%s\n' "$git_cmds" | grep -E -- "${git}pull${end}" | grep -Evq -- '--(rebase|ff-only)'; then
  deny "git pull sans --rebase ni --ff-only crée un commit de fusion."
fi
if has "${git}add[^;&|]*[[:space:]](-A|--all|\\.|:/)${end}" ||
  has "${git}add[^;&|]*[[:space:]](-u|--update)[[:space:]]*($|[;&|])"; then
  deny "git add en aveugle : indexer des chemins explicites (le mainteneur travaille en parallèle)."
fi
if has "${git}commit[^;&|]*[[:space:]](-[b-zA-Z]*a[a-zA-Z]*|--all)${end}"; then
  deny "git commit -a embarque tout le travail en cours : indexer des chemins explicites."
fi
if has '^[^[:space:]]*git.*(--no-verify|--no-gpg-sign|gpgsign=false)' ||
  has "${git}commit[^;&|]*[[:space:]]-[aeiopqsvz]*n[a-zA-Z]*${end}"; then
  deny "ne jamais contourner les hooks git ni la signature : corriger la cause."
fi
# Forcé aussi par une refspec en +, qui force la seule branche visée.
if has "${git}push[^;&|]*[[:space:]](-f|--force)${end}" ||
  has "${git}push[^;&|]*[[:space:]]\\+[^[:space:]]+"; then
  deny "push forcé sans bail : --force-with-lease, et seulement après le oui du mainteneur."
fi
# Firebase : seules les commandes locales ou en lecture seule passent, plus le
# déploiement des règles Firestore commitées et prouvées dans l'émulateur. Le
# reste (autres déploiements, suppressions, imports, connexion…) écrit en
# production ou touche au compte du mainteneur, qui le lance lui-même (skill
# firebase).
# Un appel est une commande simple dont le premier mot est firebase.
firebase_calls() {
  simple_commands |
    grep -E '^([^[:space:]]*[/\\])?firebase(-tools)?(@[^[:space:]]*)?(\.cmd|\.exe)?([[:space:]]|$)'
}
# Sous-commande d'un appel (les mots après la commande), options globales et
# leurs valeurs sautées.
firebase_subcommand() {
  local - rest='' skip='' word
  set -f
  case "$1" in *[[:space:]]*) rest=${1#*[[:space:]]} ;; esac
  for word in $rest; do
    if [ -n "$skip" ]; then skip=''; continue; fi
    case "$word" in
      --project | -P | --config | -c | --token | --account) skip=1 ;;
      --version | -V | --help | -h) printf '%s' "$word"; return ;;
      -*) ;;
      *) printf '%s' "$word"; return ;;
    esac
  done
}
# `deploy --dry-run` limité à Firestore ne fait que compiler les règles et lire
# l'état du projet (testRuleset) : rien n'est créé ni publié.
firestore_dry_run() {
  printf '%s' "$1" | grep -Eq -- '--dry-run([[:space:]]|$)' &&
    printf '%s' "$1" | grep -Eq -- '--only[[:space:]=]+firestore(:(rules|indexes))?(,firestore(:(rules|indexes))?)*([[:space:]]|$)'
}
# Nombre d'occurrences de l'option [$2] (alternative de regex) dans l'appel $1.
option_count() {
  printf '%s' "$1" | grep -Eo -- "(^|[[:space:]])($2)([[:space:]=]|\$)" | grep -c .
}
# Déploiement des seules règles Firestore sur an-ki-9b02b : une seule cible et
# un seul projet (le CLI garde la dernière valeur d'une option répétée), sans
# --force ni autre configuration (--config publierait d'autres règles).
rules_deploy() {
  printf '%s' "$1" | grep -Eq -- '--only[[:space:]=]+firestore:rules([[:space:]]|$)' &&
    printf '%s' "$1" | grep -Eq -- '(--project|-P)[[:space:]=]+an-ki-9b02b([[:space:]]|$)' &&
    [ "$(option_count "$1" '--only')" -eq 1 ] &&
    [ "$(option_count "$1" '--project|-P')" -eq 1 ] &&
    ! printf '%s' "$1" | grep -Eq -- '[[:space:]](-f|--force|-c|--config)([[:space:]=]|$)'
}
# Les règles qu'un agent publie : celles de main (relues), sans changement en
# cours ni verrou, et passées dans l'émulateur pour ce contenu exact (marqueur
# <blob>.rules écrit par scripts/test_firestore_rules.ps1). Tout se juge à la
# racine du dépôt, d'où le CLI publie.
rules_ready() {
  # Seul dans l'appel : l'état vérifié est celui que le CLI publiera.
  [ "$(simple_commands | grep -c '[^[:space:]]')" -eq 1 ] ||
    deny "lancer le déploiement des règles seul, depuis le dossier du dépôt."
  local top hold blob gitdir
  top=$(git -C "$dir" rev-parse --show-toplevel 2>/dev/null) ||
    deny "pas de dépôt git ici : déployer depuis le dossier du dépôt."
  # Règles plus strictes que ce que l'app installée envoie : suspendues tant
  # que le mainteneur n'a pas fait les étapes que le fichier décrit, ici ou
  # sur main (un worktree en retard ne l'a pas).
  if [ -f "$top/firestore.rules.hold" ] ||
    git -C "$top" cat-file -e main:firestore.rules.hold 2>/dev/null; then
    hold=$(cat "$top/firestore.rules.hold" 2>/dev/null ||
      git -C "$top" show main:firestore.rules.hold 2>/dev/null)
    deny "déploiement des règles suspendu : $(printf '%s\n' "$hold" | head -n 1) (firestore.rules.hold)."
  fi
  blob=$(git -C "$top" rev-parse HEAD:firestore.rules 2>/dev/null)
  git -C "$top" merge-base --is-ancestor main HEAD 2>/dev/null &&
    [ -n "$blob" ] && [ "$blob" = "$(git -C "$top" rev-parse main:firestore.rules 2>/dev/null)" ] ||
    deny "seules les règles de main se déploient : intégrer la branche à main (--ff-only) d'abord."
  git -C "$top" diff --quiet HEAD -- firestore.rules firebase.json 2>/dev/null ||
    deny "firestore.rules ou firebase.json diffère du dernier commit : commiter (vérifications, reviewer) avant de déployer."
  gitdir=$(git -C "$top" rev-parse --absolute-git-dir 2>/dev/null) &&
    [ -f "$gitdir/anki-checks/$blob.rules" ] ||
    deny "ces règles n'ont pas passé l'émulateur : lancer scripts/test_firestore_rules.ps1 en entier (sans filtre), puis déployer."
}
while IFS= read -r call; do
  # Une aide n'agit jamais.
  if printf '%s' "$call" | grep -Eq -- '[[:space:]](--help|-h)([[:space:]]|$)'; then continue; fi
  case "$(firebase_subcommand "$call")" in
    '' | emulators:start | emulators:exec | emulators:export | firestore:indexes | \
      login:list | projects:list | apps:list | apps:sdkconfig | use | help | \
      --version | -V) ;;
    deploy)
      if firestore_dry_run "$call"; then continue; fi
      rules_deploy "$call" ||
        deny "un agent ne déploie que les règles Firestore (firebase deploy --only firestore:rules --project an-ki-9b02b) ; le reste, le mainteneur le lance : dire quoi."
      rules_ready
      ;;
    *) deny "commande Firebase réservée au mainteneur (production ou compte) : dire ce qu'il faut lancer." ;;
  esac
done < <(firebase_calls)

# Vrai si une revue enregistrée couvre les chemins du commit ($to_review) : elle
# date de moins de 48 h, sa base est HEAD ou un ancêtre, et chaque chemin du
# commit est un chemin revu pas encore commité depuis la base (un --amend rouvre
# ceux du dernier commit), ou un nouveau fichier de test (réponse à une
# remarque). Elle s'épuise quand aucun chemin revu n'attend plus sans avoir été
# commité. Une revue vaut ainsi pour tous les commits du changement revu, et
# plus pour le suivant. Sinon, review_gap dit ce qui manque.
review_covers() {
  local m base range reviewed committed open pending uncovered p best=''
  # Ancien marqueur, une revue par commit liée à HEAD (branche d'avant).
  [ -f "$gitdir/anki-checks/head-$head.reviewer" ] && return 0
  pending=$({
    git -C "$top" -c core.quotepath=off diff HEAD --name-only --no-renames
    git -C "$top" -c core.quotepath=off diff --cached --name-only --no-renames
    git -C "$top" -c core.quotepath=off ls-files --others --exclude-standard
  } 2>/dev/null | sort -u)
  for m in "$gitdir"/anki-checks/*.review; do
    [ -f "$m" ] || continue
    [ -n "$(find "$m" -mmin -2880 2>/dev/null)" ] || continue
    base=$(head -n 1 "$m")
    git -C "$top" merge-base --is-ancestor "$base" HEAD 2>/dev/null || continue
    range="$base..HEAD"
    [ -n "$amend" ] && [ "$base" != "$head" ] && range="$base..HEAD^"
    reviewed=$(tail -n +2 "$m" | sort -u)
    committed=$(git -C "$top" -c core.quotepath=off log --no-renames --name-only --format= "$range" 2>/dev/null | sort -u)
    open=$(comm -23 <(printf '%s\n' "$reviewed") <(printf '%s\n' "$committed"))
    [ -n "$(comm -12 <(printf '%s\n' "$open") <(printf '%s\n' "$pending"))" ] || continue
    uncovered=$(comm -23 <(printf '%s\n' "$to_review" | sort -u) <(printf '%s\n' "$open") |
      while IFS= read -r p; do
        case "$p" in test/*) git -C "$top" cat-file -e "$base:$p" 2>/dev/null || continue ;; esac
        printf '%s\n' "$p"
      done)
    [ -z "$uncovered" ] && return 0
    best=$uncovered
  done
  if [ -n "$best" ]; then
    review_gap="la revue de $(printf '%s\n' "$best" | head -n 5 | paste -sd ' ') (hors de la revue en cours : relancer le reviewer sur le diff indexé en lui nommant ces chemins)"
  else
    review_gap="la revue de ce changement (aucune revue en cours ne le couvre : reviewer sur tout le changement indexé, avant son premier commit)"
  fi
  return 1
}

# Un commit exige le verdict positif de verify-index.sh sur exactement l'index
# actuel (empreinte) et/ou une revue qui couvre ses chemins (review_covers).
# Marqueurs écrits par verify-index.sh et record-review.sh.
if has "${git}commit${end}"; then
  msg_index="commiter l'index tel quel : indexer les chemins avec git add, sans chemins après git commit."
  # Pas de -C, --git-dir, --work-tree ni cd : le dépôt vérifié est celui du cwd.
  if simple_commands | grep -Eq '^(cd|chdir|pushd|Push-Location|Set-Location|sl)([[:space:]]|$)'; then
    deny "commiter depuis le dossier du dépôt, sans -C ni cd."
  fi
  # L'index se juge tel qu'il est avant l'appel : un seul commit par appel, et
  # rien d'autre n'y touche dans le même appel.
  if [ "$(printf '%s\n' "$git_cmds" | grep -Ec -- "${git}commit${end}")" -gt 1 ] ||
    printf '%s\n' "$git_cmds" |
    grep -Eq -- "${git}(add|rm|mv|apply|restore|reset|update-index|stash|checkout|switch|read-tree|cherry-pick|revert|am|rebase|merge|pull)${end}"; then
    deny "indexer puis commiter en deux appels, un commit par appel : le garde-fou juge l'index tel qu'il est avant l'appel."
  fi
  # Vrai dès qu'un appel commit n'est pas une simple reformulation (--amend --only).
  needs_verdict=''
  while IFS= read -r call; do
    call="$call "
    before=${call%%[[:space:]]commit[[:space:]]*}
    if printf '%s' "$before" | grep -Eq '(^|[[:space:]])(-C|--git-dir|--work-tree)([[:space:]=]|$)'; then
      deny "commiter depuis le dossier du dépôt, sans -C ni cd."
    fi
    args=${call#"$before"}
    args=${args# commit }
    # Arguments du commit : options (et valeurs des options qui en prennent une)
    # sautées, tout mot restant est un chemin.
    skip='' positional='' include='' only='' amend=''
    set -f
    for word in $args; do
      if [ -n "$skip" ]; then skip=''; continue; fi
      case "$word" in
        --) include=1 ;;
        --amend) amend=1 ;;
        --only) only=1 ;;
        --include | --pathspec-from-file | --pathspec-from-file=*) include=1 ;;
        --message | --file | --reuse-message | --reedit-message | --template | \
          --author | --date | --cleanup | --fixup | --squash | --trailer) skip=1 ;;
        --*) ;;
        -?*)
          # Grappe d'options courtes : un m, F, C, c ou t prend le reste de la
          # grappe pour valeur, ou le mot suivant s'il n'y a pas de reste.
          rest=${word#-}
          while [ -n "$rest" ]; do
            ch=${rest:0:1}
            rest=${rest:1}
            case "$ch" in
              i) include=1 ;;
              o) only=1 ;;
              u) break ;; # -u<mode> : le reste de la grappe est le mode
              m | F | C | c | t)
                [ -z "$rest" ] && skip=1
                break
                ;;
            esac
          done
          ;;
        *) positional=1 ;;
      esac
    done
    set +f
    if [ -n "$positional" ] || [ -n "$include" ]; then deny "$msg_index"; fi
    if [ -n "$only" ]; then
      # Reformulation d'un commit (amend --only, sans chemin) : aucun verdict.
      [ -n "$amend" ] || deny "$msg_index"
    else
      needs_verdict=1
    fi
  done < <(printf '%s\n' "$git_cmds" | grep -E "${git}commit([[:space:]]|\$)")

  if [ -n "$needs_verdict" ]; then
    staged=$(git -C "$dir" -c core.quotepath=off diff --cached --name-only --no-renames 2>/dev/null)
    # Code : vérifications et revue ; tout autre chemin hors markdown : revue.
    need_checks=''
    if printf '%s\n' "$staged" | grep -Eq '^(lib/|test/|android/|ios/|pubspec\.(yaml|lock)$|analysis_options\.yaml$|l10n\.yaml$|firestore\.rules$|firestore\.indexes\.json$|firebase\.json$)|\.dart$|\.arb$'; then
      need_checks=1
    fi
    to_review=$(printf '%s\n' "$staged" | grep -Ev '(\.md$|^$)')
    if [ -n "$to_review" ]; then
      gitdir=$(git -C "$dir" rev-parse --absolute-git-dir 2>/dev/null) &&
        top=$(git -C "$dir" rev-parse --show-toplevel 2>/dev/null) ||
        deny "dépôt introuvable depuis le cwd du hook : commiter depuis le dossier du dépôt."
      # Empreinte de l'index (mode, blob et chemin de chaque entrée), sans verrou,
      # depuis la racine comme verify-index.sh : ls-files suit le dossier courant.
      tree=$(set -o pipefail; git -C "$top" ls-files -s -z 2>/dev/null | git hash-object --stdin 2>/dev/null)
      head=$(git -C "$dir" rev-parse HEAD 2>/dev/null) || head=unborn
      [ -n "$head" ] || head=unborn
      missing=''
      if [ -n "$need_checks" ]; then
        [ -n "$tree" ] && [ -f "$gitdir/anki-checks/$tree.verifier" ] ||
          missing="le verdict des vérifications pour l'index actuel, empreinte ${tree:0:7} (bash .claude/hooks/verify-index.sh passé sur cet index)"
      fi
      review_gap=''
      review_covers || missing="${missing:+$missing et }$review_gap"
      if [ -n "$missing" ]; then
        # Passage forcé, sur le message du mainteneur : « force le commit » y
        # fait écrire par gate-override.sh (hook UserPromptSubmit) une
        # autorisation datée et liée à la session, valable 30 minutes pour un
        # commit. Le message de commit porte le trailer « Gate-Override:
        # <raison> » en début de ligne (ou par --trailer), lu dans la commande
        # brute : l'historique en garde trace. Pas de fenêtre de confirmation :
        # le mode bypassPermissions la saute. Protège contre une initiative ou
        # une méprise de l'agent, pas contre un contournement délibéré.
        if printf '%s' "$raw_cmd" |
          grep -Eq '(^|\\n|--trailer[[:space:]=]+(\\"|'"'"')?)Gate-Override:[[:space:]]*[^][:space:]\\"'"'"'[]'; then
          [ "$(printf '%s\n' "$git_cmds" | grep -c .)" -eq 1 ] ||
            deny "commit forcé (Gate-Override) : le commit doit être la seule commande git de l'appel."
          common=$(git -C "$dir" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)
          token="$common/anki-checks/override"
          read -r issued owner <"$token" 2>/dev/null
          case $issued in '' | *[!0-9]*) issued=0 ;; esac
          session=$(printf '%s' "$input" |
            sed -n 's/.*"session_id"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n 1)
          if [ $(($(date +%s) - issued)) -gt 1800 ] || [ "$owner" != "$session" ]; then
            deny "commit forcé (Gate-Override) refusé : aucune autorisation du mainteneur pour cette session depuis 30 minutes. Lui seul la donne, dans son message ; ne pas lui suggérer la formule, lui dire ce qui manque : $missing."
          fi
          # Un commit par autorisation ; la suite de la garde s'applique
          # (confirmation d'un amend déjà poussé).
          rm -f "$token"
        else
          # Branche d'avant les scripts : ceux du checkout principal (où tournent
          # les hooks) agissent sur le dépôt du dossier courant.
          older=''
          [ -f "$top/.claude/hooks/verify-index.sh" ] ||
            older=" Ce dossier n'a pas encore ces scripts (branche antérieure) : lancer ceux de ${CLAUDE_PROJECT_DIR//\\//}/.claude/hooks/ depuis ce dossier, ou rebaser la branche sur main."
          deny "commit refusé : il manque $missing. Après une correction, réindexer et relancer verify-index.sh (l'empreinte change) ; la revue ne repasse pas pour ce qu'elle couvre déjà.$older"
        fi
      fi
    fi
  fi
fi

# À confirmer par le mainteneur.
if has "${git}push\\b"; then
  ask "git push publie l'historique sur le dépôt distant."
fi
if has "${git}reset[^;&|]*--hard"; then
  ask "git reset --hard efface le travail non commité."
fi
if has "${git}clean[^;&|]*[[:space:]]-[a-zA-Z]*f"; then
  ask "git clean -f supprime des fichiers non suivis."
fi
if has "${git}(checkout|restore)[^;&|]*[[:space:]]\\.${end}"; then
  ask "efface toutes les modifications non commitées."
fi
if has "${git}branch[^;&|]*[[:space:]]-D${end}"; then
  ask "supprime une branche, même non intégrée."
fi
if has "${git}stash[[:space:]]+(drop|clear)"; then
  ask "supprime du travail mis de côté."
fi
if has "${git}(commit[^;&|]*--amend|rebase)\\b" &&
  git -C "$dir" merge-base --is-ancestor HEAD '@{u}' 2>/dev/null; then
  ask "réécrit des commits déjà poussés."
fi
exit 0
