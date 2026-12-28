"""
Database layer for the NGO Donation Management System (Community & Services).

Responsibilities:
- Initializes and seeds SQLite database from sql/schema.sql and sql/seed.sql
- Registers custom SQLite User-Defined Functions (UDFs)
- Exposes transactional procedure-equivalent functions (sp_*)
- Exposes live database catalog introspection from sqlite_master
"""

import os
import sqlite3
from datetime import datetime
from typing import Any, Dict, List, Optional

BASE_DIR = os.path.dirname(os.path.abspath(__file__))
DATA_DIR = os.path.join(BASE_DIR, "data")
SQL_DIR = os.path.join(BASE_DIR, "sql")
DB_PATH = os.path.join(DATA_DIR, "ngo_donations.db")
SCHEMA_PATH = os.path.join(SQL_DIR, "schema.sql")
SEED_PATH = os.path.join(SQL_DIR, "seed.sql")


# ---------------------------------------------------------------------------
# Custom SQLite User-Defined Functions (registered on every connection)
# ---------------------------------------------------------------------------

def calc_donor_tier(total_amount: Optional[float]) -> str:
    """Returns donor recognition tier based on cumulative completed donations."""
    amount = float(total_amount or 0)
    if amount >= 100000:
        return "Platinum"
    if amount >= 50000:
        return "Gold"
    if amount >= 15000:
        return "Silver"
    if amount > 0:
        return "Bronze"
    return "Supporter"


def calc_funding_pct(raised: Optional[float], target: Optional[float]) -> float:
    """Safely computes percentage funded rounded to 2 decimal places."""
    if not target or float(target) <= 0:
        return 0.0
    return round((float(raised or 0) * 100.0) / float(target), 2)


def mask_email(email: Optional[str]) -> str:
    """Masks the local part of an email address for privacy-safe reports."""
    if not email or "@" not in email:
        return "***"
    local, domain = email.split("@", 1)
    if len(local) <= 2:
        return f"{local[0]}*@{domain}"
    return f"{local[:2]}{'*' * min(len(local) - 2, 5)}@{domain}"


CUSTOM_SQL_FUNCTIONS = [
    ("calc_donor_tier", 1, calc_donor_tier, "Classifies donor into Platinum/Gold/Silver/Bronze/Supporter"),
    ("calc_funding_pct", 2, calc_funding_pct, "Computes safe campaign funding progress percentage"),
    ("mask_email", 1, mask_email, "Masks donor email local-part for public privacy-safe reports"),
]


def get_connection(db_path: str = DB_PATH) -> sqlite3.Connection:
    """Creates a configured SQLite connection with FK enforcement and UDFs."""
    os.makedirs(os.path.dirname(db_path), exist_ok=True)
    conn = sqlite3.connect(db_path)
    conn.row_factory = sqlite3.Row
    conn.execute("PRAGMA foreign_keys = ON;")
    conn.execute("PRAGMA journal_mode = WAL;")
    for name, num_args, fn, _desc in CUSTOM_SQL_FUNCTIONS:
        conn.create_function(name, num_args, fn)
    return conn


def init_db(db_path: str = DB_PATH, reset: bool = False) -> None:
    """Initializes schema and seed data if database does not exist or reset=True."""
    if not reset and os.path.exists(db_path) and os.path.getsize(db_path) > 0:
        return

    os.makedirs(os.path.dirname(db_path), exist_ok=True)
    if reset and os.path.exists(db_path):
        os.remove(db_path)

    with open(SCHEMA_PATH, "r", encoding="utf-8") as f:
        schema_sql = f.read()
    with open(SEED_PATH, "r", encoding="utf-8") as f:
        seed_sql = f.read()

    conn = get_connection(db_path)
    try:
        conn.executescript(schema_sql)
        conn.executescript(seed_sql)
        conn.commit()
    finally:
        conn.close()


def rows_to_dicts(rows: List[sqlite3.Row]) -> List[Dict[str, Any]]:
    return [dict(row) for row in rows]


# ---------------------------------------------------------------------------
# Transactional Service Procedures (Python equivalents of Stored Procedures)
# ---------------------------------------------------------------------------

def sp_get_dashboard_metrics(db_path: str = DB_PATH) -> Dict[str, Any]:
    """Returns consolidated NGO dashboard KPIs, category impact, and recent activity."""
    conn = get_connection(db_path)
    try:
        kpis = dict(conn.execute("""
            SELECT
                ROUND(COALESCE((SELECT SUM(amount) FROM donations WHERE status = 'Completed'), 0), 2) AS total_raised,
                COALESCE((SELECT COUNT(*) FROM donations WHERE status = 'Completed'), 0) AS completed_donations,
                COALESCE((SELECT COUNT(*) FROM donations WHERE status = 'Pending'), 0) AS pending_donations,
                COALESCE((SELECT COUNT(*) FROM donors WHERE is_active = 1), 0) AS active_donors,
                COALESCE((SELECT COUNT(*) FROM campaigns), 0) AS total_campaigns,
                COALESCE((SELECT COUNT(*) FROM campaigns WHERE status = 'Completed'), 0) AS completed_campaigns,
                ROUND(COALESCE((SELECT SUM(amount_allocated) FROM fund_allocations), 0), 2) AS total_allocated,
                COALESCE((SELECT SUM(people_served) FROM beneficiaries), 0) AS total_people_served,
                COALESCE((SELECT COUNT(*) FROM volunteers WHERE status = 'Active'), 0) AS active_volunteers,
                COALESCE((SELECT COUNT(*) FROM donation_receipts), 0) AS receipts_issued
        """).fetchone())

        kpis["available_funds"] = round(kpis["total_raised"] - kpis["total_allocated"], 2)

        categories = rows_to_dicts(conn.execute("SELECT * FROM vw_category_impact").fetchall())
        monthly_trend = rows_to_dicts(conn.execute("""
            SELECT
                strftime('%Y-%m', donation_date) AS month,
                COUNT(*) AS count,
                ROUND(SUM(amount), 2) AS total
            FROM donations
            WHERE status = 'Completed'
            GROUP BY month
            ORDER BY month ASC
        """).fetchall())
        recent_donations = rows_to_dicts(conn.execute("""
            SELECT * FROM vw_donation_details
            ORDER BY donation_date DESC, donation_id DESC
            LIMIT 6
        """).fetchall())
        recent_audit = rows_to_dicts(conn.execute("""
            SELECT * FROM audit_log
            ORDER BY log_id DESC
            LIMIT 8
        """).fetchall())

        return {
            "kpis": kpis,
            "categories": categories,
            "monthly_trend": monthly_trend,
            "recent_donations": recent_donations,
            "recent_audit": recent_audit,
        }
    finally:
        conn.close()


def sp_list_campaigns(category: Optional[str] = None, status: Optional[str] = None, db_path: str = DB_PATH) -> List[Dict[str, Any]]:
    query = "SELECT * FROM vw_campaign_summary WHERE 1=1"
    params: List[Any] = []
    if category:
        query += " AND category = ?"
        params.append(category)
    if status:
        query += " AND status = ?"
        params.append(status)
    query += " ORDER BY progress_pct DESC, campaign_id ASC"

    conn = get_connection(db_path)
    try:
        return rows_to_dicts(conn.execute(query, params).fetchall())
    finally:
        conn.close()


def sp_create_campaign(data: Dict[str, Any], db_path: str = DB_PATH) -> Dict[str, Any]:
    """Creates a new Community & Services campaign."""
    code = (data.get("campaign_code") or "").strip().upper()
    if not code:
        prefix = (data.get("category") or "GEN")[:3].upper()
        code = f"CMP-{prefix}-{datetime.now().strftime('%H%M%S')}"

    conn = get_connection(db_path)
    try:
        cur = conn.execute("""
            INSERT INTO campaigns (
                campaign_code, title, category, description, location,
                target_amount, start_date, end_date, status, volunteer_id
            )
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        """, (
            code,
            (data.get("title") or "").strip(),
            (data.get("category") or "").strip(),
            (data.get("description") or "").strip(),
            (data.get("location") or "").strip(),
            float(data.get("target_amount", 0)),
            (data.get("start_date") or datetime.now().strftime("%Y-%m-%d")).strip(),
            (data.get("end_date") or datetime.now().strftime("%Y-%m-%d")).strip(),
            (data.get("status") or "Active").strip(),
            int(data["volunteer_id"]) if data.get("volunteer_id") else None,
        ))
        campaign_id = cur.lastrowid
        conn.commit()
        row = conn.execute("SELECT * FROM vw_campaign_summary WHERE campaign_id = ?", (campaign_id,)).fetchone()
        return dict(row)
    finally:
        conn.close()


def sp_list_donors(donor_type: Optional[str] = None, search: Optional[str] = None, db_path: str = DB_PATH) -> List[Dict[str, Any]]:
    query = """
        SELECT
            vs.*,
            calc_donor_tier(vs.total_donated) AS udf_tier,
            mask_email(vs.email) AS masked_email
        FROM vw_donor_summary vs
        WHERE 1=1
    """
    params: List[Any] = []
    if donor_type:
        query += " AND vs.donor_type = ?"
        params.append(donor_type)
    if search:
        like = f"%{search.strip()}%"
        query += " AND (vs.full_name LIKE ? OR vs.city LIKE ? OR vs.email LIKE ?)"
        params.extend([like, like, like])
    query += " ORDER BY vs.total_donated DESC, vs.full_name ASC"

    conn = get_connection(db_path)
    try:
        return rows_to_dicts(conn.execute(query, params).fetchall())
    finally:
        conn.close()


def sp_register_donor(data: Dict[str, Any], db_path: str = DB_PATH) -> Dict[str, Any]:
    """Registers a new donor inside a transaction."""
    tax_id = (data.get("tax_id") or "").strip() or None
    phone = (data.get("phone") or "").strip() or None
    conn = get_connection(db_path)
    try:
        cur = conn.execute("""
            INSERT INTO donors (full_name, email, phone, donor_type, city, state, tax_id)
            VALUES (?, ?, ?, ?, ?, ?, ?)
        """, (
            (data.get("full_name") or "").strip(),
            (data.get("email") or "").strip().lower(),
            phone,
            (data.get("donor_type") or "Individual").strip(),
            (data.get("city") or "").strip(),
            (data.get("state") or "").strip(),
            tax_id,
        ))
        donor_id = cur.lastrowid
        conn.commit()
        row = conn.execute("SELECT * FROM vw_donor_summary WHERE donor_id = ?", (donor_id,)).fetchone()
        return dict(row)
    finally:
        conn.close()


def sp_list_donations(status: Optional[str] = None, campaign_id: Optional[int] = None, db_path: str = DB_PATH) -> List[Dict[str, Any]]:
    query = "SELECT * FROM vw_donation_details WHERE 1=1"
    params: List[Any] = []
    if status:
        query += " AND status = ?"
        params.append(status)
    if campaign_id:
        query += " AND campaign_id = ?"
        params.append(int(campaign_id))
    query += " ORDER BY donation_date DESC, donation_id DESC"

    conn = get_connection(db_path)
    try:
        return rows_to_dicts(conn.execute(query, params).fetchall())
    finally:
        conn.close()


def sp_record_donation(data: Dict[str, Any], db_path: str = DB_PATH) -> Dict[str, Any]:
    """
    Records a donation. SQLite triggers automatically:
      - update campaigns.raised_amount and status
      - generate donation_receipts record (if Completed)
      - append an entry to audit_log
    """
    txn_ref = (data.get("transaction_ref") or "").strip().upper()
    if not txn_ref:
        txn_ref = f"TXN-{datetime.now().strftime('%Y%m%d%H%M%S%f')[:18]}"

    conn = get_connection(db_path)
    try:
        cur = conn.execute("""
            INSERT INTO donations (
                donor_id, campaign_id, amount, payment_method, transaction_ref,
                donation_date, status, is_anonymous, notes
            )
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
        """, (
            int(data["donor_id"]),
            int(data["campaign_id"]),
            float(data["amount"]),
            (data.get("payment_method") or "UPI").strip(),
            txn_ref,
            (data.get("donation_date") or datetime.now().strftime("%Y-%m-%d")).strip(),
            (data.get("status") or "Completed").strip(),
            1 if data.get("is_anonymous") else 0,
            (data.get("notes") or "").strip() or None,
        ))
        donation_id = cur.lastrowid
        conn.commit()
        row = conn.execute("SELECT * FROM vw_donation_details WHERE donation_id = ?", (donation_id,)).fetchone()
        return dict(row)
    finally:
        conn.close()


def sp_update_donation_status(donation_id: int, new_status: str, db_path: str = DB_PATH) -> Optional[Dict[str, Any]]:
    """Updates donation status; triggers reconcile campaign raised_amount, receipt & audit log."""
    conn = get_connection(db_path)
    try:
        cur = conn.execute(
            "UPDATE donations SET status = ? WHERE donation_id = ?",
            (new_status.strip(), int(donation_id)),
        )
        if cur.rowcount == 0:
            return None
        conn.commit()
        row = conn.execute("SELECT * FROM vw_donation_details WHERE donation_id = ?", (int(donation_id),)).fetchone()
        return dict(row)
    finally:
        conn.close()


def sp_delete_donation(donation_id: int, db_path: str = DB_PATH) -> bool:
    """Deletes a donation; trigger reverses campaign raised_amount and logs audit."""
    conn = get_connection(db_path)
    try:
        cur = conn.execute("DELETE FROM donations WHERE donation_id = ?", (int(donation_id),))
        conn.commit()
        return cur.rowcount > 0
    finally:
        conn.close()


def sp_list_allocations(db_path: str = DB_PATH) -> Dict[str, Any]:
    conn = get_connection(db_path)
    try:
        allocations = rows_to_dicts(conn.execute("""
            SELECT
                fa.*,
                c.campaign_code,
                c.title AS campaign_title,
                c.category,
                b.name AS beneficiary_name,
                b.beneficiary_type,
                b.people_served,
                v.full_name AS volunteer_name
            FROM fund_allocations fa
            JOIN campaigns c ON fa.campaign_id = c.campaign_id
            JOIN beneficiaries b ON fa.beneficiary_id = b.beneficiary_id
            LEFT JOIN volunteers v ON fa.volunteer_id = v.volunteer_id
            ORDER BY fa.allocation_date DESC, fa.allocation_id DESC
        """).fetchall())
        balances = rows_to_dicts(conn.execute(
            "SELECT * FROM vw_fund_allocation_status ORDER BY available_balance DESC"
        ).fetchall())
        beneficiaries = rows_to_dicts(conn.execute(
            "SELECT * FROM beneficiaries ORDER BY name ASC"
        ).fetchall())
        volunteers = rows_to_dicts(conn.execute(
            "SELECT * FROM volunteers WHERE status = 'Active' ORDER BY full_name ASC"
        ).fetchall())
        return {
            "allocations": allocations,
            "balances": balances,
            "beneficiaries": beneficiaries,
            "volunteers": volunteers,
        }
    finally:
        conn.close()


def sp_allocate_campaign_funds(data: Dict[str, Any], db_path: str = DB_PATH) -> Dict[str, Any]:
    """Allocates campaign funds to a beneficiary (enforced by trg_allocations_before_insert_check)."""
    conn = get_connection(db_path)
    try:
        cur = conn.execute("""
            INSERT INTO fund_allocations (
                campaign_id, beneficiary_id, volunteer_id, amount_allocated, purpose, allocation_date, status
            )
            VALUES (?, ?, ?, ?, ?, ?, ?)
        """, (
            int(data["campaign_id"]),
            int(data["beneficiary_id"]),
            int(data["volunteer_id"]) if data.get("volunteer_id") else None,
            float(data["amount_allocated"]),
            (data.get("purpose") or "").strip(),
            (data.get("allocation_date") or datetime.now().strftime("%Y-%m-%d")).strip(),
            (data.get("status") or "Disbursed").strip(),
        ))
        allocation_id = cur.lastrowid
        conn.commit()
        row = conn.execute("""
            SELECT fa.*, c.campaign_code, b.name AS beneficiary_name
            FROM fund_allocations fa
            JOIN campaigns c ON fa.campaign_id = c.campaign_id
            JOIN beneficiaries b ON fa.beneficiary_id = b.beneficiary_id
            WHERE fa.allocation_id = ?
        """, (allocation_id,)).fetchone()
        return dict(row)
    finally:
        conn.close()


def sp_get_audit_log(limit: int = 50, db_path: str = DB_PATH) -> List[Dict[str, Any]]:
    conn = get_connection(db_path)
    try:
        return rows_to_dicts(conn.execute(
            "SELECT * FROM audit_log ORDER BY log_id DESC LIMIT ?",
            (int(limit),),
        ).fetchall())
    finally:
        conn.close()


def sp_get_receipt(donation_id: int, db_path: str = DB_PATH) -> Optional[Dict[str, Any]]:
    conn = get_connection(db_path)
    try:
        row = conn.execute("""
            SELECT
                r.receipt_id,
                r.receipt_number,
                r.issued_date,
                r.tax_section,
                r.amount_certified,
                d.transaction_ref,
                d.donation_date,
                d.payment_method,
                d.is_anonymous,
                CASE WHEN d.is_anonymous = 1 THEN 'Anonymous Donor' ELSE dr.full_name END AS donor_name,
                CASE WHEN d.is_anonymous = 1 THEN 'Hidden' ELSE mask_email(dr.email) END AS donor_email,
                dr.city AS donor_city,
                dr.tax_id AS donor_tax_id,
                c.campaign_code,
                c.title AS campaign_title,
                c.category AS campaign_category
            FROM donation_receipts r
            JOIN donations d ON r.donation_id = d.donation_id
            JOIN donors dr ON d.donor_id = dr.donor_id
            JOIN campaigns c ON d.campaign_id = c.campaign_id
            WHERE r.donation_id = ?
        """, (int(donation_id),)).fetchone()
        return dict(row) if row else None
    finally:
        conn.close()


def sp_list_data_objects(db_path: str = DB_PATH) -> Dict[str, Any]:
    """Introspects sqlite_master to return all live database objects."""
    conn = get_connection(db_path)
    try:
        objects = rows_to_dicts(conn.execute("""
            SELECT type, name, tbl_name, sql
            FROM sqlite_master
            WHERE name NOT LIKE 'sqlite_%'
            ORDER BY
                CASE type
                    WHEN 'table' THEN 1
                    WHEN 'view' THEN 2
                    WHEN 'trigger' THEN 3
                    WHEN 'index' THEN 4
                    ELSE 5
                END,
                name ASC
        """).fetchall())

        table_counts: Dict[str, int] = {}
        for obj in objects:
            if obj["type"] == "table":
                count = conn.execute(f'SELECT COUNT(*) FROM "{obj["name"]}"').fetchone()[0]
                table_counts[obj["name"]] = count
                obj["row_count"] = count
            elif obj["type"] == "view":
                count = conn.execute(f'SELECT COUNT(*) FROM "{obj["name"]}"').fetchone()[0]
                obj["row_count"] = count

        grouped: Dict[str, List[Dict[str, Any]]] = {
            "tables": [o for o in objects if o["type"] == "table"],
            "views": [o for o in objects if o["type"] == "view"],
            "triggers": [o for o in objects if o["type"] == "trigger"],
            "indexes": [o for o in objects if o["type"] == "index"],
            "functions": [
                {"name": name, "args": args, "description": desc, "type": "udf"}
                for name, args, _fn, desc in CUSTOM_SQL_FUNCTIONS
            ],
        }
        grouped["summary"] = {
            "tables": len(grouped["tables"]),
            "views": len(grouped["views"]),
            "triggers": len(grouped["triggers"]),
            "indexes": len(grouped["indexes"]),
            "functions": len(grouped["functions"]),
            "total_rows": sum(table_counts.values()),
            "db_path": db_path,
        }
        return grouped
    finally:
        conn.close()


if __name__ == "__main__":
    init_db(reset=True)
    info = sp_list_data_objects()
    print("Database initialized successfully at:", DB_PATH)
    print("Data objects summary:", info["summary"])
