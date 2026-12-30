# V1 roadmap

Phases 0.8 and 0.9 cover documentation and read-only verification. Implementation requires separate authorization on develop using AssetCareDev.

| Phase | Acceptance criteria |
| --- | --- |
| 0.8 · Documentation | Document scope, rules, setup, architecture, draft model and milestones. |
| 0.9 · Architecture finalization | Record V1 decisions, standard field and relationship checks, license and capacity findings, sales-line linkage and remaining checks. |
| 1 · Access and schema | Confirm custom quotas, role entitlements and Asset lookup support. Resolve warranty policy. Validate permissions and restricted record access. |
| 1.2 · Product catalogue | Verify administrator access, layout, warranty and stock rules. Seed six active products and standard prices once per code. |
| 1.3 · Customer acquisition and sales | Convert a fictional Lead, add whole equipment units from the Standard Price Book and verify that only a populated sale can close as won. Confirm zero Assets and keep the demo open. |
| 3 · Delivery and warranty | Reject partial delivery, fractional equipment and duplicate serials across products. Confirm full delivery and reconcile each line to its unit Assets. Verify one valid warranty period per Asset. |
| 4 · Case and assignment | Verify coverage at both boundaries and outside the period. Assign an active technician without a new license. Block uncovered repairs until customer approval and invalidate approval on estimate changes. |
| 5 · Repair and closure | Post parts usage once per event. Test concurrent stock requests, retries and rollback. Reject negative balances and incomplete closure. Close with parts or explicit no-parts confirmation. |
| 6 · Analytics and validation | Reconcile case counts, coverage, resolution times and usage totals. Pass lifecycle, access, bulk and limit checks. |

Before implementation, confirm warranty duration, the coverage reference date and boundary rules, and acceptable customer approval evidence. Review [architecture checks](architecture.md) at each phase.
