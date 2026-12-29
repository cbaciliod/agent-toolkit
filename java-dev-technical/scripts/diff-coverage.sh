#!/usr/bin/env bash
# Coverage of the lines the PR adds (NKH1 floor: 70% on changed code), not of the whole project.
# Usage: git diff -U0 <base>...<pr> -- '*.java' | diff-coverage.sh <jacoco.xml>
# Lists each uncovered or partially covered added line, then the total.
set -u
xml=${1:?jacoco.xml}
[ -f "$xml" ] || { echo "NO VERIFICADO: no existe $xml"; exit 2; }

awk '
  function attr(s, name,   m) {
    if (match(s, "[ ]" name "=\"[^\"]*\"")) { m = substr(s, RSTART, RLENGTH); sub(/^[^"]*"/, "", m); sub(/"$/, "", m); return m }
    return ""
  }
  # First input: unified diff on stdin -> set of added lines per file
  FNR == NR {
    sub(/\r$/, "")
    if ($0 ~ /^\+\+\+ /) { file = substr($0, 7); prod = (file ~ /\.java$/ && file !~ /(^|\/)src\/test\//); next }
    if ($0 ~ /^@@/ && prod) {
      split($3, h, ","); start = substr(h[1], 2) + 0; n = (h[2] == "" ? 1 : h[2] + 0)
      for (i = 0; i < n; i++) added[file, start + i] = 1
      files[file] = 1
    }
    next
  }
  # Second input: jacoco.xml split on "<"
  /^package /    { pkg = attr($0, "name") }
  /^sourcefile / {
    suffix = "/" pkg "/" attr($0, "name"); cur = ""
    for (f in files) if (length(f) >= length(suffix) && substr("/" f, length(f) + 2 - length(suffix)) == suffix) cur = f
    if (cur != "") seen[cur] = 1
  }
  /^\/sourcefile/ { cur = "" }
  /^line / && cur != "" {
    nr = attr($0, "nr")
    if ((cur, nr) in added) {
      total++; ci = attr($0, "ci") + 0; mb = attr($0, "mb") + 0
      if (ci > 0) covered++
      if (ci == 0)     printf "SIN CUBRIR    %s:%s\n", cur, nr
      else if (mb > 0) printf "RAMA FALTANTE %s:%s (%d)\n", cur, nr, mb
    }
  }
  END {
    for (f in files) if (!(f in seen)) printf "SIN DATOS     %s (interfaz, generado o excluido de jacoco)\n", f
    if (total) printf "TOTAL %d/%d lineas ejecutables nuevas cubiertas = %.1f%%\n", covered, total, 100 * covered / total
    else print "TOTAL sin lineas ejecutables nuevas"
  }
' - RS='<' "$xml"
