#!/usr/bin/env python3
"""Create a reproducible source-only archive after publication checks."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import zipfile
from publication_check import check,IGNORED
ROOT=Path(__file__).resolve().parents[1]
EXCLUDE=IGNORED|{'dist','wheels'}
def package(root,destination,denylist=None):
    root=Path(root).resolve();destination=Path(destination).resolve()
    if destination.is_relative_to(root):raise ValueError('Release output must be outside the source tree')
    errors=check(root,denylist)
    if errors:raise ValueError('Publication checks failed: '+', '.join(errors))
    destination.mkdir(parents=True,exist_ok=True)
    archive=destination/'platform-foundation.zip'
    if archive.exists():raise ValueError('Release archive already exists; use a fresh output directory')
    hashes={}
    with zipfile.ZipFile(archive,'w',zipfile.ZIP_DEFLATED,compresslevel=9) as z:
        for p in sorted(root.rglob('*')):
            rel=p.relative_to(root)
            if any(x in EXCLUDE for x in rel.parts) or not p.is_file() or rel.as_posix() == 'SOURCE-MANIFEST.json':continue
            data=p.read_bytes();hashes[str(rel)]=hashlib.sha256(data).hexdigest()
            info=zipfile.ZipInfo('platform-foundation/'+str(rel),(2026,1,1,0,0,0));info.compress_type=zipfile.ZIP_DEFLATED
            info.external_attr=(0o100755 if p.stat().st_mode&0o111 else 0o100644)<<16
            z.writestr(info,data)
        info=zipfile.ZipInfo('platform-foundation/SOURCE-MANIFEST.json',(2026,1,1,0,0,0));info.compress_type=zipfile.ZIP_DEFLATED;info.external_attr=0o100644<<16
        z.writestr(info,json.dumps({'sha256':hashes},indent=2)+'\n')
    sha=hashlib.sha256(archive.read_bytes()).hexdigest()
    (destination/'platform-foundation.zip.sha256').write_text(sha+'  platform-foundation.zip\n')
    return {'files':len(hashes),'sha256':sha}
if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--out',required=True);a=p.parse_args()
    denylist=json.loads(Path(os.environ['PLATFORM_PRIVATE_DENYLIST']).read_text()) if os.environ.get('PLATFORM_PRIVATE_DENYLIST') else []
    print(json.dumps(package(ROOT,a.out,denylist),indent=2))
