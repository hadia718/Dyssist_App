# fix_gradle.ps1
# Run this whenever you get "Could not read workspace metadata" Gradle errors.
# Usage: .\fix_gradle.ps1

Write-Host "Clearing corrupted Gradle transform cache..." -ForegroundColor Yellow
Remove-Item -Recurse -Force "$env:USERPROFILE\.gradle\caches\8.14\transforms" -ErrorAction SilentlyContinue

Write-Host "Running flutter clean..." -ForegroundColor Yellow
flutter clean

Write-Host "`nDone! Now run: flutter run" -ForegroundColor Green
