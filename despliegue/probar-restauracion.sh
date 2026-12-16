#!/usr/bin/env bash
# Measures a full backup and restore of the six databases (T-22, RNF-08: under 30 minutes).
# Each dump is restored into a temporary database instead of over the real one, its row
# counts are compared table by table with the original, and the copy is dropped.
set -euo pipefail
secretos=${PARTYEARS_SECRETOS:-/srv/compartido/partyears}
usuario=${PARTYEARS_PG_USUARIO:-darlington}

set -a
. "$secretos/postgres/.env"
set +a
clave="PG_PASS_USER_${usuario^^}"
export PGPASSWORD=${!clave} PGHOST=127.0.0.1 PGUSER=$usuario

declare -A PUERTOS=([auth]=5441 [music]=5442 [party]=5443 [queue]=5444 [streaming]=5445 [logs]=5446)
tmp=$(mktemp -d)
limpiar() {
    for s in "${!PUERTOS[@]}"; do dropdb -p "${PUERTOS[$s]}" --if-exists "restauracion_prueba_$s" 2>/dev/null || true; done
    rm -rf "$tmp"
}
trap limpiar EXIT

tablas() {
    psql -p "$1" -d "$2" -tAc "select format('%I.%I', schemaname, tablename) from pg_tables
                               where schemaname not in ('pg_catalog', 'information_schema') order by 1"
}

conteos() {
    local puerto=$1 base=$2
    for t in $(tablas "$puerto" "$base"); do
        echo "$t=$(psql -p "$puerto" -d "$base" -tAc "select count(*) from $t")"
    done
}

printf '%-10s %8s %10s %10s %8s  %s\n' base tablas filas tamano segundos resultado
inicio_total=$(date +%s)
fallas=0
for s in auth music party queue streaming logs; do
    p=${PUERTOS[$s]}
    original="partyears_$s"
    copia="restauracion_prueba_$s"
    inicio=$(date +%s)
    pg_dump -p "$p" -d "$original" -Fc -f "$tmp/$s.dump"
    dropdb -p "$p" --if-exists "$copia"
    createdb -p "$p" "$copia"
    # No owners or grants: the copy only exists to be compared and dropped.
    pg_restore -p "$p" -d "$copia" --no-owner --no-privileges "$tmp/$s.dump"
    segundos=$(( $(date +%s) - inicio ))

    conteos "$p" "$original" > "$tmp/$s.antes"
    conteos "$p" "$copia" > "$tmp/$s.despues"
    if cmp -s "$tmp/$s.antes" "$tmp/$s.despues"; then resultado=igual; else resultado=DISTINTO; fallas=$((fallas + 1)); fi
    filas=$(awk -F= '{n += $2} END {print n + 0}' "$tmp/$s.antes")
    printf '%-10s %8s %10s %10s %8s  %s\n' "$s" "$(wc -l < "$tmp/$s.antes")" "$filas" \
        "$(du -h "$tmp/$s.dump" | cut -f1)" "$segundos" "$resultado"
    dropdb -p "$p" "$copia"
done
echo "Total: $(( $(date +%s) - inicio_total )) s para respaldar y restaurar las 6 bases (meta: menos de 1800 s)."
[ "$fallas" -eq 0 ]
