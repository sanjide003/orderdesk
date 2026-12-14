#!/usr/bin/env python3
import base64
import os
import re
import shutil
import subprocess
from pathlib import Path


def _resolve_installed_ndk_version() -> str | None:
    sdk_candidates = [
        os.environ.get("ANDROID_HOME", "").strip(),
        os.environ.get("ANDROID_SDK_ROOT", "").strip(),
        "/usr/local/lib/android/sdk",
    ]
    versions: list[tuple[tuple[int, ...], str]] = []
    seen_dirs: set[Path] = set()
    for candidate in sdk_candidates:
        if not candidate:
            continue
        ndk_root = Path(candidate) / "ndk"
        if not ndk_root.is_dir() or ndk_root in seen_dirs:
            continue
        seen_dirs.add(ndk_root)
        for child in ndk_root.iterdir():
            if not child.is_dir():
                continue
            if not (child / "source.properties").is_file():
                continue
            parts: list[int] = []
            valid = True
            for part in child.name.split("."):
                if part.isdigit():
                    parts.append(int(part))
                else:
                    valid = False
                    break
            if valid and parts:
                versions.append((tuple(parts), child.name))
    if not versions:
        return None
    versions.sort(key=lambda item: item[0], reverse=True)
    return versions[0][1]


def main() -> None:
    gs_src = Path("firebase/google-services.json")
    if gs_src.exists():
        shutil.copy2(gs_src, Path("android/app/google-services.json"))

    xml_dir = Path("android/app/src/main/res/xml")
    xml_dir.mkdir(parents=True, exist_ok=True)
    shutil.copy2(Path("android_config/file_paths.xml"), xml_dir / "file_paths.xml")

    kotlin_dir = Path("android/app/src/main/kotlin/com/wapp/orderdesk")
    kotlin_dir.mkdir(parents=True, exist_ok=True)
    shutil.copy2(Path("android_config/MainActivity.kt"), kotlin_dir / "MainActivity.kt")

    signing_dir = Path.home() / ".android-signing"
    signing_dir.mkdir(parents=True, exist_ok=True)
    keystore_dest = Path("android/app/release-keystore.jks")

    keystore_b64 = os.environ.get("ANDROID_KEYSTORE_BASE64", "").strip()
    if keystore_b64:
        keystore_dest.write_bytes(base64.b64decode(keystore_b64))
        store_pass = os.environ.get("ANDROID_STORE_PASSWORD") or "orderdesk2026"
        key_alias = os.environ.get("ANDROID_KEY_ALIAS") or "orderdesk"
        key_pass = os.environ.get("ANDROID_KEY_PASSWORD") or store_pass
    else:
        cached_jks = signing_dir / "orderdesk-release.jks"
        if not cached_jks.exists():
            subprocess.run(
                [
                    "keytool",
                    "-genkey",
                    "-v",
                    "-keystore",
                    str(cached_jks),
                    "-storepass",
                    "orderdesk2026",
                    "-alias",
                    "orderdesk",
                    "-keypass",
                    "orderdesk2026",
                    "-keyalg",
                    "RSA",
                    "-keysize",
                    "2048",
                    "-validity",
                    "10000",
                    "-dname",
                    "CN=OrderDesk, O=OrderDesk, C=IN",
                ],
                check=True,
            )
        shutil.copy2(cached_jks, keystore_dest)
        store_pass = "orderdesk2026"
        key_alias = "orderdesk"
        key_pass = "orderdesk2026"

    Path("android/key.properties").write_text(
        f"storePassword={store_pass}\n"
        f"keyPassword={key_pass}\n"
        f"keyAlias={key_alias}\n"
        "storeFile=release-keystore.jks\n"
    )

    manifest_path = Path("android/app/src/main/AndroidManifest.xml")
    if manifest_path.exists():
        m = manifest_path.read_text()
        for perm in (
            "android.permission.INTERNET",
            "android.permission.REQUEST_INSTALL_PACKAGES",
            "android.permission.CAMERA",
            "android.permission.BLUETOOTH",
            "android.permission.BLUETOOTH_ADMIN",
            "android.permission.BLUETOOTH_CONNECT",
            "android.permission.BLUETOOTH_SCAN",
        ):
            if perm not in m:
                m = m.replace(
                    "<application",
                    f'<uses-permission android:name="{perm}"/>\n    <application',
                    1,
                )
        if "android:allowBackup" not in m:
            m = m.replace("<application", '<application android:allowBackup="false"', 1)
        if "androidx.core.content.FileProvider" not in m:
            provider = (
                '        <provider\n'
                '            android:name="androidx.core.content.FileProvider"\n'
                '            android:authorities="${applicationId}.orderdesk.fileprovider"\n'
                '            android:exported="false"\n'
                '            android:grantUriPermissions="true">\n'
                '            <meta-data\n'
                '                android:name="android.support.FILE_PROVIDER_PATHS"\n'
                '                android:resource="@xml/file_paths" />\n'
                '        </provider>\n'
                '    </application>'
            )
            m = m.replace("</application>", provider, 1)
        manifest_path.write_text(m)

    installed_ndk = _resolve_installed_ndk_version()
    kts_path = Path("android/app/build.gradle.kts")
    groovy_path = Path("android/app/build.gradle")
    if kts_path.exists():
        g = kts_path.read_text()
        if re.search(r"minSdk\s*=\s*flutter\.minSdkVersion", g):
            g = re.sub(
                r"minSdk\s*=\s*flutter\.minSdkVersion",
                "minSdk = 23",
                g,
                count=1,
            )
        elif re.search(r"minSdkVersion\s+flutter\.minSdkVersion", g):
            g = re.sub(
                r"minSdkVersion\s+flutter\.minSdkVersion",
                "minSdk = 23",
                g,
                count=1,
            )
        if installed_ndk and re.search(r"ndkVersion\s*=\s*flutter\.ndkVersion", g):
            g = re.sub(
                r"ndkVersion\s*=\s*flutter\.ndkVersion",
                f'ndkVersion = "{installed_ndk}"',
                g,
                count=1,
            )
            print(f"Configured Android ndkVersion = {installed_ndk} (pre-installed)")
        if "key.properties" not in g:
            imports = (
                "import java.util.Properties\n"
                "import java.io.FileInputStream\n\n"
            )
            props_block = (
                "val keystoreProperties = Properties()\n"
                'val keystorePropertiesFile = rootProject.file("key.properties")\n'
                "if (keystorePropertiesFile.exists()) {\n"
                "    keystoreProperties.load(FileInputStream(keystorePropertiesFile))\n"
                "}\n\n"
                "android {"
            )
            g = imports + g
            if "android {" in g:
                g = g.replace("android {", props_block, 1)
            else:
                g = g + "\n" + props_block.replace("android {", "")
        if 'create("release")' not in g:
            signing_cfg = (
                "    signingConfigs {\n"
                '        create("release") {\n'
                '            keyAlias = keystoreProperties.getProperty("keyAlias")\n'
                '            keyPassword = keystoreProperties.getProperty("keyPassword")\n'
                '            storeFile = keystoreProperties.getProperty("storeFile")?.let { file(it) }\n'
                '            storePassword = keystoreProperties.getProperty("storePassword")\n'
                "        }\n"
                "    }\n\n"
                "    buildTypes {"
            )
            if "buildTypes {" in g:
                g = g.replace("buildTypes {", signing_cfg, 1)
            else:
                g = g + "\nandroid {\n" + signing_cfg.replace("    buildTypes {", "") + "}\n"
        g = g.replace(
            'signingConfig = signingConfigs.getByName("debug")',
            'signingConfig = signingConfigs.getByName("release")',
        )
        if "checkReleaseBuilds" not in g:
            g = g + (
                "\nandroid {\n"
                "    lint {\n"
                "        checkReleaseBuilds = false\n"
                "        abortOnError = false\n"
                "    }\n"
                "}\n"
            )
        kts_path.write_text(g)
    elif groovy_path.exists():
        g = groovy_path.read_text()
        if re.search(r"minSdkVersion\s+flutter\.minSdkVersion", g):
            g = re.sub(
                r"minSdkVersion\s+flutter\.minSdkVersion",
                "minSdkVersion 23",
                g,
                count=1,
            )
        elif re.search(r"minSdk\s+flutter\.minSdkVersion", g):
            g = re.sub(
                r"minSdk\s+flutter\.minSdkVersion",
                "minSdk 23",
                g,
                count=1,
            )
        if installed_ndk and re.search(r"ndkVersion\s+flutter\.ndkVersion", g):
            g = re.sub(
                r"ndkVersion\s+flutter\.ndkVersion",
                f'ndkVersion "{installed_ndk}"',
                g,
                count=1,
            )
            print(f"Configured Android ndkVersion = {installed_ndk} (pre-installed)")
        if "key.properties" not in g:
            header = (
                "def keystoreProperties = new Properties()\n"
                "def keystorePropertiesFile = rootProject.file('key.properties')\n"
                "if (keystorePropertiesFile.exists()) {\n"
                "    keystoreProperties.load(new FileInputStream(keystorePropertiesFile))\n"
                "}\n\n"
            )
            g = header + g
        if "signingConfigs" not in g or "release {" not in g:
            signing_cfg = (
                "    signingConfigs {\n"
                "        release {\n"
                "            keyAlias keystoreProperties['keyAlias']\n"
                "            keyPassword keystoreProperties['keyPassword']\n"
                "            storeFile keystoreProperties['storeFile'] ? file(keystoreProperties['storeFile']) : null\n"
                "            storePassword keystoreProperties['storePassword']\n"
                "        }\n"
                "    }\n\n"
                "    buildTypes {"
            )
            if "buildTypes {" in g:
                g = g.replace("buildTypes {", signing_cfg, 1)
            else:
                g = g + "\nandroid {\n" + signing_cfg.replace("    buildTypes {", "") + "}\n"
        g = g.replace(
            "signingConfig signingConfigs.debug",
            "signingConfig signingConfigs.release",
        )
        if "checkReleaseBuilds" not in g:
            g = g + (
                "\nandroid {\n"
                "    lintOptions {\n"
                "        checkReleaseBuilds false\n"
                "        abortOnError false\n"
                "    }\n"
                "}\n"
            )
        groovy_path.write_text(g)


if __name__ == "__main__":
    main()
