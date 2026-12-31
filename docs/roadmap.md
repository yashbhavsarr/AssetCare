# V1 roadmap

All V1 portfolio phases are **complete**. Operator rollout still requires the [manual verification checklist](qa-report.md#manual-verification-before-rollout), including restricted-user access, scheduled SLA execution, concurrent transactions and governor limits. Parallel Apex tests can contend for the Standard Price Book. Use serial release testing.

| Phase | Status | Acceptance criteria |
| --- | --- | --- |
| 0.8 · Documentation | Complete | Document scope, rules, setup, architecture, draft model and milestones. |
| 0.9 · Architecture finalization | Complete | Record V1 decisions, standard field and relationship checks, license and capacity findings, sales-line linkage and remaining checks. |
| 1 · Access and schema | Complete | Confirm custom quotas, role entitlements and Asset lookup support. Resolve warranty policy. Validate permissions and restricted record access. |
| 1.2 · Product catalogue | Complete | Verify administrator access, layout, warranty and stock rules. Seed six active products and standard prices once per code. |
| 1.3 · Customer acquisition and sales | Complete | Convert a fictional Lead, add whole equipment units from the Standard Price Book and verify that only a populated sale can close as won. Confirm that closing the sale alone creates no Assets. |
| 2.1 · Delivery and Asset data model | Complete | Verify the sales lookups, unique serial key, delivery and warranty rules, administrator access and warranty boundaries. |
| 2.2 · Delivery and registration | Complete | Confirm a full sale of up to 200 units through Apex. Reconcile every line, validate month-end expiry and reject duplicate serials, replays and direct edits. Verify rollback. |
| 2.3 · Delivery screen action | Complete | Verify desktop action visibility, authorized preview, grouped serial entry, validation, retry and refresh. |
| 2.4 · Post-delivery follow-up | Complete | Verify the delivered ABC Textiles sale, three registered Assets and the customer follow-up task created for the sale owner. |
| 3.1 · Equipment Service Cases | Complete | Verify the support process, administrator layout, field defaults and account, contact, asset and date checks. Roll back test Cases. |
| 3.2 · Warranty eligibility | Complete | Verify the five outcomes, inclusive start and exclusive expiry, fault changes and manual override correction. Preserve Case status and exclude other record types. |
| 3.3A · Guided complaint registration | Complete | Launch Register Complaint from an Asset. Verify customer-specific contacts, required inputs and saved Case number and eligibility. Preserve demo Assets and remove test Cases. |
| 3.3B · Repair authorization | Complete | Verify covered authorization, investigation blocking, positive estimates, decision evidence and locked approvals. |
| 3.4 · Assignment SLA | Complete | Verify 24, 48 and 72 hour deadlines, a 9 AM daily check, one overdue owner task and unchanged Case status. |
| 4.1 · Technician data model | Complete | Verify five directory records, equipment families, capacity validation, Case history and navigation. |
| 4.2 · Technician assignment | Complete | Verify eligibility, utilization ranking, locked capacity checks, assignment guards and preservation of owner and SLA timestamps. |
| 4.3 · Assign Technician | Complete | Check the desktop Case feed action, recommended selection, explicit confirmation, stale capacity recovery and refresh. Preserve both demo Cases. |
| 4.4 · Repair execution | Complete | Verify Assigned → In Repair → Closed, notes, timestamp protection, capacity release and one owner follow-up task. |
| 5.1 · Spare parts ledger | Complete | Verify required links, price snapshots, line totals and the Case related list. |
| 5.2 · Consumption service | Complete | Verify stock deductions, retry rejection, rollback, access and 200-line processing. Preserve balances on reseeding. |
| 5.3 · Consumption action | Complete | Verify multi-part selection, explicit confirmation, safe retries and related list refresh on a disposable repair. |
| 5.4 · Repair costs | Complete | Reconcile posted totals, test rollback and authorization-based charges, and backfill existing repairs without stock or status changes. |
| 5.5 · Low stock | Complete | Verify threshold crossings, one open Task per part, repeat alerts after replenishment and equipment exclusion. |
| 6 · Security and access | Complete | Verify the four operator groups, protected fields, private technician sharing and cross-role denials. |
| 7 · Reports and dashboards | Complete | Reconcile seven reports with sales, warranties, case counts, workload, assignment deadlines, inventory and costs. Verify viewer-context dashboard access. |
| 8 · Final QA and regression | Complete | Validate the full project, reconcile demo records and document serial test results and rollout risks. |
| 9 · Portfolio release | Complete | Document the walkthrough, diagrams, screenshots and administrator setup in the [README](../README.md). |
