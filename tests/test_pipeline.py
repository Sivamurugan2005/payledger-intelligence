import sqlite3
from contextlib import closing
import sys
import tempfile
import unittest
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
from run import ROOT, build, connect, script

class PipelineTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.temp=tempfile.TemporaryDirectory()
        cls.path=Path(cls.temp.name)/'test.db'
        build(cls.path)
        cls.db=connect(cls.path)
    @classmethod
    def tearDownClass(cls):
        cls.db.close()
        cls.temp.cleanup()
    def scalar(self,sql):
        return self.db.execute(sql).fetchone()[0]
    def test_01_seed_counts(self):
        for table,n in [('customer',5000),('merchant',250),('payment',25000)]:
            self.assertEqual(self.scalar(f'SELECT COUNT(*) FROM {table}'),n)
    def test_02_integrity(self):
        self.assertEqual(self.scalar('PRAGMA integrity_check'),'ok')
        self.assertEqual(self.db.execute('PRAGMA foreign_key_check').fetchall(),[])
    def test_03_every_raw_delivery_classified_once(self):
        self.assertEqual(self.scalar('SELECT COUNT(*) FROM settlement_stage'),self.scalar('SELECT COUNT(*) FROM settlement_event')+self.scalar('SELECT COUNT(*) FROM settlement_reject'))
        self.assertEqual(self.scalar('SELECT COUNT(*) FROM settlement_event JOIN settlement_reject USING(raw_id)'),0)
    def test_04_reject_reasons_and_duplicate_precedence(self):
        reasons=dict(self.db.execute('SELECT reason,COUNT(*) FROM settlement_reject GROUP BY reason'))
        self.assertEqual(reasons,{'DUPLICATE_EVENT':229,'UNKNOWN_PAYMENT':1,'INVALID_AMOUNT':1,'INVALID_EVENT_TYPE':1,'INVALID_TIMESTAMP':1,'EVENT_BEFORE_PAYMENT':1,'PAYMENT_NOT_CAPTURED':1})
        self.assertEqual(self.scalar('SELECT COUNT(*) FROM settlement_event e JOIN settlement_stage s USING(raw_id) WHERE e.amount_paise!=s.amount_paise'),0)
        self.assertEqual(self.scalar('SELECT COUNT(*) FROM settlement_event e WHERE e.raw_id!=(SELECT MIN(raw_id) FROM settlement_stage s WHERE s.event_id=e.event_id)'),0)
    def test_05_known_reconciliation_scenarios(self):
        actual=dict(self.db.execute('SELECT payment_id,reconciliation_status FROM v_reconciliation WHERE payment_id IN (1,6,11,14,18,20,50)'))
        self.assertEqual(actual,{1:'MISSING_OVERDUE',6:'UNDERPAID',11:'OVERPAID',14:'MATCHED',18:'ZERO_NET_SETTLEMENT',20:'MATCHED',50:'MATCHED'})
        self.assertEqual(self.scalar('SELECT event_count FROM v_reconciliation WHERE payment_id=14'),2)
        self.assertEqual(self.scalar('SELECT has_late_event FROM v_reconciliation WHERE payment_id=20'),1)
    def test_06_financial_identity_and_cutoff(self):
        self.assertEqual(self.scalar('SELECT SUM(expected_paise)-SUM(settled_paise)-SUM(variance_paise) FROM v_reconciliation'),0)
        self.assertEqual(self.scalar('SELECT COUNT(*) FROM v_reconciliation WHERE status!=\'CAPTURED\' OR last_event_at>=as_of'),0)
        self.assertEqual(self.scalar('SELECT SUM(settled_paise) FROM v_reconciliation'),self.scalar("SELECT SUM(CASE WHEN event_type='CREDIT' THEN amount_paise ELSE -amount_paise END) FROM settlement_event CROSS JOIN reporting_config WHERE event_at<as_of"))
    def test_07_risk_rules(self):
        self.assertEqual(self.scalar("SELECT COUNT(*) FROM v_payment_risk WHERE risk_band='HIGH'"),26)
        self.assertGreater(self.scalar('SELECT COUNT(*) FROM v_payment_risk WHERE repeated_failure_flag=1'),0)
        self.assertEqual(self.scalar('SELECT COUNT(*) FROM v_payment_risk WHERE risk_score NOT BETWEEN 0 AND 100'),0)
    def test_08_idempotent_etl(self):
        before=[self.scalar('SELECT COUNT(*) FROM '+t) for t in ('settlement_event','settlement_reject')]
        script(self.db,'03_etl.sql')
        self.assertEqual(before,[self.scalar('SELECT COUNT(*) FROM '+t) for t in ('settlement_event','settlement_reject')])
    def test_09_append_and_replay(self):
        # Isolated copy, so this test never mutates the shared seed fixture.
        with closing(sqlite3.connect(':memory:')) as copy:
            self.db.backup(copy)
            copy.execute('PRAGMA foreign_keys=ON')
            expected,paid=copy.execute('SELECT expected_paise,paid_at FROM v_reconciliation WHERE payment_id=1').fetchone()
            copy.execute("INSERT INTO settlement_stage(event_id,payment_id,event_at,event_type,amount_paise) VALUES ('NEW-1',1,datetime(?,'+1 day'),'CREDIT',?)",(paid,expected))
            copy.commit()
            script(copy,'03_etl.sql')
            self.assertEqual(copy.execute('SELECT reconciliation_status FROM v_reconciliation WHERE payment_id=1').fetchone()[0],'MATCHED')
            script(copy,'03_etl.sql')
            self.assertEqual(copy.execute("SELECT COUNT(*) FROM settlement_event WHERE event_id='NEW-1'").fetchone()[0],1)
    def test_10_reports_execute(self):
        reports=sorted((ROOT/'reports').glob('*.sql'))
        self.assertEqual(len(reports),12)
        for f in reports:
            with self.subTest(report=f.name):
                self.assertTrue(self.db.execute(f.read_text()).fetchall())
    def test_11_constraints(self):
        with self.assertRaises(sqlite3.IntegrityError):
            self.db.execute("INSERT INTO settlement_event VALUES ('x',999999,1,'2026-10-01 00:00:00','CREDIT',-100)")
        self.db.rollback()

if __name__=='__main__':
    unittest.main()
