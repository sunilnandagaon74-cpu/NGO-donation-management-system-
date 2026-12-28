-- ============================================================================
-- NGO DONATION MANAGEMENT SYSTEM (Domain: Community & Services)
-- File            : sql/seed.sql
-- Purpose         : Realistic sample dataset to populate & demonstrate DB objects
-- Note            : Triggers automatically compute raised_amount, receipts & audit_log
-- ============================================================================

PRAGMA foreign_keys = ON;

-- 1. Volunteers (Coordinators)
INSERT INTO volunteers (full_name, email, phone, specialization, city, joined_date, status) VALUES
('Ananya Deshmukh', 'ananya.d@sevaaid.org', '+91-9820100001', 'Education', 'Pune', '2023-02-14', 'Active'),
('Rohan Kulkarni',  'rohan.k@sevaaid.org',  '+91-9820100002', 'Healthcare', 'Mumbai', '2022-08-05', 'Active'),
('Meera Nair',      'meera.n@sevaaid.org',  '+91-9820100003', 'Water & Sanitation', 'Kochi', '2023-06-20', 'Active'),
('Vikram Singh',    'vikram.s@sevaaid.org', '+91-9820100004', 'Food Relief', 'Jaipur', '2021-11-12', 'Active'),
('Priya Sharma',    'priya.s@sevaaid.org',  '+91-9820100005', 'Disaster Relief', 'Guwahati', '2022-04-01', 'Active'),
('Arjun Rao',       'arjun.r@sevaaid.org',  '+91-9820100006', 'Elderly Care', 'Bengaluru', '2024-01-10', 'Active');

-- 2. Donors (Core Table 1)
INSERT INTO donors (full_name, email, phone, donor_type, city, state, tax_id) VALUES
('Sunita Patil',           'sunita.patil@example.com',    '+91-9811111101', 'Individual',      'Pune',      'Maharashtra', 'PANSP1001A'),
('Horizon Tech Foundation','grants@horizontech.org',      '+91-9811111102', 'Foundation',      'Bengaluru', 'Karnataka',   'PANHT2002B'),
('Karthik Iyer',           'karthik.iyer@example.com',    '+91-9811111103', 'Individual',      'Chennai',   'Tamil Nadu',  'PANKI3003C'),
('GreenLeaf Solutions Pvt','csr@greenleafsolutions.in',   '+91-9811111104', 'Corporate',       'Mumbai',    'Maharashtra', 'PANGL4004D'),
('Aisha Khan',             'aisha.khan@example.com',      '+91-9811111105', 'Individual',      'Hyderabad', 'Telangana',   'PANAK5005E'),
('Rotaract Civic Club',    'treasurer@rotaractcivic.org', '+91-9811111106', 'Community Group', 'Jaipur',    'Rajasthan',   'PANRC6006F'),
('Devika Menon',           'devika.menon@example.com',    '+91-9811111107', 'Individual',      'Kochi',     'Kerala',      'PANDM7007G'),
('Sahyadri Builders CSR',  'impact@sahyadribuilders.in',  '+91-9811111108', 'Corporate',       'Nashik',    'Maharashtra', 'PANSB8008H'),
('Nikhil Joshi',           'nikhil.joshi@example.com',    '+91-9811111109', 'Individual',      'Indore',    'Madhya Pradesh', 'PANNJ9009J'),
('Harpreet Gill',          'harpreet.gill@example.com',   '+91-9811111110', 'Individual',      'Chandigarh','Punjab',      'PANHG1010K');

-- 3. Campaigns (Core Table 2)
-- Note: raised_amount starts at 0; triggers update it automatically from donations!
INSERT INTO campaigns (campaign_code, title, category, description, location, target_amount, start_date, end_date, status, volunteer_id) VALUES
('CMP-EDU-001', 'Rural Digital Classrooms 2026', 'Education',
 'Equipping 5 underserved rural schools with solar-powered laptops, projectors, and curated STEM learning kits.',
 'Satara, Maharashtra', 180000.00, '2026-07-01', '2027-03-31', 'Active', 1),

('CMP-HLT-002', 'Mobile Health Clinics Drive', 'Healthcare',
 'Deploying mobile diagnostic vans offering free checkups, maternal care, and essential medicines across tribal blocks.',
 'Palghar, Maharashtra', 250000.00, '2026-06-15', '2027-02-28', 'Active', 2),

('CMP-WTR-003', 'Clean Drinking Water Borewells', 'Clean Water',
 'Installing community water filtration plants and handpumps for fluoride-affected hamlets.',
 'Alappuzha, Kerala', 120000.00, '2026-05-01', '2026-12-31', 'Active', 3),

('CMP-FOD-004', 'Zero Hunger Midday Kitchen', 'Food Security',
 'Operating a community kitchen providing hot, nutritious meals daily to migrant families and school children.',
 'Jaipur, Rajasthan', 95000.00, '2026-08-01', '2027-01-31', 'Active', 4),

('CMP-DIS-005', 'Monsoon Flood Relief & Kits', 'Disaster Relief',
 'Emergency dry rations, tarpaulins, hygiene kits, and temporary shelter support for flood-affected households.',
 'Barpeta, Assam', 200000.00, '2026-07-10', '2027-02-15', 'Active', 5),

('CMP-ELD-006', 'Senior Citizen Care & Companion Home', 'Elderly Care',
 'Providing monthly medicine packs, vision screening, physiotherapy, and warm community gatherings for abandoned seniors.',
 'Bengaluru, Karnataka', 110000.00, '2026-09-01', '2027-04-30', 'Active', 6),

('CMP-SHL-007', 'Winter Shelter Renovation Project', 'Shelter',
 'Upgrading insulation, solar lighting, and bedding for night shelters supporting urban homeless residents.',
 'Delhi NCR', 150000.00, '2026-10-01', '2027-03-15', 'Active', 4);

-- 4. Beneficiaries (Community & Services Recipients)
INSERT INTO beneficiaries (name, beneficiary_type, service_category, location, people_served, contact_person) VALUES
('Zila Parishad Primary School',   'School',           'Education',       'Satara, Maharashtra',  320, 'Ramesh Shinde'),
('Sahyadri Tribal Health Outpost', 'Clinic',           'Healthcare',      'Palghar, Maharashtra', 540, 'Dr. Kavita More'),
('Kuttanad Hamlet Water Trust',    'Village Council',  'Clean Water',     'Alappuzha, Kerala',    410, 'Suresh Pillai'),
('Amber Community Kitchen',        'Community Center', 'Food Security',   'Jaipur, Rajasthan',    260, 'Sunita Verma'),
('Brahmaputra Relief Camp #3',     'Shelter Home',     'Disaster Relief', 'Barpeta, Assam',       480, 'Bimal Das'),
('Shanti Vihar Senior Home',       'Shelter Home',     'Elderly Care',    'Bengaluru, Karnataka',  85, 'Lakshmi Narayanan'),
('Yamuna Night Shelter Unit',      'Shelter Home',     'Shelter',         'Delhi NCR',            150, 'Rajesh Gupta');

-- 5. Donations (Core Table 3)
-- Inserting Completed donations fires:
--   - trg_donations_after_insert_campaign  (updates raised_amount & auto-completes CMP-WTR-003!)
--   - trg_donations_after_insert_receipt   (creates receipt in donation_receipts)
--   - trg_donations_after_insert_audit     (writes audit_log record)
INSERT INTO donations (donor_id, campaign_id, amount, payment_method, transaction_ref, donation_date, status, is_anonymous, notes) VALUES
(2, 1, 75000.00, 'Bank Transfer', 'TXN-2026-0001', '2026-08-10', 'Completed', 0, 'CSR Grant - Phase 1 solar laptops'),
(1, 1, 12000.00, 'UPI',           'TXN-2026-0002', '2026-08-22', 'Completed', 0, 'Happy to support rural students'),
(4, 2, 110000.00,'Bank Transfer', 'TXN-2026-0003', '2026-09-02', 'Completed', 0, 'Mobile van medical kit sponsorship'),
(3, 2, 25000.00, 'Credit Card',   'TXN-2026-0004', '2026-09-14', 'Completed', 0, 'Monthly health drive contribution'),
(8, 3, 70000.00, 'Cheque',        'TXN-2026-0005', '2026-09-20', 'Completed', 0, 'Filtration plant equipment fund'),
(7, 3, 55000.00, 'Bank Transfer', 'TXN-2026-0006', '2026-10-03', 'Completed', 0, 'Completing borewell funding target'),
(6, 4, 30000.00, 'UPI',           'TXN-2026-0007', '2026-10-12', 'Completed', 0, 'Community club food drive collection'),
(5, 4, 18000.00, 'Debit Card',    'TXN-2026-0008', '2026-10-25', 'Completed', 1, 'Anonymous family donation for meals'),
(2, 5, 65000.00, 'Bank Transfer', 'TXN-2026-0009', '2026-11-01', 'Completed', 0, 'Emergency ration kits for Assam'),
(9, 5, 15000.00, 'UPI',           'TXN-2026-0010', '2026-11-14', 'Completed', 0, 'Stay strong Barpeta'),
(1, 6, 22000.00, 'UPI',           'TXN-2026-0011', '2026-11-28', 'Completed', 0, 'In memory of my grandmother'),
(10,6, 35000.00, 'Credit Card',   'TXN-2026-0012', '2026-12-02', 'Completed', 0, 'Winter medicine support'),
(4, 7, 45000.00, 'Bank Transfer', 'TXN-2026-0013', '2026-12-08', 'Completed', 0, 'Night shelter bedding upgrade'),
(5, 1, 10000.00, 'UPI',           'TXN-2026-0014', '2026-12-15', 'Pending',   0, 'Awaiting bank settlement confirmation'),
(3, 4, 8000.00,  'Credit Card',   'TXN-2026-0015', '2026-12-18', 'Completed', 0, 'Midday meals year-end support'),
(9, 2, 6500.00,  'UPI',           'TXN-2026-0016', '2026-12-20', 'Refunded',  0, 'Duplicate payment reversed on request');

-- 6. Fund Allocations (Disbursing raised funds to community beneficiaries)
-- Trigger trg_allocations_before_insert_check verifies available balance before insert!
INSERT INTO fund_allocations (campaign_id, beneficiary_id, volunteer_id, amount_allocated, purpose, allocation_date, status) VALUES
(1, 1, 1, 52000.00, 'Procured 6 laptops & solar charging unit', '2026-09-15', 'Utilized'),
(2, 2, 2, 85000.00, 'Diagnostic kits & essential medicines batch 1', '2026-10-01', 'Disbursed'),
(3, 3, 3, 98000.00, 'Water filtration unit installation & testing', '2026-10-20', 'Utilized'),
(4, 4, 4, 34000.00, 'Bulk grains, pulses & LPG cylinders', '2026-11-05', 'Utilized'),
(5, 5, 5, 50000.00, 'Dry ration & hygiene kits for 200 families', '2026-11-22', 'Disbursed'),
(6, 6, 6, 30000.00, 'Quarterly medication & cataract camp', '2026-12-10', 'Approved'),
(7, 7, 4, 28000.00, 'Thermal blankets and solar lamps', '2026-12-19', 'Approved');
