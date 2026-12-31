# Phase 8 · Final QA and regression testing

31 December 2026 · `develop` · AssetCareDev, Salesforce Developer Edition. The org identity and environment matched the project. The working tree already contained `scripts/apex/verifyLowStock.apex`. Demo verification used read-only queries. Apex test data was isolated.

## Automated results

The full `force-app` dry run with `RunLocalTests` passed all 164 components and 38 Apex tests, with zero errors. No metadata was deployed. Salesforce reported 91% org-wide Apex coverage. The validation covered 579 of 632 executable lines (91.61%) across 16 classes and six triggers. All six triggers reached 100%.

| Apex component | Covered lines |
| --- | ---: |
| AssetDeliveryService | 156 / 172 |
| AssetDeliveryGuard | 54 / 56 |
| TechnicianAssignmentService | 139 / 151 |
| SparePartConsumptionService | 139 / 154 |
| AssetDeliveryController and TechnicianAssignmentController | 14 / 18 each |
| SparePartConsumptionController | 13 / 13 |
| Remaining classes and triggers | 50 / 50 |

The affected classes also passed separately with `sf apex run test --synchronous --tests <class> --code-coverage --target-org AssetCareDev`. AssetCareAccessTest passed 4, SparePartConsumptionControllerTest passed 2 and SparePartConsumptionServiceTest passed 7.

The first asynchronous Apex run completed 38 methods across eight classes. Three methods failed when concurrent fixtures tried to activate the same Standard Price Book. The setup failure also appeared as a separate diagnostic. Removing the activation in a dry run caused seven failures because the isolated price book needs activation. The original fixture was restored. Run Apex serially for release checks. Parallel test execution remains susceptible to this lock.

The three LWC Jest suites passed all 26 tests. Line coverage was 96.63%, statement coverage 96.21%, branch coverage 89.13% and function coverage 95.52%. The runner used the declared 7.0.1 version in a temporary directory. The project has no dependency lockfile.

## Demo reconciliation

| Check | Verified result |
| --- | --- |
| Acquisition | The converted lead links ABC Textiles Pvt. Ltd. in Ahmedabad, India to the equipment sale. The account is Manufacturing and has a procurement contact. |
| Sale and delivery | Closed Won and Delivered on 30 December 2026. Two AC-100 at USD 85,000 and one IP-200 at USD 45,000 total USD 215,000. One delivery follow-up is complete. |
| Assets | Three registered units match the sales lines, account and purchase date. Each has quantity one, a distinct normalized serial key and active warranty from 30 December 2026 through 29 December 2027. |
| 00001053 | AC-100-0001, covered, approval not required. TECH-001 assigned in 39m 7s against 24h. Motor and filter cost USD 9,250. Charge USD 0. |
| 00001054 | IP-200-0001, uncovered, approved estimate USD 1,200. TECH-003 assigned in 39m 33s against 48h. Valve cost and charge both USD 1,200. |
| Inventory | Each part has one posted unit. Motor 10 → 9, filter 25 → 24, valve 15 → 14. Reorder levels 3, 5 and 3. All in stock, with no replenishment Tasks. |
| Closure | Both Cases have start and completion timestamps and one open customer follow-up each, assigned to their owner. Neither has an escalation timestamp or overdue Task. All five technicians have zero open assignments. |
| Reporting | Three usage lines total USD 10,450. Authorized charges total USD 1,200. These values agree with the Phase 7 report and dashboard checks. Payment collection is outside scope. |

The SLA baseline was backfilled for the demo. These intervals measure elapsed time from that baseline. The daily job was waiting for its first scheduled run at 09:00 Pacific. Both completed Cases are ineligible.

## Code and deployment audit

- Delivery locks the Opportunity and protects sales lines. The Asset insert and delivery update share a savepoint. The unique serial key and trigger guards reject duplicate or unauthorized writes.
- Assignment locks the Case and selected technician before checking capacity. The aggregate includes all open assignments for visible candidates. The guarded update preserves the owner and SLA.
- Consumption locks the Case and products. Usage, cost and stock share one savepoint. Unique request keys prevent replay. The cost aggregate includes hidden usage. A failed balance update rolls back all three writes.
- Production loops process collections. SOQL loops execute one query per collection. No per-item DML or queries were found. Tests exercise 200-record guards, a 200-line posting and delivery limits. The catalogue preview and technician search have no explicit row cap. Large catalogues and cumulative per-Case usage warrant limit testing. Peak CPU, heap and concurrent lock behavior remain unmeasured.
- Services use explicit sharing, custom permissions, user-mode reads, CRUD/FLS and record edit checks. System writes cover controlled fields. Three screen Flows use user mode. Triggered and scheduled automation performs managed updates. The four permission groups are Updated, with no permanent group assignments. Technicians and usage are private. The fallback inventory queue has one member.
- The tracked tree and working files were scanned for credential patterns, authentication files and hardcoded Salesforce IDs. No matches were found. Local CLI caches and dependencies were excluded. The project references native Salesforce metadata and no managed packages. Deployment assumes the target supports the standard price book, Equipment Service record type, standard layouts, Flow scheduling and a dynamic dashboard. Validation on the configured org does not establish clean-org portability.

## Release decision

The serial validation gate passed. The parallel test lock remains a CI risk. Operator rollout is pending the following checks. No production defect was reproduced, and no application changes were retained.

## Manual verification before rollout

- [ ] Assign each group to an existing minimum-access operator. Share eligible technicians with coordinators and check profile-specific desktop layouts, page activation and denied actions. The desktop API lists delivery and complaint on their record pages and four Case actions in the feed composer.
- [ ] On disposable records, verify delivery, complaint contact filtering, warranty boundaries, approval, assignment, repair notes, consumption and closure. Check refresh, duplicate submission, retry after a lost response and related-list rendering in Lightning.
- [ ] Observe the daily SLA run on an isolated overdue ready Case. Check one owner Task, one timestamp and no repeat on the next run. Verify a timely assigned Case is excluded.
- [ ] Exercise concurrent delivery, last-slot assignment and competing stock reductions. Verify one successful write and preserved balances. Measure governor headroom with representative data.
- [ ] Test fallback queue routing and viewer-specific dashboard visibility. Share both reporting folders only with authorized viewers. Keep the dashboard in logged-in-user mode.

Keep the permanent demo records unchanged during manual checks.
