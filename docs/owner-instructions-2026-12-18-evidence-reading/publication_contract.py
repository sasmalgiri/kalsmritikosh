"""Executable specification for the two stores. Synthetic SQLite only, no production data.
Run with python3 publication_contract.py. The UI and actual application do not call this file.
"""
import sqlite3, unittest

class Review(unittest.TestCase):
    def setUp(self):
        d = self.d = sqlite3.connect(':memory:')
        d.executescript("""
        CREATE TABLE page(occ TEXT PRIMARY KEY, version INTEGER, digest TEXT, generation INTEGER, current_id TEXT);
        CREATE TABLE rights(occ TEXT, actor TEXT, can_approve INTEGER, can_read INTEGER, PRIMARY KEY(occ,actor));
        CREATE TABLE draft(id TEXT PRIMARY KEY, occ TEXT, version INTEGER, digest TEXT, base INTEGER,
            body TEXT, whole_checked INTEGER, unresolved INTEGER);
        CREATE TABLE decision(id TEXT PRIMARY KEY, occ TEXT, gen INTEGER, actor TEXT, draft_id TEXT, action TEXT,
            UNIQUE(occ,gen));
        CREATE TABLE outbox(occ TEXT, gen INTEGER, PRIMARY KEY(occ,gen));
        CREATE TRIGGER immutable BEFORE UPDATE ON decision BEGIN SELECT RAISE(ABORT,'history'); END;
        CREATE TRIGGER retain BEFORE DELETE ON decision BEGIN SELECT RAISE(ABORT,'history'); END;
        CREATE TRIGGER frozen_draft BEFORE UPDATE ON draft BEGIN SELECT RAISE(ABORT,'immutable revision'); END;
        CREATE TRIGGER retain_draft BEFORE DELETE ON draft BEGIN SELECT RAISE(ABORT,'immutable revision'); END;
        INSERT INTO page VALUES('caseA/file7/part1/page1',1,'same-scan',0,NULL);
        INSERT INTO page VALUES('caseA/file7/part2/page1',1,'same-scan',0,NULL);
        INSERT INTO rights SELECT occ,'reviewer',1,1 FROM page;
        INSERT INTO draft VALUES('d1','caseA/file7/part1/page1',1,'same-scan',0,'Payment released',1,0);
        INSERT INTO draft VALUES('d2','caseA/file7/part1/page1',1,'same-scan',0,'Payment not released',1,0);
        """)
        self.page='caseA/file7/part1/page1'

    def commit(self,token='first',draft='d1',actor='reviewer',fail=False):
        d=self.d
        with d:
            d.execute('BEGIN IMMEDIATE')
            old=d.execute('SELECT actor,draft_id FROM decision WHERE id=?',(token,)).fetchone()
            if old:
                if old!=(actor,draft): raise ValueError('operation ID reused')
                return 'already recorded'  # Never deliver case content on a retry.
            r=d.execute("""SELECT p.occ,p.generation FROM page p JOIN draft t ON p.occ=t.occ
              JOIN rights a ON a.occ=p.occ WHERE t.id=? AND t.version=p.version AND t.digest=p.digest
              AND t.base=p.generation AND t.whole_checked=1 AND t.unresolved=0 AND length(trim(t.body))>0
              AND a.actor=? AND a.can_approve=1 AND a.can_read=1""",(draft,actor)).fetchone()
            if not r: raise ValueError('blocked')
            occ,gen=r
            d.execute("INSERT INTO decision VALUES(?,?,?,?,?,'approve')",(token,occ,gen+1,actor,draft))
            n=d.execute("UPDATE page SET generation=generation+1,current_id=? WHERE occ=? AND generation=?",
                      (token,occ,gen)).rowcount
            if n!=1: raise ValueError('concurrent change')
            if fail: raise OSError('injected storage failure')
            d.execute('INSERT INTO outbox VALUES(?,?)',(occ,gen+1))
        return 'committed'

    def read(self,occ=None,actor='reviewer',cached_gen=None):
        return self.d.execute("""SELECT t.body FROM page p JOIN decision x ON x.id=p.current_id
          AND x.occ=p.occ AND x.gen=p.generation AND x.action='approve'
          JOIN draft t ON t.id=x.draft_id AND t.occ=p.occ AND t.version=p.version AND t.digest=p.digest
          JOIN rights a ON a.occ=p.occ WHERE p.occ=? AND a.actor=? AND a.can_read=1
          AND p.generation=coalesce(?,p.generation)""",(occ or self.page,actor,cached_gen)).fetchone()

    def test_no_leak(self):
        self.assertIsNone(self.read())
        self.commit()
        self.assertIsNone(self.read(self.page.replace('part1','part2')))
        self.assertIsNone(self.read(self.page.replace('caseA','caseB')))
        self.assertIsNone(self.read(actor='guest'))

    def test_rights_change(self):
        self.d.execute('UPDATE rights SET can_approve=0')
        self.d.commit()
        with self.assertRaises(ValueError): self.commit()
        self.d.execute('UPDATE rights SET can_approve=1')
        self.d.commit()
        self.commit()
        self.d.execute('UPDATE rights SET can_read=0')
        self.assertIsNone(self.read())

    def test_stale(self):
        self.commit()
        with self.assertRaises(ValueError): self.commit('second','d2')
        self.d.execute('UPDATE page SET version=2')
        self.assertIsNone(self.read())

    def test_unresolved(self):
        self.d.execute("INSERT INTO draft SELECT 'bad',occ,version,digest,0,body,1,1 FROM draft WHERE id='d1'")
        self.d.commit()
        with self.assertRaises(ValueError): self.commit(draft='bad')

    def test_immutable_revision(self):
        self.commit()
        with self.assertRaises(sqlite3.IntegrityError): self.d.execute("UPDATE draft SET body='replaced'")
        self.assertEqual(self.read(),('Payment released',))

    def test_rollback(self):
        with self.assertRaises(OSError): self.commit(fail=True)
        self.assertIsNone(self.read())
        for t in ('decision','outbox'):
            self.assertEqual(self.d.execute('SELECT count(*) FROM '+t).fetchone()[0],0)
        self.assertEqual(self.commit(),'committed')

    def test_retry(self):
        self.commit()
        self.assertEqual(self.commit(),'already recorded')
        with self.assertRaises(ValueError): self.commit(draft='d2')
        self.assertEqual(self.d.execute('SELECT count(*) FROM outbox').fetchone()[0],1)

    def test_withdraw_then_correct_same_bytes(self):
        self.commit()
        self.assertEqual(self.read(cached_gen=1),('Payment released',))
        with self.d:
            self.d.execute("INSERT INTO decision VALUES('withdraw',?,2,'reviewer','d1','withdraw')",(self.page,))
            self.d.execute('UPDATE page SET generation=2,current_id=NULL WHERE occ=?',(self.page,))
            self.d.execute('INSERT INTO outbox VALUES(?,2)',(self.page,))
            self.d.execute("INSERT INTO draft SELECT 'd3',occ,version,digest,2,body,whole_checked,unresolved FROM draft WHERE id='d2'")
        self.assertIsNone(self.read())
        self.commit('fix','d3')
        self.assertIsNone(self.read(cached_gen=1))
        self.assertEqual(self.read(),('Payment not released',))
        with self.assertRaises(sqlite3.IntegrityError): self.d.execute("DELETE FROM decision")

if __name__=='__main__': unittest.main(verbosity=2)

