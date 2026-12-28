"""
Automated test suite for the NGO Donation Management System.

Validates:
- Core & supporting tables and 3NF foreign keys
- CHECK and UNIQUE constraints
- Triggers (insert raised_amount update, auto campaign completion, receipt generation,
            status update reconciliation, delete reversal, over-allocation guard, audit_log)
- Views (vw_campaign_summary, vw_donor_summary, vw_donation_details,
         vw_fund_allocation_status, vw_category_impact)
- Custom SQLite UDFs (calc_donor_tier, calc_funding_pct, mask_email)
- Database catalog introspection (sp_list_data_objects)
"""

import os
import sqlite3
import tempfile
import unittest

import sys
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import db


class TestNGODatabase(unittest.TestCase):
    def setUp(self):
        self.tmpdir = tempfile.TemporaryDirectory()
        self.test_db = os.path.join(self.tmpdir.name, "test_ngo.db")
        db.init_db(db_path=self.test_db, reset=True)

    def tearDown(self):
        self.tmpdir.cleanup()

    def test_data_objects_inventory(self):
        objs = db.sp_list_data_objects(db_path=self.test_db)
        self.assertEqual(objs["summary"]["tables"], 8)
        self.assertEqual(objs["summary"]["views"], 5)
        self.assertEqual(objs["summary"]["triggers"], 8)
        self.assertEqual(objs["summary"]["indexes"], 7)
        self.assertEqual(objs["summary"]["functions"], 3)

    def test_core_tables_seeded(self):
        conn = db.get_connection(self.test_db)
        try:
            self.assertEqual(conn.execute("SELECT COUNT(*) FROM donors").fetchone()[0], 10)
            self.assertEqual(conn.execute("SELECT COUNT(*) FROM campaigns").fetchone()[0], 7)
            self.assertEqual(conn.execute("SELECT COUNT(*) FROM donations").fetchone()[0], 16)
            # 14 Completed donations => 14 auto-generated receipts
            self.assertEqual(conn.execute("SELECT COUNT(*) FROM donation_receipts").fetchone()[0], 14)
        finally:
            conn.close()

    def test_campaign_auto_completed_by_trigger(self):
        conn = db.get_connection(self.test_db)
        try:
            row = conn.execute(
                "SELECT raised_amount, target_amount, status FROM campaigns WHERE campaign_code = 'CMP-WTR-003'"
            ).fetchone()
            self.assertEqual(row["raised_amount"], 125000.0)
            self.assertEqual(row["target_amount"], 120000.0)
            self.assertEqual(row["status"], "Completed")
        finally:
            conn.close()

    def test_insert_donation_fires_triggers_and_receipt(self):
        created = db.sp_record_donation({
            "donor_id": 1,
            "campaign_id": 4,
            "amount": 5000,
            "payment_method": "UPI",
            "donation_date": "2026-12-28",
            "status": "Completed",
            "is_anonymous": True,
            "notes": "Test gift",
        }, db_path=self.test_db)

        self.assertEqual(created["display_donor_name"], "Anonymous Donor")
        self.assertIsNotNone(created["receipt_number"])
        self.assertTrue(created["receipt_number"].startswith("RCP-2026-"))

        receipt = db.sp_get_receipt(created["donation_id"], db_path=self.test_db)
        self.assertEqual(receipt["amount_certified"], 5000.0)
        self.assertEqual(receipt["donor_email"], "Hidden")

        audit = db.sp_get_audit_log(limit=1, db_path=self.test_db)
        self.assertEqual(audit[0]["action_type"], "INSERT")
        self.assertEqual(audit[0]["table_name"], "donations")

    def test_update_pending_to_completed_and_refund(self):
        conn = db.get_connection(self.test_db)
        pending_id = conn.execute("SELECT donation_id FROM donations WHERE status = 'Pending'").fetchone()[0]
        before = conn.execute("SELECT raised_amount FROM campaigns WHERE campaign_id = 1").fetchone()[0]
        conn.close()

        # Pending -> Completed should raise campaign total by 10000 and issue receipt
        updated = db.sp_update_donation_status(pending_id, "Completed", db_path=self.test_db)
        self.assertIsNotNone(updated["receipt_number"])

        conn = db.get_connection(self.test_db)
        after_complete = conn.execute("SELECT raised_amount FROM campaigns WHERE campaign_id = 1").fetchone()[0]
        conn.close()
        self.assertEqual(after_complete, before + 10000.0)

        # Completed -> Refunded should subtract 10000 back out
        db.sp_update_donation_status(pending_id, "Refunded", db_path=self.test_db)
        conn = db.get_connection(self.test_db)
        after_refund = conn.execute("SELECT raised_amount FROM campaigns WHERE campaign_id = 1").fetchone()[0]
        conn.close()
        self.assertEqual(after_refund, before)

    def test_delete_donation_reverses_campaign_total(self):
        created = db.sp_record_donation({
            "donor_id": 2,
            "campaign_id": 6,
            "amount": 4000,
            "payment_method": "Bank Transfer",
            "status": "Completed",
        }, db_path=self.test_db)

        conn = db.get_connection(self.test_db)
        mid = conn.execute("SELECT raised_amount FROM campaigns WHERE campaign_id = 6").fetchone()[0]
        conn.close()

        self.assertTrue(db.sp_delete_donation(created["donation_id"], db_path=self.test_db))

        conn = db.get_connection(self.test_db)
        after = conn.execute("SELECT raised_amount FROM campaigns WHERE campaign_id = 6").fetchone()[0]
        last_log = conn.execute("SELECT action_type FROM audit_log ORDER BY log_id DESC LIMIT 1").fetchone()[0]
        conn.close()

        self.assertEqual(after, mid - 4000.0)
        self.assertEqual(last_log, "DELETE")

    def test_allocation_guard_blocks_over_allocation(self):
        with self.assertRaises(sqlite3.IntegrityError) as ctx:
            db.sp_allocate_campaign_funds({
                "campaign_id": 4,
                "beneficiary_id": 4,
                "amount_allocated": 999999.0,
                "purpose": "Should fail trigger check",
            }, db_path=self.test_db)
        self.assertIn("Insufficient available campaign funds", str(ctx.exception))

    def test_check_and_unique_constraints(self):
        with self.assertRaises(sqlite3.IntegrityError):
            db.sp_record_donation({
                "donor_id": 1,
                "campaign_id": 1,
                "amount": -500,
                "payment_method": "UPI",
            }, db_path=self.test_db)

        with self.assertRaises(sqlite3.IntegrityError):
            db.sp_register_donor({
                "full_name": "Duplicate Email User",
                "email": "sunita.patil@example.com",
                "city": "Pune",
                "state": "Maharashtra",
            }, db_path=self.test_db)

    def test_custom_sql_udfs(self):
        conn = db.get_connection(self.test_db)
        try:
            self.assertEqual(conn.execute("SELECT calc_donor_tier(120000)").fetchone()[0], "Platinum")
            self.assertEqual(conn.execute("SELECT calc_donor_tier(60000)").fetchone()[0], "Gold")
            self.assertEqual(conn.execute("SELECT calc_donor_tier(20000)").fetchone()[0], "Silver")
            self.assertEqual(conn.execute("SELECT calc_donor_tier(500)").fetchone()[0], "Bronze")
            self.assertEqual(conn.execute("SELECT calc_funding_pct(500, 1000)").fetchone()[0], 50.0)
            self.assertEqual(conn.execute("SELECT calc_funding_pct(100, 0)").fetchone()[0], 0.0)
            self.assertEqual(conn.execute("SELECT mask_email('sunita.patil@example.com')").fetchone()[0], "su*****@example.com")
        finally:
            conn.close()

    def test_views_return_expected_metrics(self):
        conn = db.get_connection(self.test_db)
        try:
            self.assertEqual(conn.execute("SELECT COUNT(*) FROM vw_campaign_summary").fetchone()[0], 7)
            self.assertEqual(conn.execute("SELECT COUNT(*) FROM vw_donor_summary").fetchone()[0], 10)
            self.assertEqual(conn.execute("SELECT COUNT(*) FROM vw_donation_details").fetchone()[0], 16)
            self.assertEqual(conn.execute("SELECT COUNT(*) FROM vw_fund_allocation_status").fetchone()[0], 7)
            self.assertEqual(conn.execute("SELECT COUNT(*) FROM vw_category_impact").fetchone()[0], 7)
        finally:
            conn.close()


if __name__ == "__main__":
    unittest.main()
