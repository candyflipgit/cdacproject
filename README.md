# DBMS Project — Tata Supply Chain CO LTD

A database management system for the **procurement, storage and issue of material** at a large manufacturing organisation — covering vendors, purchase orders, challan-wise goods receipt (GRR), quality inspection and material issue to production (MIR).

**DBMS:** MySQL 8.0 · **Normalisation:** 3NF · **Schema:** 12 tables (5 master + 7 transaction) + 4 report views

![ER Diagram](er_diagram.png)

## Repository contents

| File | Description |
|------|-------------|
| `Tata_Supply_Chain_ER_Diagram.pdf` | ER diagram (vector PDF) — PK/FK marked on every column, crow's-foot cardinality |
| `Tata_Supply_Chain_Table_Structures.xlsx` | Table structures, relationships, report views and normalisation notes (5 sheets) |
| `tata_supply_chain.sql` | Runnable MySQL script — schema, constraints, sample data and report views |
| `er_diagram.png` | ER diagram image (embedded above) |

## Material flow modelled

Vendor → Purchase Order → Challan / GRR → Quality Inspection → Stores → MIR → Production

## Key design decisions

- `vendor_part` junction table resolves the vendor ↔ part many-to-many; vendor-specific `supply_rate` and `payment_terms` live here because both vary per vendor–part pair (3NF)
- Header–detail split used three times: `purchase_order`/`po_detail`, `grr`/`grr_detail`, `mir`/`mir_detail`
- `rate` is copied into `po_detail` at order time, so later rate revisions never corrupt old purchase orders
- `grr_no` is `AUTO_INCREMENT` (system-generated, as required by the brief)
- Composite foreign key `inspection (grr_no, part_no) → grr_detail` guarantees only received material can be inspected
- `CHECK (qty_accepted + qty_rejected = qty_inspected)` enforces inspection arithmetic at the database level
- Current stock is never stored — it is computed on demand by `v_current_stock`, avoiding update anomalies

## How to run

```bash
mysql -u root -p < tata_supply_chain.sql
```

The script drops/creates the `tata_supply_chain` database, builds all objects, loads sample data and prints the four report views. Verify the objects with:

```sql
USE tata_supply_chain;
SHOW FULL TABLES;   -- 12 BASE TABLEs + 4 VIEWs
```

## Report views

| View | Used by | Purpose |
|------|---------|---------|
| `v_current_stock` | Stores | Live stock position (opening + accepted − issued) |
| `v_reorder_alert` | Purchase dept | Parts below minimum stock, with suggested order quantity |
| `v_vendor_rejection` | QA / Purchase | Vendor quality scorecard — rejection % per vendor |
| `v_transporter_supplies` | Logistics | Challans delivered and quantity carried per transporter |

---

*Submitted by: 
Anushka Kulkarni - 24104A0025, EXTC, Batch B
Viraj Phad  - 24104A0037, EXTC, Batch B
— SM VITA (MySQL & MongoDB)*
