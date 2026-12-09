#!/usr/bin/env python3
"""Check distributable source for private inputs, keys, host paths and private-network literals."""
import hashlib
import ipaddress
import json
import os
from pathlib import Path
import re
import sys
import unicodedata
ROOT=Path(__file__).resolve().parents[1]
IGNORED={'.git','__pycache__','.terraform','.artifacts','.venv','.cache','node_modules'}
PRIVATE_NAMES={'.private','.env','.env.local','terraform.tfstate','terraform.tfstate.backup'}
DEFAULT_NETWORKS={'0.0.0.0','127.0.0.1','10.96.0.10','10.96.0.0','10.244.0.0'}
DOC_NETS=[ipaddress.ip_network(x) for x in ['192.0.2.0/24','198.51.100.0/24','203.0.113.0/24']]
def fold(s):return ''.join(c for c in unicodedata.normalize('NFKD',s.lower().replace('\u0131','i')) if not unicodedata.combining(c))
# Known private identifiers are stored as fingerprints to avoid publishing the identifiers themselves.
# This is a regression safeguard, not a substitute for a private pre-publication review.
IDENTITY_FINGERPRINTS = {'138828968d7c07d9359c567e5d40ce8d2ba46b5481953e5e8de7ac952f0d02a1', '8172f065322763c5074bab24f71ae72675027bee9eadf8a397e1a52578220b92', '8bad61152ea8ab433a4320cb84c3012168f2e80de1e3d5432177fa38aff5c385', '4e2e1fbe6424bc264074ec7fbadc7a102890edccab413e7e7f230e2436679225', '20b43df9daee10081a82e5417a7c668bf1981d1b08ef7e429339681064c760f2', '986d0b47510eeb32ac74f4740057fcd75cb19331298bce5e507ed6e4bd80a36d', '1696b21f6f0be9e7ac416aaad55ee3a9365435b417108c69daf1ebee46a093ac', '007a036a55fed236dd89163b4e98c4c15bec25bb48cc700affd02c93558b0be6', '3ba8b498b0cb09294ce269fb7ed57416ce9c8a4fb937b8ec7bc6dabf1819e16e', 'db8436ea279339210d0b2e8a77ed090646ed33cf5f6191de103c0915f7b7a62b', '6f6b65283e51272e133288e76a36baa7a4921aef561e6bdd8ee7edbfe1f0995d', 'f7de63a521312f409966bbb74c5ff358c297ca827eba286902f060938ad088e3', '23baf21a9ddbbf63ae0520d1b3e1d71619955fb7bda5e8726f9ae154627952f9', '15637bc936a5e0a6bc72bb7379856821e951a317a53be4aafe80f6e6f4a56863', 'a29306559b88830a097b490586ccef987cfd638c43a1d1bc0dce677955b549c1', '728425c5ddb918ac6a245adfbc18464a0ac9f318de3c5a3331be9f4729d54421', 'd046d64dc4768d77f52a44067ac059dbbbcf0c2af2447c7c5c461b0c7c6f28fc'}

def identity_matches(text):
    normalized = fold(text)
    tokens = set(re.findall(r"[a-z0-9]+(?:[._-][a-z0-9]+)*", normalized))
    tokens.update(part for token in list(tokens) for part in token.split("."))
    tokens.update(re.findall(r"[a-z0-9]+", normalized))
    return any(hashlib.sha256(token.encode()).hexdigest() in IDENTITY_FINGERPRINTS for token in tokens)

def check(root=ROOT,denylist=None):
    errors=[]
    for p in sorted(Path(root).rglob('*')):
        rel=p.relative_to(root)
        if any(part in IGNORED for part in rel.parts):continue
        if p.is_symlink():errors.append(str(rel)+': symlink is not publishable');continue
        if any(part in PRIVATE_NAMES for part in rel.parts) or p.suffix in {'.tfstate','.tfplan','.pem','.key','.p12','.pfx'}:
            errors.append(str(rel)+': private/runtime artifact');continue
        if not p.is_file():continue
        try:text=p.read_text()
        except UnicodeDecodeError:errors.append(str(rel)+': unreviewed binary');continue
        if re.search(r'/(?:Users|home)/[a-zA-Z0-9_-]+/',text):errors.append(str(rel)+': personal absolute path')
        if re.search(r'^-----BEGIN (?:[A-Z]+ )?PRIVATE KEY-----\s*$',text,re.M):errors.append(str(rel)+': private key material')
        for raw in set(re.findall(r'\b(?:\d{1,3}\.){3}\d{1,3}\b',text)):
            try:ip=ipaddress.ip_address(raw)
            except ValueError:continue
            if ip.is_private and raw not in DEFAULT_NETWORKS and not any(ip in net for net in DOC_NETS):errors.append(str(rel)+': non-documentation private address')
        normalized=fold(str(rel)+' '+text)
        if identity_matches(normalized):errors.append(str(rel)+': excluded identity fingerprint matched')
        for term in denylist or []:
            if re.search(r'(?<![a-z0-9])'+re.escape(fold(term))+r'(?![a-z0-9])',normalized):
                errors.append(str(rel)+': excluded identity matched');break
    return errors
if __name__=='__main__':
    terms=[]
    if os.environ.get('PLATFORM_PRIVATE_DENYLIST'):
        terms=json.loads(Path(os.environ['PLATFORM_PRIVATE_DENYLIST']).read_text())
    errors=check(denylist=terms)
    print(json.dumps({'passed':not errors,'errors':errors},indent=2));sys.exit(bool(errors))
