#!/bin/bash
# Build the documentation site, in Japanese and English, into .build/docs/docc-table-format.
# Fails if an article for users is in only one language, if a table in the articles has a mistake or is not
# formatted, or if docc gives a warning.
# To view it: python3 -m http.server -d .build/docs, then open http://localhost:8000/docc-table-format/
set -euo pipefail

cd "$(dirname "$0")/.."

usage() { (cd "docs/$1/DocCTableFormat.docc/Usage" && find . -name '*.md' | sort); }
if ! diff <(usage ja) <(usage en); then
  echo "error: these articles for users are only in Japanese (<) or only in English (>)" >&2
  exit 1
fi

swift run docc-table-format lint 'docs/ja/DocCTableFormat.docc/**/*.md' 'docs/en/DocCTableFormat.docc/**/*.md'

# The site is served under the name of the repository, as on GitHub Pages.
base=docc-table-format
site=".build/docs/$base"
rm -rf "$site"
mkdir -p "$site"

for lang in ja en; do
  xcrun docc convert "docs/$lang/DocCTableFormat.docc" \
    --output-path "$site/$lang" \
    --fallback-display-name DocCTableFormat \
    --fallback-bundle-identifier docc-table-format \
    --hosting-base-path "$base/$lang" \
    --experimental-enable-custom-templates \
    --warnings-as-errors
done

# docc has no option for the language: its pages say en-US, and its script sets that again when a page opens.
# So change both the pages and the default locale of the script, which also translates headings such as "Topics".
# The script of Xcode 26 does not read the default from that list, so also check that it does.
# The license of docc-render asks that changed files say so, so mark each of them.
changed='Modified by Scripts/build-docs.sh of docc-table-format.'
find "$site/ja" -name '*.html' -exec sed -i '' "s|<html lang=\"en-US\"|<!-- $changed --><html lang=\"ja\"|" {} +
sed -i '' -e "1s|^|/* $changed */|" -e 's/"slug":"en-US","default":true/"slug":"en-US"/' \
  -e 's/"slug":"ja-JP"/"slug":"ja-JP","default":true/' "$site"/ja/js/index.*.js
if [ -n "$(find "$site/ja" -name '*.html' -exec grep -L '<html lang="ja"' {} +)" ] ||
  ! grep -q '"slug":"ja-JP","default":true' "$site"/ja/js/index.*.js ||
  ! grep -q '\.default)\.slug' "$site"/ja/js/index.*.js ||
  grep -q '"slug":"en-US","default":true' "$site"/ja/js/index.*.js; then
  echo "error: could not set the language of the Japanese pages; it needs Xcode 27 or later, or docc's output has changed" >&2
  exit 1
fi

# The colors are only in the Japanese catalog, so that the two languages cannot differ.
cp "$site/ja/theme-settings.json" "$site/en/theme-settings.json"

# Give the tables a background and a border color of their own. docc has no theme settings for them, so add rules to the
# style sheet. table-border is a key of ours, and :root makes its rule win over docc's own for the cells.
# Unlike docc's own dark colors, those of the theme also apply to print, so print the headings and code of a dark page in black.
rule='table{background:var(--color-fill-secondary)}'
rule+=':root table td,:root table th{border-color:var(--color-table-border)}'
rule+='@media print{body{--color-figure-gray:#000!important}code,code *{color:#000!important}}'
sed -i '' "1s|^|/* $changed */$rule|" "$site"/ja/css/index.*.css "$site"/en/css/index.*.css

cat >"$site/index.html" <<HTML
<!doctype html>
<html lang="ja">
<meta charset="utf-8">
<title>DocCTableFormat</title>
<meta http-equiv="refresh" content="0; url=/$base/ja/documentation/docctableformat/">
<a href="/$base/ja/documentation/docctableformat/">DocCTableFormat</a>
</html>
HTML

# The notices for the code of docc that the pages run and style sheets they use.
cp docs/site-third-party-notices.txt "$site/THIRD-PARTY-NOTICES.txt"

echo "$site"
