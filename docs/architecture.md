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

AssetCareDev accepted both sales lookups, including Sales_Line__c → OpportunityLineItem. The 80-character Serial_Key__c is unique without case sensitivity. Uniqueness applies to populated keys. Phase 2.2 must normalize serials, reject blanks and verify the sale, line, account and product match.

The administrator layouts show delivery status, delivery date and serial key as read-only. Layout settings restrict page edits. Administrator API access remains writable for stored fields. The warranty formula is read-only and evaluates TODAY() against an inclusive start and exclusive expiry. Missing dates return Not Registered.

## Implementation decisions

Use Lightning pages, standard conversion and native reporting. Screen flows guide delivery, coverage review and estimate approval. Validation rules enforce local field constraints. Use record-triggered Flow for simple lifecycle changes with explicit entry conditions.

Use bulkified Apex for transactional operations requiring row locks and cross-record checks.

- Lock the sale before confirming full delivery. Validate all equipment serials against line quantities and create the complete Asset set atomically. Reject conflicting retries and preserve the delivered lines.
- Lock affected Cases and spare parts in a consistent order. Verify repair authorization, deduplicate stable consumption keys and aggregate quantities by part. Reject insufficient stock. Commit usage and stock changes together or roll back both. Restrict direct balance edits and posted usage changes.

Use LWC only for an approved interaction that standard pages and Flow cannot support.

## Security and tests

Use least-privilege permission sets, record sharing and CRUD/FLS checks. Review Flow context. Enforce sharing and user-mode access or equivalent checks in Apex. Restrict estimate approval and stock adjustments to authorized staff.

Test restricted access, bulk operations, concurrent submissions, retries and rollback. Assert exact Asset counts, coverage boundaries, approval gates and stock balances. Monitor query, DML and CPU limits. Use Flow tests where supported, Apex assertions and Jest for any LWC. Reconcile reports with fictional source records.
