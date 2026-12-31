# V1 data model

The business model is final. Custom API names and types are proposed for implementation. Phase 0.9 created no metadata. Each object has an Id. The standard fields below were inspected in AssetCareDev.

## Standard objects and fields

| Object | Fields and types | Responsibility |
| --- | --- | --- |
| Lead | Company, LastName (Text), Status (Picklist), IsConverted (Checkbox), ConvertedAccountId, ConvertedContactId, ConvertedOpportunityId (references) | Preserve conversion links. |
| Account, Contact | Account.Name, Contact.LastName (Text), Contact.AccountId (Lookup → Account) | Customer and contact. |
| Product2 | Name, ProductCode (Text), Family (Picklist), IsActive (Checkbox) | Equipment families match technician specializations. |
| Pricebook2, PricebookEntry | Pricebook2.Name (Text), PricebookEntry.Pricebook2Id, Product2Id (references), UnitPrice (Currency), IsActive (Checkbox) | Price each product in a price book. |
| Opportunity | Name (Text), AccountId, Pricebook2Id (references), StageName (Picklist), IsWon, HasOpportunityLineItem (Checkboxes), CloseDate (Date) | A won sale requires at least one product. |
| OpportunityLineItem | OpportunityId, PricebookEntryId, Product2Id (references), Quantity (Number, scale 2), UnitPrice (Currency) | Only products classified as Equipment in positive whole units. Prices use USD. |
| Asset | Name, SerialNumber (Text, serial length 80), AccountId, ContactId, Product2Id (references), Quantity (Number), PurchaseDate (Date), Status (Picklist) | One registered unit with Quantity = 1. Match the sale account and line product. |
| Case | AccountId, ContactId, AssetId (references), OwnerId (User or queue), Subject (Text), Description (Long Text), Status (Picklist), CaseNumber (Auto Number), CreatedDate, ClosedDate (Date/Time), IsClosed (Checkbox) | Complaint through closure. Match customer and Asset. |

## Standard object extensions

Phases 1.2, 2.1 and 3.1 deployed the catalogue, delivery, Asset and Case intake fields. Later service extensions remain proposed.

| Object | API names and types | Constraints |
| --- | --- | --- |
| Product2 | Item_Type__c (restricted Picklist, Equipment or Spare Part), Warranty_Months__c (Number 3,0), Stock_Quantity__c (Number 9,0) | Both numbers default to zero. Equipment requires positive warranty months. Spare parts require zero warranty months. Single-warehouse stock cannot be negative. |
| Product2 | Reorder_Level__c (Number 9,0, default 0), Stock_Status__c (Text formula) | Zero stock is Out of Stock. Positive balances at or below the threshold are Low Stock. Higher balances are In Stock. Equipment has no stock status. |
| Opportunity | Delivery_Status__c (restricted Picklist, Pending by default or Delivered), Delivery_Date__c (Date) | Delivered requires Closed Won and a delivery date. The default applies to new records. Existing records can have blank status. DeliveryInstallationStatus__c is separate. |
| Asset | Sales_Opportunity__c (Lookup → Opportunity), Sales_Line__c (Lookup → OpportunityLineItem), Serial_Key__c (Text 80, unique, case-insensitive) | The service links the originating sale and line. The trigger derives the key from trimmed, uppercase SerialNumber on every insert and update. All Assets require a serial. |
| Asset | Warranty_Start_Date__c, Warranty_End_Date__c (Date), Warranty_Status__c (Formula, Text) | Expiry must follow start when both dates exist. Missing either date yields Not Registered. Before start the status is Not Started. From start through the day before expiry it is Active. On and after expiry it is Expired. |
| Case | Reported_On__c (Date, defaults to TODAY()), Fault_Category__c (restricted Picklist, Unknown, Manufacturing Defect, Accidental Damage, Misuse, Normal Wear) | Equipment Service requires a report date on or before today. Fault Category defaults to Unknown. |
| Case | Warranty_Eligibility__c (restricted Picklist, Pending Review, Covered, Not Covered), Warranty_Reason__c (Text 255) | The before-save Flow derives both values from the report date, warranty dates and fault. Pending Review is the default. The layout displays both fields as read-only. |
| Case | Assigned_Technician__c (Lookup → Technician__c), Assigned_At__c (DateTime) | The assignment service writes both fields once. Both track history. |
| Case | Repair_Estimate__c (Currency 12,2), Customer_Approval_Status__c (restricted Picklist), Customer_Approval_Date__c (Date), Approval_Method__c (restricted Picklist), Approval_Notes__c (Long Text Area) | Default Not Requested. Covered repairs use Not Required. Uncovered repairs require a positive estimate, then Pending and Approved or Declined. Record the decision date, Email, Phone or In Person method and evidence notes. |
| Case | Assignment_Ready_At__c, Assignment_Due_At__c, Assignment_Escalated_At__c (DateTime) | The first two timestamps capture readiness and the original deadline. The third records escalation. All three are system-managed. |
| Case | Repair_Started_At__c, Repair_Completed_At__c (DateTime), Repair_Notes__c (Long Text Area) | The system stamps each transition once. Completion requires notes. |
| Case | Total_Parts_Cost__c (Currency 16,2, default 0), Customer_Charge__c (Currency formula) | Posted line totals sum into a protected Case field. Authorized coverage gives zero charge. Approved uncovered work uses the estimate. Other charges are blank. |

The Equipment_Service record type uses the AssetCare Service support process. AccountId, ContactId and AssetId are required. Both the Contact and Asset must belong to the selected Account. New is the default status. Closed and Cancelled end the Case.

## Custom objects

| Object | Fields | Constraints |
| --- | --- | --- |
| Technician__c | Name (Text), Technician_Code__c (Text 20, unique external ID), Specialization__c (required restricted Picklist), Active__c and Available__c (Checkbox, default true), Max_Concurrent_Cases__c (Number 2,0, default 3) | Deployed. Capacity must be 1–10. One technician can serve many Cases without a login. |
| Spare_Part_Usage__c | Name (Auto Number), Case__c and Product__c (required lookups), Quantity__c (Number 9,0), Unit_Price__c (Currency 12,2), Line_Total__c (Currency formula), Request_Id__c (Text 80), Consumption_Key__c (unique Text 100) | Immutable line per product in a request. CreatedDate records posting time. Product2 requires a validation rule and deletion guard because Salesforce rejects restricted deletion on this lookup. |

One sales line can produce many Assets. Each Asset can have many Cases. Each Case can have many usage entries. Preserve referenced sales lines and posted usage for audit.

Each delivery creates one Registered Asset per unit, up to 200 units across all lines. PurchaseDate copies the Opportunity close date. Warranty start is the actual delivery date. Exclusive expiry uses `deliveryDate.addMonths(Warranty_Months__c)` with Salesforce month-end handling. Later catalogue changes leave the snapshot intact.
