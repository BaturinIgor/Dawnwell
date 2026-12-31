#!/bin/bash
# App Store screenshots on the iPhone Duo simulator, in every language: the inner display, then the outer one.
# Runs only in GitHub Actions (appstore.yml). Usage: duo_store_shots.sh <app> <output folder> [languages]
set -uo pipefail
APP="$1"; OUT="$2"
PAIRS="${3:-en:en_US de:de_DE fr:fr_FR es:es_ES it:it_IT pt-BR:pt_BR pt-PT:pt_PT nl:nl_NL sv:sv_SE da:da_DK nb:nb_NO fi:fi_FI pl:pl_PL ru:ru_RU tr:tr_TR ja:ja_JP ko:ko_KR zh-Hans:zh_CN zh-Hant:zh_TW}"
BUNDLE=com.dawnwell.app
# picture, headline (- for the plain screen), tab, card to scroll to. The outer display is shown plain:
# its bars sit at the side, and a scaled-down copy of the app would hide them.
INNER="1-wait wait 0 -
2-week week 1 week
3-visit visit 2 -
4-learn learn 3 -"
OUTER="5-wait-folded - 0 -
6-protein-folded - 1 protein"

xcrun simctl install "$HINGE_DEVICE" "$APP" || exit 1
xcrun simctl status_bar "$HINGE_DEVICE" override --time 9:41 --batteryState charged --batteryLevel 100 || true
# The app sees nine in the morning, to match the status bar. Etc/GMT counts the other way.
h=$(date -u +%H); n=$(( 9 - 10#$h )); [ "$n" -lt -12 ] && n=$(( n + 24 ))
if [ "$n" -ge 0 ]; then export SIMCTL_CHILD_TZ="Etc/GMT-$n"; else export SIMCTL_CHILD_TZ="Etc/GMT+$(( -n ))"; fi

take() { # list of pictures
  for pair in $PAIRS; do
    lang="${pair%%:*}"; locale="${pair#*:}"; mkdir -p "$OUT/$lang"
    while read -r name caption tab scroll; do
      args=(-demo -design -design-plus -design-tab "$tab")
      [ "$caption" = "-" ] || args+=(-store-caption "$caption")
      [ "$scroll" = "-" ] || args+=(-design-scroll "$scroll")
      # The status bar shows the app's own time, so it never disagrees with "Taken at".
      xcrun simctl status_bar "$HINGE_DEVICE" override --time "9:$(date +%M)" || true
      ok=""
      for try in 1 2 3; do
        xcrun simctl launch --terminate-running-process "$HINGE_DEVICE" "$BUNDLE" "${args[@]}" \
          -AppleLanguages "($lang)" -AppleLocale "$locale" > /dev/null < /dev/null || exit 1
        sleep $((3 + try * 2))
        hinge screenshot "$OUT/$lang/$name.png" < /dev/null || exit 1
        # Now and then the simulator shows a blank page: such a file is tiny.
        [ "$(stat -f %z "$OUT/$lang/$name.png")" -gt 150000 ] && { ok=1; break; }
        echo "$lang $name: blank on try $try"
      done
      [ -n "$ok" ] || { echo "::error::$lang $name stays blank"; exit 1; }
    done <<< "$1"
    echo "$lang: $(ls "$OUT/$lang" | wc -l)"
  done
}
hinge orient portrait || true
hinge open --wait || hinge open --wait || exit 1
take "$INNER"
hinge close --wait || hinge close --wait || exit 1
take "$OUTER"
