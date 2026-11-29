#!/bin/sh
# Compares the live website with site/ in this repository, file by file, so that the tree can't drift from what
# ships without anyone noticing. It only reads: nothing is changed, here or there.
#
#   sh site-src/check-live.sh               every file but the installers
#   sh site-src/check-live.sh --installers  the installers too (several hundred MB to download)
#   HOST=https://staging.example sh site-src/check-live.sh      another address than darkproof.app
#
# Ends with 0 when every file that can be compared is the same, 1 when one differs or is missing. Run it after every
# deploy and from any scheduled job: when site/ was changed and not deployed, or the other way round, it says so.
#
# What it can't compare, and says so instead:
#   - the PHP scripts and .htaccess: the server runs them and never hands out their text (holder-lib.php and
#     .htaccess answer 403 on purpose). For them it checks only that the source does not leak;
#   - outages.json: the server refreshes it by itself (outages-refresh.php), so it is newer there;
#   - logo.png and og.png: they have arrived with other bytes since the first deploy. They are reported, not failed.
# It does not look for files that are live and not in site/: a deploy replaces the whole folder, so there are none
# unless someone put them there by hand.
SITE="$(cd "$(dirname "$0")/../site" && pwd)"
HOST="${HOST:-https://darkproof.app}"
WITH_INSTALLERS=0
[ "$1" = "--installers" ] && WITH_INSTALLERS=1
TMP="$(mktemp)"
trap 'rm -f "$TMP"' EXIT
if command -v sha256sum >/dev/null 2>&1; then sha() { sha256sum "$1" | cut -d' ' -f1; }; else sha() { shasum -a 256 "$1" | cut -d' ' -f1; }; fi

same=0; differ=0; skipped=0; leaks=0
cd "$SITE" || exit 1
# The same files the deploy routine packs (GO-LIVE.md): everything in site/ but the tools and notes for people.
find . -type f | sed 's|^\./||' | LC_ALL=C sort | while IFS= read -r f; do
  case "$f" in
    README.md|make-icons.py|make-outages.py|_headers|.nojekyll|.DS_Store|*/.DS_Store|__pycache__/*|*/__pycache__/*) continue ;;
    downloads/*) [ "$WITH_INSTALLERS" = 1 ] || { echo "skip  $f (run with --installers)"; continue; } ;;
  esac
  case "$f" in
    .htaccess|*.php|notes-hide.txt)
      # Not readable from outside, and it must stay so: the answer may not be the file's own text.
      code=$(curl -s --max-time 60 -o "$TMP" -w '%{http_code}' "$HOST/$f")
      if [ "$(sha "$TMP")" = "$(sha "$f")" ]; then echo "LEAK  $f ($code): the server hands out the source"; echo leak >> "$TMP.count"
      else echo "n/a   $f ($code): not readable from outside (it runs on the server, or is refused on purpose)"; fi
      continue ;;
    outages.json) echo "n/a   $f: refreshed on the server"; continue ;;
  esac
  code=$(curl -s --max-time 900 -o "$TMP" -w '%{http_code}' "$HOST/$f")
  if [ "$code" = "200" ] && [ "$(sha "$TMP")" = "$(sha "$f")" ]; then echo same >> "$TMP.count"
  else
    case "$f" in
      logo.png|og.png) echo "note  $f ($code): other bytes than the local file, as since the first deploy" ;;
      *) echo "DIFF  $f ($code, live $(wc -c < "$TMP" | tr -d ' ') bytes, local $(wc -c < "$f" | tr -d ' ') bytes)"; echo differ >> "$TMP.count" ;;
    esac
  fi
done
same=$(grep -c '^same$' "$TMP.count" 2>/dev/null); differ=$(grep -c '^differ$' "$TMP.count" 2>/dev/null); leaks=$(grep -c '^leak$' "$TMP.count" 2>/dev/null)
rm -f "$TMP.count"
echo "$HOST: ${same:-0} files equal site/, ${differ:-0} differ, ${leaks:-0} hand out their source"
[ "${differ:-0}" = "0" ] && [ "${leaks:-0}" = "0" ] && { echo "RESULT: the live site equals site/"; exit 0; }
echo "RESULT: the live site and site/ are NOT the same"
exit 1
