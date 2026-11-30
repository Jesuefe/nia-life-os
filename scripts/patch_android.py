#!/usr/bin/env python3
"""
Patches the Gradle files that `flutter create` generates, in CI only.
  --sign      use the release keystore from env (NIA_KEYSTORE_FILE, NIA_KEYSTORE_PASSWORD, NIA_KEY_ALIAS, NIA_KEY_PASSWORD)
  --firebase  apply the Google Services plugin (needs android/app/google-services.json)
"""
import pathlib
import re
import sys

android = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 and not sys.argv[1].startswith("--") else "app/android")
flags = set(a for a in sys.argv[1:] if a.startswith("--"))

app_kts = android / "app" / "build.gradle.kts"
settings_kts = android / "settings.gradle.kts"
if not app_kts.exists() or not settings_kts.exists():
    sys.exit(f"Expected Kotlin DSL Gradle files in {android}; found none. Update patch_android.py for this Flutter version.")

app = app_kts.read_text()
settings = settings_kts.read_text()

if "--firebase" in flags and "com.google.gms.google-services" not in settings:
    settings, n = re.subn(
        r'(\n(\s*)id\("dev\.flutter\.flutter-plugin-loader"\)[^\n]*)',
        r'\1\n\2id("com.google.gms.google-services") version "4.4.2" apply false',
        settings, count=1)
    if n == 0:
        sys.exit("Could not add google-services to settings.gradle.kts")
    app, n = re.subn(
        r'(\n(\s*)id\("dev\.flutter\.flutter-gradle-plugin"\))',
        r'\1\n\2id("com.google.gms.google-services")',
        app, count=1)
    if n == 0:
        sys.exit("Could not add google-services to app/build.gradle.kts")
    print("firebase: google-services plugin applied")

if "--sign" in flags and 'create("release")' not in app:
    block = '''    signingConfigs {
        create("release") {
            storeFile = file(System.getenv("NIA_KEYSTORE_FILE") ?: "nia.jks")
            storePassword = System.getenv("NIA_KEYSTORE_PASSWORD")
            keyAlias = System.getenv("NIA_KEY_ALIAS")
            keyPassword = System.getenv("NIA_KEY_PASSWORD")
        }
    }

    buildTypes {'''
    app, n = re.subn(r'    buildTypes \{', block, app, count=1)
    if n == 0:
        sys.exit("Could not find buildTypes in app/build.gradle.kts")
    app, n = re.subn(r'signingConfig\s*=\s*signingConfigs\.getByName\("debug"\)',
                     'signingConfig = signingConfigs.getByName("release")', app)
    if n == 0:
        sys.exit("Could not switch release build to the release signing config")
    print("sign: release signing config applied")

app_kts.write_text(app)
settings_kts.write_text(settings)
