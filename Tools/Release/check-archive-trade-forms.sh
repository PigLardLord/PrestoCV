#!/usr/bin/env bash
# Checks that the trade CVs an archive ships are the sources' forms, byte for byte (#873). The tests of TradeCVs, which
# ci_scripts/ci_post_xcodebuild.sh runs beside this check after an archive, hold the sources' forms to the SHA-256 the
# owner approved in TradeCVs/Sources/TradeCVsBundled/Forms/approved.json (ApprovedListTests): together they fail an
# archive that holds a form changed since the owner's yes, or one the approved list does not name.
#
# The archive's folder of forms is found by its approved.json, wherever the resource bundle that holds it is (Xcode
# names it TradeCVs_TradeCVsBundled.bundle). Its regular files must be the sources' folder's, with the same names and
# bytes; Finder's .DS_Store, which Xcode does not copy, is left out on both sides, and so are folders, which hold no
# bytes. A link or any other entry that is neither a file nor a folder in the archive's folder fails. An archive with
# no such folder passes only while the sources hold no form (the app links the forms from #874 on); more than one
# folder fails. Every difference is printed, then the check fails.
#
#   Tools/Release/check-archive-trade-forms.sh <path to PrestoCV.xcarchive>
#
# Tools/SourceChecks (ArchiveTradeFormsScriptTests) tests this check on fixture archives, on Linux and on a Mac.
set -euo pipefail
ARCHIVE="${1:?usage: check-archive-trade-forms.sh <archive>}"
ARCHIVE="${ARCHIVE%/}"
APP="$ARCHIVE/Products/Applications/PrestoCV.app"
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
SOURCES_PATH="TradeCVs/Sources/TradeCVsBundled/Forms"
SOURCES="$ROOT/$SOURCES_PATH"
fail() { echo "::error::$1"; exit 1; }
problems=0
problem() { echo "::error::$1"; problems=$((problems + 1)); }

[ -d "$APP" ] || fail "no PrestoCV.app in $ARCHIVE"
[ -f "$SOURCES/approved.json" ] || fail "no approved list at $SOURCES_PATH/approved.json"

# files <folder>: its regular files but Finder's, as paths relative to it, one a line, sorted.
files() { (cd "$1" && find . -type f ! -name .DS_Store | sed 's#^\./##' | LC_ALL=C sort); }
# others <folder>: what in it is neither a regular file nor a folder, the same way.
others() { (cd "$1" && find . ! -type f ! -type d | sed 's#^\./##' | LC_ALL=C sort); }
# listed <path> <list>: whether the path is a line of the list.
listed() { grep -qxF -- "$1" <<< "$2"; }
# joined <separator>: the lines of the input on one line, the separator between them.
joined() { awk -v separator="$1" 'NR > 1 { printf "%s", separator } { printf "%s", $0 }'; }

source_files="$(files "$SOURCES")" || fail "cannot list $SOURCES_PATH"
folders="$(find "$APP" -name approved.json | while IFS= read -r list; do dirname "$list"; done | LC_ALL=C sort)" \
  || fail "cannot search $APP for approved.json"

if [ -z "$folders" ]; then
  forms="$(grep -vxF -e README.md -e approved.json <<< "$source_files" || true)"
  if [ -n "$forms" ]; then
    message="the sources hold trade forms ($(joined ", " <<< "$forms")), and the archive holds no folder of trade forms"
    fail "$message (no approved.json) to check them against"
  fi
  echo "the archive holds no folder of trade forms, and the sources no form: trade form checks passed"
  exit 0
fi
if [ "$(grep -c . <<< "$folders")" -ne 1 ]; then
  names=""
  while IFS= read -r folder; do names="$names ${folder#"$ARCHIVE"/}"; done <<< "$folders"
  fail "the archive holds more than one folder of trade forms:$names"
fi
FOLDER="$folders"
FOLDER_PATH="${FOLDER#"$ARCHIVE"/}"

odd="$(others "$FOLDER")" || fail "cannot list $FOLDER_PATH"
while IFS= read -r path; do
  [ -z "$path" ] || problem "the archive's folder of trade forms holds $path, which is not a regular file or a folder"
done <<< "$odd"
archive_files="$(files "$FOLDER")" || fail "cannot list $FOLDER_PATH"
while IFS= read -r path; do
  [ -n "$path" ] || continue
  if ! listed "$path" "$source_files"; then
    problem "the archive holds $path, which the sources do not"
  elif ! cmp -s "$FOLDER/$path" "$SOURCES/$path"; then
    problem "the archive's $path is not the sources', byte for byte"
  fi
done <<< "$archive_files"
while IFS= read -r path; do
  [ -z "$path" ] || listed "$path" "$archive_files" || problem "the archive lacks $path, which the sources hold"
done <<< "$source_files"

[ "$problems" -eq 0 ] || exit 1
count="$(grep -c . <<< "$archive_files" || true)"
echo "$FOLDER_PATH holds the sources' $count files of trade forms, byte for byte: trade form checks passed"
