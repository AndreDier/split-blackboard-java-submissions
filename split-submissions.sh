#!/usr/bin/env bash
#
# split-submissions.sh - sorts each student's Java files into a folder of their own:
#
#   <output>/<username>/src/                 the student's Java code
#   <output>/<username>/test/                the student's unit tests
#   <output>/<username>/submission-note.txt  Blackboard's submission note (date, comments)
#   <output>/<username>/<other files>        data files, PDFs, ... (the program runs from here)
#
# A file is a test if it imports JUnit or uses @Test. Files are renamed to their
# original names (the Blackboard prefix is removed) or to their public class name.
# Zips are extracted. Only each student's latest attempt is used. The submissions
# folder is not changed.

if [ -z "${BASH_VERSINFO:-}" ] || (( BASH_VERSINFO[0] < 4 || (BASH_VERSINFO[0] == 4 && BASH_VERSINFO[1] < 4) )); then
    echo "This script requires Bash 4.4 or newer." >&2
    exit 1
fi
shopt -s nullglob

if [[ $# -lt 1 || $# -gt 2 || $1 == -h || $1 == --help ]]; then
    echo "Usage: ${0##*/} <submissions-folder> [output-folder]"
    echo "The output folder defaults to <submissions-folder>-split."
    exit 1
fi

DIR=${1%/}
[[ -d $DIR ]] || { echo "Not a directory: $DIR" >&2; exit 1; }
OUT=${2:-$DIR-split}
mkdir -p "$OUT" || exit 1
DIR=$(cd "$DIR" && pwd)
OUT=$(cd "$OUT" && pwd)
[[ $OUT != "$DIR" ]] || { echo "The output folder must differ from the submissions folder." >&2; exit 1; }

TMP=$(mktemp -d "${TMPDIR:-/tmp}/split-submissions.XXXXXX") || exit 1
trap 'rm -rf -- "$TMP"' EXIT

# Blackboard names: <Assignment>_<user>_attempt_<time>_<original name>
student_of() {
    local name=$1 user
    if [[ $name == *_attempt_* ]]; then
        user=${name%%_attempt_*}
        user=${user##*_}
    else
        user=$(awk -F'_' '{print $2}' <<< "$name")
    fi
    printf '%s' "$user"
}
attempt_of()       { [[ $1 =~ _attempt_([^_.]+) ]] && printf '%s' "${BASH_REMATCH[1]}"; }
original_name_of() { if [[ $1 =~ _attempt_[^_]+_(.+)$ ]]; then printf '%s' "${BASH_REMATCH[1]}"; else printf '%s' "$1"; fi; }

public_class_of() {
    LC_ALL=C sed -nE 's/^[[:space:]]*public[[:space:]]+((abstract|final|sealed|non-sealed|strictfp|static)[[:space:]]+)*(class|interface|enum|record)[[:space:]]+([A-Za-z_$][A-Za-z0-9_$]*).*/\4/p' "$1" | head -n 1
}
is_test_file() {
    LC_ALL=C grep -qE '^[[:space:]]*import[[:space:]]+(static[[:space:]]+)?org\.junit|@(Test|ParameterizedTest|RepeatedTest)\b' "$1"
}

# Group the files by student.
declare -A FILES=()
for f in "$DIR"/*; do
    [[ -f $f ]] || continue
    student=$(student_of "${f##*/}")
    if [[ -z $student ]]; then
        echo "Skipping (can't tell which student): ${f##*/}"
        continue
    fi
    FILES[$student]+="$f"$'\n'
done
(( ${#FILES[@]} )) || { echo "No submissions found in $DIR." >&2; exit 1; }
mapfile -t STUDENTS < <(printf '%s\n' "${!FILES[@]}" | LC_ALL=C sort -f)

for student in "${STUDENTS[@]}"; do
    raw="$TMP/$student"
    dest="$OUT/$student"
    mkdir -p "$raw"

    mapfile -t paths < <(printf '%s' "${FILES[$student]}")

    # Use only the latest attempt.
    latest=""
    for p in "${paths[@]}"; do
        ts=$(attempt_of "${p##*/}")
        [[ $ts > $latest ]] && latest=$ts
    done

    rm -rf -- "$dest"
    mkdir -p "$dest/src" "$dest/test"

    # Unpack the latest attempt into the scratch folder. Blackboard's submission
    # note (<Assignment>_<user>_attempt_<time>.txt) goes straight to the student folder.
    n=0
    note=0
    for p in "${paths[@]}"; do
        ts=$(attempt_of "${p##*/}")
        [[ -n $ts && $ts != "$latest" ]] && continue
        name=$(original_name_of "${p##*/}")
        n=$((n + 1))
        mkdir -p "$raw/$n"
        if [[ ${p##*/} =~ _attempt_[^_]+\.txt$ ]]; then
            cp -- "$p" "$dest/submission-note.txt"
            note=1
        elif [[ ${name,,} == *.zip ]]; then
            unzip -qq -o "$p" -d "$raw/$n" > /dev/null 2>&1
        else
            cp -- "$p" "$raw/$n/$name"
        fi
    done

    # Java files, newest first, so when the same class appears twice the newest copy is kept.
    mapfile -d '' -t java < <(
        find "$raw" -type f -iname '*.java' ! -path '*/__MACOSX/*' ! -name '._*' -printf '%T@\t%p\0' \
            | sort -z -rn | cut -z -f2-)

    srcs=0 tests=0
    for f in "${java[@]}"; do
        cls=$(public_class_of "$f")
        target=${cls:+$cls.java}
        target=${target:-${f##*/}}
        if is_test_file "$f"; then folder=test; else folder=src; fi
        [[ -e $dest/$folder/$target ]] && continue
        cp -- "$f" "$dest/$folder/$target"
        if [[ $folder == test ]]; then tests=$((tests + 1)); else srcs=$((srcs + 1)); fi
    done

    # Every other file (data files, PDFs, ...) goes in the student's folder, which is
    # where the program runs from, so "data.txt" is found. IDE and build leftovers
    # (.idea, .git, out/, bin/, target/, .class, .iml) and Mac junk are skipped.
    mapfile -d '' -t others < <(
        find "$raw" -type f ! -iname '*.java' ! -name '*.class' ! -name '*.iml' ! -name '._*' ! -name '.DS_Store' \
            ! -path '*/__MACOSX/*' ! -path '*/.*/*' ! -path '*/out/*' ! -path '*/bin/*' ! -path '*/target/*' \
            -print0 | sort -z)
    copied=()
    for f in "${others[@]}"; do
        target=${f##*/}
        if [[ -e $dest/$target ]]; then
            base=${target%.*} ext=${target##*.} i=2
            [[ $base == "$target" ]] && ext="" || ext=".$ext"
            while [[ -e "$dest/$base($i)$ext" ]]; do i=$((i + 1)); done
            target="$base($i)$ext"
        fi
        cp -- "$f" "$dest/$target"
        copied+=("$target")
    done

    printf '%-20s %2d java, %2d test' "$student" "$srcs" "$tests"
    (( note )) || printf ', no submission note'
    (( ${#copied[@]} )) && printf ', other files: %s' "$(IFS=,; echo "${copied[*]}" | sed 's/,/, /g')"
    echo
done

echo
echo "Done: $OUT"
