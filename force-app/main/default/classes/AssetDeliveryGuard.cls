// Trigger-only checks must see the parent delivery state even when the caller cannot.
// This class exposes no records and performs no DML.
public without sharing class AssetDeliveryGuard {
    public static String normalize(String serial) {
        return String.isBlank(serial) ? null : serial.trim().toUpperCase();
    }

    public static void checkAssets(List<Asset> records, Map<Id, Asset> previous, Boolean deleting) {
        for (Asset unit : records) {
            Asset oldUnit = previous == null ? null : previous.get(unit.Id);
            if (deleting) {
                if (registered(unit)) {
                    unit.addError('Registered assets cannot be deleted in V1.');
                }
                continue;
            }
            unit.Serial_Key__c = normalize(unit.SerialNumber);
            if (unit.Serial_Key__c == null || unit.Serial_Key__c.length() > 80) {
                unit.addError('Enter a nonblank serial number of at most 80 characters.');
            } else if (oldUnit != null && registered(oldUnit)) {
                if (changedSnapshot(unit, oldUnit)) {
                    unit.addError('Registered asset identity, sales references and warranty dates are fixed.');
                }
            } else if (registered(unit) && (oldUnit != null || !AssetDeliveryService.allowRegistration(unit))) {
                unit.addError('Use delivery confirmation to register assets against a sale.');
            }
        }
    }

    private static Boolean registered(Asset unit) {
        return unit.Sales_Opportunity__c != null || unit.Sales_Line__c != null;
    }

    private static Boolean changedSnapshot(Asset unit, Asset oldUnit) {
        return unit.AccountId != oldUnit.AccountId || unit.Product2Id != oldUnit.Product2Id ||
            unit.Serial_Key__c != oldUnit.Serial_Key__c || unit.Quantity != oldUnit.Quantity ||
            unit.PurchaseDate != oldUnit.PurchaseDate || unit.Sales_Opportunity__c != oldUnit.Sales_Opportunity__c ||
            unit.Sales_Line__c != oldUnit.Sales_Line__c || unit.Warranty_Start_Date__c != oldUnit.Warranty_Start_Date__c ||
            unit.Warranty_End_Date__c != oldUnit.Warranty_End_Date__c;
    }

    public static void checkSales(List<Opportunity> records, Map<Id, Opportunity> previous, Boolean deleting) {
        for (Opportunity sale : records) {
            Opportunity oldSale = previous == null ? null : previous.get(sale.Id);
            if (deleting) {
                if (sale.Delivery_Status__c == 'Delivered') {
                    sale.addError('Delivered opportunities cannot be deleted.');
                }
            } else if (oldSale == null) {
                if (sale.Delivery_Status__c == 'Delivered' || sale.Delivery_Date__c != null) {
                    sale.addError('Create the sale before confirming delivery.');
                }
            } else if (oldSale.Delivery_Status__c == 'Delivered') {
                if (sale.Delivery_Status__c != oldSale.Delivery_Status__c ||
                    sale.Delivery_Date__c != oldSale.Delivery_Date__c || sale.AccountId != oldSale.AccountId ||
                    sale.StageName != oldSale.StageName || sale.CloseDate != oldSale.CloseDate) {
                    sale.addError('The delivered sale and its delivery details are fixed.');
                }
            } else if ((sale.Delivery_Status__c != oldSale.Delivery_Status__c ||
                sale.Delivery_Date__c != oldSale.Delivery_Date__c) && !AssetDeliveryService.allowConfirmation(sale)) {
                sale.addError('Use delivery confirmation to change delivery details.');
            }
        }
    }

    public static void checkLines(List<OpportunityLineItem> records, Map<Id, OpportunityLineItem> previous) {
        Set<Id> sales = new Set<Id>();
        for (OpportunityLineItem line : records) {
            sales.add(line.OpportunityId);
            if (previous != null) {
                sales.add(previous.get(line.Id).OpportunityId);
            }
        }
        Set<Id> delivered = new Set<Id>();
        // Serialize line edits against the same parent lock used by confirm().
        for (Opportunity sale : [SELECT Id, Delivery_Status__c FROM Opportunity WHERE Id IN :sales FOR UPDATE]) {
            if (sale.Delivery_Status__c == 'Delivered') {
                delivered.add(sale.Id);
            }
        }
        for (OpportunityLineItem line : records) {
            if (delivered.contains(line.OpportunityId) ||
                (previous != null && delivered.contains(previous.get(line.Id).OpportunityId))) {
                line.addError('Sales lines cannot be added, changed or deleted after delivery.');
            }
        }
    }
}
