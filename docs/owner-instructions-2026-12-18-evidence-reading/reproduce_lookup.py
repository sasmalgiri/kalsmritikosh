"""SQLite isolation test of the viewer query at 6f492926df78857dd077092ccba0cdf1bb6dae06.
No customer records or app execution. Success means the old ambiguity was reproduced.
"""
import sqlite3, uuid, hashlib
db = sqlite3.connect(':memory:')
db.execute('PRAGMA foreign_keys=ON')
db.execute('CREATE TABLE evidence(id TEXT PRIMARY KEY)')
db.execute("""CREATE TABLE text_versions (id TEXT PRIMARY KEY NOT NULL, evidence_id TEXT NOT NULL REFERENCES evidence(id), case_id TEXT,
        version INTEGER NOT NULL, part INTEGER NOT NULL, part_sha TEXT NOT NULL, method TEXT NOT NULL
        CHECK (method IN ('plainText','pdfText','ocr','speech','manual')), language TEXT NOT NULL,
        status TEXT NOT NULL CHECK (status IN ('read','partlyRead','notRead')), reason TEXT, derivative_id TEXT,
        actor TEXT NOT NULL, at REAL NOT NULL);""")
query = """SELECT id, status, reason, language, method FROM text_versions WHERE evidence_id = ? AND part_sha = ? ORDER BY at DESC, rowid DESC LIMIT 1;"""
exact = query.replace('ORDER BY','AND version = ? AND part = ? ORDER BY')
sha = hashlib.sha256(b'same page').hexdigest()
a,b = str(uuid.uuid4()), str(uuid.uuid4())
db.executemany('INSERT INTO evidence VALUES (?)', [(a,),(b,)])
def add(e,v,p,status,t):
    key = str(uuid.uuid4())
    db.execute('INSERT INTO text_versions VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?)',
               (key,e,'sample',v,p,sha,'manual','en',status,None,None,'tester',t))
    return key
first = add(a,1,1,'notRead',1)
second = add(a,1,2,'read',2)
other = add(b,1,1,'read',3)
assert db.execute(query,(b,sha)).fetchone()[0] == other
for part in [1,2]:
    row = db.execute(query,(a,sha)).fetchone()
    print('currentText for part',part,'returns',row[1])
    assert row[0] == second
assert db.execute(exact,(a,sha,1,1)).fetchone()[0] == first
assert db.execute(exact,(a,sha,1,2)).fetchone()[0] == second
assert db.execute(exact,(a,sha,2,1)).fetchone() is None
print('Reproduced same-hash ambiguity. Version and part predicates separate the records.')
print('This control does not implement approvals. Test the full read path independently.')

