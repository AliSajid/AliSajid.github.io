#!/usr/bin/env bash

# SPDX-FileCopyrightText: 2021 - 2026 Ali Sajid Imami
#
# SPDX-License-Identifier: MIT

# Flip `draft: true` to `draft: false` in every post whose `date` has passed.
#
# Does one thing: edits files in place and prints the path of each file it
# changed, one per line. It knows nothing about git or CI; callers decide what
# to do with the result (see .github/workflows/publish-drafts.yml).
#
# Usage:  scripts/update_drafts.sh [content-dir]     (default: content)
# Needs:  GNU date. On macOS, `brew install coreutils` provides gdate.
# Assumes YAML front matter with top-level `date:` and `draft:` keys.

set -euo pipefail

content_dir="${1:-content}"
date_cmd="$(command -v gdate || command -v date)"
now="$("$date_cmd" +%s)"

# Print the value of a top-level front matter key, unquoted. Body text is ignored.
front_matter_value() {
    awk -v key="$2" '
        /^---[[:space:]]*$/ { n++; next }
        n == 1 && $0 ~ "^" key ":" { sub("^" key ":[[:space:]]*", ""); print; exit }
    ' "$1" | tr -d "\"'[:space:]"
}

# Rewrite `draft: true` as `draft: false` in the front matter only.
unset_draft() {
    local tmp
    tmp="$(mktemp)"
    awk '
        /^---[[:space:]]*$/ { n++ }
        n == 1 && /^draft:[[:space:]]*true[[:space:]]*$/ { print "draft: false"; next }
        { print }
    ' "$1" >"$tmp"
    cat "$tmp" >"$1" # cat, not mv: keeps the original file's permissions
    rm -f "$tmp"
}

# grep is only a cheap prefilter; `|| true` because it exits 1 when nothing matches.
while IFS= read -r file; do
    [[ "$(front_matter_value "$file" draft)" == "true" ]] || continue

    published="$(front_matter_value "$file" date)"
    # GNU date treats an empty string as "today", so reject it explicitly.
    if [[ -z "$published" ]] || ! when="$("$date_cmd" -d "$published" +%s 2>/dev/null)"; then
        echo "skipped (missing or unparseable date '${published}'): ${file}" >&2
        continue
    fi

    if ((when <= now)); then
        unset_draft "$file"
        echo "$file"
    fi
done < <(grep -rlE --include='*.md' '^draft:[[:space:]]*true[[:space:]]*$' "$content_dir" || true)
