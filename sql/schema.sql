-- ============================================================================
-- NGO DONATION MANAGEMENT SYSTEM (Domain: Community & Services)
-- Database Engine : SQLite 3 (ACID-compliant, Foreign Keys enabled)
-- File            : sql/schema.sql
-- Purpose         : Defines all Tables, Constraints, Indexes, Views & Triggers
-- ============================================================================

PRAGMA foreign_keys = ON;

-- Drop existing objects in dependency order for clean re-initialization
DROP VIEW IF EXISTS vw_category_impact;
DROP VIEW IF EXISTS vw_fund_allocation_status;
DROP VIEW IF EXISTS vw_donation_details;
DROP VIEW IF EXISTS vw_donor_summary;
DROP VIEW IF EXISTS vw_campaign_summary;

DROP TRIGGER IF EXISTS trg_allocations_after_insert_audit;
DROP TRIGGER IF EXISTS trg_allocations_before_insert_check;
DROP TRIGGER IF EXISTS trg_donations_after_delete_campaign;
DROP TRIGGER IF EXISTS trg_donations_after_update_audit;
DROP TRIGGER IF EXISTS trg_donations_after_update_campaign;
DROP TRIGGER IF EXISTS trg_donations_after_insert_audit;
DROP TRIGGER IF EXISTS trg_donations_after_insert_receipt;
DROP TRIGGER IF EXISTS trg_donations_after_insert_campaign;

DROP TABLE IF EXISTS audit_log;
DROP TABLE IF EXISTS donation_receipts;
DROP TABLE IF EXISTS fund_allocations;
DROP TABLE IF EXISTS donations;
DROP TABLE IF EXISTS beneficiaries;
DROP TABLE IF EXISTS campaigns;
DROP TABLE IF EXISTS volunteers;
DROP TABLE IF EXISTS donors;

-- ============================================================================
-- 1. CORE & SUPPORTING TABLES (Normalized to 3NF)
-- ============================================================================

-- CORE TABLE 1: donors
-- Stores individuals, corporate partners, and foundations contributing funds.
CREATE TABLE donors (
    donor_id        INTEGER PRIMARY KEY AUTOINCREMENT,
    full_name       TEXT    NOT NULL CHECK (length(trim(full_name)) >= 2),
    email           TEXT    NOT NULL UNIQUE CHECK (email LIKE '%@%.%'),
    phone           TEXT,
    donor_type      TEXT    NOT NULL DEFAULT 'Individual'
                    CHECK (donor_type IN ('Individual', 'Corporate', 'Foundation', 'Community Group')),
    city            TEXT    NOT NULL,
    state           TEXT    NOT NULL,
    tax_id          TEXT    UNIQUE,
    is_active       INTEGER NOT NULL DEFAULT 1 CHECK (is_active IN (0, 1)),
    created_at      TEXT    NOT NULL DEFAULT (datetime('now'))
);

-- SUPPORTING TABLE 1: volunteers
-- Field volunteers who coordinate community campaigns and service delivery.
CREATE TABLE volunteers (
    volunteer_id    INTEGER PRIMARY KEY AUTOINCREMENT,
    full_name       TEXT    NOT NULL CHECK (length(trim(full_name)) >= 2),
    email           TEXT    NOT NULL UNIQUE CHECK (email LIKE '%@%.%'),
    phone           TEXT,
    specialization  TEXT    NOT NULL
                    CHECK (specialization IN ('Education', 'Healthcare', 'Food Relief', 'Water & Sanitation', 'Shelter', 'Disaster Relief', 'Elderly Care', 'Coordination')),
    city            TEXT    NOT NULL,
    joined_date     TEXT    NOT NULL DEFAULT (date('now')),
    status          TEXT    NOT NULL DEFAULT 'Active'
                    CHECK (status IN ('Active', 'Inactive', 'On Leave'))
);

-- CORE TABLE 2: campaigns
-- Community & Services fundraising campaigns managed by the NGO.
CREATE TABLE campaigns (
    campaign_id     INTEGER PRIMARY KEY AUTOINCREMENT,
    campaign_code   TEXT    NOT NULL UNIQUE,
    title           TEXT    NOT NULL CHECK (length(trim(title)) >= 4),
    category        TEXT    NOT NULL
                    CHECK (category IN ('Education', 'Healthcare', 'Clean Water', 'Food Security', 'Disaster Relief', 'Shelter', 'Elderly Care')),
    description     TEXT    NOT NULL,
    location        TEXT    NOT NULL,
    target_amount   REAL    NOT NULL CHECK (target_amount > 0),
    raised_amount   REAL    NOT NULL DEFAULT 0 CHECK (raised_amount >= 0),
    start_date      TEXT    NOT NULL,
    end_date        TEXT    NOT NULL,
    status          TEXT    NOT NULL DEFAULT 'Active'
                    CHECK (status IN ('Planned', 'Active', 'Completed', 'Paused', 'Closed')),
    volunteer_id    INTEGER,
    created_at      TEXT    NOT NULL DEFAULT (datetime('now')),
    CHECK (end_date >= start_date),
    FOREIGN KEY (volunteer_id) REFERENCES volunteers(volunteer_id) ON DELETE SET NULL
);

-- CORE TABLE 3: donations
-- Financial contributions linking donors to specific campaigns.
CREATE TABLE donations (
    donation_id     INTEGER PRIMARY KEY AUTOINCREMENT,
    donor_id        INTEGER NOT NULL,
    campaign_id     INTEGER NOT NULL,
    amount          REAL    NOT NULL CHECK (amount > 0),
    payment_method  TEXT    NOT NULL
                    CHECK (payment_method IN ('UPI', 'Credit Card', 'Debit Card', 'Bank Transfer', 'Cheque', 'Cash')),
    transaction_ref TEXT    NOT NULL UNIQUE,
    donation_date   TEXT    NOT NULL DEFAULT (date('now')),
    status          TEXT    NOT NULL DEFAULT 'Completed'
                    CHECK (status IN ('Completed', 'Pending', 'Refunded')),
    is_anonymous    INTEGER NOT NULL DEFAULT 0 CHECK (is_anonymous IN (0, 1)),
    notes           TEXT,
    created_at      TEXT    NOT NULL DEFAULT (datetime('now')),
    FOREIGN KEY (donor_id)    REFERENCES donors(donor_id)       ON DELETE RESTRICT,
    FOREIGN KEY (campaign_id) REFERENCES campaigns(campaign_id) ON DELETE RESTRICT
);

-- SUPPORTING TABLE 2: beneficiaries
-- Communities, schools, shelters, or families served by NGO campaigns.
CREATE TABLE beneficiaries (
    beneficiary_id  INTEGER PRIMARY KEY AUTOINCREMENT,
    name            TEXT    NOT NULL CHECK (length(trim(name)) >= 2),
    beneficiary_type TEXT   NOT NULL
                    CHECK (beneficiary_type IN ('School', 'Community Center', 'Clinic', 'Shelter Home', 'Family Group', 'Village Council')),
    service_category TEXT   NOT NULL
                    CHECK (service_category IN ('Education', 'Healthcare', 'Clean Water', 'Food Security', 'Disaster Relief', 'Shelter', 'Elderly Care')),
    location        TEXT    NOT NULL,
    people_served   INTEGER NOT NULL CHECK (people_served > 0),
    contact_person  TEXT,
    registered_date TEXT    NOT NULL DEFAULT (date('now'))
);

-- SUPPORTING TABLE 3: fund_allocations
-- Tracks how raised campaign funds are disbursed to beneficiaries.
CREATE TABLE fund_allocations (
    allocation_id   INTEGER PRIMARY KEY AUTOINCREMENT,
    campaign_id     INTEGER NOT NULL,
    beneficiary_id  INTEGER NOT NULL,
    volunteer_id    INTEGER,
    amount_allocated REAL   NOT NULL CHECK (amount_allocated > 0),
    purpose         TEXT    NOT NULL,
    allocation_date TEXT    NOT NULL DEFAULT (date('now')),
    status          TEXT    NOT NULL DEFAULT 'Disbursed'
                    CHECK (status IN ('Approved', 'Disbursed', 'Utilized')),
    created_at      TEXT    NOT NULL DEFAULT (datetime('now')),
    FOREIGN KEY (campaign_id)    REFERENCES campaigns(campaign_id)       ON DELETE RESTRICT,
    FOREIGN KEY (beneficiary_id) REFERENCES beneficiaries(beneficiary_id) ON DELETE RESTRICT,
    FOREIGN KEY (volunteer_id)   REFERENCES volunteers(volunteer_id)     ON DELETE SET NULL
);

-- SUPPORTING TABLE 4: donation_receipts
-- Official acknowledgement & tax-exemption receipts generated via trigger.
CREATE TABLE donation_receipts (
    receipt_id      INTEGER PRIMARY KEY AUTOINCREMENT,
    donation_id     INTEGER NOT NULL UNIQUE,
    receipt_number  TEXT    NOT NULL UNIQUE,
    issued_date     TEXT    NOT NULL DEFAULT (datetime('now')),
    tax_section     TEXT    NOT NULL DEFAULT '80G Eligible',
    amount_certified REAL   NOT NULL CHECK (amount_certified > 0),
    FOREIGN KEY (donation_id) REFERENCES donations(donation_id) ON DELETE CASCADE
);

-- SUPPORTING TABLE 5: audit_log
-- Immutable change history populated automatically by database triggers.
CREATE TABLE audit_log (
    log_id          INTEGER PRIMARY KEY AUTOINCREMENT,
    table_name      TEXT    NOT NULL,
    record_id       INTEGER NOT NULL,
    action_type     TEXT    NOT NULL CHECK (action_type IN ('INSERT', 'UPDATE', 'DELETE')),
    summary         TEXT    NOT NULL,
    created_at      TEXT    NOT NULL DEFAULT (datetime('now'))
);

-- ============================================================================
-- 2. INDEXES (Performance Optimization)
-- ============================================================================

CREATE INDEX idx_donors_type_city          ON donors(donor_type, city);
CREATE INDEX idx_campaigns_status_category ON campaigns(status, category);
CREATE INDEX idx_donations_donor_id        ON donations(donor_id);
CREATE INDEX idx_donations_campaign_id     ON donations(campaign_id);
CREATE INDEX idx_donations_date_status     ON donations(donation_date, status);
CREATE INDEX idx_allocations_campaign_id   ON fund_allocations(campaign_id);
CREATE INDEX idx_audit_table_created       ON audit_log(table_name, created_at);

-- ============================================================================
-- 3. TRIGGERS (Data Integrity, Automation & Audit Trail)
-- ============================================================================

-- Trigger 1: After inserting a Completed donation, update campaign raised_amount
-- and auto-mark campaign Completed when target_amount is met.
CREATE TRIGGER trg_donations_after_insert_campaign
AFTER INSERT ON donations
WHEN NEW.status = 'Completed'
BEGIN
    UPDATE campaigns
    SET raised_amount = ROUND(raised_amount + NEW.amount, 2),
        status = CASE
            WHEN (raised_amount + NEW.amount) >= target_amount AND status = 'Active' THEN 'Completed'
            ELSE status
        END
    WHERE campaign_id = NEW.campaign_id;
END;

-- Trigger 2: After inserting a Completed donation, auto-generate an official receipt.
CREATE TRIGGER trg_donations_after_insert_receipt
AFTER INSERT ON donations
WHEN NEW.status = 'Completed'
BEGIN
    INSERT OR IGNORE INTO donation_receipts (donation_id, receipt_number, amount_certified)
    VALUES (
        NEW.donation_id,
        'RCP-' || strftime('%Y', NEW.donation_date) || '-' || printf('%06d', NEW.donation_id),
        NEW.amount
    );
END;

-- Trigger 3: Audit trail for every new donation inserted.
CREATE TRIGGER trg_donations_after_insert_audit
AFTER INSERT ON donations
BEGIN
    INSERT INTO audit_log (table_name, record_id, action_type, summary)
    VALUES (
        'donations',
        NEW.donation_id,
        'INSERT',
        'Donation #' || NEW.donation_id || ' (' || NEW.status || ') of ' || printf('%.2f', NEW.amount) ||
        ' by donor #' || NEW.donor_id || ' for campaign #' || NEW.campaign_id || ' via ' || NEW.payment_method
    );
END;

-- Trigger 4: Recalculate campaign raised_amount and issue receipt on donation UPDATE
-- (handles Pending -> Completed, Completed -> Refunded, amount changes, or campaign move).
CREATE TRIGGER trg_donations_after_update_campaign
AFTER UPDATE OF amount, status, campaign_id ON donations
BEGIN
    -- Subtract old contribution if it was previously Completed
    UPDATE campaigns
    SET raised_amount = MAX(0, ROUND(raised_amount - OLD.amount, 2))
    WHERE campaign_id = OLD.campaign_id AND OLD.status = 'Completed';

    -- Add new contribution if it is now Completed
    UPDATE campaigns
    SET raised_amount = ROUND(raised_amount + NEW.amount, 2)
    WHERE campaign_id = NEW.campaign_id AND NEW.status = 'Completed';

    -- Re-evaluate status of affected campaigns
    UPDATE campaigns
    SET status = CASE
        WHEN status = 'Active' AND raised_amount >= target_amount THEN 'Completed'
        WHEN status = 'Completed' AND raised_amount < target_amount THEN 'Active'
        ELSE status
    END
    WHERE campaign_id IN (OLD.campaign_id, NEW.campaign_id);

    -- Issue receipt if donation transitioned to Completed
    INSERT OR IGNORE INTO donation_receipts (donation_id, receipt_number, amount_certified)
    SELECT
        NEW.donation_id,
        'RCP-' || strftime('%Y', NEW.donation_date) || '-' || printf('%06d', NEW.donation_id),
        NEW.amount
    WHERE NEW.status = 'Completed';

    -- Sync receipt amount if already issued
    UPDATE donation_receipts
    SET amount_certified = NEW.amount
    WHERE donation_id = NEW.donation_id AND NEW.status = 'Completed';
END;

-- Trigger 5: Audit trail for donation updates.
CREATE TRIGGER trg_donations_after_update_audit
AFTER UPDATE OF amount, status, campaign_id ON donations
BEGIN
    INSERT INTO audit_log (table_name, record_id, action_type, summary)
    VALUES (
        'donations',
        NEW.donation_id,
        'UPDATE',
        'Donation #' || NEW.donation_id || ' updated: status ' || OLD.status || '->' || NEW.status ||
        ', amount ' || printf('%.2f', OLD.amount) || '->' || printf('%.2f', NEW.amount)
    );
END;

-- Trigger 6: Reverse campaign raised_amount and log audit on donation DELETE.
CREATE TRIGGER trg_donations_after_delete_campaign
AFTER DELETE ON donations
BEGIN
    UPDATE campaigns
    SET raised_amount = CASE
            WHEN OLD.status = 'Completed' THEN MAX(0, ROUND(raised_amount - OLD.amount, 2))
            ELSE raised_amount
        END,
        status = CASE
            WHEN OLD.status = 'Completed' AND status = 'Completed' AND (raised_amount - OLD.amount) < target_amount THEN 'Active'
            ELSE status
        END
    WHERE campaign_id = OLD.campaign_id;

    INSERT INTO audit_log (table_name, record_id, action_type, summary)
    VALUES (
        'donations',
        OLD.donation_id,
        'DELETE',
        'Donation #' || OLD.donation_id || ' (' || OLD.status || ') of ' || printf('%.2f', OLD.amount) ||
        ' deleted from campaign #' || OLD.campaign_id
    );
END;

-- Trigger 7: Business-rule validation preventing over-allocation of campaign funds.
CREATE TRIGGER trg_allocations_before_insert_check
BEFORE INSERT ON fund_allocations
BEGIN
    SELECT CASE
        WHEN NEW.amount_allocated > (
            COALESCE((SELECT raised_amount FROM campaigns WHERE campaign_id = NEW.campaign_id), 0)
            - COALESCE((SELECT SUM(amount_allocated) FROM fund_allocations WHERE campaign_id = NEW.campaign_id), 0)
        )
        THEN RAISE(ABORT, 'Insufficient available campaign funds for this allocation')
    END;
END;

-- Trigger 8: Audit trail for every fund allocation disbursed.
CREATE TRIGGER trg_allocations_after_insert_audit
AFTER INSERT ON fund_allocations
BEGIN
    INSERT INTO audit_log (table_name, record_id, action_type, summary)
    VALUES (
        'fund_allocations',
        NEW.allocation_id,
        'INSERT',
        'Allocated ' || printf('%.2f', NEW.amount_allocated) || ' from campaign #' ||
        NEW.campaign_id || ' to beneficiary #' || NEW.beneficiary_id || ' (' || NEW.purpose || ')'
    );
END;

-- ============================================================================
-- 4. VIEWS (Abstraction, Reporting & Analytics)
-- ============================================================================

-- View 1: Campaign fundraising progress & donor metrics
CREATE VIEW vw_campaign_summary AS
SELECT
    c.campaign_id,
    c.campaign_code,
    c.title,
    c.category,
    c.location,
    c.target_amount,
    c.raised_amount,
    ROUND(MAX(0, c.target_amount - c.raised_amount), 2) AS remaining_amount,
    ROUND((c.raised_amount * 100.0) / c.target_amount, 2) AS progress_pct,
    c.start_date,
    c.end_date,
    c.status,
    v.full_name AS coordinator_name,
    COUNT(DISTINCT CASE WHEN d.status = 'Completed' THEN d.donor_id END) AS donor_count,
    COUNT(CASE WHEN d.status = 'Completed' THEN d.donation_id END) AS donation_count
FROM campaigns c
LEFT JOIN volunteers v ON c.volunteer_id = v.volunteer_id
LEFT JOIN donations d ON c.campaign_id = d.campaign_id
GROUP BY c.campaign_id;

-- View 2: Donor contribution summary & recognition tier
CREATE VIEW vw_donor_summary AS
SELECT
    dr.donor_id,
    dr.full_name,
    dr.email,
    dr.phone,
    dr.donor_type,
    dr.city,
    dr.state,
    dr.is_active,
    COUNT(CASE WHEN d.status = 'Completed' THEN d.donation_id END) AS total_donations,
    ROUND(COALESCE(SUM(CASE WHEN d.status = 'Completed' THEN d.amount ELSE 0 END), 0), 2) AS total_donated,
    ROUND(COALESCE(AVG(CASE WHEN d.status = 'Completed' THEN d.amount END), 0), 2) AS avg_donation,
    MAX(CASE WHEN d.status = 'Completed' THEN d.donation_date END) AS last_donation_date,
    CASE
        WHEN COALESCE(SUM(CASE WHEN d.status = 'Completed' THEN d.amount ELSE 0 END), 0) >= 100000 THEN 'Platinum'
        WHEN COALESCE(SUM(CASE WHEN d.status = 'Completed' THEN d.amount ELSE 0 END), 0) >= 50000  THEN 'Gold'
        WHEN COALESCE(SUM(CASE WHEN d.status = 'Completed' THEN d.amount ELSE 0 END), 0) >= 15000  THEN 'Silver'
        WHEN COALESCE(SUM(CASE WHEN d.status = 'Completed' THEN d.amount ELSE 0 END), 0) > 0       THEN 'Bronze'
        ELSE 'Supporter'
    END AS donor_tier
FROM donors dr
LEFT JOIN donations d ON dr.donor_id = d.donor_id
GROUP BY dr.donor_id;

-- View 3: Full donation ledger with donor privacy masking & receipt info
CREATE VIEW vw_donation_details AS
SELECT
    d.donation_id,
    d.transaction_ref,
    d.donation_date,
    d.amount,
    d.payment_method,
    d.status,
    d.is_anonymous,
    CASE WHEN d.is_anonymous = 1 THEN 'Anonymous Donor' ELSE dr.full_name END AS display_donor_name,
    dr.donor_id,
    dr.donor_type,
    c.campaign_id,
    c.campaign_code,
    c.title AS campaign_title,
    c.category AS campaign_category,
    r.receipt_number,
    r.tax_section,
    d.notes
FROM donations d
JOIN donors dr ON d.donor_id = dr.donor_id
JOIN campaigns c ON d.campaign_id = c.campaign_id
LEFT JOIN donation_receipts r ON d.donation_id = r.donation_id;

-- View 4: Fund allocation & remaining available balance per campaign
CREATE VIEW vw_fund_allocation_status AS
SELECT
    c.campaign_id,
    c.campaign_code,
    c.title,
    c.category,
    c.raised_amount,
    ROUND(COALESCE(SUM(fa.amount_allocated), 0), 2) AS total_allocated,
    ROUND(c.raised_amount - COALESCE(SUM(fa.amount_allocated), 0), 2) AS available_balance,
    COUNT(DISTINCT fa.beneficiary_id) AS beneficiaries_supported,
    COALESCE((
        SELECT SUM(b.people_served)
        FROM beneficiaries b
        WHERE b.beneficiary_id IN (
            SELECT DISTINCT fa2.beneficiary_id
            FROM fund_allocations fa2
            WHERE fa2.campaign_id = c.campaign_id
        )
    ), 0) AS people_impacted
FROM campaigns c
LEFT JOIN fund_allocations fa ON c.campaign_id = fa.campaign_id
GROUP BY c.campaign_id;

-- View 5: Domain impact rollup by Community & Services category
CREATE VIEW vw_category_impact AS
SELECT
    c.category,
    COUNT(DISTINCT c.campaign_id) AS campaign_count,
    ROUND(SUM(c.target_amount), 2) AS total_target,
    ROUND(SUM(c.raised_amount), 2) AS total_raised,
    ROUND((SUM(c.raised_amount) * 100.0) / SUM(c.target_amount), 2) AS funding_pct,
    ROUND(COALESCE((
        SELECT SUM(fa.amount_allocated)
        FROM fund_allocations fa
        JOIN campaigns c2 ON fa.campaign_id = c2.campaign_id
        WHERE c2.category = c.category
    ), 0), 2) AS total_allocated,
    COUNT(DISTINCT CASE WHEN d.status = 'Completed' THEN d.donor_id END) AS unique_donors
FROM campaigns c
LEFT JOIN donations d ON c.campaign_id = d.campaign_id
GROUP BY c.category
ORDER BY total_raised DESC;
