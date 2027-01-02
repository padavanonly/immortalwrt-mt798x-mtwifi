"""Select a verified binary package and check the build inputs it depends on."""
import hashlib
import json
from pathlib import Path
import re
import subprocess
import sys

base = Path(__file__).resolve().parent
profile, package = sys.argv[1:3]
abi = json.loads((base / 'abi.json').read_text())


def fail(message):
    sys.exit(f'Wi-Fi 7 prebuilt ({profile}): {message}')


def config(path):
    return dict(re.findall(r'^CONFIG_(\w+)=(.*)$', path.read_text(), re.M))


def check(expected, actual):
    diff = [f'CONFIG_{key}: expected {value}, got {actual.get(key, "n")}'
            for key, value in expected.items() if actual.get(key, 'n') != value]
    if diff:
        fail('incompatible configuration\n' + '\n'.join(diff))


if profile not in abi['profiles']:
    fail('unsupported combination. Import a matching mtwifi_config profile.')
if package == '--check':
    top, kernel = map(Path, sys.argv[3:])
    features = {k: v for k, v in config(top / '.config').items()
                if k.startswith(('MTK_WIFI7_', 'MTK_HWIFI_', 'MTK_WIFI_OSAL_'))}
    check(abi['profiles'][profile], features)
    check(features, abi['profiles'][profile])
    release = (kernel / 'include/config/kernel.release').read_text().strip()
    if release != abi['release']:
        fail(f"requires kernel {abi['release']}, got {release}")
    check(abi['kernel'], config(kernel / '.config'))
    version = re.search(r'^PKG_VERSION:=(\S+)', (top / 'package/kernel/mac80211/Makefile').read_text(), re.M)
    if not version or version[1] != abi['backports']:
        fail(f"requires mac80211 backports {abi['backports']}")

    sys.exit(0)

dest = Path(sys.argv[3])
archive = base / (profile + '.tar.zst')
sums = {name: digest for digest, name in
        (line.split() for line in (base / 'SHA256SUMS').read_text().splitlines())}
if hashlib.sha256(archive.read_bytes()).hexdigest() != sums.get(archive.name):
    fail(f'SHA256 mismatch for {archive.name}')
dest.mkdir(parents=True, exist_ok=True)
subprocess.run(['tar', '--zstd', '-xf', archive, '-C', dest,
                '--strip-components=2', f'./{package}/'], check=True)
if not (dest / 'Kbuild').is_file():
    fail(f'missing Kbuild for {package}')
