"""Připraví gradle build Androidu (android/build, adresář je v .gitignore, protože je velký a dá se vygenerovat):
rozbalí build šablonu Godotu, přidá plugin ApexSignIn (android_plugin/), závislosti Credential Manageru,
registraci pluginu v manifestu a JDK 21 pro gradle (Gradle 8.11 neumí JDK 25 z Android Studia).
Spuštění: python tools/setup_android_build.py   (pak export z Godotu s gradle_build/use_gradle_build=true)
"""
import os, pathlib, shutil, sys, zipfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
BUILD = ROOT / "android" / "build"
TEMPLATE = pathlib.Path.home() / "AppData/Roaming/Godot/export_templates/4.8.stable/android_source.zip"
JDK = pathlib.Path.home() / ".jdks/ms-21.0.12.1"
PKG_DIR = BUILD / "src/main/java/cz/ugga/apexblitz"


def edit(path, old, new):
    s = path.read_bytes().decode("utf-8")
    nl = "\r\n" if "\r\n" in s else "\n"
    s = s.replace("\r\n", "\n")
    if new in s:
        return
    assert s.count(old) == 1, f"{path}: nenalezeno {old!r}"
    path.write_bytes(s.replace(old, new).replace("\n", nl).encode("utf-8"))


def main():
    if not (BUILD / "build.gradle").exists():
        BUILD.mkdir(parents=True, exist_ok=True)
        with zipfile.ZipFile(TEMPLATE) as z:
            z.extractall(BUILD)
        (ROOT / "android" / ".build_version").write_text("4.8.stable\n")
    (BUILD / ".gdignore").write_text("")  # Godot jinak exportuje i soubory z build šablony
    PKG_DIR.mkdir(parents=True, exist_ok=True)
    shutil.copy(ROOT / "android_plugin" / "ApexSignIn.java", PKG_DIR / "ApexSignIn.java")
    edit(BUILD / "build.gradle",
         '    implementation "androidx.fragment:fragment:$versions.fragmentVersion"\n',
         '    implementation "androidx.fragment:fragment:$versions.fragmentVersion"\n'
         '    implementation "androidx.credentials:credentials:1.5.0"\n'
         '    implementation "androidx.credentials:credentials-play-services-auth:1.5.0"\n'
         '    implementation "com.google.android.libraries.identity.googleid:googleid:1.1.1"\n')
    edit(BUILD / "src/main/AndroidManifest.xml",
         '        <profileable\n',
         '        <meta-data\n            android:name="org.godotengine.plugin.v2.ApexSignIn"\n'
         '            android:value="cz.ugga.apexblitz.ApexSignIn" />\n\n        <profileable\n')
    # Push notifikace (Firebase Cloud Messaging, plugin ApexPush + google-services.json v kořeni projektu)
    shutil.copy(ROOT / "android_plugin" / "ApexPush.java", PKG_DIR / "ApexPush.java")
    shutil.copy(ROOT / "google-services.json", BUILD / "google-services.json")
    edit(BUILD / "settings.gradle",
         "        id 'com.android.asset-pack' version versions.androidGradlePlugin\n",
         "        id 'com.android.asset-pack' version versions.androidGradlePlugin\n"
         "        id 'com.google.gms.google-services' version '4.4.2'\n")
    edit(BUILD / "build.gradle",
         "    id 'org.jetbrains.kotlin.android'\n",
         "    id 'org.jetbrains.kotlin.android'\n    id 'com.google.gms.google-services'\n")
    edit(BUILD / "build.gradle",
         '    implementation "com.google.android.libraries.identity.googleid:googleid:1.1.1"\n',
         '    implementation "com.google.android.libraries.identity.googleid:googleid:1.1.1"\n'
         '    implementation platform("com.google.firebase:firebase-bom:33.7.0")\n'
         '    implementation "com.google.firebase:firebase-messaging"\n')
    edit(BUILD / "src/main/AndroidManifest.xml",
         '            android:value="cz.ugga.apexblitz.ApexSignIn" />\n',
         '            android:value="cz.ugga.apexblitz.ApexSignIn" />\n\n'
         '        <meta-data\n            android:name="org.godotengine.plugin.v2.ApexPush"\n'
         '            android:value="cz.ugga.apexblitz.ApexPush" />\n')
    edit(BUILD / "src/main/AndroidManifest.xml",
         '    <uses-feature\n',
         '    <uses-permission android:name="android.permission.POST_NOTIFICATIONS" />\n\n    <uses-feature\n')
    # Godot v gradle exportu volbu permissions/request_install_packages ignoruje: oprávnění pro instalaci
    # aktualizace (UpdateChecker) se proto přidává ručně.
    edit(BUILD / "src/main/AndroidManifest.xml",
         '    <uses-feature\n',
         '    <uses-permission android:name="android.permission.REQUEST_INSTALL_PACKAGES" />\n\n    <uses-feature\n')
    if JDK.exists():
        edit(BUILD / "gradle.properties", "android.useAndroidX=true\n",
             f"android.useAndroidX=true\norg.gradle.java.home={JDK.as_posix()}\n")
    print("Hotovo:", BUILD)


if __name__ == "__main__":
    sys.exit(main())
