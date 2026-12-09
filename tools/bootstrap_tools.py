#!/usr/bin/env python3
"""Install checksum-locked validation tools into an explicit local cache, without sudo."""
import argparse
import hashlib
import io
import json
import platform
from pathlib import Path
import tarfile
import urllib.request
import zipfile
ROOT=Path(__file__).resolve().parents[1]
def install(directory, target=None):
    target=target or platform.system().lower()+'_'+{'x86_64':'amd64','aarch64':'arm64','arm64':'arm64'}.get(platform.machine(),platform.machine())
    lock=json.loads((ROOT/'management/toolchain.lock.json').read_text())
    if target not in lock:raise ValueError('Unsupported platform; add independently verified release checksums')
    dest=Path(directory);dest.mkdir(parents=True,exist_ok=True)
    for name,item in lock[target].items():
        raw=urllib.request.urlopen(item['url'],timeout=60).read()
        if hashlib.sha256(raw).hexdigest()!=item['sha256']:raise ValueError('Tool checksum mismatch: '+name)
        if item['format']=='zip':
            with zipfile.ZipFile(io.BytesIO(raw)) as archive:binary=archive.read(item['member'])
        else:
            with tarfile.open(fileobj=io.BytesIO(raw),mode='r:gz') as archive:binary=archive.extractfile(item['member']).read()
        out=dest/name;out.write_bytes(binary);out.chmod(0o755)
    return dest
if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--bin-dir',required=True);p.add_argument('--target');a=p.parse_args()
    print(install(a.bin_dir,a.target))
