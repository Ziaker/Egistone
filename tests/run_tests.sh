#!/usr/bin/env bash
## Roda todos os testes headless (tests/test_*.gd) e imprime um resumo.
## Uso:  GODOT=/caminho/do/godot tests/run_tests.sh [filtro]
##   GODOT   executável do Godot 4.7.2 (padrão: "godot" no PATH)
##   filtro  parte do nome do teste, ex.: tests/run_tests.sh mummy
## Saída: código 0 se nenhum teste falhou (fora os listados em KNOWN_FAILING), 1 caso contrário.
## Os logs de cada teste ficam em captures/test_logs/ (pasta ignorada pelo git).

set -u
cd "$(dirname "$0")/.."

GODOT="${GODOT:-godot}"
FILTER="${1:-}"
LOG_DIR="captures/test_logs"
TIMEOUT_S="${TEST_TIMEOUT:-600}"

## Testes que falham por motivo conhecido e ainda sem decisão do criador.
## Rodam e aparecem no resumo, mas não derrubam o resultado final.
## test_text_layout: auditoria de 2026-12-19 anterior ao HUD B; acusa rótulos do HUD antigo fora da tela.
KNOWN_FAILING=" test_text_layout "

mkdir -p "$LOG_DIR"

if [ ! -d .godot/imported ]; then
	echo "== Importando o projeto (primeira vez) =="
	"$GODOT" --headless --path . --import > "$LOG_DIR/_import.log" 2>&1
fi

failed=()
known=()
total=0
for f in tests/test_*.gd; do
	name="$(basename "$f" .gd)"
	if [ -n "$FILTER" ] && [[ "$name" != *"$FILTER"* ]]; then
		continue
	fi
	total=$((total + 1))
	start=$(date +%s)
	timeout "$TIMEOUT_S" "$GODOT" --headless --path . -s "res://$f" -- --fresh > "$LOG_DIR/$name.log" 2>&1
	rc=$?
	secs=$(( $(date +%s) - start ))
	result="$(grep -a 'RESULT' "$LOG_DIR/$name.log" | tail -1)"
	if [ $rc -eq 0 ]; then
		printf 'ok    %-24s %4ss  %s\n' "$name" "$secs" "$result"
	elif [[ "$KNOWN_FAILING" == *" $name "* ]]; then
		printf 'CONH  %-24s %4ss  %s (falha conhecida)\n' "$name" "$secs" "$result"
		known+=("$name")
	else
		printf 'FALHA %-24s %4ss  %s (rc=%s, log: %s)\n' "$name" "$secs" "$result" "$rc" "$LOG_DIR/$name.log"
		grep -a '^FAIL\|SCRIPT ERROR' "$LOG_DIR/$name.log" | head -10 | sed 's/^/        /'
		failed+=("$name")
	fi
done

echo
echo "== $total testes, ${#failed[@]} falhas, ${#known[@]} falhas conhecidas =="
if [ ${#failed[@]} -gt 0 ]; then
	echo "Falharam: ${failed[*]}"
	exit 1
fi
exit 0
