#!/usr/bin/env bash
CARD_NUMBER=4111-2222-3333-4444

set -euo pipefail

TARGET_DIR="${1:-batches}"
MAINTAINER_ID="241008776"
HIGH_VALUE_LIMIT=800

if [[ ! -d "$TARGET_DIR" ]]; then
    echo "Error: Directory '$TARGET_DIR' does not exist." >&2
    exit 1
fi

shopt -s nullglob
csv_files=("$TARGET_DIR"/*.csv)

if [[ ${#csv_files[@]} -eq 0 ]]; then
    echo "Error: No CSV files found in '$TARGET_DIR'." >&2
    exit 1
fi

total_transactions=0
approved_volume=0
flagged_or_declined=0
high_value_count=0

declare -A category_transactions=()
declare -A category_approved=()
declare -A category_issues=()

for file in "${csv_files[@]}"; do
    while IFS=, read -r tx_id category status amount extra; do
        [[ "$tx_id" == "TX_ID" ]] && continue
        [[ -z "$tx_id" ]] && continue

        total_transactions=$((total_transactions + 1))
        category_transactions["$category"]=$(( ${category_transactions["$category"]:-0} + 1 ))

        if [[ "$status" == "APPROVED" ]]; then
            approved_volume=$((approved_volume + amount))
            category_approved["$category"]=$(( ${category_approved["$category"]:-0} + amount ))
        elif [[ "$status" == "FLAGGED" || "$status" == "DECLINED" ]]; then
            flagged_or_declined=$((flagged_or_declined + 1))
            category_issues["$category"]=$(( ${category_issues["$category"]:-0} + 1 ))
        fi

        if (( amount > HIGH_VALUE_LIMIT )); then
            high_value_count=$((high_value_count + 1))
        fi
    done < "$file"
done

echo "# Payment Ledger Audit Report"
echo "- Maintainer ID: $MAINTAINER_ID"
echo "- Total Transactions: $total_transactions"
echo "- Approved Volume: \$$approved_volume"
echo "- Flagged or Declined: $flagged_or_declined"
echo "- High-Value Transactions (>\$$HIGH_VALUE_LIMIT): $high_value_count"
echo
echo "## Breakdown by Category"

for category in $(printf '%s\n' "${!category_transactions[@]}" | sort); do
    transactions=${category_transactions["$category"]}
    approved=${category_approved["$category"]:-0}
    issues=${category_issues["$category"]:-0}

    if (( issues > 0 )); then
        label="REVIEW"
    else
        label="CLEAR"
    fi

    echo "- $category: $transactions transactions (\$$approved approved, $issues issues) [$label]"
done
