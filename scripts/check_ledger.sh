#!/usr/bin/env bash

set -uo pipefail

failures=0

fail() {
    echo "FAIL: $1" >&2
    failures=$((failures + 1))
}

pass() {
    echo "PASS: $1"
}

check_structure() {
    echo "Phase 1: Repository Structure"

    local paths=(
        "batches"
        "scripts"
        "tests/sample_batches"
        "tests/expected_output.txt"
    )

    local path
    for path in "${paths[@]}"; do
        if [[ -e "$path" ]]; then
            pass "$path exists"
        else
            fail "$path is missing"
        fi
    done
}

check_scripts() {
    echo "Phase 2: Script Hygiene and Syntax"

    local script
    for script in scripts/*.sh; do
        [[ -e "$script" ]] || continue

        if [[ -x "$script" ]]; then
            pass "$script is executable"
        else
            fail "$script is not executable"
        fi

        IFS= read -r first_line < "$script" || true

        if [[ "$first_line" == "#!/usr/bin/env bash" || "$first_line" == "#!/bin/bash" ]]; then
            pass "$script has a valid shebang"
        else
            fail "$script has an invalid shebang"
        fi

        if bash -n "$script"; then
            pass "$script syntax is valid"
        else
            fail "$script has syntax errors"
        fi
    done
}

check_secrets() {
    echo "Phase 3: Secret Scan"

    if grep -rnE --exclude="check_ledger.sh" \
        'CARD_NUMBER=|CVV=|SECRET_KEY=' batches/ scripts/; then
        fail "Potential secrets detected"
    else
        pass "No hardcoded secrets detected"
    fi
}

check_csv_schema() {
    echo "Phase 4: CSV Schema Validation"

    shopt -s nullglob
    local csv_files=(batches/*.csv)

    if [[ ${#csv_files[@]} -eq 0 ]]; then
        fail "No CSV files found in batches/"
        return
    fi

    local file
    for file in "${csv_files[@]}"; do
        if [[ ! -s "$file" ]]; then
            fail "$file is empty"
            continue
        fi

        local line_number=0
        local tx_id category status amount extra

        while IFS=, read -r tx_id category status amount extra || [[ -n "${tx_id:-}${category:-}${status:-}${amount:-}${extra:-}" ]]; do
            line_number=$((line_number + 1))

            if (( line_number == 1 )); then
                if [[ "$tx_id" == "TX_ID" && "$category" == "CATEGORY" && "$status" == "STATUS" && "$amount" == "AMOUNT" && -z "$extra" ]]; then
                    continue
                else
                    fail "$file has an invalid CSV header"
                    continue
                fi
            fi

            if [[ -n "$extra" || -z "$tx_id" || -z "$category" ]]; then
                fail "$file line $line_number has an invalid number of columns or empty fields"
                continue
            fi

            if [[ ! "$status" =~ ^(APPROVED|DECLINED|FLAGGED)$ ]]; then
                fail "$file line $line_number has an invalid status"
                continue
            fi

            if [[ ! "$amount" =~ ^[0-9]+$ ]] || (( amount <= 0 )); then
                fail "$file line $line_number has an invalid amount"
                continue
            fi

        done < "$file"

        pass "$file schema checked"
    done
}

check_functional_test() {
    echo "Phase 5: Functional Test"

    if diff -u <(./scripts/generate_ledger.sh tests/sample_batches) tests/expected_output.txt; then
        pass "Generated report matches expected output"
    else
        fail "Generated report does not match expected output"
    fi
}

check_structure
check_scripts
check_secrets
check_csv_schema
check_functional_test

echo

if (( failures == 0 )); then
    echo "RESULT: ALL CHECKS PASSED!"
    exit 0
else
    echo "RESULT: $failures CHECK(S) FAILED!" >&2
    exit 1
fi
