#!/usr/bin/env bash
# Planits rebrand: renames the user-visible product name in an upstream Itsaplan checkout.
# Run at build time on a clean upstream tree (CI does this for every release); never commit
# its output. Idempotent. Exits non-zero if a visible old name survives, so an upstream
# rewording fails the build instead of shipping half-branded.
#
# Left alone on purpose: X-Itsaplan-* webhook headers (a protocol), the showcase copy that
# links to itsaplan.dev, "It's a Plan Pro" (upstream's paid edition, which those features
# need), @itsaplan/* package names, env vars, the license.
set -euo pipefail
BRAND="$(cd "$(dirname "$0")/.." && pwd)/brand"
cd "${1:-.}"

NAME="Planits"
OLD="It('|&#39;)s a Plan"  # &#39; is the HTML-escaped form a mailer test expects

# perl, not sed: same behavior on GNU (CI) and BSD (macOS).
sub() { local expr=$1; shift; perl -pi -e "$expr" "$@"; }

# 1. Plain "It's a Plan" -> Planits wherever it is product name in code and emails.
# Newline list, word-split on purpose: repo paths hold no spaces, and this stays portable
# across GNU grep, BSD grep and ugrep (their -Z flags differ).
files=$(grep -rl --include='*.ts' --include='*.tsx' --include='*.js' -E "$OLD" \
  apps/web/src apps/web/public apps/api/src packages/auth/src packages/mailer/src || true)
# shellcheck disable=SC2086
[[ -n "$files" ]] && sub "s/It(?:'|&#39;)s a Plan(?! Pro)/$NAME/g" $files

# 2. UI translations: only the keys that name this product (not the itsaplan.dev showcase).
sub "s/(\"internalPage\":\s*\"[^\"]*)ItsAPlan/\${1}$NAME/" apps/web/messages/*/common.json
sub "s/^(  \"label\":\s*\"[^\"]*)\QIt's a Plan\E(?! Pro)/\${1}$NAME/" apps/web/messages/*/onboarding.json

# 3. Spots spelled "Itsaplan"/"ItsAPlan" that users or agents read.
sub "s/^Itsaplan is a project tracker/$NAME is a project tracker/" apps/api/src/mcp/instructions.ts
sub "s/\{ name: 'itsaplan', title: 'Itsaplan'/{ name: 'planits', title: '$NAME'/" apps/api/src/mcp/server.ts
sub "s/\`Work on Itsaplan issue /\`Work on $NAME issue /" apps/web/src/features/issue/utils/issuePrompt.ts
sub "s/'ItsAPlan page'/'$NAME page'/" apps/web/src/components/common/editor/LinkPreviewDialog.test.tsx

# 4. Logo and icons: brand/ mirrors upstream paths and replaces those files whole. A path
# upstream no longer has fails the build, so a moved logo is not left unused. Only static
# files in apps/web/public may be new (favicon.ico, which upstream does not ship).
while IFS= read -r f; do
  rel=${f#"$BRAND"/}
  [[ -e "$rel" || "$rel" == apps/web/public/* ]] ||
    { echo "planits-rebrand: upstream has no $rel — move it in brand/" >&2; exit 1; }
  cp "$f" "$rel"
done < <(find "$BRAND" -type f)

# Check: no visible old name left outside the allow-list.
left=$(grep -rn -E "It[’']s a Plan|Itsaplan issue|title: 'Itsaplan'|\"ItsAPlan page\"|\"internalPage\": \"[^\"]*ItsAPlan" \
  apps/web/src apps/web/public apps/web/messages apps/api/src packages/auth/src packages/mailer/src \
  | grep -v -E 'messages/[^/]+/onboarding\.json:[0-9]+:\s+"(body|heading)":' \
  | perl -ne 'next if s/It(?:\x27|\xe2\x80\x99)s a Plan Pro//gr !~ /It(?:\x27|\xe2\x80\x99)s a Plan|Itsaplan issue|Itsaplan\x27|ItsAPlan/; print' || true)
if [[ -n "$left" ]]; then
  echo "planits-rebrand: old name still visible — add a rule to scripts/planits-rebrand.sh:" >&2
  echo "$left" >&2
  exit 1
fi
echo "planits-rebrand: OK"
