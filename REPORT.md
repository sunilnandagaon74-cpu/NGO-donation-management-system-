# Project Report: NGO Donation Management System (SevaAid)

**Domain:** Community & Services  
**Core Tables:** `donors`, `donations`, `campaigns`  
**Technology Stack:** Python 3 (built-in `http.server` + `sqlite3`), SQLite 3 (WAL + Foreign Keys), HTML5 / CSS3 / Vanilla JavaScript  
**Date:** December 28, 2026

---

## 1. Executive Summary

Non-Governmental Organizations (NGOs) working in the **Community & Services** sector rely on transparent fundraising, accurate donor tracking, and accountable fund disbursement to maintain public trust. **SevaAid — NGO Donation Management System** is a complete relational database application built around three core entities (`donors`, `campaigns`, and `donations`) extended with five supporting tables (`volunteers`, `beneficiaries`, `fund_allocations`, `donation_receipts`, and `audit_log`), five analytical views, eight integrity/automation triggers, seven explicit B-Tree indexes, and custom SQL user-defined functions.

The system eliminates manual spreadsheet tracking errors by pushing critical business rules directly into the database layer—ensuring every completed donation automatically updates campaign totals, flips fully funded campaigns to `Completed`, issues a unique tax-exemption receipt, and logs an immutable audit entry. Similarly, a `BEFORE INSERT` guard trigger prevents over-allocation of campaign funds to beneficiaries.

---

## 2. Problem Statement & Objectives

### Problem Statement
Community NGOs commonly face fragmented records across spreadsheets, payment apps, and paper receipts. This leads to:
- Inconsistent campaign funding totals when donations are pending, refunded, or deleted.
- Duplicate or missing tax-exemption receipts for donors.
- Risk of promising or disbursing more funds to beneficiaries than a campaign has actually collected.
- Lack of auditability and donor privacy protection in public reports.

### Objectives
1. Design a **Third Normal Form (3NF)** relational schema centered on `donors`, `campaigns`, and `donations`.
2. Demonstrate comprehensive **database data objects** (tables, constraints, indexes, views, triggers, custom SQL functions, and MySQL stored procedure/function equivalents).
3. Automate financial consistency, receipt issuance, and audit logging through SQL triggers.
4. Provide an interactive **Web Dashboard** and **CLI tool** requiring zero external package installations.
5. Verify database integrity and trigger logic through an automated `unittest` suite.

---

## 3. System Architecture

```mermaid
flowchart LR
    UI["Web Dashboard (HTML/CSS/JS)"] --> API["REST API Server (app.py)"]
    CLI["CLI Inspector (cli.py)"] --> DB["Database Layer & UDFs (db.py)"]
    API --> DB
    DB --> SQLITE[("SQLite 3 Database\n(data/ngo_donations.db)")]
    SQLITE --> OBJ["8 Tables | 5 Views | 8 Triggers | 7 Indexes"]
```

- **Presentation Layer (`static/`):** Responsive single-page dashboard featuring Overview KPIs, Campaigns, Donors, Donations Ledger (with receipt viewer and status controls), Fund Allocations, and a live **Database Objects Catalog** inspector.
- **Application & API Layer (`app.py`, `cli.py`):** Zero-dependency REST API serving JSON endpoints and static assets over `http://127.0.0.1:8000`, plus a command-line utility for inspection and database resets.
- **Database & Logic Layer (`db.py`, `sql/`):** Executes DDL/seed scripts, registers Python SQL UDFs (`calc_donor_tier`, `calc_funding_pct`, `mask_email`), enforces ACID transactions, and provides live `sqlite_master` introspection.

---

## 4. Entity-Relationship (ER) Model

```mermaid
erDiagram
    VOLUNTEERS ||--o{ CAMPAIGNS : "coordinates"
    VOLUNTEERS ||--o{ FUND_ALLOCATIONS : "oversees"
    DONORS ||--o{ DONATIONS : "makes"
    CAMPAIGNS ||--o{ DONATIONS : "receives"
    DONATIONS ||--o| DONATION_RECEIPTS : "generates"
    CAMPAIGNS ||--o{ FUND_ALLOCATIONS : "funds"
    BENEFICIARIES ||--o{ FUND_ALLOCATIONS : "receives"

    DONORS {
        int donor_id PK
        text full_name
        text email UK
        text donor_type
        text city
        text state
        text tax_id UK
        int is_active
    }

    CAMPAIGNS {
        int campaign_id PK
        text campaign_code UK
        text title
        text category
        real target_amount
        real raised_amount
        text start_date
        text end_date
        text status
        int volunteer_id FK
    }

    DONATIONS {
        int donation_id PK
        int donor_id FK
        int campaign_id FK
        real amount
        text payment_method
        text transaction_ref UK
        text donation_date
        text status
        int is_anonymous
    }

    DONATION_RECEIPTS {
        int receipt_id PK
        int donation_id FK, UK
        text receipt_number UK
        text tax_section
        real amount_certified
    }

    BENEFICIARIES {
        int beneficiary_id PK
        text name
        text beneficiary_type
        text service_category
        text location
        int people_served
    }

    FUND_ALLOCATIONS {
        int allocation_id PK
        int campaign_id FK
        int beneficiary_id FK
        int volunteer_id FK
        real amount_allocated
        text purpose
        text status
    }

    VOLUNTEERS {
        int volunteer_id PK
        text full_name
        text email UK
        text specialization
        text status
    }

    AUDIT_LOG {
        int log_id PK
        text table_name
        int record_id
        text action_type
        text summary
        text created_at
    }
```

---

## 5. Normalization Analysis (1NF → 2NF → 3NF)

1. **First Normal Form (1NF):** Every column holds atomic values (e.g., `city` and `state` separated; one donation per row; no repeating lists of beneficiaries inside `campaigns`). Each table defines an explicit surrogate primary key.
2. **Second Normal Form (2NF):** Because all tables use single-column primary keys (`donor_id`, `campaign_id`, `donation_id`, etc.), partial dependencies on composite keys cannot occur.
3. **Third Normal Form (3NF):** Non-key attributes depend strictly on the primary key of their own table:
   - Donor details live only in `donors` (referenced via `donor_id` in `donations`).
   - Coordinator details live only in `volunteers` (referenced via `volunteer_id` in `campaigns` and `fund_allocations`).
   - Beneficiary details live only in `beneficiaries` (referenced via `beneficiary_id` in `fund_allocations`).
   - Receipt metadata lives in `donation_receipts` (1-to-1 with completed `donations`).
   - *Controlled denormalization:* `campaigns.raised_amount` is intentionally materialized for fast dashboard reads and **strictly synchronized by triggers** on every `INSERT`, `UPDATE`, and `DELETE` on `donations`, preserving consistency at all times.

---

## 6. Summary of Database Objects Used

A complete column-by-column specification is provided in [DATA_OBJECTS.md](file:///Users/sunilnandagav/.gemini/antigravity/scratch/ngo-donation-management-system/DATA_OBJECTS.md) and executable DDL is stored in [sql/schema.sql](file:///Users/sunilnandagav/.gemini/antigravity/scratch/ngo-donation-management-system/sql/schema.sql).

- **Tables (8):** `donors`, `campaigns`, `donations` (core), plus `volunteers`, `beneficiaries`, `fund_allocations`, `donation_receipts`, `audit_log` (supporting).
- **Views (5):** `vw_campaign_summary`, `vw_donor_summary`, `vw_donation_details`, `vw_fund_allocation_status`, `vw_category_impact`.
- **Triggers (8):**
  - Donation insert/update/delete synchronization triggers keeping `campaigns.raised_amount` and `campaigns.status` accurate.
  - Automatic receipt generation (`RCP-YYYY-XXXXXX`) in `donation_receipts`.
  - Financial integrity guard (`trg_allocations_before_insert_check`) preventing over-allocation via `RAISE(ABORT, ...)`.
  - Audit trail triggers writing every donation and allocation mutation to `audit_log`.
- **Indexes (7):** Composite and foreign-key B-Tree indexes on `donors`, `campaigns`, `donations`, `fund_allocations`, and `audit_log`.
- **Custom SQL Functions (3 UDFs):** `calc_donor_tier`, `calc_funding_pct`, `mask_email`.
- **MySQL 8.0+ Parity Reference:** [sql/data_objects_mysql.sql](file:///Users/sunilnandagav/.gemini/antigravity/scratch/ngo-donation-management-system/sql/data_objects_mysql.sql) documents equivalent `STORED FUNCTIONS` (`fn_donor_tier`, `fn_funding_percentage`) and `STORED PROCEDURES` (`sp_record_donation`, `sp_allocate_funds`, `sp_campaign_report`).

---

## 7. Live Dataset Metrics & Analytical Results

After executing [sql/schema.sql](file:///Users/sunilnandagav/.gemini/antigravity/scratch/ngo-donation-management-system/sql/schema.sql) and [sql/seed.sql](file:///Users/sunilnandagav/.gemini/antigravity/scratch/ngo-donation-management-system/sql/seed.sql), the database holds **90 total rows** across 8 tables:

### Key Performance Indicators
| Metric | Value | Notes |
| --- | ---: | --- |
| Total Funds Raised (Completed) | ₹5,85,000 | 14 completed donations (+1 pending, 1 refunded) |
| Total Funds Allocated | ₹3,77,000 | 7 disbursements across 7 beneficiaries |
| Available Unallocated Funds | ₹2,08,000 | Protected by `trg_allocations_before_insert_check` |
| Active Donors | 10 | Individuals, Corporates, Foundation, Community Group |
| Campaigns | 7 | 1 automatically marked `Completed`, 6 `Active` |
| People Impacted | 2,245 | Across schools, clinics, kitchens, shelters & camps |
| Active Volunteers | 6 | Coordinating community service delivery |
| Auto-Generated Receipts | 14 | 100% of completed donations |
| Audit Log Entries | 23 | 16 donation + 7 allocation trigger events |

### Campaign Progress Snapshot (`vw_campaign_summary`)
| Code | Campaign | Category | Target (₹) | Raised (₹) | Progress | Donors | Status |
| --- | --- | --- | ---: | ---: | ---: | ---: | --- |
| `CMP-WTR-003` | Clean Drinking Water Borewells | Clean Water | 1,20,000 | 1,25,000 | 104.17% | 2 | **Completed** (auto) |
| `CMP-FOD-004` | Zero Hunger Midday Kitchen | Food Security | 95,000 | 56,000 | 58.95% | 3 | Active |
| `CMP-HLT-002` | Mobile Health Clinics Drive | Healthcare | 2,50,000 | 1,35,000 | 54.00% | 2 | Active |
| `CMP-ELD-006` | Senior Citizen Care & Companion Home | Elderly Care | 1,10,000 | 57,000 | 51.82% | 2 | Active |
| `CMP-EDU-001` | Rural Digital Classrooms 2026 | Education | 1,80,000 | 87,000 | 48.33% | 2 | Active |
| `CMP-DIS-005` | Monsoon Flood Relief & Kits | Disaster Relief | 2,00,000 | 80,000 | 40.00% | 2 | Active |
| `CMP-SHL-007` | Winter Shelter Renovation Project | Shelter | 1,50,000 | 45,000 | 30.00% | 1 | Active |

### Donor Recognition Snapshot (`vw_donor_summary`)
| Donor | Type | City | Donations | Total Donated (₹) | Tier |
| --- | --- | --- | ---: | ---: | --- |
| GreenLeaf Solutions Pvt | Corporate | Mumbai | 2 | 1,55,000 | Platinum |
| Horizon Tech Foundation | Foundation | Bengaluru | 2 | 1,40,000 | Platinum |
| Sahyadri Builders CSR | Corporate | Nashik | 1 | 70,000 | Gold |
| Devika Menon | Individual | Kochi | 1 | 55,000 | Gold |
| Harpreet Gill | Individual | Chandigarh | 1 | 35,000 | Silver |
| Sunita Patil | Individual | Pune | 2 | 34,000 | Silver |
| Karthik Iyer | Individual | Chennai | 2 | 33,000 | Silver |
| Rotaract Civic Club | Community Group | Jaipur | 1 | 30,000 | Silver |
| Aisha Khan | Individual | Hyderabad | 1 | 18,000 | Silver |
| Nikhil Joshi | Individual | Indore | 1 | 15,000 | Silver |

---

## 8. Key SQL Queries Demonstrated

[sql/queries.sql](file:///Users/sunilnandagav/.gemini/antigravity/scratch/ngo-donation-management-system/sql/queries.sql) contains 10 analytical queries covering:
- View-based fundraising and donor leaderboard reporting
- `GROUP BY` monthly trends and payment-method share percentages
- Correlated/scalar subqueries (donors contributing above average)
- Common Table Expressions (CTEs) with window functions (`RANK() OVER (PARTITION BY donor_type ORDER BY total_given DESC)`)
- Multi-table joins for receipt verification and audit inspection

---

## 9. Testing & Verification

Automated tests in [tests/test_database.py](file:///Users/sunilnandagav/.gemini/antigravity/scratch/ngo-donation-management-system/tests/test_database.py) validate the entire lifecycle against an isolated temporary SQLite database:
1. Exact object catalog counts (`8 tables`, `5 views`, `8 triggers`, `7 indexes`, `3 UDFs`).
2. Seed integrity and automatic receipt generation (14 receipts for 14 completed donations).
3. Automatic campaign completion trigger (`CMP-WTR-003` transitions to `Completed`).
4. Donation insertion triggers (totals, receipt, anonymous masking, `audit_log`).
5. Status transition reconciliation (`Pending → Completed → Refunded`).
6. Deletion reversal trigger and `DELETE` audit log entry.
7. Over-allocation guard trigger rejecting disbursements exceeding available funds.
8. `CHECK` constraint (negative donation amount) and `UNIQUE` constraint (duplicate email).
9. Custom SQLite UDFs (`calc_donor_tier`, `calc_funding_pct`, `mask_email`).
10. All five SQL views returning expected row counts and calculations.

---

## 10. Limitations & Future Scope

- **Authentication & Role-Based Access Control (RBAC):** Adding Admin, Accountant, and Volunteer login roles with password hashing.
- **Payment Gateway Integration:** Connecting UPI/Stripe/Razorpay webhooks to automatically flip `Pending` donations to `Completed`.
- **PDF Receipt Export & Emailing:** Rendering downloadable 80G PDF certificates using the auto-generated `donation_receipts` records.
- **Recurring Pledges:** Adding a `recurring_plans` table for monthly donor subscriptions.
- **PostgreSQL / MySQL Deployment:** Porting the runnable schema using the provided [sql/data_objects_mysql.sql](file:///Users/sunilnandagav/.gemini/antigravity/scratch/ngo-donation-management-system/sql/data_objects_mysql.sql) reference for multi-user cloud hosting.

---

## 11. Conclusion

**SevaAid — NGO Donation Management System** fulfills all functional and database-engineering requirements for the Community & Services domain. By centering on `donors`, `donations`, and `campaigns` and enforcing financial integrity, automated receipts, privacy masking, and auditing directly through relational data objects, the project delivers a clean, verifiable, and immediately runnable software solution.
