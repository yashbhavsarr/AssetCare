# AssetCare — Enterprise Warranty & Service Management System

**Salesforce Developer Edition · Portfolio release · Fictional customer and equipment data**

Vertex Industrial Solutions needs to know which equipment a customer received, whether a reported fault qualifies for warranty coverage, and what a repair cost. A sales line can represent several units, each with its own serial number and service history.

AssetCare links each delivered unit to its original sales line. Service staff start a complaint from that Asset, review coverage, authorize work, assign a technician and record parts against the same Case. Managers can trace a repair from the dashboard back to its source records.

[Demo walkthrough](#demo-walkthrough) · [Architecture](#architecture) · [Deployment](#deployment) · [QA results](#verified-release-results)

## Features

| Area | What operators can do |
| --- | --- |
| Sales and delivery | Convert a Lead, sell equipment from the Standard Price Book and confirm full delivery. Each unit gets a registered Asset with a unique normalized serial and a warranty snapshot. |
| Warranty and authorization | Register a complaint with a contact from the Asset’s Account. Evaluate coverage on the reported date. Record an estimate and customer decision for uncovered work. |
| Assignment and repair | Review technicians by specialization, availability and capacity. Confirm an assignment, start work, save notes and close the repair. Closure releases capacity and creates a follow-up Task. |
| Inventory | Post multiple parts together. The service snapshots prices, deducts stock and recalculates parts cost. A retry uses the same request ID to prevent repeat deductions. |
| Reporting | Review sales, warranties, Cases, workload, assignment deadlines, stock and repair finances in seven reports and the eight-component **AssetCare Operations** dashboard. |

## Business workflow

```mermaid
flowchart TD
    A[Product catalogue] --> B[Lead conversion]
    B --> C[Account, Contact and Opportunity]
    C --> D[Equipment lines and Closed Won]
    D --> E[Confirm full delivery]
    E --> F[Register one Asset per unit and start warranty]
    F --> G[Register complaint on Equipment Service Case]
    G --> H{Warranty assessment}
    H -->|Pending review| I[Investigate fault]
    I --> H
    H -->|Covered| J[Authorize without customer approval]
    H -->|Not covered| K[Submit estimate and record decision]
    K -->|Declined| L[Cancelled]
    K -->|Approved| M[Ready for Assignment]
    J --> M
    M --> N[Assign technician]
    N --> O[In Repair]
    O -->|Parts needed| P[Record usage and deduct stock]
    P --> Q[Complete repair with notes]
    O -->|No parts needed| Q
    Q --> R[Closed and follow-up Task]
    R --> S[Reports and dashboard]
```

Coverage starts on delivery and ends **before** the expiry date. A manufacturing defect within that period is covered. Accidental damage, misuse and normal wear are excluded. Missing warranty information or an unknown fault within the period requires review.

## Architecture

The Salesforce DX project stores metadata in [force-app](force-app/main/default). It uses standard Salesforce records, validation rules, formulas, Flow, Apex and Lightning Web Components (LWC). Development uses Salesforce CLI, VS Code with Salesforce extensions, GitHub and Jest. The project defaults to API 62.0. Release validation used API 68.0.

```mermaid
flowchart LR
    UI[Desktop Lightning record actions] --> SF[User-mode screen Flows]
    UI --> LW[Delivery, assignment and consumption LWCs]
    LW --> AC[Apex controllers]
    AC --> AS[Sharing-aware Apex services]
    SF --> DB[(Salesforce records)]
    AS --> DB
    VR[Validation rules and trigger guards] -->|Enforce writes| DB
    DB --> RF[Record-triggered Flows]
    RF --> T[Managed fields and Tasks]
    SL[Daily SLA Flow] --> T
    DB --> RP[Native reports]
    RP --> DA[Viewer-context dashboard]
```

- **Flow** guides complaint intake, authorization and repair progress. Record-triggered Flows evaluate warranty, stamp milestones and create follow-up or replenishment Tasks. The daily SLA check runs at 9 AM Pacific. High, Medium and Low priorities allow 24, 48 and 72 elapsed hours.
- **Apex** locks the sale for delivery, the Case and technician for assignment, and the Case and products for consumption. Savepoints protect delivery and inventory transactions. A failed stock update rolls back usage and cost too.
- **Validation and triggers** protect delivered sales, registered Asset snapshots, assignments, posted usage and stored totals. The inventory alert checks for an existing open replenishment Task before creating another.

## Data model

```mermaid
erDiagram
    LEAD }o--o| ACCOUNT : converts_to
    LEAD }o--o| CONTACT : converts_to
    LEAD }o--o| OPPORTUNITY : converts_to
    ACCOUNT ||--o{ CONTACT : has
    ACCOUNT ||--o{ OPPORTUNITY : has
    OPPORTUNITY ||--o{ OPPORTUNITYLINEITEM : contains
    PRICEBOOK2 ||--o{ PRICEBOOKENTRY : lists
    PRODUCT2 ||--o{ PRICEBOOKENTRY : priced_by
    PRICEBOOKENTRY ||--o{ OPPORTUNITYLINEITEM : prices
    OPPORTUNITY ||--o{ ASSET : delivers
    OPPORTUNITYLINEITEM ||--o{ ASSET : originates
    PRODUCT2 ||--o{ ASSET : identifies
    ACCOUNT ||--o{ ASSET : owns
    ASSET ||--o{ CASE : serviced_on
    ACCOUNT ||--o{ CASE : requests
    CONTACT ||--o{ CASE : reports
    TECHNICIAN__c |o--o{ CASE : assigned_to
    CASE ||--o{ SPARE_PART_USAGE__c : records
    PRODUCT2 ||--o{ SPARE_PART_USAGE__c : consumed_as
```

The diagram shows relationships for registered equipment and Equipment Service Cases. `Product2` holds equipment and spare parts. `Asset.Sales_Line__c` links to the originating Opportunity Product. `Technician__c` records represent people without Salesforce logins. Each `Spare_Part_Usage__c` row links one part to one Case.

**Parts cost** sums posted line totals. **Customer charge** is zero for authorized covered work, the approved estimate for uncovered work, and blank while authorization is outstanding. Charges are not collected revenue.

## Security and access

Assign the appropriate **AssetCare** permission set group to an existing operator through **Setup → Permission Set Groups → Manage Assignments**. Check the user's profile and direct grants first. Permissions are additive.

| Group | Responsibility |
| --- | --- |
| Sales Operator | Customer acquisition, sales and delivery |
| Service Coordinator | Complaint intake, repair authorization and technician assignment |
| Repair Operator | Repair progress, notes and closure |
| Inventory Operator | Parts consumption and replenishment Tasks |

Apex checks custom permissions, sharing, object and field access, and record edit rights. Controlled system writes maintain protected fields. Workload and cost calculations include records hidden from the caller. Technician and usage records are private. Share eligible technicians with coordinators. The dashboard runs as the logged-in viewer. Grant access to both reporting folders only to authorized viewers.

## Demo walkthrough

The [QA snapshot](docs/qa-report.md) records the completed fictional demo on 31 December 2026. Use the following walkthrough without changing those records.

1. Open **AssetCare → Opportunities → ABC Textiles - Equipment Purchase**. The delivered sale contains two AC-100 compressors and one IP-200 pump for **USD 215,000**.
2. Open **Assets**. Three registered units have active warranties from 30 December 2026 through 29 December 2027. Compare each serial with its originating sales line.
3. Open **Cases** and compare the two closed repairs. Both assignments met their deadlines. Each Case has one open customer follow-up Task.

| Case | Authorization | Parts cost | Customer charge |
| --- | --- | ---: | ---: |
| 00001053 · AC-100-0001 | Covered | $9,250 | $0 |
| 00001054 · IP-200-0001 | Approved uncovered repair | $1,200 | $1,200 |

4. Check **Products** for 9 motors, 24 filters and 14 valves. Each balance reflects one consumed unit.
5. Refresh **Dashboards → AssetCare Dashboards → AssetCare Operations**. The snapshot showed 47 units, zero open assignments, $10,450 in parts costs and $1,200 in charges. Open **AssetCare Reports** for the supporting rows.

## Screenshots

### AssetCare Operations

![Operations dashboard showing delivered sales, repair finances, warranties, Cases, stock and workload](docs/screenshots/operations-dashboard.png)

The dashboard separates $10,450 in parts costs from $1,200 in authorized customer charges. It also shows three active warranties, two closed Cases and zero open assignments.

### From sale to registered equipment

![Closed Won opportunity with two compressor units, one pump and a delivery follow-up Task](docs/screenshots/delivered-opportunity.png)

ABC Textiles purchased two compressors and one pump for $215,000. The activity timeline shows the completed delivery and warranty follow-up.

![Registered compressor with serial number, sales line and active warranty dates](docs/screenshots/registered-asset-with-active-warranty.png)

Compressor AC-100-0001 links back to its Opportunity and sales line. Its warranty was active at capture, with an exclusive expiry date of 30 December 2027.

### Completed repair

![Industrial pump Case showing assignment deadline, technician, repair notes and both cost fields](docs/screenshots/completed-case-with-repair-costs.png)

Case 00001054 records the pressure valve replacement and successful operational checks. The $1,200 parts cost and $1,200 approved charge appear separately under **Repair Costs**.

### Technician directory and access

![Technicians list showing five fictional service technicians](docs/screenshots/technician-directory.png)

The directory lists five technician records. Coordinators use their specialization, availability and capacity when assigning repairs.

![Salesforce Setup showing four AssetCare permission set groups with Updated status](docs/screenshots/permission-set-groups.png)

Salesforce Setup shows all four AssetCare groups in **Updated** status. Assignments are managed separately for each operator.

## Deployment

Use the configured free Developer Edition org and a Salesforce CLI session authorized for `AssetCareDev`. From the repository root, confirm the branch is `develop` and compare the returned org identity with the intended org before any write.

```powershell
git branch --show-current
sf --version
sf data query --query "SELECT Id, OrganizationType, IsSandbox FROM Organization" --target-org AssetCareDev
```

The full dry run validated the configured org. A clean org may require additional setup for the Standard Price Book, layouts, record types, scheduled Flow and dynamic dashboard. Review target metadata before deploying. Run this dry run before a future authorized release.

```powershell
sf project deploy start --source-dir force-app --api-version 68.0 --test-level RunLocalTests --dry-run --wait 5 --target-org AssetCareDev
```

After successful validation and deployment approval, run the same command without `--dry-run`. Verify the permission groups show **Updated** and the scheduled Flow is active.

### Administrator field visibility

The Equipment Service layout includes both repair cost fields. Configure administrator visibility manually because the project’s Admin profile metadata omits these grants.

1. In **Setup → Object Manager → Case → Fields & Relationships**, open **Total Parts Cost** (`Total_Parts_Cost__c`) and select **Set Field-Level Security**.
2. For **System Administrator**, enable **Visible** and **Read-Only**, then save. Repeat for **Customer Charge** (`Customer_Charge__c`), which is a read-only formula.
3. Open an Equipment Service Case and check **Details → Repair Costs**. If the section is missing, verify the **Equipment Service Layout** assignment for that profile and record type. The Apex guard protects the stored total even when an administrator can edit read-only fields.

### Seed a fresh demo

Use these steps only for a fresh, configured USD demo with administrator access. The sales seed stops on a closed Opportunity. The catalogue seed preserves existing stock but restores sample prices. The technician script upserts by code.

```powershell
sf apex run --file scripts/apex/catalogueCurrency.apex --target-org AssetCareDev
sf apex run --file scripts/apex/seedCatalogue.apex --target-org AssetCareDev
./scripts/seedTechnicians.ps1
sf apex run --file scripts/apex/seedSales.apex --target-org AssetCareDev
```

Set Product Family for AC-100, IP-200 and PG-500 to **Air Compressors**, **Industrial Pumps** and **Power Generators** respectively. Set reorder levels for SP-001, SP-002 and SP-003 to 3, 5 and 3.

The seed leaves the sale open. On disposable records, close it as won and use **Confirm Delivery** with a unique serial per unit. Use **Register Complaint** on an Asset. On the Case, use **Manage Repair Authorization**, **Assign Technician**, **Manage Repair Progress** and **Record Spare Parts Usage** while in repair. Complete the repair with notes. The desktop API listed the Case actions in the feed composer.

## Verified release results

| Check | Phase 8 result |
| --- | --- |
| Full metadata dry run | 164 components validated, zero errors |
| Apex | 38/38 passed in serial validation. Salesforce reported 91% org-wide coverage. All six triggers reached 100%. |
| LWC Jest | 26/26 passed across three suites. Line coverage was 96.63%. |

**Run Apex classes serially.** The initial parallel run failed three methods when fixtures competed for the Standard Price Book lock. All affected classes passed individually. Keep the fixture activation because isolated tests require it.

```powershell
$classes = Get-ChildItem force-app/main/default/classes -Filter '*Test.cls'
foreach ($class in $classes) {
    sf apex run test --synchronous --tests $class.BaseName --code-coverage --result-format human --target-org AssetCareDev
    if ($LASTEXITCODE -ne 0) { throw "Failed: $($class.BaseName)" }
}
npm install --ignore-scripts
npm run test:unit:coverage -- --runInBand
```

## Known limitations and rollout checks

V1 supports one warehouse, full deliveries of up to 200 units and up to 200 consumption lines per request. It excludes renewals, partial deliveries, reassignment, returns, usage corrections and reopening completed repairs. It uses desktop Lightning actions and requires no Field Service, Work Orders, paid add-ons, billing or external integrations.

Before operator rollout, verify role-specific Lightning pages and related-list refresh, observe the first scheduled SLA escalation, test competing transactions and measure governor headroom. Verify fallback queue routing and dashboard visibility for restricted viewers. See the [manual checklist](docs/qa-report.md#manual-verification-before-rollout).

[Requirements](docs/requirements.md) · [Architecture notes](docs/architecture.md) · [Field reference](docs/data-model.md) · [Roadmap](docs/roadmap.md) · [Development rules](AGENTS.md)
