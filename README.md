# SevaAid — NGO Donation Management System

A full-stack **Community & Services** database project built with **Python 3** (zero external dependencies), **SQLite 3**, and a responsive web dashboard. Centered on the core tables **`donors`**, **`campaigns`**, and **`donations`**, it showcases normalized relational design, views, triggers, indexes, custom SQL functions, and transactional procedures.

## Project Structure

```
ngo-donation-management-system/
├── app.py                        # Zero-dependency web server & REST API
├── db.py                         # DB init, custom SQL UDFs, sp_* service procedures
├── cli.py                        # CLI inspector & summary tool
├── DATA_OBJECTS.md               # Complete list & specification of all data objects
├── REPORT.md                     # Comprehensive project report (ER diagram, 3NF, results)
├── data/
│   └── ngo_donations.db          # Generated SQLite 3 database
├── sql/
│   ├── schema.sql                # Runnable DDL (tables, constraints, indexes, views, triggers)
│   ├── seed.sql                  # Realistic Community & Services sample data
│   ├── queries.sql               # 10 analytical & reporting SQL queries
│   └── data_objects_mysql.sql    # MySQL 8+ reference stored functions & procedures
├── static/
│   ├── index.html                # Web dashboard UI
│   ├── styles.css                # Clean Community & Services theme
│   └── app.js                    # Interactive frontend calling /api/*
└── tests/
    └── test_database.py          # Automated unittest suite
```

## Quick Start

1. **Initialize / reset the database** (already initialized with sample data):
   ```bash
   python3 cli.py --reset --summary
   ```

2. **Launch the web dashboard**:
   ```bash
   python3 app.py
   ```
   Open `http://127.0.0.1:8000` in your browser.

3. **Inspect database objects from CLI**:
   ```bash
   python3 cli.py --objects --campaigns --donors
   ```

4. **Run automated tests**:
   ```bash
   python3 -m unittest discover -s tests -v
   ```

## Key Deliverables
- **Database Objects List:** [DATA_OBJECTS.md](file:///Users/sunilnandagav/.gemini/antigravity/scratch/ngo-donation-management-system/DATA_OBJECTS.md)
- **Project Report:** [REPORT.md](file:///Users/sunilnandagav/.gemini/antigravity/scratch/ngo-donation-management-system/REPORT.md)
- **Runnable SQL Schema:** [sql/schema.sql](file:///Users/sunilnandagav/.gemini/antigravity/scratch/ngo-donation-management-system/sql/schema.sql)
- **MySQL Reference Procedures/Functions:** [sql/data_objects_mysql.sql](file:///Users/sunilnandagav/.gemini/antigravity/scratch/ngo-donation-management-system/sql/data_objects_mysql.sql)
