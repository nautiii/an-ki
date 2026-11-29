#!/usr/bin/env bash
# Hook UserPromptSubmit : autorisation de commit forcé, donnée par le message du
# mainteneur. Quand son message contient « force le commit » (ou « forcer le
# commit »), une autorisation datée, liée à la session, est écrite dans
# anki-checks/override (dossier git commun) : guard-git.sh laisse alors passer
# UN commit de cette session portant le trailer « Gate-Override: <raison> »
# dans les 30 minutes, puis l'efface.
# Les notifications du harnais (tâche ou agent terminé, sessions annexes)
# arrivent aussi par ce hook : elles sont ignorées, leur texte n'est pas celui
# du mainteneur. Protège contre une initiative ou une méprise de l'agent, pas
# contre un contournement délibéré (même limite que les marqueurs, voir
# guard-git.sh). Auto-test : bash .claude/hooks/test-guard-git.sh

input=$(cat)
field() {
  printf '%s' "$input" |
    sed -n "s/.*\"$1\"[[:space:]]*:[[:space:]]*\"\\(\\([^\"\\\\]\\|\\\\.\\)*\\)\".*/\\1/p" |
    head -n 1
}
# Échappements JSON (\n, \t, \") remplacés par une espace : une phrase en
# début de ligne reste reconnue.
prompt=$(field prompt | sed 's/\\[nrt"\\/]/ /g')
case $prompt in
  *task-notification* | *'SYSTEM NOTIFICATION'* | *side-sessions-event* | *ci-monitor-event*) exit 0 ;;
esac
printf '%s' "$prompt" | grep -Eiq '(^|[^[:alnum:]])forcer? le commit([^[:alnum:]]|$)' || exit 0

cwd=$(field cwd | sed 's/\\\\/\\/g')
session=$(field session_id)
common=$(git -C "${cwd:-${CLAUDE_PROJECT_DIR:-.}}" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || exit 0
mkdir -p "$common/anki-checks" &&
  printf '%s %s\n' "$(date +%s)" "$session" >"$common/anki-checks/override" || exit 0
# Sortie ajoutée au contexte de l'agent.
echo "Autorisation de commit forcé enregistrée : un commit de cette session, 30 minutes, avec le trailer « Gate-Override: <raison> » (git-workflow, references/gate.md). À n'utiliser que si le message du mainteneur demande bien de forcer ce commit ; sinon l'ignorer."
