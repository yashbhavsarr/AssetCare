# V1 requirements

| Actor | Required workflow |
| --- | --- |
| Sales representative | Maintain equipment and spare parts in Product2. Convert a Lead to Account, Contact and Opportunity. Add only equipment in positive whole quantities. Closed Won requires at least one product and creates no Assets. |
| Registration staff | Use Confirm Delivery in desktop Lightning Experience to review the sale and enter one serial per unit. Confirm a full won sale in one transaction of at most 200 units. Register each Asset with a globally unique serial and its originating line. Reject partial deliveries, corrections and returns. |
| Registration staff | Activate one warranty period on the Asset. Coverage includes the start date and excludes the expiry date. Renewals are excluded. |
| Service agent | Use Register Complaint on a registered equipment Asset. Select a contact from its customer account and enter the complaint, origin, priority, fault and report date. The date cannot be in the future. The new Equipment Service Case shows the coverage decision. Uncovered repairs require customer estimate approval before work or parts consumption. |
| Service agent | Authorize covered repairs or record a positive estimate and the customer's dated decision, method and evidence for uncovered repairs. Investigate pending coverage first. |
| Coordinator | Assign an active, available technician with matching specialization and spare capacity to an authorized Case ready for assignment. The daily SLA check flags overdue assignments once for the Case owner. |
| Technician and service staff | The technician supplies diagnosis, work performed and parts used. Licensed staff record these details on the Case and its usage entries. |
| Service agent | Close completed repairs only after recording the outcome and parts usage or confirming no parts were needed. |
| Service manager | Report on case volume, coverage, resolution time and consumption by product and period. |
| Administrator | Manage permissions, technician records, catalogue and opening stock for one warehouse. |

Each consumption event must reduce stock exactly once. Reject insufficient stock and preserve both the balance and usage history on failure. Protect customer data through sharing and field permissions. Support bulk operations within Developer Edition limits and use fictional data only.

V1 excludes partial delivery, warranty renewal, separate Work Orders, Field Service, multiple warehouses, payment, billing, paid add-ons, paid services and external integrations.
