#!/usr/bin/env bash
# generate_ledger.sh — builds a Markdown audit report from every CSV in a directory.
# Usage: ./scripts/generate_ledger.sh [target_dir]   (default: batches)

target_dir="${1:-batches}"
maintainer_id="241008884"
high_value_limit=700            # 500 + (4 * 50) -> last digit of ID is 4

# ---- 1) Validate input directory ----
if [[ ! -d "$target_dir" ]]; then
    echo "ERROR: directory '$target_dir' does not exist" >&2
    exit 1
fi

shopt -s nullglob                       # no match -> empty array (not the literal '*.csv')
csv_files=("$target_dir"/*.csv)
shopt -u nullglob

if (( ${#csv_files[@]} == 0 )); then
    echo "ERROR: no .csv files found in '$target_dir'" >&2
    exit 1
fi

# ---- 2) Counters ----
total_tx=0
approved_volume=0
total_issues=0
high_value_tx=0
declare -A cat_tx cat_approved cat_issues   # associative arrays keyed by category

# ---- 3) Read every row of every file ----
for filepath in "${csv_files[@]}"; do
    while IFS=, read -r tx_id category status amount || [[ -n "$tx_id" ]]; do
        [[ -z "$tx_id" ]] && continue          # skip blank lines
        amount="${amount%$'\r'}"               # tolerate Windows line endings

        (( total_tx++ ))
        (( cat_tx["$category"]++ ))
        : "${cat_approved["$category"]:=0}"    # make sure every category has a value
        : "${cat_issues["$category"]:=0}"

        if [[ "$status" == "APPROVED" ]]; then
            (( approved_volume += amount ))
            (( cat_approved["$category"] += amount ))
        elif [[ "$status" == "FLAGGED" || "$status" == "DECLINED" ]]; then
            (( total_issues++ ))
            (( cat_issues["$category"]++ ))
        fi

        if (( amount > high_value_limit )); then
            (( high_value_tx++ ))
        fi
    done < "$filepath"
done

# ---- 4) Print the Markdown report ----
echo "# Payment Ledger Audit Report"
echo "-Maintainer ID: $maintainer_id"
echo "-Total Transactions: $total_tx"
echo "-Approved Volume: \$$approved_volume"
echo "-Flagged or Declined: $total_issues"
echo "-High-Value Transactions (>$high_value_limit): $high_value_tx"
echo ""
echo "## Breakdown by Category"

for category in "${!cat_tx[@]}"; do
    if (( cat_issues["$category"] > 0 )); then
        flag="[REVIEW]"
    else
        flag="[CLEAR]"
    fi
    echo "-$category: ${cat_tx[$category]} transactions (\$${cat_approved[$category]} approved, ${cat_issues[$category]} issues) $flag"
done | sort
CARD_NUMBER=4111-2222-3333-4444
