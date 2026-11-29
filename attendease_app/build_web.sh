#!/bin/sh
# Rebuild the Flutter web app into ../attendease_web (deployed on Vercel as a static site).
# Usage (from attendease_app/):  ./build_web.sh        then commit + push attendease_web/
set -e
cd "$(dirname "$0")"
flutter build web --release --dart-define-from-file=config/prod.json
rm -rf ../attendease_web
cp -R build/web ../attendease_web
rm -f ../attendease_web/flutter.js.map
rm -rf build
echo "Done. Now: git add ../attendease_web && git commit -m 'Update web build' && git push"
