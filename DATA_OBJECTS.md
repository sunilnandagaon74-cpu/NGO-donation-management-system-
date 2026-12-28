# Data Objects Catalog — NGO Donation Management System

- **Project Name:** SevaAid — NGO Donation Management System
- **Domain:** Community & Services
- **Database Engine:** SQLite 3 (`data/ngo_donations.db`), ACID-compliant with `PRAGMA foreign_keys = ON` and WAL journaling
- **SQL DDL Source:** [sql/schema.sql](file:///Users/sunilnandagav/.gemini/antigravity/scratch/ngo-donation-management-system/sql/schema.sql)
- **MySQL 8+ Reference Source:** [sql/data_objects_mysql.sql](file:///Users/sunilnandagav/.gemini/antigravity/scratch/ngo-donation-management-system/sql/data_objects_mysql.sql)
- **Python Stored Logic & UDFs:** [db.py](file:///Users/sunilnandagav/.gemini/antigravity/scratch/ngo-donation-management-system/db.py)

---

## Inventory Summary

| Object Type | Count | Description |
| --- | ---: | --- |
| **Core Tables** | 3 | `donors`, `campaigns`, `donations` |
| **Supporting Tables** | 5 | `volunteers`, `beneficiaries`, `fund_allocations`, `donation_receipts`, `audit_log` |
| **Views** | 5 | `vw_campaign_summary`, `vw_donor_summary`, `vw_donation_details`, `vw_fund_allocation_status`, `vw_category_impact` |
| **Triggers** | 8 | Automated campaign totals, status transitions, receipts, over-allocation guard, and audit logging |
| **Indexes (Custom B-Tree)** | 7 | Query optimization across foreign keys, status filters, dates, and audit lookups |
| **Custom SQL Functions (UDFs)** | 3 | Registered on SQLite connections via `db.py` (`calc_donor_tier`, `calc_funding_pct`, `mask_email`) |
| **Transactional Procedures (Python)** | 11 | Reusable `sp_*` data-access/service procedures in `db.py` |
| **MySQL Reference Routines** | 5 | Equivalent `fn_*` stored functions (2) and `sp_*` stored procedures (3) in `sql/data_objects_mysql.sql` |

---

## 1. Tables (8 Tables — 3NF Normalized)

### Core Tables

#### 1.1 `donors` (10 seeded rows)
Stores individuals, corporate partners, foundations, and community groups who contribute funds.
- **Primary Key:** `donor_id` (`INTEGER AUTOINCREMENT`)
- **Unique Constraints:** `email`, `tax_id`
- **Check Constraints:** `length(trim(full_name)) >= 2`, `email LIKE '%@%.%'`, `donor_type IN ('Individual', 'Corporate', 'Foundation', 'Community Group')`, `is_active IN (0, 1)`
- **Columns:** `donor_id`, `full_name`, `email`, `phone`, `donor_type`, `city`, `state`, `tax_id`, `is_active`, `created_at`

#### 1.2 `campaigns` (7 seeded rows)
Represents Community & Services fundraising drives organized by the NGO.
- **Primary Key:** `campaign_id` (`INTEGER AUTOINCREMENT`)
- **Foreign Key:** `volunteer_id` → `volunteers(volunteer_id)` (`ON DELETE SET NULL`)
- **Unique Constraint:** `campaign_code`
- **Check Constraints:** `length(trim(title)) >= 4`, `category IN ('Education', 'Healthcare', 'Clean Water', 'Food Security', 'Disaster Relief', 'Shelter', 'Elderly Care')`, `target_amount > 0`, `raised_amount >= 0`, `end_date >= start_date`, `status IN ('Planned', 'Active', 'Completed', 'Paused', 'Closed')`
- **Columns:** `campaign_id`, `campaign_code`, `title`, `category`, `description`, `location`, `target_amount`, `raised_amount`, `start_date`, `end_date`, `status`, `volunteer_id`, `created_at`

#### 1.3 `donations` (16 seeded rows)
Financial transactions connecting donors to fundraising campaigns.
- **Primary Key:** `donation_id` (`INTEGER AUTOINCREMENT`)
- **Foreign Keys:** `donor_id` → `donors(donor_id)` (`ON DELETE RESTRICT`), `campaign_id` → `campaigns(campaign_id)` (`ON DELETE RESTRICT`)
- **Unique Constraint:** `transaction_ref`
- **Check Constraints:** `amount > 0`, `payment_method IN ('UPI', 'Credit Card', 'Debit Card', 'Bank Transfer', 'Cheque', 'Cash')`, `status IN ('Completed', 'Pending', 'Refunded')`, `is_anonymous IN (0, 1)`
- **Columns:** `donation_id`, `donor_id`, `campaign_id`, `amount`, `payment_method`, `transaction_ref`, `donation_date`, `status`, `is_anonymous`, `notes`, `created_at`

### Supporting Tables

#### 1.4 `volunteers` (6 seeded rows)
Field coordinators who manage campaigns and oversee aid distribution.
- **Primary Key:** `volunteer_id`
- **Unique Constraint:** `email`
- **Check Constraints:** `specialization` enum, `status IN ('Active', 'Inactive', 'On Leave')`
- **Columns:** `volunteer_id`, `full_name`, `email`, `phone`, `specialization`, `city`, `joined_date`, `status`

#### 1.5 `beneficiaries` (7 seeded rows)
Schools, clinics, shelters, village councils, and community centers receiving aid.
- **Primary Key:** `beneficiary_id`
- **Check Constraints:** `beneficiary_type` enum, `service_category` enum, `people_served > 0`
- **Columns:** `beneficiary_id`, `name`, `beneficiary_type`, `service_category`, `location`, `people_served`, `contact_person`, `registered_date`

#### 1.6 `fund_allocations` (7 seeded rows)
Tracks how raised funds from campaigns are disbursed to beneficiaries.
- **Primary Key:** `allocation_id`
- **Foreign Keys:** `campaign_id` → `campaigns(campaign_id)` (`ON DELETE RESTRICT`), `beneficiary_id` → `beneficiaries(beneficiary_id)` (`ON DELETE RESTRICT`), `volunteer_id` → `volunteers(volunteer_id)` (`ON DELETE SET NULL`)
- **Check Constraints:** `amount_allocated > 0`, `status IN ('Approved', 'Disbursed', 'Utilized')`
- **Columns:** `allocation_id`, `campaign_id`, `beneficiary_id`, `volunteer_id`, `amount_allocated`, `purpose`, `allocation_date`, `status`, `created_at`

#### 1.7 `donation_receipts` (14 auto-generated rows)
Official acknowledgement and 80G tax-exemption receipts generated automatically by triggers for every `Completed` donation.
- **Primary Key:** `receipt_id`
- **Foreign Key:** `donation_id` → `donations(donation_id)` (`ON DELETE CASCADE`)
- **Unique Constraints:** `donation_id`, `receipt_number`
- **Check Constraint:** `amount_certified > 0`
- **Columns:** `receipt_id`, `donation_id`, `receipt_number`, `issued_date`, `tax_section`, `amount_certified`

#### 1.8 `audit_log` (23 auto-generated rows)
Immutable event history automatically populated by triggers on `donations` and `fund_allocations`.
- **Primary Key:** `log_id`
- **Check Constraint:** `action_type IN ('INSERT', 'UPDATE', 'DELETE')`
- **Columns:** `log_id`, `table_name`, `record_id`, `action_type`, `summary`, `created_at`

---

## 2. Views (5 Views)

| View Name | Underlying Sources | Purpose |
| --- | --- | --- |
| `vw_campaign_summary` | `campaigns`, `volunteers`, `donations` | Calculates remaining amount, funding progress %, unique donor count, completed gift count, and coordinator name. |
| `vw_donor_summary` | `donors`, `donations` | Aggregates completed donation count, total contributed, average donation, last donation date, and donor recognition tier. |
| `vw_donation_details` | `donations`, `donors`, `campaigns`, `donation_receipts` | Provides a joined donation ledger that masks anonymous donors as `'Anonymous Donor'` and attaches receipt numbers. |
| `vw_fund_allocation_status` | `campaigns`, `fund_allocations`, `beneficiaries` | Shows raised vs. allocated vs. available unallocated balance, beneficiary count, and total people impacted per campaign. |
| `vw_category_impact` | `campaigns`, `fund_allocations`, `donations` | Rolls up Community & Services impact metrics (targets, funds raised, funding %, funds allocated, unique donors) by category. |

---

## 3. Triggers (8 Triggers)

| Trigger Name | Table & Event | Automated Behavior |
| --- | --- | --- |
| `trg_donations_after_insert_campaign` | `AFTER INSERT ON donations` (`Completed`) | Adds `NEW.amount` to `campaigns.raised_amount`; auto-updates campaign status to `'Completed'` when `raised_amount >= target_amount`. |
| `trg_donations_after_insert_receipt` | `AFTER INSERT ON donations` (`Completed`) | Generates a unique receipt record (`RCP-YYYY-XXXXXX`) inside `donation_receipts`. |
| `trg_donations_after_insert_audit` | `AFTER INSERT ON donations` | Writes an `'INSERT'` audit trail record to `audit_log`. |
| `trg_donations_after_update_campaign` | `AFTER UPDATE OF amount, status, campaign_id ON donations` | Reconciles old/new campaign totals (e.g., `Pending → Completed`, `Completed → Refunded`), re-evaluates campaign status, issues receipt if newly `Completed`, and syncs certified amount. |
| `trg_donations_after_update_audit` | `AFTER UPDATE OF amount, status, campaign_id ON donations` | Writes an `'UPDATE'` audit entry showing old vs. new status and amount. |
| `trg_donations_after_delete_campaign` | `AFTER DELETE ON donations` | Subtracts deleted `Completed` donation amount from campaign total, restores status to `'Active'` if below target, and writes a `'DELETE'` audit log entry. |
| `trg_allocations_before_insert_check` | `BEFORE INSERT ON fund_allocations` | Enforces financial integrity using `RAISE(ABORT, ...)` to reject any allocation exceeding `raised_amount - SUM(amount_allocated)`. |
| `trg_allocations_after_insert_audit` | `AFTER INSERT ON fund_allocations` | Logs every new disbursement to `audit_log`. |

---

## 4. Indexes (7 Explicit B-Tree Indexes)

| Index Name | Table & Columns | Query Pattern Accelerated |
| --- | --- | --- |
| `idx_donors_type_city` | `donors(donor_type, city)` | Filtering donors by contributor category and geographic location |
| `idx_campaigns_status_category` | `campaigns(status, category)` | Filtering active/completed campaigns by Community & Services category |
| `idx_donations_donor_id` | `donations(donor_id)` | Joins and donor contribution history lookups |
| `idx_donations_campaign_id` | `donations(campaign_id)` | Campaign donation aggregations and balance checks |
| `idx_donations_date_status` | `donations(donation_date, status)` | Monthly trend reports and completed-donation filtering |
| `idx_allocations_campaign_id` | `fund_allocations(campaign_id)` | Available balance calculation in views and validation trigger |
| `idx_audit_table_created` | `audit_log(table_name, created_at)` | Fast lookup of recent trigger logs per table |

---

## 5. Custom SQL Functions & Stored Routines

### SQLite Runtime UDFs (`db.py`)
| Function Name | Arguments | Purpose |
| --- | --- | --- |
| `calc_donor_tier` | `(total_amount)` | Returns `'Platinum'` (≥100,000), `'Gold'` (≥50,000), `'Silver'` (≥15,000), `'Bronze'` (>0), or `'Supporter'`. |
| `calc_funding_pct` | `(raised, target)` | Safely computes funding progress % rounded to 2 decimals without divide-by-zero errors. |
| `mask_email` | `(email)` | Privacy-masks email addresses (e.g., `su*****@example.com`) for public reporting and receipts. |

### Transactional Python Service Procedures (`db.py`)
- `sp_get_dashboard_metrics()` — Aggregates KPIs, category impact, monthly trend, recent gifts, and audit trail.
- `sp_list_campaigns(category, status)` — Queries `vw_campaign_summary` with optional filters.
- `sp_create_campaign(data)` — Inserts a new campaign with generated code if omitted.
- `sp_list_donors(donor_type, search)` — Queries `vw_donor_summary` combined with `calc_donor_tier()` and `mask_email()`.
- `sp_register_donor(data)` — Inserts a validated donor record.
- `sp_list_donations(status, campaign_id)` — Queries `vw_donation_details`.
- `sp_record_donation(data)` — Inserts a donation, firing campaign update, receipt, and audit triggers.
- `sp_update_donation_status(donation_id, new_status)` — Updates donation status with full trigger reconciliation.
- `sp_delete_donation(donation_id)` — Deletes a donation with trigger reversal and audit logging.
- `sp_list_allocations()` — Returns allocations, `vw_fund_allocation_status`, beneficiaries, and volunteers.
- `sp_allocate_campaign_funds(data)` — Disburses funds guarded by `trg_allocations_before_insert_check`.
- `sp_get_audit_log(limit)` — Retrieves trigger-generated audit entries.
- `sp_get_receipt(donation_id)` — Fetches receipt details with masked donor email.
- `sp_list_data_objects()` — Live catalog query against `sqlite_master` returning all objects and row counts.

### MySQL 8.0+ Reference Objects (`sql/data_objects_mysql.sql`)
- Stored Functions: `fn_donor_tier`, `fn_funding_percentage`
- Stored Procedures: `sp_record_donation`, `sp_allocate_funds`, `sp_campaign_report`

---

## 6. Verification Query

You can verify all live objects directly in SQLite:

```sql
SELECT type, name, tbl_name
FROM sqlite_master
WHERE name NOT LIKE 'sqlite_%'
ORDER BY type, name;
```
