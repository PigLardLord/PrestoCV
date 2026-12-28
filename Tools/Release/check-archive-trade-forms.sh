#!/usr/bin/env bash
# Checks that the trade CVs and the phrase bank's files an archive ships are the sources', byte for byte (#873, ADR
# 0048). The tests of TradeCVs, which ci_scripts/ci_post_xcodebuild.sh runs beside this check after an archive, hold the
# sources' files to the SHA-256 the owner approved in the approved.json of each folder of
# TradeCVs/Sources/TradeCVsBundled, Forms (ApprovedListTests) and Bank (ApprovedBankTests): together they fail an
# archive that holds a file changed since the owner's yes, or one the approved list does not name.
#
# Each of the archive's two folders is found by its name and its approved.json, wherever the resource bundle that holds
# it is (Xcode names it TradeCVs_TradeCVsBundled.bundle); an approved.json in a folder of any other name fails. The
# folder's regular files must be the sources' folder's, with the same names and bytes; Finder's .DS_Store, which Xcode
# does not copy, is left out on both sides, and so are folders, which hold no bytes. A link or any other entry that is
# neither a file nor a folder fails. An archive with no such folder passes only while the sources' folder holds nothing
# but its list and README (the app links the forms from #874 on); more than one fails. Every difference is printed, then
# the check fails.
#
#   Tools/Release/check-archive-trade-forms.sh <path to PrestoCV.xcarchive>
#
# Tools/SourceChecks (ArchiveTradeFormsScriptTests) tests this check on fixture archives, on Linux and on a Mac.
set -euo pipefail
ARCHIVE="${1:?usage: check-archive-trade-forms.sh <archive>}"
ARCHIVE="${ARCHIVE%/}"
APP="$ARCHIVE/Products/Applications/PrestoCV.app"
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
BUNDLED="TradeCVs/Sources/TradeCVsBundled"
fail() { echo "::error::$1"; exit 1; }
problems=0
problem() { echo "::error::$1"; problems=$((problems + 1)); }

[ -d "$APP" ] || fail "no PrestoCV.app in $ARCHIVE"

# files <folder>: its regular files but Finder's, as paths relative to it, one a line, sorted.
files() { (cd "$1" && find . -type f ! -name .DS_Store | sed 's#^\./##' | LC_ALL=C sort); }
# others <folder>: what in it is neither a regular file nor a folder, the same way.
others() { (cd "$1" && find . ! -type f ! -type d | sed 's#^\./##' | LC_ALL=C sort); }
# listed <path> <list>: whether the path is a line of the list.
listed() { grep -qxF -- "$1" <<< "$2"; }
# joined <separator>: the lines of the input on one line, the separator between them.
joined() { awk -v separator="$1" 'NR > 1 { printf "%s", separator } { printf "%s", $0 }'; }

lists="$(find "$APP" -name approved.json | LC_ALL=C sort)" || fail "cannot search $APP for approved.json"

# check <folder of the sources> <what it holds> <what one of them is>: the archive's folder of that name against it.
check() {
  local name="$1" what="$2" one="$3" before="$problems"
  local sources_path="$BUNDLED/$name" sources="$ROOT/$BUNDLED/$name"
  local source_files folders held names folder folder_path odd archive_files path count
  [ -f "$sources/approved.json" ] || fail "no approved list at $sources_path/approved.json"
  source_files="$(files "$sources")" || fail "cannot list $sources_path"
  folders="$(grep -E "/$name/approved\.json\$" <<< "$lists" | sed 's#/approved\.json$##' || true)"

  if [ -z "$folders" ]; then
    held="$(grep -vxF -e README.md -e approved.json <<< "$source_files" || true)"
    if [ -n "$held" ]; then
      problem "the sources hold $what ($(joined ", " <<< "$held")), and the archive holds no folder of $what$NO_LIST"
      return
    fi
    echo "the archive holds no folder of $what, and the sources no $one: checks of the $what passed"
    return
  fi
  if [ "$(grep -c . <<< "$folders")" -ne 1 ]; then
    names=""
    while IFS= read -r folder; do names="$names ${folder#"$ARCHIVE"/}"; done <<< "$folders"
    problem "the archive holds more than one folder of $what:$names"
    return
  fi
  folder="$folders"
  folder_path="${folder#"$ARCHIVE"/}"

  odd="$(others "$folder")" || fail "cannot list $folder_path"
  while IFS= read -r path; do
    [ -z "$path" ] || problem "the archive's folder of $what holds $path, which is not a regular file or a folder"
  done <<< "$odd"
  archive_files="$(files "$folder")" || fail "cannot list $folder_path"
  while IFS= read -r path; do
    [ -n "$path" ] || continue
    if ! listed "$path" "$source_files"; then
      problem "the archive holds $path, which the sources do not"
    elif ! cmp -s "$folder/$path" "$sources/$path"; then
      problem "the archive's $path is not the sources', byte for byte"
    fi
  done <<< "$archive_files"
  while IFS= read -r path; do
    [ -z "$path" ] || listed "$path" "$archive_files" || problem "the archive lacks $path, which the sources hold"
  done <<< "$source_files"

  [ "$problems" -eq "$before" ] || return 0
  count="$(grep -c . <<< "$archive_files" || true)"
  echo "$folder_path holds the sources' $count files, byte for byte: checks of the $what passed"
}

NO_LIST=" (no approved.json) to check them against"
while IFS= read -r list; do
  case "$list" in
    "" | */Forms/approved.json | */Bank/approved.json) ;;
    *) problem "the archive holds ${list#"$ARCHIVE"/}, in no folder this check knows" ;;
  esac
done <<< "$lists"
check Forms "trade forms" form
check Bank "phrase bank files" file
[ "$problems" -eq 0 ] || exit 1
