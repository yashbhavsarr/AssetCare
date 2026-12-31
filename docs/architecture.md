# V1 Salesforce architecture

## Read-only verification

AssetCareDev reported Developer Edition and IsSandbox = false. The CLI described all ten standard objects in the [data model](data-model.md). The inspection confirmed these relationships.

- OpportunityLineItem references Opportunity, PricebookEntry and Product2. Opportunity has Closed Won and IsWon.
- Asset references Account, Contact and Product2. Case references Asset, Account and Contact. Case ownership supports users and queues.
- Asset.SerialNumber is 80 characters and lacks a uniqueness constraint. Use a unique normalized custom key. Quantity permits decimals, so enforce whole equipment units.
- No standard Asset relationship to OpportunityLineItem appeared in either direction. Use Asset.Sales_Line__c as a direct custom lookup to Opportunity Product. Salesforce documents this target for standard objects in Developer Edition. Confirm the specific field in the implementation phase. [Salesforce lookup support](https://help.salesforce.com/s/articleView?id=release-notes.rn_sales_features_core_opportunities_line_item_lookup.htm&language=en_US&release=230&type=5)

Active licenses showed 2 of 4 Salesforce seats used and 0 of 6 Salesforce Platform seats used. Verify role entitlements before assigning access. Technicians need no seats. The limits snapshot showed 5 of 5 MB data storage, 20 of 20 MB file storage and 14,999 of 15,000 daily API requests remaining. Use small fictional datasets. Custom object, field and Flow quotas were unavailable in the limits output.

## Phase 1.3 · Sales

AssetCareDev uses USD and the master sales process. Lead statuses are Open - Not Contacted, Working - Contacted, Closed - Converted and Closed - Not Converted. No custom conversion mappings were returned. Native conversion verified company, industry and address on Account, name, title and address on Contact, and an open Prospecting Opportunity. The assigned administrator layouts already included Products and the required sales fields.

OpportunityLineItem validation checks Product2.Item_Type__c and whole positive Quantity. Opportunity validation uses IsWon and HasOpportunityLineItem. The rules compiled and passed transaction tests without deployed Apex. Closing a sale created no Assets.

## Phase 2.1 · Delivery and Asset schema

AssetCareDev accepted both sales lookups, including Sales_Line__c → OpportunityLineItem. The 80-character Serial_Key__c is unique without case sensitivity. The Asset trigger requires a serial and recomputes the key from the trimmed uppercase value.

The administrator layouts show delivery status, delivery date and serial key as read-only. Layout settings restrict page edits. Administrator API access remains writable for stored fields. The warranty formula is read-only and evaluates TODAY() against an inclusive start and exclusive expiry. Missing dates return Not Registered.

## Phase 2.2 · Delivery service and security

The sharing-aware service requires Confirm_Asset_Delivery, Opportunity edit rights including record access, Asset create permission and create access to the standard fields it writes. User-mode queries enforce read access to the sale, lines and catalogue. The AssetCare Delivery permission set grants the custom permission, service and DTO class access, and read access to the needed custom fields. It grants no object permissions.

The service locks the Opportunity before checking Closed Won and Pending or blank status. It reads all lines and derives the customer, products, quantities and warranty terms from the sale. One transaction covers up to 200 units. Duplicate keys in the request fail validation. The database unique index resolves collisions with existing or concurrent registrations. A savepoint rolls back both writes on failure.

System-mode DML permits controlled writes to the sales lookups, warranty snapshot, serial key and delivery fields without granting operators direct edit access to them. The guard checks the pending service writes. Its without-sharing parent lookup checks delivered state even for callers lacking parent visibility. It returns no records. Line changes acquire the same Opportunity lock as confirmation.

Delivery locks the sale's account, stage, close date and delivery fields. It blocks additions, changes and deletions of sales lines and protects registered Asset identity, sales references and warranty dates. V1 excludes partial delivery, corrections, returns and registration deletion.

## Phase 2.3 · Confirm Delivery

The desktop Opportunity screen action waits for the record ID setter. AssetDeliveryController exposes a read-only preview and a confirmation endpoint. Both use the service's permission, record access and eligibility checks. Preview queries use user mode without locking and return the current Salesforce date, sale summary, equipment lines and any blocker. Blank delivery status displays as Pending.

The LWC checks blanks and duplicate trimmed uppercase serials across all lines. It keeps input on rejection and prevents duplicate submission. Confirmation reads the sale again under lock and validates the complete request. On success the component notifies Lightning Data Service, requests a page refresh, shows a toast and closes. A refresh failure prompts a manual refresh after confirmation.

AssetCare Delivery grants access to the controller and preview DTO. The standard Opportunity Layout supplies the action. Custom Dynamic Actions pages need their own action placement.

## Phase 2.4 · Post-delivery follow-up

The active Opportunity_Post_Delivery_Follow_Up Flow runs after an Opportunity transitions to Delivered. It creates a task for the owner due three days after the transition. The ABC Textiles demo has three registered units and a completed follow-up task.

## Phase 3.1 · Case intake

Equipment_Service uses the AssetCare Service support process. Its statuses are New, Under Review, Awaiting Customer Approval, Ready for Assignment, Assigned, In Repair, Closed and Cancelled. The last two are closed statuses. Working and Escalated remain available outside this process.

Four rules use RecordType.DeveloperName to scope required customer and equipment links, account matching and the report date. The dedicated layout groups customer and Asset details, complaint details, warranty assessment and system information. System Administrator has this record type as its default. AssetCare already includes Assets and Cases in navigation. Warranty assessment, approval and technician assignment are later phases.

The administrator profile sets both warranty fields to read-only, as does the layout. Its existing Edit Read Only Fields permission overrides those restrictions for administrators. The UI API reports both fields as editable for that profile. Keep service operators free of that override when assigning access.

## Phase 3.2 · Warranty assessment

The active Case_Warranty_Eligibility Flow runs before save on creation or a change to AssetId, RecordTypeId, Reported_On__c, Fault_Category__c, Warranty_Eligibility__c or Warranty_Reason__c. A RecordType lookup matches the current ID, Case and Equipment_Service. Other types exit before the Asset lookup.

The ordered decision checks missing information first, then dates, excluded faults and manufacturing defects. The default requests investigation. Each outcome assigns only eligibility and reason to the triggering Case. Manual changes to either result trigger recalculation. The Flow uses the report date and the Asset's stored warranty dates. Case status stays unchanged.

Phase 3.1 validation still requires an Asset and reported date for Equipment Service. Missing warranty dates on an otherwise valid Case can save as Pending Review.

## Phase 3.3A · Guided complaint registration

The Asset record action Register Complaint passes the current ID to the Register_Equipment_Complaint Screen Flow through the Text input recordId. The Flow uses API version 68.0 and explicit UserMode. The Asset layout retains its original actions.

The Flow checks Registered status, a customer account and an Equipment product. It checks for an accessible contact before showing the form. The Contact record choice set filters by Asset.AccountId and stores Contact.Id. The Flow finds the active Equipment_Service Case record type by developer name. Priority and Origin use live Case picklists. Fault Category uses the five Equipment Service values, with Unknown selected by default.

The Flow creates one New Case and reads it back for the confirmation. The existing before-save Flow supplies warranty eligibility and reason. Read, create and confirmation failures have separate paths. A readback failure warns that the Case was saved to prevent repeat submissions.

Service operators need Run Flows and access to this Flow when restricted. They need the Asset action and Equipment Service record type, record visibility and field read access for Asset, Product2, Account and Contact, and Case create and read access. Grant write access to the intake fields and read access to Case Number and Warranty Eligibility. The action does not require delivery confirmation privileges.

## Phase 3.3B · Repair authorization

Manage_Repair_Authorization runs in user mode from the Equipment Service Case. The AssetCare Repair Authorization permission set grants the Flow, custom permission and authorization field access. Operators also need Run Flows and Case record edit access. Validation rules protect direct edits. Covered repairs use Not Required and move to Ready for Assignment. Pending Review blocks authorization. An uncovered estimate moves the Case to Awaiting Customer Approval. Approval releases the Case for assignment and decline cancels it. Submission locks the estimate and warranty inputs. Final evidence is immutable.

## Phase 3.4 · Assignment SLA

Case_Initialize_Assignment_SLA runs before save for Ready for Assignment Cases with both timestamps blank. The record type lookup matches Equipment_Service by developer name. The first readiness time fixes the deadline at 24, 48 or 72 elapsed hours for High, Medium or Low. Later priority changes preserve it.

Case_Assignment_SLA_Escalation runs at 9 AM America/Los_Angeles. Salesforce requires literal start filters, so the Flow selects ready Cases with a deadline and no escalation timestamp. It rereads the Case to verify the deadline has passed, current status and record type. It looks for an existing task by Case and subject before creating a High priority task for the current owner. The Flow stamps the Case after task creation or when it finds the existing task. An unhandled write failure rolls back the transaction. Status stays unchanged. This daily check can lag the deadline by up to a day.

The two demo Cases were backfilled at 2026-12-30 21:38:37 UTC using the current time in Salesforce. This is a demo baseline. The API tests verified the deadline, overdue selection and task lookup separately. The scheduled execution remains unobserved.

## Phase 4.1 · Technician directory

Technician__c uses private sharing and a unique, case-insensitive external code. System Administrators can create, read and edit directory records. The Case lookup preserves the existing owner and restricts deletion of referenced technicians. Case history tracks the lookup and assignment time. Assignment logic will use the equipment family, availability and capacity in a later phase.

## Phase 4.2 · Technician assignment

TechnicianAssignmentService checks Assign_AssetCare_Technician, Case and status edit rights, and record edit access. User-mode queries enforce sharing and field access for the Case, equipment and technicians. The AssetCare Technician Assignment permission set grants the service, custom permission, technician read access and required custom field reads. Existing Case and equipment access is required.

The private without-sharing workload query counts all non-closed Cases for visible candidates. It returns counts without exposing hidden Case records. Recommendations compare workload divided by capacity, breaking ties by ascending technician code. Confirmation locks the Case first, then the technician, and checks authorization, availability, specialization and capacity again.

A single system-mode update writes the two managed assignment fields and the authorized status change. The guard accepts only the exact service write and blocks direct changes, reassignment, unassignment and unassigned progression to Assigned or In Repair. Owner and SLA timestamps are preserved. Existing repair validation rules still apply.

## Phase 4.3 · Assign Technician

The desktop screen action uses TechnicianAssignmentController and the existing assignment permission. A single read-only preview returns the Case summary, eligible technicians and recommendation from the service. Confirmation rechecks eligibility under lock. A rejected selection reloads the preview and requires another confirmation. Success refreshes the Case and closes the action.

Case feed tracking is enabled. Salesforce's desktop UI API lists the action in CollaborateComposer on both demo Cases. The Equipment Service layout supplies the action. Placement in the Highlights Panel would require Dynamic Actions.

## Phase 4.4 · Repair execution

Manage_Repair_Progress runs in user mode. AssetCare Repair Management grants the Flow, custom permission and field access. Case edit and status permissions remain prerequisites. The Equipment Service layout and Case_Record_Page1 Dynamic Actions expose the action. A before-save Flow rejects supplied timestamps and stamps valid transitions. Validation requires an assignment, the repair sequence and at least 10 trimmed characters of notes to close. Cancellation remains available. Completed repairs cannot reopen.

The after-save Flow checks for an existing Customer repair follow-up task by Case and subject before creating one for the owner. It sends no email. Closed and cancelled Cases release capacity through the existing workload query.

## Phases 5.1 and 5.2 · Spare parts

The service checks Consume_AssetCare_Spare_Parts, Case edit access and usage create access. User-mode reads enforce sharing and field access. The narrow permission set grants usage creation and read access to managed fields. System-mode writes snapshot the active standard price, generate keys and deduct stock without granting direct stock edits.

The service locks the repair Case and products, combines repeated product lines and checks stock. Each trimmed uppercase request ID reserves a unique first key ending in :1. A retry cannot post a second batch, even with different products. A savepoint rolls back usage and balances together. Triggers reject direct usage writes and protect referenced products from deletion. V1 accepts up to 200 input lines per request.

## Phase 5.3 · Consumption action

The Case screen action supports multi-part selection and explicit confirmation in one transaction. The controller delegates authorization, pricing and stock checks to the existing Apex service. The LWC retains the exact request in browser session storage per user and Case until a definitive response. A retry uses the same ID. Success notifies Lightning Data Service and dispatches RefreshView for the related list.

## Phase 5.4 · Repair costs

The Case lookup precludes a native roll-up. The consumption service uses its existing lock and savepoint to sum immutable usage across owners and write the protected total in system mode. The existing Case trigger checks the exact authorized value. The charge formula uses repair authorization independently of parts costs.

## Phase 5.5 · Replenishment

Product_Low_Stock_Alert runs after a stock reduction crosses the threshold on an active spare part. It checks for an open Replenish spare part Task linked by WhatId. The first consumption permission assignment by assignee ID receives the Task if active. Otherwise the AssetCare Inventory queue receives it. Configure queue members in Setup. Replenish above the threshold and close the Task to allow another alert.

## Phase 6 · Operator access

Assign the matching permission set group to an existing Salesforce user with a Minimum Access baseline. Groups add permissions to existing grants. Review profile and direct assignments for overlapping access before assigning.

| Group | Responsibilities | Reused permission sets |
| --- | --- | --- |
| AssetCare Sales Operator | Manage leads, customers, sales lines and delivery. Create registered Assets. | Delivery |
| AssetCare Service Coordinator | Register complaints, authorize repairs and assign technicians. | Repair Authorization, Technician Assignment |
| AssetCare Repair Operator | Start, document and close assigned repairs. | Repair Management |
| AssetCare Inventory Operator | Post usage on in-repair Cases and handle replenishment Tasks. | Spare Part Consumption |

In Setup → Permission Set Groups, select the group, confirm Updated status, then use Manage Assignments → Add Assignments. Check the user's record access and Lightning page, layout and app availability. The Equipment Service layout and Case page overrides were configured for administrators. Use the appropriate existing profile assignments for desktop actions.

Technician and usage records are private. Share eligible Technician records read-only with coordinators. Usage visibility follows ownership and sharing. Technicians remain business records without logins. Use existing licensed operators and keep stock adjustments with administrators.

The audit found read/write sharing for Account, Contact, Opportunity, Asset and Product2, read/write with transfer for Lead and Case, and ReadSelect for Pricebook2. Object and field permissions still apply. Inventory requires Case edit access for atomic posting, and both inventory and repair require technician lookup reads. The groups grant neither direct stock writes nor edits to protected totals. Salesforce requires Edit Tasks for lead conversion.

The three screen flows use user mode. Record-triggered and scheduled flows run in system context for managed fields and Tasks. Apex controllers and services enforce sharing, user-mode reads, custom permissions and record edit checks. Privileged reads cover global workload, posted usage totals and integrity guards. The isolated access tests use Minimum Access users with one group each.

## Phase 7 · Operations reporting

The seven reports use native Opportunity, AssetWithProduct, CaseList and ProductList types. All dates are included. Sales Performance counts delivered opportunities once. Asset Warranty Overview requires an originating sale. Service reports filter to Equipment Service. Technician Workload counts open assigned Cases, so an empty report means no visible active assignments. Assignment SLA Performance shows readiness, deadline, assignment and escalation timestamps for comparison. Spare Parts Inventory includes active parts only. Repair Financial Summary separates parts costs from authorized charges.

Both folders have restricted access. In Reports and Dashboards, use each folder’s Share action to grant Viewer access only to authorized users or groups. Check Run Reports and dashboard access and verify the source records and fields for each viewer. AssetCare Operations runs as the logged-in user. Refresh it after changes. Keep the viewer setting when editing.

The administrator snapshot showed one delivered sale worth USD 215,000, three active warranties, two closed Cases and zero open assignments. Both assignments preceded their deadlines. Three active parts held 47 units. Parts cost USD 10,450 and authorized charges totaled USD 1,200. Charges are not collected revenue.

## Implementation decisions

Use Lightning pages, standard conversion and native reporting. Screen flows guide delivery, coverage review and estimate approval. Validation rules enforce local field constraints. Use record-triggered Flow for simple lifecycle changes with explicit entry conditions.

Use bulkified Apex for transactional operations requiring row locks and cross-record checks.

- Lock the sale before confirming full delivery. Validate all equipment serials against line quantities and create the complete Asset set atomically. Reject conflicting retries and preserve the delivered lines.
- Lock affected Cases and spare parts in a consistent order. Verify repair authorization, deduplicate stable consumption keys and aggregate quantities by part. Reject insufficient stock. Commit usage and stock changes together or roll back both. Restrict direct balance edits and posted usage changes.

Use LWC only for an approved interaction that standard pages and Flow cannot support.

## Security and tests

Use least-privilege permission sets, record sharing and CRUD/FLS checks. Review Flow context. Enforce sharing and user-mode access or equivalent checks in Apex. Restrict estimate approval and stock adjustments to authorized staff.

Test restricted access, bulk operations, concurrent submissions, retries and rollback. Assert exact Asset counts, coverage boundaries, approval gates and stock balances. Monitor query, DML and CPU limits. Use Flow tests where supported, Apex assertions and Jest for any LWC. Reconcile reports with fictional source records.
