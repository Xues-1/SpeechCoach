# CI_CD_AND_SIGNING.md — Windows-to-iOS GitHub Actions & Ad-Hoc `.ipa` Signing Playbook

## 1. Verified Certificate & Provisioning Profile Metadata

Extracted directly from `0c1cbb72_dist.mobileprovision` (never commit the raw `.p12` or `.mobileprovision` files to Git):

| Property | Verified Value | CI / XcodeGen Impact |
|---|---|---|
| **Profile File** | `0c1cbb72_dist.mobileprovision` | Stored in GitHub Secret `PROVISIONING_PROFILE_BASE64` |
| **Certificate File** | `0c1cbb72_dist.p12` | Stored in GitHub Secret `P12_BASE64` + `P12_PASSWORD` |
| **Team Identifier** | `QS6V848373` | Used for `DEVELOPMENT_TEAM` and `ExportOptions.plist` `teamID` |
| **Signing Certificate CN** | `iPhone Distribution: Oleg Kovalev (QS6V848373)` | Auto-detected in CI via `security find-identity` |
| **Explicit Application ID** | `QS6V848373.app.radish7547.citrine9441` | **Not a wildcard** — app Bundle ID **must** be `app.radish7547.citrine9441` |
| **Profile UUID** | `7aedcad8-f6a0-44f7-8720-3580e460a344` | Extracted dynamically in CI from the decoded profile |
| **Distribution Type** | Ad-Hoc (`ProvisionedDevices: 1`, `get-task-allow: false`) | `ExportOptions.plist` `method` **must** be `ad-hoc` |
| **Expiration Date** | `2027-08-16` (UTC) | Rotate secrets before this date |
| **Key Included Entitlements** | `keychain-access-groups` (`QS6V848373.*`), time-sensitive notifications, multitasking camera access | Supports Keychain API key storage, streak reminders, and optional front-camera gaze check |

## 2. One-Time Windows Setup (GitHub Secrets)

Run these PowerShell commands on your Windows 11 machine from the folder containing `0c1cbb72_dist.p12` and `0c1cbb72_dist.mobileprovision`, then paste each clipboard output into **GitHub Repo -> Settings -> Secrets and variables -> Actions -> New repository secret**:

1. **`P12_BASE64`**
```powershell
[Convert]::ToBase64String([IO.File]::ReadAllBytes(".\0c1cbb72_dist.p12")) | Set-Clipboard
```

2. **`PROVISIONING_PROFILE_BASE64`**
```powershell
[Convert]::ToBase64String([IO.File]::ReadAllBytes(".\0c1cbb72_dist.mobileprovision")) | Set-Clipboard
```

3. **`P12_PASSWORD`**
   - Paste the password for `0c1cbb72_dist.p12` directly into the GitHub Secret value field.

## 3. Repository `.gitignore`

```gitignore
# Signing secrets & build artifacts (NEVER COMMIT)
*.p12
*.mobileprovision
*.cer
*.key
*.ipa
*.xcarchive
build/
ExportOptions.plist

# Generated Xcode project & user state
*.xcodeproj
*.xcworkspace
xcuserdata/
.DS_Store
.swiftpm/

# Local-only UI inspiration screenshots (never commit)
ui_reference/
```

## 4. `project.yml` (XcodeGen Spec)

Explicitly locks `PRODUCT_BUNDLE_IDENTIFIER` to `app.radish7547.citrine9441` and `DEVELOPMENT_TEAM` to `QS6V848373` so the generated `.xcodeproj` matches `0c1cbb72_dist.mobileprovision` with zero case or prefix mismatches.

```yaml
name: SpeechCoach
options:
  deploymentTarget:
    iOS: "26.0"
settings:
  base:
    SWIFT_VERSION: "6.0"
    TARGETED_DEVICE_FAMILY: "1"
    DEVELOPMENT_TEAM: "QS6V848373"
    MARKETING_VERSION: "0.1.0"
    CURRENT_PROJECT_VERSION: "1"
targets:
  SpeechCoach:
    type: application
    platform: iOS
    sources:
      - path: SpeechCoach
    settings:
      base:
        PRODUCT_BUNDLE_IDENTIFIER: "app.radish7547.citrine9441"
        INFOPLIST_KEY_CFBundleDisplayName: "SpeechCoach"
    info:
      path: SpeechCoach/Info.plist
      properties:
        CFBundleDisplayName: SpeechCoach
        UILaunchScreen: {}
        NSMicrophoneUsageDescription: "Analyzes your speaking pace, pauses, and vocal intonation during practice drills."
        NSSpeechRecognitionUsageDescription: "Transcribes your practice sessions on-device to detect filler words and articulation."
        NSCameraUsageDescription: "Optional front-camera eye-contact check during Practice Studio rehearsals. No video is recorded or saved."
```

## 5. Tier 1 Workflow: `.github/workflows/compile.yml` (Fast 60–90s Check)

Triggers on every push to `main`. Selects the newest installed Xcode on `macos-latest`, generates `SpeechCoach.xcodeproj`, and runs an unsigned build check to catch Swift 6 concurrency and import errors fast.

```yaml
name: Fast Compile Check
on:
  push:
    branches: [main]
jobs:
  compile:
    runs-on: macos-latest
    steps:
      - uses: actions/checkout@v4
      - name: Select Latest Installed Xcode
        run: |
          LATEST_XCODE=$(ls -d /Applications/Xcode*.app | sort -V | tail -n 1)
          echo "Using Xcode: $LATEST_XCODE"
          sudo xcode-select -s "$LATEST_XCODE"
          xcodebuild -version
      - name: Install XcodeGen
        run: brew install xcodegen
      - name: Generate Xcode Project
        run: xcodegen generate
      - name: Fast Build Check
        run: |
          xcodebuild build \
            -project SpeechCoach.xcodeproj \
            -scheme SpeechCoach \
            -configuration Debug \
            -destination "generic/platform=iOS" \
            CODE_SIGN_IDENTITY="" \
            CODE_SIGNING_REQUIRED=NO \
            CODE_SIGNING_ALLOWED=NO
```

## 6. Tier 2 Workflow: `.github/workflows/build-ipa.yml` (Signed Ad-Hoc `.ipa`)

Triggers manually (`workflow_dispatch`) or on `v*` tags. Dynamically extracts `UUID`, `TEAM_ID`, `BUNDLE_ID`, and `SIGN_IDENTITY` from the imported secrets so manual signing succeeds cleanly on every run.

```yaml
name: Build Signed IPA
on:
  workflow_dispatch:
  push:
    tags: ["v*"]
jobs:
  build-ipa:
    runs-on: macos-latest
    steps:
      - uses: actions/checkout@v4
      - name: Select Latest Installed Xcode
        run: |
          LATEST_XCODE=$(ls -d /Applications/Xcode*.app | sort -V | tail -n 1)
          echo "Using Xcode: $LATEST_XCODE"
          sudo xcode-select -s "$LATEST_XCODE"
          xcodebuild -version
      - name: Install XcodeGen & Generate Project
        run: |
          brew install xcodegen
          xcodegen generate
      - name: Install Distribution Certificate & Provisioning Profile
        env:
          P12_BASE64: ${{ secrets.P12_BASE64 }}
          P12_PASSWORD: ${{ secrets.P12_PASSWORD }}
          PROFILE_BASE64: ${{ secrets.PROVISIONING_PROFILE_BASE64 }}
        run: |
          mkdir -p ~/Library/MobileDevice/Provisioning\ Profiles
          echo "$P12_BASE64" | base64 --decode > cert.p12
          echo "$PROFILE_BASE64" | base64 --decode > profile.mobileprovision

          security cms -D -i profile.mobileprovision > profile.plist
          UUID=$(/usr/libexec/PlistBuddy -c 'Print :UUID' profile.plist)
          TEAM_ID=$(/usr/libexec/PlistBuddy -c 'Print :TeamIdentifier:0' profile.plist)
          APP_ID=$(/usr/libexec/PlistBuddy -c 'Print :Entitlements:application-identifier' profile.plist)
          BUNDLE_ID="${APP_ID#${TEAM_ID}.}"

          cp profile.mobileprovision ~/Library/MobileDevice/Provisioning\ Profiles/"$UUID.mobileprovision"

          security create-keychain -p actions build.keychain
          security list-keychains -d user -s build.keychain
          security default-keychain -s build.keychain
          security unlock-keychain -p actions build.keychain
          security set-keychain-settings -t 3600 -u build.keychain
          security import cert.p12 -k build.keychain -P "$P12_PASSWORD" -T /usr/bin/codesign -T /usr/bin/security
          security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k actions build.keychain

          SIGN_IDENTITY=$(security find-identity -v -p codesigning build.keychain | grep -o '"[^"]*"' | head -n 1 | tr -d '"')
          echo "Resolved UUID=$UUID TEAM_ID=$TEAM_ID BUNDLE_ID=$BUNDLE_ID SIGN_IDENTITY=$SIGN_IDENTITY"

          echo "UUID=$UUID" >> "$GITHUB_ENV"
          echo "TEAM_ID=$TEAM_ID" >> "$GITHUB_ENV"
          echo "BUNDLE_ID=$BUNDLE_ID" >> "$GITHUB_ENV"
          echo "SIGN_IDENTITY=$SIGN_IDENTITY" >> "$GITHUB_ENV"
      - name: Archive & Export Signed IPA
        run: |
          xcodebuild archive \
            -project SpeechCoach.xcodeproj \
            -scheme SpeechCoach \
            -configuration Release \
            -destination "generic/platform=iOS" \
            -archivePath build/SpeechCoach.xcarchive \
            DEVELOPMENT_TEAM="$TEAM_ID" \
            PRODUCT_BUNDLE_IDENTIFIER="$BUNDLE_ID" \
            CODE_SIGN_STYLE="Manual" \
            CODE_SIGN_IDENTITY="$SIGN_IDENTITY" \
            PROVISIONING_PROFILE_SPECIFIER="$UUID"

          cat <<EOF > ExportOptions.plist
          <?xml version="1.0" encoding="UTF-8"?>
          <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
          <plist version="1.0">
          <dict>
            <key>method</key><string>ad-hoc</string>
            <key>teamID</key><string>$TEAM_ID</string>
            <key>signingStyle</key><string>manual</string>
            <key>signingCertificate</key><string>$SIGN_IDENTITY</string>
            <key>provisioningProfiles</key>
            <dict>
              <key>$BUNDLE_ID</key><string>$UUID</string>
            </dict>
          </dict>
          </plist>
          EOF

          xcodebuild -exportArchive \
            -archivePath build/SpeechCoach.xcarchive \
            -exportOptionsPlist ExportOptions.plist \
            -exportPath build/ipa
      - name: Clean Up Temporary Cert Files
        if: always()
        run: rm -f cert.p12 profile.mobileprovision profile.plist ExportOptions.plist
      - uses: actions/upload-artifact@v4
        with:
          name: SpeechCoach-Signed-IPA
          path: build/ipa/*.ipa
```

## 7. Windows-to-iPhone Live Debugging (Optional)

Once `SpeechCoach-Signed-IPA` is installed on your iPhone 15 Pro, stream live runtime logs or inspect crashes directly from Windows 11 over USB:

```powershell
pip install pymobiledevice3
pymobiledevice3 syslog live -m SpeechCoach
```
