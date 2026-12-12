#!/usr/bin/env python3
"""Build, inspect and export PayLedger with Python's standard library only."""
import argparse
import csv
from contextlib import closing
from pathlib import Path
import sqlite3

ROOT = Path(__file__).resolve().parent

def connect(path):
    db = sqlite3.connect(path)
    db.execute('PRAGMA foreign_keys=ON')
    return db

def script(db, filename):
    db.executescript((ROOT / 'sql' / filename).read_text())

def build(path):
    if sqlite3.sqlite_version_info < (3, 38, 0):
        raise RuntimeError('SQLite 3.38+ required')
    if path.exists():
        raise FileExistsError(f'{path} already exists; choose a new --db path or remove it explicitly')
    path.parent.mkdir(parents=True, exist_ok=True)
    try:
        with closing(connect(path)) as db:
            for filename in ('01_schema.sql','02_seed.sql','03_etl.sql','04_views.sql'):
                script(db, filename)
    except Exception:
        path.unlink(missing_ok=True)
        raise

def export(path, out):
    out.mkdir(parents=True, exist_ok=True)
    with closing(connect(path)) as db:
        for f in sorted((ROOT/'reports').glob('*.sql')):
            cursor = db.execute(f.read_text())
            with (out/(f.stem+'.csv')).open('w', newline='', encoding='utf-8') as target:
                w = csv.writer(target)
                w.writerow([col[0] for col in cursor.description])
                w.writerows(cursor)
    print(f'Exported 12 SQL reports to {out}')

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('command',choices=['build','etl','export','summary'])
    parser.add_argument('--db',type=Path,default=ROOT/'payledger.db')
    parser.add_argument('--out',type=Path,default=ROOT/'output')
    args=parser.parse_args()
    if args.command=='build':
        build(args.db)
        print(f'Created {args.db}')
        return
    if not args.db.is_file():
        parser.error('Database does not exist; run build first')
    if args.command=='export':
        export(args.db,args.out)
    else:
        with closing(connect(args.db)) as db:
            if args.command=='etl':
                script(db,'03_etl.sql')
                print('ETL complete')
            else:
                result=db.execute((ROOT/'reports'/'01_executive_summary.sql').read_text())
                for col,value in zip(result.description,result.fetchone()):
                    print(f'{col[0]}: {value}')

if __name__=='__main__':
    main()
