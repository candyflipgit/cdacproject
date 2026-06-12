/* ============================================================
   PROJECT  : DBMS for Tata Supply Chain CO LTD
   PURPOSE  : Procurement, Storage & Issue of Material
   DBMS     : MySQL 8.0+
   RUN      : mysql -u root -p < tata_supply_chain.sql
   NOTE     : Schema is normalised to Third Normal Form (3NF)
   ============================================================ */

DROP DATABASE IF EXISTS tata_supply_chain;
CREATE DATABASE tata_supply_chain;
USE tata_supply_chain;

/* ============================================================
   SECTION 1 : MASTER TABLES
   ============================================================ */

-- 1. Part categories kept as rows (not hard-coded) so new
--    categories can be added without altering the schema.
CREATE TABLE part_category (
    category_id   TINYINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    category_name VARCHAR(30) NOT NULL UNIQUE
);

-- 2. Part master : one row per raw material / finished part.
CREATE TABLE part (
    part_no         VARCHAR(10) PRIMARY KEY,
    category_id     TINYINT UNSIGNED NOT NULL,
    description     VARCHAR(100) NOT NULL,
    unit_of_measure VARCHAR(10)  NOT NULL,
    unit_rate       DECIMAL(10,2) NOT NULL,        -- standard book rate
    opening_stock   INT NOT NULL DEFAULT 0,
    minimum_stock   INT NOT NULL DEFAULT 0,
    std_order_qty   INT NOT NULL DEFAULT 0,
    CONSTRAINT fk_part_category
        FOREIGN KEY (category_id) REFERENCES part_category (category_id),
    CONSTRAINT chk_part_rate  CHECK (unit_rate >= 0),
    CONSTRAINT chk_part_stock CHECK (opening_stock >= 0)
);

-- 3. Vendor master.
CREATE TABLE vendor (
    vendor_code  VARCHAR(6)  PRIMARY KEY,
    vendor_name  VARCHAR(60) NOT NULL,
    address      VARCHAR(150) NOT NULL,
    city         VARCHAR(40) NOT NULL,
    contact_no   VARCHAR(15)
);

-- 4. Junction table resolving the M:N between vendor and part.
--    supply_rate and payment_terms sit HERE because both vary
--    per vendor-part combination (a 3NF decision).
CREATE TABLE vendor_part (
    vendor_code   VARCHAR(6),
    part_no       VARCHAR(10),
    supply_rate   DECIMAL(10,2) NOT NULL,
    payment_terms VARCHAR(50)   NOT NULL,
    PRIMARY KEY (vendor_code, part_no),
    CONSTRAINT fk_vp_vendor FOREIGN KEY (vendor_code) REFERENCES vendor (vendor_code),
    CONSTRAINT fk_vp_part   FOREIGN KEY (part_no)     REFERENCES part (part_no),
    CONSTRAINT chk_vp_rate  CHECK (supply_rate > 0)
);

-- 5. Transporter master (the company uses exactly five).
CREATE TABLE transporter (
    transporter_id   TINYINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    transporter_name VARCHAR(60) NOT NULL UNIQUE,
    base_city        VARCHAR(40),
    contact_no       VARCHAR(15)
);

/* ============================================================
   SECTION 2 : TRANSACTION TABLES
   ============================================================ */

-- 6. Purchase order header (one vendor per PO).
CREATE TABLE purchase_order (
    po_no       VARCHAR(10) PRIMARY KEY,
    po_date     DATE NOT NULL,
    vendor_code VARCHAR(6) NOT NULL,
    status      ENUM('OPEN','PARTIAL','CLOSED','CANCELLED')
                NOT NULL DEFAULT 'OPEN',
    CONSTRAINT fk_po_vendor FOREIGN KEY (vendor_code) REFERENCES vendor (vendor_code)
);

-- 7. Purchase order line items. rate is copied from vendor_part
--    at order time so later rate revisions never corrupt old POs.
CREATE TABLE po_detail (
    po_no     VARCHAR(10),
    part_no   VARCHAR(10),
    order_qty INT NOT NULL,
    rate      DECIMAL(10,2) NOT NULL,
    PRIMARY KEY (po_no, part_no),
    CONSTRAINT fk_pod_po   FOREIGN KEY (po_no)   REFERENCES purchase_order (po_no),
    CONSTRAINT fk_pod_part FOREIGN KEY (part_no) REFERENCES part (part_no),
    CONSTRAINT chk_pod_qty CHECK (order_qty > 0)
);

-- 8. GRR header : one Goods Received Report per challan.
--    grr_no is AUTO_INCREMENT as demanded by the brief.
CREATE TABLE grr (
    grr_no         INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    challan_no     VARCHAR(20) NOT NULL,
    challan_date   DATE NOT NULL,
    po_no          VARCHAR(10) NOT NULL,
    transporter_id TINYINT UNSIGNED NOT NULL,
    grr_date       DATE NOT NULL,
    remarks        VARCHAR(150),
    CONSTRAINT fk_grr_po          FOREIGN KEY (po_no) REFERENCES purchase_order (po_no),
    CONSTRAINT fk_grr_transporter FOREIGN KEY (transporter_id) REFERENCES transporter (transporter_id),
    CONSTRAINT uq_grr_challan     UNIQUE (po_no, challan_no)
);
ALTER TABLE grr AUTO_INCREMENT = 1001;

-- 9. GRR line items : quantity received per part on that challan.
CREATE TABLE grr_detail (
    grr_no      INT UNSIGNED,
    part_no     VARCHAR(10),
    challan_qty INT NOT NULL,
    PRIMARY KEY (grr_no, part_no),
    CONSTRAINT fk_grrd_grr  FOREIGN KEY (grr_no)  REFERENCES grr (grr_no),
    CONSTRAINT fk_grrd_part FOREIGN KEY (part_no) REFERENCES part (part_no),
    CONSTRAINT chk_grrd_qty CHECK (challan_qty > 0)
);

-- 10. Quality inspection : one record per GRR line.
--     Composite FK guarantees we can only inspect material
--     that was actually received on that GRR.
CREATE TABLE inspection (
    inspection_id   INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    grr_no          INT UNSIGNED NOT NULL,
    part_no         VARCHAR(10)  NOT NULL,
    inspection_date DATE NOT NULL,
    qty_inspected   INT NOT NULL,
    qty_accepted    INT NOT NULL DEFAULT 0,
    qty_rejected    INT NOT NULL DEFAULT 0,
    remarks         VARCHAR(150),
    CONSTRAINT fk_insp_grr_line
        FOREIGN KEY (grr_no, part_no) REFERENCES grr_detail (grr_no, part_no),
    CONSTRAINT uq_insp_line UNIQUE (grr_no, part_no),
    CONSTRAINT chk_insp_balance
        CHECK (qty_accepted + qty_rejected = qty_inspected),
    CONSTRAINT chk_insp_qty CHECK (qty_inspected > 0)
);

-- 11. MIR header : Material Issue Requisition to production.
CREATE TABLE mir (
    mir_no    VARCHAR(10) PRIMARY KEY,
    mir_date  DATE NOT NULL,
    issued_to VARCHAR(60) NOT NULL
);

-- 12. MIR line items : quantity issued per part.
CREATE TABLE mir_detail (
    mir_no     VARCHAR(10),
    part_no    VARCHAR(10),
    qty_issued INT NOT NULL,
    PRIMARY KEY (mir_no, part_no),
    CONSTRAINT fk_mird_mir  FOREIGN KEY (mir_no)  REFERENCES mir (mir_no),
    CONSTRAINT fk_mird_part FOREIGN KEY (part_no) REFERENCES part (part_no),
    CONSTRAINT chk_mird_qty CHECK (qty_issued > 0)
);

/* ============================================================
   SECTION 3 : SAMPLE DATA
   ============================================================ */

INSERT INTO part_category (category_name) VALUES
('Raw Material'), ('Finished Part');

INSERT INTO part VALUES
('RM001', 1, 'MS Sheet 2mm x 1250mm',    'KG',  62.50,  5000, 1500, 2000),
('RM002', 1, 'Copper Wire 1.5 sq.mm',    'MTR', 18.75, 12000, 4000, 5000),
('RM003', 1, 'ABS Granules Black',       'KG', 145.00,   800,  500, 1000),
('RM004', 1, 'Hydraulic Oil 68',         'LTR',210.00,   400,  200,  300),
('RM005', 1, 'Welding Electrode E6013',  'PKT',320.00,   150,  100,  120),
('RM006', 1, 'Hex Bolt M8 x 40',         'NOS',  4.50, 20000, 8000,10000),
('FP001', 2, 'Motor Housing Assembly',   'NOS',1850.00,  120,   60,   80),
('FP002', 2, 'Control Panel Board',      'NOS',4200.00,   45,   25,   30),
('FP003', 2, 'Gear Box Unit GB-40',      'NOS',6500.00,   30,   15,   20),
('FP004', 2, 'Ball Bearing 6204-ZZ',     'NOS',  95.00,  600,  250,  400);

INSERT INTO vendor VALUES
('V001', 'Bharat Steel & Alloys',      'Plot 14, MIDC Taloja',        'Mumbai',   '9820011223'),
('V002', 'Precision Castings Pvt Ltd', '88 Bhosari Indl Estate',      'Pune',     '9850022334'),
('V003', 'Apex Polymers',              'GIDC Phase 2, Makarpura',     'Vadodara', '9712033445'),
('V004', 'Shree Fasteners',            'Focal Point, Phase 7',        'Ludhiana', '9814044556'),
('V005', 'Elmech Components',          'Ambattur Indl Estate',        'Chennai',  '9444055667');

INSERT INTO vendor_part VALUES
('V001','RM001',  61.00, '30 days credit'),
('V001','RM005', 315.00, '30 days credit'),
('V001','RM006',   4.40, '30 days credit'),
('V002','FP001',1820.00, '45 days credit'),
('V002','FP003',6400.00, '45 days credit'),
('V003','RM003', 142.00, '50% advance'),
('V003','RM004', 205.00, '50% advance'),
('V004','RM001',  63.00, '15 days credit'),
('V004','RM006',   4.25, '15 days credit'),
('V004','FP004',  92.00, '15 days credit'),
('V005','FP002',4150.00, 'Against delivery'),
('V005','RM002',  18.20, 'Against delivery');

INSERT INTO transporter (transporter_name, base_city, contact_no) VALUES
('Sahyadri Roadways',    'Mumbai',  '9821111111'),
('Konkan Cargo Movers',  'Panvel',  '9822222222'),
('Deccan Transport Co',  'Pune',    '9823333333'),
('NorthStar Logistics',  'Delhi',   '9824444444'),
('Eastern Freightways',  'Kolkata', '9825555555');

INSERT INTO purchase_order VALUES
('PO26001', '2026-05-04', 'V001', 'CLOSED'),
('PO26002', '2026-05-09', 'V003', 'CLOSED'),
('PO26003', '2026-05-15', 'V002', 'CLOSED'),
('PO26004', '2026-05-22', 'V004', 'CLOSED');

INSERT INTO po_detail VALUES
('PO26001','RM001',  2000,   61.00),
('PO26001','RM005',   120,  315.00),
('PO26002','RM003',  1000,  142.00),
('PO26002','RM004',   300,  205.00),
('PO26003','FP001',    80, 1820.00),
('PO26003','FP003',    20, 6400.00),
('PO26004','RM006', 10000,    4.25),
('PO26004','FP004',   400,   92.00);

INSERT INTO grr (challan_no, challan_date, po_no, transporter_id, grr_date, remarks) VALUES
('CH/BSA/2231', '2026-05-12', 'PO26001', 1, '2026-05-13', 'Full supply received'),
('AP/26/0871',  '2026-05-18', 'PO26002', 3, '2026-05-19', 'Bags slightly damp'),
('PC/0457',     '2026-05-27', 'PO26003', 2, '2026-05-28', 'Full supply received'),
('SF/26/1190',  '2026-06-03', 'PO26004', 4, '2026-06-04', 'Cartons intact');

INSERT INTO grr_detail VALUES
(1001,'RM001', 2000),
(1001,'RM005',  120),
(1002,'RM003', 1000),
(1002,'RM004',  300),
(1003,'FP001',   80),
(1003,'FP003',   20),
(1004,'RM006',10000),
(1004,'FP004',  400);

INSERT INTO inspection
(grr_no, part_no, inspection_date, qty_inspected, qty_accepted, qty_rejected, remarks) VALUES
(1001,'RM001','2026-05-14', 2000, 1960,  40, 'Edge rust on 40 sheets'),
(1001,'RM005','2026-05-14',  120,  120,   0, 'OK'),
(1002,'RM003','2026-05-20', 1000,  880, 120, 'High moisture in 6 bags'),
(1002,'RM004','2026-05-20',  300,  300,   0, 'OK'),
(1003,'FP001','2026-05-29',   80,   78,   2, 'Casting blowholes'),
(1003,'FP003','2026-05-29',   20,   20,   0, 'OK'),
(1004,'RM006','2026-06-05',10000, 9850, 150, 'Thread damage'),
(1004,'FP004','2026-06-05',  400,  396,   4, 'Noise test failed');

INSERT INTO mir VALUES
('MIR001', '2026-05-20', 'Production - Assembly Line 1'),
('MIR002', '2026-05-30', 'Production - Moulding Shop'),
('MIR003', '2026-06-08', 'Production - Assembly Line 2');

INSERT INTO mir_detail VALUES
('MIR001','RM001', 1500),
('MIR001','RM005',   60),
('MIR002','RM003',  900),
('MIR002','RM004',  150),
('MIR003','FP001',   50),
('MIR003','FP002',   25),
('MIR003','RM006', 6000),
('MIR003','FP004',  250);

/* ============================================================
   SECTION 4 : REPORT VIEWS (the "weightage" extras)
   ============================================================ */

-- Live stock position : opening + accepted - issued.
CREATE VIEW v_current_stock AS
SELECT  p.part_no,
        p.description,
        p.unit_of_measure,
        p.opening_stock,
        COALESCE(a.total_accepted, 0) AS total_accepted,
        COALESCE(i.total_issued,  0)  AS total_issued,
        p.opening_stock
          + COALESCE(a.total_accepted, 0)
          - COALESCE(i.total_issued,  0) AS current_stock,
        p.minimum_stock
FROM part p
LEFT JOIN (SELECT part_no, SUM(qty_accepted) AS total_accepted
           FROM inspection GROUP BY part_no) a ON a.part_no = p.part_no
LEFT JOIN (SELECT part_no, SUM(qty_issued) AS total_issued
           FROM mir_detail GROUP BY part_no) i ON i.part_no = p.part_no;

-- Reorder alert : parts that have fallen below minimum stock.
CREATE VIEW v_reorder_alert AS
SELECT  cs.part_no,
        cs.description,
        cs.current_stock,
        cs.minimum_stock,
        p.std_order_qty AS suggested_order_qty
FROM v_current_stock cs
JOIN part p ON p.part_no = cs.part_no
WHERE cs.current_stock < cs.minimum_stock;

-- Vendor quality scorecard : rejection % per vendor.
CREATE VIEW v_vendor_rejection AS
SELECT  v.vendor_code,
        v.vendor_name,
        COALESCE(SUM(i.qty_inspected), 0) AS qty_inspected,
        COALESCE(SUM(i.qty_rejected), 0)  AS qty_rejected,
        ROUND(100 * SUM(i.qty_rejected) / SUM(i.qty_inspected), 2) AS rejection_pct
FROM vendor v
LEFT JOIN purchase_order po ON po.vendor_code = v.vendor_code
LEFT JOIN grr g  ON g.po_no  = po.po_no
LEFT JOIN inspection i ON i.grr_no = g.grr_no
GROUP BY v.vendor_code, v.vendor_name;

-- Transporter-wise supplies (brief: records per transporter).
CREATE VIEW v_transporter_supplies AS
SELECT  t.transporter_id,
        t.transporter_name,
        COUNT(DISTINCT g.grr_no)      AS challans_delivered,
        COALESCE(SUM(gd.challan_qty), 0) AS total_qty_carried
FROM transporter t
LEFT JOIN grr g         ON g.transporter_id = t.transporter_id
LEFT JOIN grr_detail gd ON gd.grr_no = g.grr_no
GROUP BY t.transporter_id, t.transporter_name;

/* ============================================================
   SECTION 5 : DEMO QUERIES (run automatically)
   ============================================================ */

SELECT * FROM v_current_stock;
SELECT * FROM v_reorder_alert;
SELECT * FROM v_vendor_rejection;
SELECT * FROM v_transporter_supplies;
