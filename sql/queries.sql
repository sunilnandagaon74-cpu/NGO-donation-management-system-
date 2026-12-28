-- ============================================================================
-- NGO DONATION MANAGEMENT SYSTEM (Domain: Community & Services)
-- File            : sql/queries.sql
-- Purpose         : Collection of analytical, operational & demonstration SQL queries
-- ============================================================================

-- 1. Campaign Fundraising Dashboard (using View)
SELECT campaign_code, title, category, target_amount, raised_amount, progress_pct, donor_count, status
FROM vw_campaign_summary
ORDER BY progress_pct DESC;

-- 2. Top Donors Leaderboard with Recognition Tier (using View)
SELECT full_name, donor_type, city, total_donations, total_donated, donor_tier, last_donation_date
FROM vw_donor_summary
ORDER BY total_donated DESC;

-- 3. Monthly Donation Trend (Completed donations only)
SELECT
    strftime('%Y-%m', donation_date) AS month,
    COUNT(*) AS donation_count,
    ROUND(SUM(amount), 2) AS total_amount,
    ROUND(AVG(amount), 2) AS average_amount
FROM donations
WHERE status = 'Completed'
GROUP BY month
ORDER BY month;

-- 4. Payment Method Breakdown
SELECT
    payment_method,
    COUNT(*) AS transactions,
    ROUND(SUM(amount), 2) AS total_volume,
    ROUND(SUM(amount) * 100.0 / (SELECT SUM(amount) FROM donations WHERE status = 'Completed'), 2) AS share_pct
FROM donations
WHERE status = 'Completed'
GROUP BY payment_method
ORDER BY total_volume DESC;

-- 5. Category-wise Community Impact & Fund Utilization (using View)
SELECT category, campaign_count, total_target, total_raised, funding_pct, total_allocated, unique_donors
FROM vw_category_impact;

-- 6. Fund Utilization Transparency Report (Raised vs Allocated vs Unallocated)
SELECT campaign_code, title, raised_amount, total_allocated, available_balance, beneficiaries_supported, people_impacted
FROM vw_fund_allocation_status
ORDER BY available_balance DESC;

-- 7. Donors Who Contributed Above the Overall Average Completed Donation (Subquery)
SELECT dr.full_name, dr.donor_type, d.amount, c.title AS campaign_title, d.donation_date
FROM donations d
JOIN donors dr ON d.donor_id = dr.donor_id
JOIN campaigns c ON d.campaign_id = c.campaign_id
WHERE d.status = 'Completed'
  AND d.amount > (SELECT AVG(amount) FROM donations WHERE status = 'Completed')
ORDER BY d.amount DESC;

-- 8. Ranking Donors Within Each Donor Type (Window Function)
WITH donor_totals AS (
    SELECT
        dr.donor_id,
        dr.full_name,
        dr.donor_type,
        ROUND(COALESCE(SUM(CASE WHEN d.status = 'Completed' THEN d.amount ELSE 0 END), 0), 2) AS total_given
    FROM donors dr
    LEFT JOIN donations d ON dr.donor_id = d.donor_id
    GROUP BY dr.donor_id
)
SELECT
    donor_type,
    full_name,
    total_given,
    RANK() OVER (PARTITION BY donor_type ORDER BY total_given DESC) AS rank_in_type
FROM donor_totals
ORDER BY donor_type, rank_in_type;

-- 9. Complete Receipt Ledger for Tax Verification
SELECT
    r.receipt_number,
    r.issued_date,
    d.display_donor_name,
    d.campaign_code,
    r.amount_certified,
    r.tax_section
FROM vw_donation_details d
JOIN donation_receipts r ON d.donation_id = r.donation_id
ORDER BY r.receipt_id DESC;

-- 10. Recent Database Audit Activity (populated by Triggers)
SELECT log_id, table_name, record_id, action_type, summary, created_at
FROM audit_log
ORDER BY log_id DESC
LIMIT 15;
