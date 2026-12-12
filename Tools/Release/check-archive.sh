#!/usr/bin/env bash
# Checks an archive before it is uploaded: the bundle identifier, the display name, the version and build, the privacy
# manifest (it must be a valid property list, the same as the source manifest PrestoCV/PrivacyInfo.xcprivacy, which
# ReleaseHygieneTests checks against the code, and it must declare no tracking, no tracking domain and no collected data
# type: the app tracks nothing and collects nothing), the encryption declaration, the app icon, the oldest iOS release the app supports (MinimumOSVersion, which
# Xcode writes from IPHONEOS_DEPLOYMENT_TARGET: the check reads what the archive says, not what the sources set, so a
# target that no source check can read is found here), and the document types that "Open in PrestoCV" needs. They are
# PDF, then the ZIP of LinkedIn's data archive (#166), each with role Viewer and rank Alternate, and the app never opens
# them in place; the app declares no type of its own (no exported or imported type declaration). Tools/SourceChecks (ReleaseHygieneTests and DocumentTypesTests) requires
# the same of the source Info.plist and the target's settings, so change both together. Fails on the first thing that
# is wrong.
#
#   Tools/Release/check-archive.sh <path to PrestoCV.xcarchive>
#
# Tools/Release/check-archive-selftest.sh tests this check on fake archives.
set -euo pipefail
# The oldest iOS release the app supports (#180). Tools/SourceChecks requires it to be the release its own check holds.
MINIMUM_OS_VERSION="26.5"
ARCHIVE="${1:?usage: check-archive.sh <archive>}"
APP="$ARCHIVE/Products/Applications/PrestoCV.app"
PLIST="$APP/Info.plist"
read_key() { /usr/libexec/PlistBuddy -c "Print :$1" "$PLIST" 2>/dev/null; }
fail() { echo "::error::$1"; exit 1; }
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"

[ -d "$APP" ] || fail "no PrestoCV.app in $ARCHIVE"
[ "$(read_key CFBundleIdentifier)" = "com.PigLardLord.prestocv" ] || fail "unexpected bundle identifier: $(read_key CFBundleIdentifier)"
[ "$(read_key CFBundleDisplayName)" = "PrestoCV" ] || fail "unexpected display name: $(read_key CFBundleDisplayName)"
[ -n "$(read_key CFBundleShortVersionString)" ] || fail "no version"
[ -n "$(read_key CFBundleVersion)" ] || fail "no build number"
[ "$(read_key ITSAppUsesNonExemptEncryption)" = "false" ] || fail "ITSAppUsesNonExemptEncryption is not false"
[ -f "$APP/PrivacyInfo.xcprivacy" ] || fail "no privacy manifest in the app bundle"

# The privacy manifest the archive ships is read, not only found. The two are compared as property lists (both converted
# to JSON by plutil with sorted keys), so that the format and the order of the keys do not matter.
MANIFEST="$APP/PrivacyInfo.xcprivacy"
SOURCE_MANIFEST="$ROOT/PrestoCV/PrivacyInfo.xcprivacy"
[ -f "$SOURCE_MANIFEST" ] || fail "no source privacy manifest at PrestoCV/PrivacyInfo.xcprivacy"
plutil -lint "$MANIFEST" >/dev/null 2>&1 || fail "the privacy manifest is not a valid property list"
[ "$(plutil -type NSPrivacyTracking "$MANIFEST" 2>/dev/null)" = "bool" ] \
  && [ "$(plutil -extract NSPrivacyTracking raw -o - "$MANIFEST")" = "false" ] || fail "NSPrivacyTracking is not the boolean false"
# no_entries <key>: the key is absent, or an empty array.
no_entries() {
  local type
  type="$(plutil -type "$1" "$MANIFEST" 2>/dev/null)" || return 0
  [ "$type" = "array" ] && [ "$(plutil -extract "$1" raw -o - "$MANIFEST")" = "0" ]
}
no_entries NSPrivacyTrackingDomains || fail "the privacy manifest lists tracking domains"
no_entries NSPrivacyCollectedDataTypes || fail "the privacy manifest declares collected data types"
# -r sorts the keys of every dictionary, so that the order of the keys in the file does not matter (without it plutil
# lists them in an order that depends on the file). Each conversion is checked on its own.
manifest_json="$(plutil -convert json -r -o - "$MANIFEST" 2>/dev/null)" || fail "the privacy manifest cannot be converted to JSON"
source_json="$(plutil -convert json -r -o - "$SOURCE_MANIFEST" 2>/dev/null)" || fail "the source privacy manifest cannot be converted to JSON"
[ "$manifest_json" = "$source_json" ] || fail "the privacy manifest differs from the source manifest PrestoCV/PrivacyInfo.xcprivacy"
[ -n "$(read_key CFBundleIcons:CFBundlePrimaryIcon:CFBundleIconName)" ] || fail "no app icon"

# The document types' contract, as the source checks require it: ReleaseHygieneTests (infoPlistOpensPDFs,
# infoPlistDeclaresNoTypes, theInfoPlistBuildsOnEveryPlatform) and DocumentTypesTests (pdfIsDeclaredAtTheAlternateRank,
# aPDFIsNeverOpenedInPlace, macOSOpensInPlace). The in-place key comes from the target's settings, NO for the iOS SDKs,
# so an iOS archive holds false. Those checks read typed values, and PlistBuddy prints a string "false", a number or a
# dictionary with the key 0 the same way as the right type, so here the types are checked with plutil, which names
# them. Its key paths are separated by dots, and an array index is a number.
plist_type() { plutil -type "$1" "$PLIST" 2>/dev/null; }
plist_value() { plutil -extract "$1" raw -o - "$PLIST" 2>/dev/null; }
DOCUMENT_TYPES="CFBundleDocumentTypes"
plist_type "$DOCUMENT_TYPES" >/dev/null || fail "the app declares no document type"
[ "$(plist_type "$DOCUMENT_TYPES")" = "array" ] || fail "$DOCUMENT_TYPES is not an array"
plist_type "$DOCUMENT_TYPES.0" >/dev/null || fail "the app declares no document type"
if plist_type "$DOCUMENT_TYPES.2" >/dev/null; then fail "the app declares more than two document types"; fi
# document_type <index> <its place in words> <its one content type> <the content type's name>
document_type() {
  local type="$DOCUMENT_TYPES.$1" content="$DOCUMENT_TYPES.$1.LSItemContentTypes"
  plist_type "$type" >/dev/null || fail "the app declares no $2 document type"
  [ "$(plist_type "$type")" = "dictionary" ] || fail "the $2 document type is not a dictionary"
  [ "$(plist_type "$content")" = "array" ] || fail "the $2 document type's content types are not an array"
  [ "$(plist_type "$content.0")" = "string" ] && [ "$(plist_value "$content.0")" = "$3" ] \
    && ! plist_type "$content.1" >/dev/null || fail "the $2 document type is not $4 only"
  [ "$(plist_value "$type.CFBundleTypeRole")" = "Viewer" ] || fail "the $2 document type's role is not Viewer"
  [ "$(plist_value "$type.LSHandlerRank")" = "Alternate" ] || fail "the $2 document type's rank is not Alternate"
}
document_type 0 first com.adobe.pdf PDF
document_type 1 second public.zip-archive ZIP
plist_type LSSupportsOpeningDocumentsInPlace >/dev/null || fail "LSSupportsOpeningDocumentsInPlace is missing"
[ "$(plist_type LSSupportsOpeningDocumentsInPlace)" = "bool" ] || fail "LSSupportsOpeningDocumentsInPlace is not a boolean"
in_place="$(plist_value LSSupportsOpeningDocumentsInPlace)"
[ "$in_place" = "false" ] || fail "LSSupportsOpeningDocumentsInPlace is $in_place, not false"
for declaration in UTExportedTypeDeclarations UTImportedTypeDeclarations; do
  if read_key "$declaration" >/dev/null; then fail "the app declares $declaration"; fi
done

# The oldest iOS release the archive runs on. It is compared as numbers, so that 26.10 is later than 26.5.
# release_at_least <release> <minimum>: both are one to three numbers separated by dots.
release_at_least() {
  local IFS=.
  local -a release=($1) minimum=($2)
  local part
  for part in 0 1 2; do
    local have=$((10#${release[part]:-0})) want=$((10#${minimum[part]:-0}))
    [ "$have" -gt "$want" ] && return 0
    [ "$have" -lt "$want" ] && return 1
  done
  return 0
}
plist_type MinimumOSVersion >/dev/null || fail "MinimumOSVersion is missing"
[ "$(plist_type MinimumOSVersion)" = "string" ] || fail "MinimumOSVersion is not a string"
minimum_os="$(plist_value MinimumOSVersion)"
[[ "$minimum_os" =~ ^[0-9]+(\.[0-9]+){0,2}$ ]] || fail "MinimumOSVersion is not a release: $minimum_os"
release_at_least "$minimum_os" "$MINIMUM_OS_VERSION" || fail "MinimumOSVersion is $minimum_os, below $MINIMUM_OS_VERSION"

echo "$(read_key CFBundleDisplayName) $(read_key CFBundleShortVersionString) ($(read_key CFBundleVersion)), $(read_key CFBundleIdentifier): archive checks passed"
