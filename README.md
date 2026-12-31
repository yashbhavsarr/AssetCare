# AssetCare — Enterprise Warranty & Service Management System

Vertex Industrial Solutions, a fictional industrial equipment manufacturer, needs to trace each delivered unit from its sale through warranty coverage and repair. The planned system will help service staff verify coverage, assign technicians, record spare parts and report on service outcomes.

**Status** · AssetCareDev uses single-currency USD. Phase 7 adds seven reports and the AssetCare Operations dashboard. Phase 6 adds four [operator permission set groups](docs/architecture.md#phase-6--operator-access). Demo reorder levels are 3 motors, 5 filters and 3 valves. Run `sf apex run --file scripts/apex/verifyLowStock.apex --target-org AssetCareDev` as the assigned consumption operator for rollback checks.

## Product catalogue

System Administrators can edit Item Type, Warranty Months and Stock Quantity in Product Information. The six fictional products use the active Standard Price Book in USD. General user access is deferred to the security phase.

Run the following commands from the repository root. The seed checks currency, rejects duplicate product codes and restores sample prices. It sets opening stock only on new products. Existing balances survive reseeding.

```powershell
sf apex run --file scripts/apex/catalogueCurrency.apex --target-org AssetCareDev
sf apex run --file scripts/apex/seedCatalogue.apex --target-org AssetCareDev
sf apex run --file scripts/apex/verifyCatalogue.apex --target-org AssetCareDev
```

The verification script checks defaults, valid products and validation errors, then rolls back its test records.

## Customer acquisition and sales

After seeding the catalogue, run the sales demo as System Administrator. The seed converts a fictional Lead once and checks the existing records on repeat runs. It preserves the stage and stops if the sale has closed. The verification script rolls back all test writes.

```powershell
sf apex run --file scripts/apex/seedSales.apex --target-org AssetCareDev
sf apex run --file scripts/apex/verifySales.apex --target-org AssetCareDev
```

Open AssetCare → Opportunities → ABC Textiles - Equipment Purchase → Related → Products. Check the Standard Price Book, two AC-100 units and one IP-200 unit, totaling USD 215,000. The demo is now Closed Won and Delivered. The sales seed stops on closed sales. Use a separate open sale for further delivery tests.

## Delivery and Asset data

The Opportunity Delivery section shows status and date. Delivered requires Closed Won and a delivery date. The Asset layout shows the originating opportunity and sales line, serial key and warranty coverage. Delivery fields and the serial key are read-only on these layouts.

Warranty coverage starts on delivery and expires on the end date. Missing either date displays Not Registered.

Assign **AssetCare Sales Operator** through Permission Set Groups. It includes AssetCare Delivery and the necessary sales and Asset permissions. See [operator access](docs/architecture.md#phase-6--operator-access).

In desktop Lightning Experience, open an Opportunity and select **Confirm Delivery** from the action menu. The action requires the Opportunity Layout. If a custom record page uses Dynamic Actions, add Confirm Delivery to its highlights panel. The Salesforce mobile app does not support this LWC action.

Phase 2.4 is complete. ABC Textiles received three units on 30 December 2026. The post-delivery Flow creates a customer follow-up task for the Opportunity owner when the sale transitions to Delivered. The demo task is complete. Check the three registered units under **Assets**. Confirm Delivery on the demo should show the existing delivery and block a repeat.

For a separate Closed Won sale, enter one serial per unit. Confirmation registers all units and locks the delivered sale. V1 allows up to 200 units.

Apex callers use `AssetDeliveryService.confirm(request)` with an `AssetDeliveryRequest` containing `opportunityId`, `deliveryDate` and `lines`. Each `AssetDeliveryLine` contains `lineId` and `serialNumbers`. The result includes the sale ID, date and created Asset IDs.

```powershell
sf apex run test --tests AssetDeliveryServiceTest --tests AssetDeliveryGuardTest --tests AssetDeliveryControllerTest --code-coverage --result-format human --wait 5 --target-org AssetCareDev
npm run test:unit -- --runInBand
```

## Equipment Service Cases

In AssetCare, open **Cases → New**. System Administrators use the Equipment Service record type by default. Select the customer, its contact and one of its Assets. Reported On defaults to today and cannot be in the future. Fault Category defaults to Unknown. Warranty Eligibility starts at Pending Review and both warranty fields are read-only on the layout.

To check the layout without saving, use ABC Textiles Pvt. Ltd., Riya Mehta and AC-100-0001, then cancel. The System Administrator profile has Edit Read Only Fields, so the warranty fields can appear editable for administrators. No demo Case is required.

## Register a complaint

Use **AssetCare → Assets → AC-100-0001 → Register Complaint** in the action menu. The Flow shows Air Compressor AC-100, ABC Textiles Pvt. Ltd., the serial and warranty details. Choose Riya Mehta from the customer contacts. Enter a subject and description, select a priority and origin, and review the defaults of today and Unknown. The Flow rejects future report dates.

For a test without permanent records, use **Setup → Flows → Register Equipment Complaint → Debug**. Enable rollback and supply the Asset ID from the record URL as `recordId`. Enter **Compressor will not start** and **Unit fails to start after installation**, choose Medium, Phone and Manufacturing Defect, and set Reported On to 30 December 2026. Select **Register Complaint**. Check the Case number, customer, Asset and Covered result, then finish the interview. A normal action submission saves a real Case.

Service users need Run Flows, access to this Flow if restricted, the Equipment Service record type, and the Asset layout or a record page with the action. Grant read access to the Asset, Product, Account and Contact records and fields used by the Flow. Grant Case create and read access, writable intake fields and read access to Case Number and Warranty Eligibility. See [security boundaries](docs/architecture.md).

## Verify warranty eligibility

Open **Setup → Flows → Case - Warranty Eligibility → Debug**. Use a Case creation simulation with rollback enabled. Select Equipment Service, ABC Textiles Pvt. Ltd., Riya Mehta and Asset AC-100-0001. Set Reported On to 30 December 2026, the warranty start, and choose Manufacturing Defect. Check the final record values for Covered and the manufacturing defect reason. Repeat with Misuse for Not Covered and Unknown for Pending Review. The Case status stays unchanged.

For an expiry check, use an isolated Asset whose warranty has already expired. A report on the expiry date is outside coverage. The demo expiry is still in the future and Case intake rejects future dates.

## Repair authorization and assignment SLA

Assign **AssetCare Repair Authorization** to authorized operators with Run Flows, Equipment Service record type access and Case edit access. Open **Cases → Manage Repair Authorization**. Confirm covered repairs directly. For uncovered repairs, submit a positive estimate and reopen the action to record the customer decision, date, method and notes. Pending Review requires investigation. The action sends no messages.

Check **Details → Assignment SLA** on Cases 00001053 and 00001054. The demo backfill used the current time, not historical readiness. High and Medium deadlines are 24 and 48 hours later. Low priority allows 72 hours. After the first 9 AM Pacific run at or beyond the deadline, check **Related → Activities** for one high-priority **Overdue technician assignment** task and confirm the escalation timestamp. The Case stays Ready for Assignment.

## Technicians

Open **AssetCare → Technicians → All** to view five fictional records. To restore the sample values on develop, run `./scripts/seedTechnicians.ps1` from the repository root. It upserts by technician code in AssetCareDev and resets the sample availability and capacities.

AC-100, IP-200 and PG-500 use Air Compressors, Industrial Pumps and Power Generators respectively. The Equipment Service layout includes Technician Assignment.

Assign **AssetCare Technician Assignment** to authorized operators. They also need Case record and status edit access, visibility of the technicians, and read access to the Asset and product family. Apex callers use `TechnicianAssignmentService.eligible(caseId)`, `recommend(caseId)` and `confirm(caseId, technicianId)`. A recommendation returns null when no candidate qualifies. Confirmation records the technician and time and moves the Case to Assigned. V1 excludes reassignment and unassignment.

On a separate authorized test Case, use **Assign Technician** in the Case highlights panel. Check the specialization, recommendation and workload bars. Select **Confirm Assignment** and verify the refreshed status and technician. V1 assignments are final.

```powershell
sf apex run test --tests TechnicianAssignmentServiceTest --tests TechnicianAssignmentControllerTest --code-coverage --result-format human --wait 5 --target-org AssetCareDev
npm run test:unit -- --runInBand technicianAssignment
```

## Repair execution

Assign **AssetCare Repair Management** to operators with Run Flows, Equipment Service access and edit rights to the Case and its status. In the Case highlights panel, choose **Manage Repair Progress**. Both demo Cases are Assigned. Close the action without starting work to preserve them.

On a separate assigned test Case, select **Start Repair**, then reopen the action and save notes. Confirm the start time stays fixed. Reopen it again and choose **Complete repair and close the Case**. Describe the work and result in at least 10 trimmed characters. Check **Details → Repair Execution** for both timestamps and **Related → Activities** for one Customer repair follow-up task assigned to the owner. Closure releases capacity and is final.

## Spare parts

Assign **AssetCare Spare Part Consumption** to operators with Case edit access and catalogue and price book read access. Use `SparePartConsumptionService.preview(caseId)` for available parts and `consume(caseId, requestId, lines)` to post up to 200 SparePartLine inputs. Each line supplies productId and quantity. Reuse the same request ID on retry. The service returns usage IDs. Check **Related → Spare Part Usages** on the Case. V1 excludes corrections and returns.

## Record spare parts usage

Assign AssetCare Spare Part Consumption to the operator. Open an assigned Equipment Service Case in In Repair on desktop and select **Record Spare Parts Usage** in the highlights panel. Search SP-002 and enter 2, then search SP-003 and enter 1. Check the $2,700.00 total and cancel on demo Cases. On a disposable repair, confirm once and check the usage related list and stock reductions. After a lost response, check usage or choose **Retry Same Request**.

## Reports and dashboards

Open **Dashboards → AssetCare Dashboards → AssetCare Operations** and select Refresh. The dashboard runs as the logged-in viewer. Open **Reports → AssetCare Reports** for details. Customer charges are authorized amounts and exclude payment tracking. See [report scope and folder sharing](docs/architecture.md#phase-7--operations-reporting).

## Business workflow

Product catalogue → Lead → Account, Contact and Opportunity → Closed Won → Full delivery confirmation → One Asset per equipment unit → Warranty activation → Case → Warranty verification → Customer estimate approval when out of warranty → Technician assignment → Repair and spare parts consumption → Service closure → Analytics

V1 uses globally unique serials, one warranty period per Asset and one Case for each complaint and repair. Technician records require no additional user licenses. Product2 covers equipment and spare parts. Usage entries deduct stock from a single warehouse once per event.

V1 excludes partial deliveries, warranty renewals, Work Orders, Field Service, payments, billing, paid add-ons and external integrations.

## Stack and setup

Use free Salesforce Developer Edition, Salesforce CLI and DX, VS Code with Salesforce extensions, and GitHub. The DX project uses `force-app` and source API version 62.0. Planned tools include Flow, validation rules, reports and dashboards, with Apex or Lightning Web Components (LWC) where justified.

1. Open the repository in VS Code and check that `git branch --show-current` returns `develop`.
2. Check the CLI with `sf --version`. Documentation work requires no org connection.
3. Before future org work, verify the existing `AssetCareDev` alias against the intended Developer Edition org. Use `--target-org AssetCareDev` explicitly on every org operation. Keep authentication files and credentials private.

## Project documentation

- [Development rules](AGENTS.md)
- [Requirements](docs/requirements.md)
- [Architecture](docs/architecture.md)
- [V1 data model](docs/data-model.md)
- [Roadmap and acceptance criteria](docs/roadmap.md)
