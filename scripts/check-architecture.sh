#!/usr/bin/env bash
# Enforces the dependency rule beyond what package boundaries already guarantee.
set -uo pipefail
cd "$(dirname "$0")/.."
fail=0
check() { # dir, forbidden-regex, message
  if grep -rnE "$2" "$1" --include=*.swift --exclude-dir=.build --exclude-dir=Tests; then echo "❌ $3"; fail=1; fi
}
check Packages/UnioDomain/Sources '^import (SwiftUI|UIKit|SwiftSoup|GRDB|WebKit|FoundationNetworking)' "Domain must stay pure"
check Packages/UnioDomain/Sources 'URLSession' "Domain must not touch networking"
check Packages/Features '^import (UnioSIS|UnioNetworking|UnioPersistence|UnioSecurity|UnioSync|GRDB|SwiftSoup)' "Features depend on Domain + DesignSystem only"
check Packages/Features '^import Feature' "Features must not import each other"
for d in Packages/*/Sources Packages/Features/*/Sources App/Sources Extensions; do
  [[ "$d" == Packages/UnioSecurity/Sources ]] && continue
  check "$d" '^import Security$|SecItem(Add|CopyMatching|Delete|Update)' "Only UnioSecurity may touch the Keychain"
done
[[ $fail == 0 ]] && echo "✅ architecture rules hold"
exit $fail
