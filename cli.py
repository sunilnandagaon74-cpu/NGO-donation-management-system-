"""
Interactive Command-Line Interface for inspecting and operating the
NGO Donation Management System SQLite database and data objects.

Usage:
    python3 cli.py --summary      Show KPIs and object counts
    python3 cli.py --objects      List every database object (tables, views, triggers, indexes, UDFs)
    python3 cli.py --campaigns    Display vw_campaign_summary
    python3 cli.py --donors       Display vw_donor_summary
    python3 cli.py --reset        Rebuild and re-seed data/ngo_donations.db
"""

import argparse
import db


def print_table(rows, columns):
    if not rows:
        print("  (no records)")
        return
    widths = {col: len(col) for col in columns}
    for row in rows:
        for col in columns:
            widths[col] = max(widths[col], len(str(row.get(col, ""))))
    header = " | ".join(col.ljust(widths[col]) for col in columns)
    sep = "-+-".join("-" * widths[col] for col in columns)
    print(header)
    print(sep)
    for row in rows:
        print(" | ".join(str(row.get(col, "")).ljust(widths[col]) for col in columns))


def main():
    parser = argparse.ArgumentParser(description="NGO Donation Management System CLI")
    parser.add_argument("--reset", action="store_true", help="Re-initialize and re-seed the SQLite database")
    parser.add_argument("--summary", action="store_true", help="Show executive KPI summary")
    parser.add_argument("--objects", action="store_true", help="List all database objects from sqlite_master")
    parser.add_argument("--campaigns", action="store_true", help="Show campaign fundraising summary view")
    parser.add_argument("--donors", action="store_true", help="Show donor contribution summary view")
    args = parser.parse_args()

    if args.reset:
        db.init_db(reset=True)
        print("Database rebuilt and seeded at:", db.DB_PATH)
    else:
        db.init_db(reset=False)

    show_default = not any([args.reset, args.summary, args.objects, args.campaigns, args.donors])

    if args.summary or show_default:
        metrics = db.sp_get_dashboard_metrics()["kpis"]
        print("\n=== NGO DONATION MANAGEMENT SYSTEM — SUMMARY ===")
        for key, value in metrics.items():
            print(f"  {key:22s}: {value}")

    if args.objects or show_default:
        objs = db.sp_list_data_objects()
        print("\n=== DATABASE OBJECTS ===")
        print(f"Summary: {objs['summary']}")
        for section in ("tables", "views", "triggers", "indexes"):
            print(f"\n[{section.upper()}]")
            for item in objs[section]:
                extra = f" (rows: {item['row_count']})" if "row_count" in item else f" (on: {item['tbl_name']})"
                print(f"  - {item['name']}{extra}")
        print("\n[CUSTOM SQL FUNCTIONS]")
        for fn in objs["functions"]:
            print(f"  - {fn['name']}({fn['args']} args) — {fn['description']}")

    if args.campaigns:
        print("\n=== CAMPAIGN SUMMARY (vw_campaign_summary) ===")
        print_table(
            db.sp_list_campaigns(),
            ["campaign_code", "title", "category", "target_amount", "raised_amount", "progress_pct", "donor_count", "status"],
        )

    if args.donors:
        print("\n=== DONOR SUMMARY (vw_donor_summary) ===")
        print_table(
            db.sp_list_donors(),
            ["full_name", "donor_type", "city", "total_donations", "total_donated", "donor_tier"],
        )


if __name__ == "__main__":
    main()
