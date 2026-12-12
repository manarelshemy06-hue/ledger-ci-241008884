#!/usr/bin/env bash
# check_ledger.sh — 5-phase CI Quality Gate for the payment ledger repo.
# Exit 0 = every check passed, exit 1 = at least one check failed.

cd "$(dirname "$0")/.." || exit 1      # always run from the repo root

failures=0

pass() { echo "  [PASS] $1"; }
fail() { echo "  [FAIL] $1"; (( failures++ )); }

# ---------- Phase 1: Structure ----------
check_structure() {
    echo "== Phase 1: Repository structure =="
    local dir
    for dir in batches scripts tests/sample_batches; do
        if [[ -d "$dir" ]]; then pass "directory '$dir' exists"
        else fail "directory '$dir' is missing"; fi
    done
    if [[ -f tests/expected_output.txt ]]; then pass "file 'tests/expected_output.txt' exists"
    else fail "file 'tests/expected_output.txt' is missing"; fi
}

# ---------- Phase 2: Script hygiene & syntax ----------
check_scripts() {
    echo "== Phase 2: Script hygiene & syntax =="
    local script first_line
    for script in scripts/*.sh; do
        [[ -e "$script" ]] || { fail "no scripts found in scripts/"; return; }

        first_line="$(head -n 1 "$script")"
        if [[ "$first_line" == "#!/usr/bin/env bash" || "$first_line" == "#!/bin/bash" ]]; then
            pass "$script has a valid shebang"
        else
            fail "$script has an invalid shebang: '$first_line'"
        fi

        if [[ -x "$script" ]]; then pass "$script is executable"
        else fail "$script is NOT executable (run: chmod +x $script)"; fi

        if bash -n "$script" 2>/dev/null; then pass "$script passes 'bash -n' syntax check"
        else fail "$script has syntax errors (bash -n)"; fi
    done
}

# ---------- Phase 3: Secret scan ----------
check_secrets() {
    echo "== Phase 3: Secret scan =="
    local hits
    hits="$(grep -rnE --exclude="check_ledger.sh" 'CARD_NUMBER=|CVV=|SECRET_KEY=' batches/ scripts/)"
    if [[ -n "$hits" ]]; then
        fail "possible leaked secret(s) found:"
        echo "$hits" | sed 's/^/         /'
    else
        pass "no leaked secrets found"
    fi
}

# ---------- Phase 4: CSV schema validation ----------
check_batches() {
    echo "== Phase 4: CSV schema validation =="
    local file line_no bad tx_id category status amount extra
    for file in batches/*.csv; do
        [[ -e "$file" ]] || { fail "no CSV files found in batches/"; return; }

        if [[ ! -s "$file" ]]; then
            fail "$file is empty"
            continue
        fi

        line_no=0
        bad=0
        while IFS=, read -r tx_id category status amount extra || [[ -n "$tx_id" ]]; do
            (( line_no++ ))
            amount="${amount%$'\r'}"
            if [[ -z "$tx_id" || -z "$category" || -n "$extra" ]]; then
                fail "$file line $line_no: expected exactly 4 columns"; bad=1; continue
            fi
            if [[ ! "$status" =~ ^(APPROVED|DECLINED|FLAGGED)$ ]]; then
                fail "$file line $line_no: invalid STATUS '$status'"; bad=1
            fi
            if [[ ! "$amount" =~ ^[0-9]+$ ]]; then
                fail "$file line $line_no: invalid AMOUNT '$amount'"; bad=1
            fi
        done < "$file"

        (( bad == 0 )) && pass "$file: all $line_no rows are valid"
    done
}

# ---------- Phase 5: Functional test ----------
check_functional_test() {
    echo "== Phase 5: Functional test (diff -u) =="
    if diff -u <(./scripts/generate_ledger.sh tests/sample_batches) tests/expected_output.txt; then
        pass "generate_ledger.sh output matches tests/expected_output.txt"
    else
        fail "generate_ledger.sh output does NOT match tests/expected_output.txt (see diff above)"
    fi
}

check_structure
check_scripts
check_secrets
check_batches
check_functional_test

echo "======================================"
if (( failures == 0 )); then
    echo "RESULT: ALL CHECKS PASSED!"
    exit 0
else
    echo "RESULT: $failures CHECK(S) FAILED!" >&2
    exit 1
fi
