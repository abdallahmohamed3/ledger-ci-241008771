#!/usr/bin/env bash

failures=0

check_structure() {
    local dir file
    for dir in batches scripts tests/sample_batches; do
        if [[ ! -d "$dir" ]]; then
            echo "[FAIL] Missing required directory: $dir"
            failures=$(( failures + 1 ))
        fi
    done

    for file in tests/expected_output.txt; do
        if [[ ! -f "$file" ]]; then
            echo "[FAIL] Missing required file: $file"
            failures=$(( failures + 1 ))
        fi
    done
}

check_scripts() {
    local script first_line
    shopt -s nullglob
    local scripts=(scripts/*.sh)
    shopt -u nullglob

    if (( ${#scripts[@]} == 0 )); then
        echo "[FAIL] No shell scripts found in scripts/"
        failures=$(( failures + 1 ))
        return
    fi

    for script in "${scripts[@]}"; do
        read -r first_line < "$script"
        first_line="${first_line%$'\r'}"
        if [[ "$first_line" != "#!/usr/bin/env bash" && "$first_line" != "#!/bin/bash" ]]; then
            echo "[FAIL] Invalid shebang in $script: '$first_line'"
            failures=$(( failures + 1 ))
        fi

        if [[ ! -x "$script" ]]; then
            echo "[FAIL] Script is not executable: $script"
            failures=$(( failures + 1 ))
        fi

        if ! bash -n "$script"; then
            echo "[FAIL] Syntax error in $script"
            failures=$(( failures + 1 ))
        fi
    done
}

check_secrets() {
    local matches
    if matches=$(grep -rnE --exclude="check_ledger.sh" "(CARD_NUMBER|CVV|SECRET_KEY)=" batches/ scripts/ 2>/dev/null); then
        echo "[FAIL] Potential hardcoded secret detected:"
        echo "$matches"
        failures=$(( failures + 1 ))
    fi
}

check_batches() {
    local csv line_num tx_id category status amount extra
    shopt -s nullglob
    local csvs=(batches/*.csv)
    shopt -u nullglob

    if (( ${#csvs[@]} == 0 )); then
        echo "[FAIL] No CSV files found in batches/"
        failures=$(( failures + 1 ))
        return
    fi

    for csv in "${csvs[@]}"; do
        if [[ ! -s "$csv" ]]; then
            echo "[FAIL] CSV file is empty: $csv"
            failures=$(( failures + 1 ))
            continue
        fi

        line_num=0
        while IFS=, read -r tx_id category status amount extra; do
            line_num=$(( line_num + 1 ))
            amount="${amount%$'\r'}"
            extra="${extra%$'\r'}"

            if [[ -z "$tx_id" || -z "$category" || -n "$extra" ]]; then
                echo "[FAIL] $csv:$line_num - Must have exactly 4 non-empty columns"
                failures=$(( failures + 1 ))
                continue
            fi

            if [[ ! "$status" =~ ^(APPROVED|DECLINED|FLAGGED)$ ]]; then
                echo "[FAIL] $csv:$line_num - Invalid status '$status'"
                failures=$(( failures + 1 ))
            fi

            if [[ ! "$amount" =~ ^[0-9]+$ ]]; then
                echo "[FAIL] $csv:$line_num - Invalid amount '$amount'"
                failures=$(( failures + 1 ))
            fi
        done < "$csv"
    done
}

check_functional_test() {
    if ! diff -u <(./scripts/generate_ledger.sh tests/sample_batches) tests/expected_output.txt; then
        echo "[FAIL] Functional test failed: output does not match tests/expected_output.txt"
        failures=$(( failures + 1 ))
    fi
}

check_structure
check_scripts
check_secrets
check_batches
check_functional_test

if (( failures == 0 )); then
    echo "RESULT: ALL CHECKS PASSED!"
    exit 0
else
    echo "RESULT: $failures CHECK(S) FAILED!" >&2
    exit 1
fi
