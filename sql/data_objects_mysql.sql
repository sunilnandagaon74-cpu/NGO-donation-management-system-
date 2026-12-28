-- ============================================================================
-- NGO DONATION MANAGEMENT SYSTEM (Domain: Community & Services)
-- File            : sql/data_objects_mysql.sql
-- Purpose         : MySQL 8.0+ Reference DDL for Stored Functions & Procedures
-- Note            : The runnable app uses SQLite 3 (sql/schema.sql + db.py).
--                   This file demonstrates equivalent MySQL Stored Procedures
--                   and Stored Functions for academic / enterprise RDBMS parity.
-- ============================================================================

DELIMITER $$

-- ----------------------------------------------------------------------------
-- STORED FUNCTION 1: fn_donor_tier
-- Returns recognition tier based on a donor's cumulative completed donations.
-- ----------------------------------------------------------------------------
DROP FUNCTION IF EXISTS fn_donor_tier$$
CREATE FUNCTION fn_donor_tier(p_total_amount DECIMAL(12,2))
RETURNS VARCHAR(20)
DETERMINISTIC
BEGIN
    IF p_total_amount >= 100000 THEN
        RETURN 'Platinum';
    ELSEIF p_total_amount >= 50000 THEN
        RETURN 'Gold';
    ELSEIF p_total_amount >= 15000 THEN
        RETURN 'Silver';
    ELSEIF p_total_amount > 0 THEN
        RETURN 'Bronze';
    ELSE
        RETURN 'Supporter';
    END IF;
END$$

-- ----------------------------------------------------------------------------
-- STORED FUNCTION 2: fn_funding_percentage
-- Safely calculates campaign funding progress percentage.
-- ----------------------------------------------------------------------------
DROP FUNCTION IF EXISTS fn_funding_percentage$$
CREATE FUNCTION fn_funding_percentage(p_raised DECIMAL(12,2), p_target DECIMAL(12,2))
RETURNS DECIMAL(6,2)
DETERMINISTIC
BEGIN
    IF p_target <= 0 THEN
        RETURN 0.00;
    END IF;
    RETURN ROUND((p_raised * 100.0) / p_target, 2);
END$$

-- ----------------------------------------------------------------------------
-- STORED PROCEDURE 1: sp_record_donation
-- Records a new donation inside a transaction and returns the receipt number.
-- ----------------------------------------------------------------------------
DROP PROCEDURE IF EXISTS sp_record_donation$$
CREATE PROCEDURE sp_record_donation(
    IN  p_donor_id        INT,
    IN  p_campaign_id     INT,
    IN  p_amount          DECIMAL(12,2),
    IN  p_payment_method  VARCHAR(30),
    IN  p_transaction_ref VARCHAR(60),
    IN  p_is_anonymous    TINYINT(1),
    IN  p_notes           TEXT,
    OUT p_donation_id     INT,
    OUT p_receipt_number  VARCHAR(40)
)
BEGIN
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    IF p_amount <= 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Donation amount must be greater than zero';
    END IF;

    START TRANSACTION;

    INSERT INTO donations (
        donor_id, campaign_id, amount, payment_method, transaction_ref,
        donation_date, status, is_anonymous, notes
    )
    VALUES (
        p_donor_id, p_campaign_id, p_amount, p_payment_method, p_transaction_ref,
        CURDATE(), 'Completed', p_is_anonymous, p_notes
    );

    SET p_donation_id = LAST_INSERT_ID();
    SET p_receipt_number = CONCAT('RCP-', YEAR(CURDATE()), '-', LPAD(p_donation_id, 6, '0'));

    -- Update campaign raised amount and auto-complete if goal reached
    UPDATE campaigns
    SET raised_amount = raised_amount + p_amount,
        status = IF(raised_amount + p_amount >= target_amount AND status = 'Active', 'Completed', status)
    WHERE campaign_id = p_campaign_id;

    -- Generate receipt
    INSERT INTO donation_receipts (donation_id, receipt_number, amount_certified)
    VALUES (p_donation_id, p_receipt_number, p_amount);

    COMMIT;
END$$

-- ----------------------------------------------------------------------------
-- STORED PROCEDURE 2: sp_allocate_funds
-- Safely disburses campaign funds to a beneficiary after balance verification.
-- ----------------------------------------------------------------------------
DROP PROCEDURE IF EXISTS sp_allocate_funds$$
CREATE PROCEDURE sp_allocate_funds(
    IN p_campaign_id      INT,
    IN p_beneficiary_id   INT,
    IN p_volunteer_id     INT,
    IN p_amount           DECIMAL(12,2),
    IN p_purpose          VARCHAR(255)
)
BEGIN
    DECLARE v_raised    DECIMAL(12,2) DEFAULT 0;
    DECLARE v_allocated DECIMAL(12,2) DEFAULT 0;
    DECLARE v_available DECIMAL(12,2) DEFAULT 0;

    START TRANSACTION;

    SELECT raised_amount INTO v_raised
    FROM campaigns WHERE campaign_id = p_campaign_id FOR UPDATE;

    SELECT COALESCE(SUM(amount_allocated), 0) INTO v_allocated
    FROM fund_allocations WHERE campaign_id = p_campaign_id;

    SET v_available = v_raised - v_allocated;

    IF p_amount <= 0 THEN
        ROLLBACK;
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Allocation amount must be positive';
    END IF;

    IF p_amount > v_available THEN
        ROLLBACK;
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Insufficient available campaign funds';
    END IF;

    INSERT INTO fund_allocations (campaign_id, beneficiary_id, volunteer_id, amount_allocated, purpose, allocation_date, status)
    VALUES (p_campaign_id, p_beneficiary_id, p_volunteer_id, p_amount, p_purpose, CURDATE(), 'Disbursed');

    COMMIT;
END$$

-- ----------------------------------------------------------------------------
-- STORED PROCEDURE 3: sp_campaign_report
-- Returns a formatted fundraising and utilization summary for one category.
-- ----------------------------------------------------------------------------
DROP PROCEDURE IF EXISTS sp_campaign_report$$
CREATE PROCEDURE sp_campaign_report(IN p_category VARCHAR(40))
BEGIN
    SELECT
        c.campaign_code,
        c.title,
        c.target_amount,
        c.raised_amount,
        fn_funding_percentage(c.raised_amount, c.target_amount) AS progress_pct,
        COALESCE(SUM(fa.amount_allocated), 0) AS total_allocated,
        c.raised_amount - COALESCE(SUM(fa.amount_allocated), 0) AS available_balance,
        c.status
    FROM campaigns c
    LEFT JOIN fund_allocations fa ON c.campaign_id = fa.campaign_id
    WHERE p_category IS NULL OR c.category = p_category
    GROUP BY c.campaign_id
    ORDER BY progress_pct DESC;
END$$

DELIMITER ;
