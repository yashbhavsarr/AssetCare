# V1 roadmap

Phases 0.8 and 0.9 cover documentation and read-only verification. Implementation requires separate authorization on develop using AssetCareDev.

| Phase | Acceptance criteria |
| --- | --- |
| 0.8 · Documentation | Document scope, rules, setup, architecture, draft model and milestones. |
| 0.9 · Architecture finalization | Record V1 decisions, standard field and relationship checks, license and capacity findings, sales-line linkage and remaining checks. |
| 1 · Access and schema | Confirm custom quotas, role entitlements and Asset lookup support. Resolve warranty policy. Validate permissions and restricted record access. |
| 1.2 · Product catalogue | Verify administrator access, layout, warranty and stock rules. Seed six active products and standard prices once per code. |
| 1.3 · Customer acquisition and sales | Convert a fictional Lead, add whole equipment units from the Standard Price Book and verify that only a populated sale can close as won. Confirm zero Assets and keep the demo open. |
| 2.1 · Delivery and Asset data model | Verify the sales lookups, unique serial key, delivery and warranty rules, administrator access and warranty boundaries. Keep the demo open. |
| 2.2 · Delivery and registration | Confirm a full sale of up to 200 units through Apex. Reconcile every line, validate month-end expiry and reject duplicate serials, replays and direct edits. Verify rollback and keep the demo open. |
| 2.3 · Delivery screen action | Verify desktop action visibility, authorized preview, grouped serial entry, validation, retry and refresh. Keep the demonstration sale open. |
| 2.4 · Post-delivery follow-up | Complete. Verify the delivered ABC Textiles sale, three registered Assets and the customer follow-up task created for the sale owner. |
| 3.1 · Equipment Service Cases | Verify the support process, administrator layout, field defaults and account, contact, asset and date checks. Roll back test Cases. |
| 3.2 · Warranty eligibility | Verify the five outcomes, inclusive start and exclusive expiry, fault changes and manual override correction. Preserve Case status and exclude other record types. |
| 3.3A · Guided complaint registration | Launch Register Complaint from an Asset. Verify customer-specific contacts, required inputs and saved Case number and eligibility. Preserve demo Assets and remove test Cases. |
| 3.3B · Repair authorization | Verify covered authorization, investigation blocking, positive estimates, decision evidence and locked approvals. |
| 3.4 · Assignment SLA | Verify 24, 48 and 72 hour deadlines, a 9 AM daily check, one overdue owner task and unchanged Case status. |
| 4.1 · Technician data model | Verify five directory records, equipment families, capacity validation, Case history and navigation. |
| 4.2 · Technician assignment | Verify eligibility, utilization ranking, locked capacity checks, assignment guards and preservation of owner and SLA timestamps. |
| 4.3 · Assign Technician | Check the desktop Case feed action, recommended selection, explicit confirmation, stale capacity recovery and refresh. Preserve both demo Cases. |
| 4.4 · Repair execution | Verify Assigned → In Repair → Closed, notes, timestamp protection, capacity release and one owner follow-up task. |
| 5.1 · Spare parts ledger | Verify required links, price snapshots, line totals and the Case related list. |
| 5.2 · Consumption service | Verify stock deductions, retry rejection, rollback, access and 200-line processing. Preserve balances on reseeding. |
| 5.3 · Consumption action | Verify multi-part selection, explicit confirmation, safe retries and related list refresh on a disposable repair. |
| 5.4 · Repair costs | Reconcile posted totals, test rollback and authorization-based charges, and backfill existing repairs without stock or status changes. |
| 5.5 · Low stock | Verify threshold crossings, one open Task per part, repeat alerts after replenishment and equipment exclusion. |
| 6 · Security and access | Verify the four operator groups, protected fields, private technician sharing and cross-role denials. |
| 7 · Reports and dashboards | Reconcile seven reports with sales, warranties, case counts, workload, assignment deadlines, inventory and costs. Verify viewer-context dashboard access. |

Review [architecture checks](architecture.md) at each phase.
