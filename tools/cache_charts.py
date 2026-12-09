#!/usr/bin/env python3
"""Fetch the published management and ingress charts with required SHA-256 verification."""
import argparse
from pathlib import Path
from runtime import read
from management import fetch_charts
ROOT=Path(__file__).resolve().parents[1]
if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--cache',required=True);a=p.parse_args()
    lock=read(ROOT/'management/charts.lock.json');lock['traefik']=read(ROOT/'management/edge-chart.lock.json')
    fetch_charts(lock,a.cache);print('All chart checksums verified.')
