public with sharing class SparePartConsumptionService {
    public class ConsumptionException extends Exception {}
    private static final Integer MAX_LINES = 200;
    private static Map<String, Spare_Part_Usage__c> pending = new Map<String, Spare_Part_Usage__c>();

    public static List<SparePartPreview> preview(Id caseId) {
        checkCase(caseId, false);
        List<SparePartPreview> parts = new List<SparePartPreview>();
        try {
            for (PricebookEntry entry : [
                SELECT Product2Id, Product2.Name, Product2.ProductCode, Product2.Stock_Quantity__c, UnitPrice
                FROM PricebookEntry
                WHERE Pricebook2.IsStandard = true AND Pricebook2.IsActive = true AND IsActive = true
                    AND Product2.IsActive = true AND Product2.Item_Type__c = 'Spare Part'
                    AND Product2.Stock_Quantity__c > 0
                WITH USER_MODE ORDER BY Product2.ProductCode, Product2Id
            ]) {
                SparePartPreview part = new SparePartPreview();
                part.productId = entry.Product2Id;
                part.name = entry.Product2.Name;
                part.code = entry.Product2.ProductCode;
                part.stock = entry.Product2.Stock_Quantity__c;
                part.unitPrice = entry.UnitPrice;
                parts.add(part);
            }
        } catch (QueryException ex) {
            throw new ConsumptionException('Check catalogue and standard price book access.');
        }
        return parts;
    }

    public static List<Id> consume(Id caseId, String requestId, List<SparePartLine> lines) {
        checkCase(caseId, true);
        if (String.isBlank(requestId) || requestId.trim().toUpperCase().length() > 80) {
            throw new ConsumptionException('Enter a request ID of up to 80 characters.');
        }
        String requestKey = requestId.trim().toUpperCase();
        Map<Id, Decimal> quantities = requestedQuantities(lines);
        if (!pending.isEmpty()) {
            throw new ConsumptionException('A consumption request is already being posted.');
        }
        try {
            Set<Id> productIds = quantities.keySet();
            Map<Id, Product2> products = new Map<Id, Product2>([
                SELECT Id, IsActive, Item_Type__c, Stock_Quantity__c FROM Product2
                WHERE Id IN :productIds WITH USER_MODE FOR UPDATE
            ]);
            if (products.size() != productIds.size()) {
                throw new ConsumptionException('One or more products are missing or unavailable.');
            }
            Map<Id, Decimal> prices = new Map<Id, Decimal>();
            for (PricebookEntry entry : [
                SELECT Product2Id, UnitPrice FROM PricebookEntry
                WHERE Product2Id IN :productIds AND IsActive = true
                    AND Pricebook2.IsStandard = true AND Pricebook2.IsActive = true
                WITH USER_MODE
            ]) {
                prices.put(entry.Product2Id, entry.UnitPrice);
            }
            List<Spare_Part_Usage__c> usage = new List<Spare_Part_Usage__c>();
            List<Product2> balances = new List<Product2>();
            List<Id> sortedIds = new List<Id>(productIds);
            sortedIds.sort();
            for (Id productId : sortedIds) {
                Product2 product = products.get(productId);
                Decimal quantity = quantities.get(productId);
                if (!product.IsActive || product.Item_Type__c != 'Spare Part') {
                    throw new ConsumptionException('Select active spare parts only.');
                }
                if (product.Stock_Quantity__c == null || product.Stock_Quantity__c < quantity) {
                    throw new ConsumptionException('Insufficient stock. Refresh the available quantities.');
                }
                Decimal price = prices.get(productId);
                if (price == null || price < 0 || price > 9999999999.99) {
                    throw new ConsumptionException('Check the active standard price for each part.');
                }
                // Every request reserves :1, even when a retry changes its case or product selection.
                usage.add(new Spare_Part_Usage__c(Case__c=caseId, Product__c=productId,
                    Quantity__c=quantity, Unit_Price__c=price, Request_Id__c=requestKey,
                    Consumption_Key__c=requestKey + ':' + (usage.size() + 1)));
                balances.add(new Product2(Id=productId, Stock_Quantity__c=product.Stock_Quantity__c - quantity));
            }
            return post(usage, balances);
        } catch (QueryException ex) {
            throw new ConsumptionException('Check inventory access or retry when the products are available.');
        }
    }

    private static Map<Id, Decimal> requestedQuantities(List<SparePartLine> lines) {
        if (lines == null || lines.isEmpty() || lines.size() > MAX_LINES) {
            throw new ConsumptionException('Provide 1 to 200 part lines.');
        }
        Map<Id, Decimal> quantities = new Map<Id, Decimal>();
        for (SparePartLine line : lines) {
            if (line == null || line.productId == null || line.productId.getSObjectType() != Product2.SObjectType) {
                throw new ConsumptionException('Select a product for every line.');
            }
            if (line.quantity == null || line.quantity <= 0 || line.quantity > 999999999 ||
                line.quantity != line.quantity.intValue()) {
                throw new ConsumptionException('Enter positive whole quantities within the stock limit.');
            }
            Decimal previous = quantities.containsKey(line.productId) ? quantities.get(line.productId) : 0;
            quantities.put(line.productId, previous + line.quantity);
        }
        return quantities;
    }

    private static void checkCase(Id caseId, Boolean lockCase) {
        if (!FeatureManagement.checkPermission('Consume_AssetCare_Spare_Parts')) {
            throw new ConsumptionException('Ask an administrator for AssetCare Spare Part Consumption access.');
        }
        if (!Case.SObjectType.getDescribe().isUpdateable() ||
            !Spare_Part_Usage__c.SObjectType.getDescribe().isCreateable() ||
            !Spare_Part_Usage__c.Case__c.getDescribe().isCreateable() ||
            !Spare_Part_Usage__c.Product__c.getDescribe().isCreateable() ||
            !Spare_Part_Usage__c.Quantity__c.getDescribe().isCreateable()) {
            throw new ConsumptionException('Check case edit and usage creation permissions.');
        }
        for (Schema.SObjectField field : new List<Schema.SObjectField>{
            Spare_Part_Usage__c.Request_Id__c, Spare_Part_Usage__c.Consumption_Key__c,
            Spare_Part_Usage__c.Unit_Price__c, Product2.Stock_Quantity__c, Case.Total_Parts_Cost__c
        }) {
            if (!field.getDescribe().isAccessible()) {
                throw new ConsumptionException('Check read access to inventory and usage fields.');
            }
        }
        if (caseId == null || caseId.getSObjectType() != Case.SObjectType) {
            throw new ConsumptionException('Select a repair case.');
        }
        List<Case> tickets;
        try {
            String query = 'SELECT Id, Status, RecordType.DeveloperName, Assigned_Technician__c, Assigned_At__c ' +
                'FROM Case WHERE Id = :caseId';
            if (lockCase) {
                query += ' FOR UPDATE';
            }
            tickets = Database.queryWithBinds(query, new Map<String, Object>{'caseId'=>caseId}, AccessLevel.USER_MODE);
        } catch (QueryException ex) {
            throw new ConsumptionException('Check case access or retry when the case is available.');
        }
        if (tickets.isEmpty()) {
            throw new ConsumptionException('The case is missing or unavailable.');
        }
        List<UserRecordAccess> access = [
            SELECT RecordId, HasEditAccess FROM UserRecordAccess
            WHERE UserId = :UserInfo.getUserId() AND RecordId = :caseId
        ];
        if (access.isEmpty() || !access[0].HasEditAccess) {
            throw new ConsumptionException('You need edit access to this case.');
        }
        Case ticket = tickets[0];
        if (ticket.RecordType?.DeveloperName != 'Equipment_Service' || ticket.Status != 'In Repair' ||
            ticket.Assigned_Technician__c == null || ticket.Assigned_At__c == null) {
            throw new ConsumptionException('Select an assigned Equipment Service case in In Repair status.');
        }
    }

    private static Case expectedCost;

    public static void guardCosts(List<Case> tickets, Map<Id, Case> previous) {
        for (Case ticket : tickets) {
            Decimal total = ticket.Total_Parts_Cost__c;
            if (previous == null ? total == null || total == 0 : total == previous.get(ticket.Id).Total_Parts_Cost__c) {
                continue;
            }
            if (expectedCost != null && expectedCost.Id == ticket.Id && expectedCost.Total_Parts_Cost__c == total) {
                expectedCost = null;
            } else {
                ticket.addError('Total Parts Cost is calculated from posted spare parts usage.');
            }
        }
    }

    // Include every posted line, even when the caller cannot see another operator's usage.
    private without sharing class UsageTotals {
        Decimal sumForCase(Id caseId) {
            AggregateResult result = [
                SELECT SUM(Line_Total__c) amount FROM Spare_Part_Usage__c WHERE Case__c = :caseId
            ];
            Decimal amount = (Decimal)result.get('amount');
            return amount == null ? 0 : amount;
        }
    }

    public static void backfillRepairCost(Id caseId) {
        checkCase(caseId, true);
        writeCost(caseId);
    }

    private static void writeCost(Id caseId) {
        Decimal amount = new UsageTotals().sumForCase(caseId);
        expectedCost = new Case(Id=caseId, Total_Parts_Cost__c=amount);
        try {
            update as system expectedCost;
        } finally {
            expectedCost = null;
        }
    }

    @TestVisible
    private static List<Id> post(List<Spare_Part_Usage__c> usage, List<Product2> balances) {
        Savepoint beforePost = Database.setSavepoint();
        try {
            for (Spare_Part_Usage__c line : usage) {
                pending.put(line.Consumption_Key__c, line);
            }
            // Usage inputs were checked above. Price, keys and stock are controlled system writes.
            insert as system usage;
            writeCost(usage[0].Case__c);
            update as system balances;
            List<Id> ids = new List<Id>();
            for (Spare_Part_Usage__c line : usage) {
                ids.add(line.Id);
            }
            return ids;
        } catch (DmlException ex) {
            Database.rollback(beforePost);
            if (ex.getDmlType(0) == StatusCode.DUPLICATE_VALUE) {
                throw new ConsumptionException('This request ID has already been used. Check existing usage.');
            }
            throw new ConsumptionException('Consumption rolled back. Check the parts, stock and case before retrying.');
        } finally {
            pending.clear();
        }
    }

    public static void guardUsage(List<Spare_Part_Usage__c> records, Boolean inserting) {
        for (Spare_Part_Usage__c line : records) {
            if (!inserting) {
                line.addError('Posted usage cannot be edited or deleted in V1.');
                continue;
            }
            Spare_Part_Usage__c expected = pending.remove(line.Consumption_Key__c);
            if (expected == null || line.Case__c != expected.Case__c || line.Product__c != expected.Product__c ||
                line.Quantity__c != expected.Quantity__c || line.Unit_Price__c != expected.Unit_Price__c ||
                line.Request_Id__c != expected.Request_Id__c) {
                line.addError('Use the spare part consumption service to post usage.');
            }
        }
    }
}
