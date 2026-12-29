# PyInstaller spec for ctrlaltorion. Build from the repo root:
#   pyinstaller desktop/griffies.spec --noconfirm
import sys
from pathlib import Path

root = Path(SPECPATH).parent
is_mac = sys.platform == "darwin"
is_win = sys.platform.startswith("win")
icon = str(root / "desktop" / ("icon.icns" if is_mac else "icon.ico"))

hidden = ["server"]
try:
    import wreq  # optional: Grindr sign-in
    hidden += ["wreq", "wreq.blocking", "wreq.redirect"]
except Exception:
    pass
try:
    # Keychain-held key that encrypts saved sign-ins. keyring picks its OS backend
    # at runtime, so the backends must be bundled explicitly.
    from PyInstaller.utils.hooks import collect_submodules
    import keyring  # noqa: F401
    import cryptography  # noqa: F401
    hidden += collect_submodules("keyring.backends")
    hidden += ["cryptography.hazmat.primitives.ciphers.aead"]
except Exception:
    print("WARNING: keyring/cryptography missing; saved sign-ins will not be encrypted")

import json, os
version = os.environ.get("GRIFFIES_VERSION", "").strip().lstrip("vV") or (root / "VERSION").read_text().strip()
(root / "desktop" / "VERSION").write_text(version)
datas = [(str(root / "static"), "static"), (str(root / "desktop" / "VERSION"), ".")]
print(f"Building ctrlaltorion {version}")
map_key = os.environ.get("GRIFFIES_AWS_MAP_KEY", "").strip()
accounts_client = os.environ.get("GRIFFIES_ACCOUNTS_CLIENT_ID", "").strip()
bundle = {}
if map_key:
    bundle["awsMapKey"] = map_key
    bundle["awsMapRegion"] = os.environ.get("GRIFFIES_AWS_MAP_REGION", "us-east-1")
    print("Bundling map key from GRIFFIES_AWS_MAP_KEY")
if accounts_client:
    # Public Cognito app client ID (not a secret); turns on member accounts.
    bundle["accountsClientId"] = accounts_client
    bundle["accountsRegion"] = os.environ.get("GRIFFIES_ACCOUNTS_REGION", "us-east-1")
    print("Bundling member account settings from GRIFFIES_ACCOUNTS_CLIENT_ID")
if bundle:
    bundled = root / "desktop" / "_bundled-config.json"
    bundled.write_text(json.dumps(bundle))
    target = root / "desktop" / "bundled-config.json"
    target.write_text(bundled.read_text())
    bundled.unlink()
    datas.append((str(target), "."))

a = Analysis(
    [str(root / "desktop" / "app.py")],
    pathex=[str(root)],
    datas=datas,
    hiddenimports=hidden,
    excludes=["tkinter"],
)
pyz = PYZ(a.pure)

if is_mac:
    exe = EXE(pyz, a.scripts, [], exclude_binaries=True, name="ctrlaltorion", console=False, icon=icon)
    coll = COLLECT(exe, a.binaries, a.datas, name="ctrlaltorion")
    app = BUNDLE(
        coll,
        name="ctrlaltorion.app",
        icon=icon,
        bundle_identifier="com.ctrlaltorion.griffies",
        info_plist={
            "CFBundleShortVersionString": version,
            "CFBundleVersion": version,
            "NSHighResolutionCapable": True,
            "LSMinimumSystemVersion": "11.0",
            "NSLocationWhenInUseUsageDescription": "ctrlaltorion uses your location only when you tap Use my location on the map.",
        },
    )
else:
    exe = EXE(pyz, a.scripts, [], exclude_binaries=True, name="ctrlaltorion", console=False, icon=icon, upx=False)
    coll = COLLECT(exe, a.binaries, a.datas, name="ctrlaltorion", upx=False)
