public with sharing class AssetDeliveryService {
    public class DeliveryException extends Exception {}
    private static final Integer MAX_UNITS = 200;
    private static Map<String, Asset> registering = new Map<String, Asset>();
    private static Id confirmingId;
    private static Date confirmingDate;

    public static AssetDeliveryPreview preview(Id opportunityId) {
        checkPermissions();
        Opportunity sale = loadSale(opportunityId, false);
        AssetDeliveryPreview result = new AssetDeliveryPreview();
        result.opportunityName = sale.Name;
        result.customerName = sale.Account == null ? null : sale.Account.Name;
        result.stage = sale.StageName;
        result.deliveryStatus = String.isBlank(sale.Delivery_Status__c) ? 'Pending' : sale.Delivery_Status__c;
        result.today = Date.today();
        result.lines = loadLines(sale.Id);
        result.unitCount = 0;
        for (OpportunityLineItem line : result.lines) {
            result.unitCount += line.Quantity;
        }
        if (result.lines.size() > MAX_UNITS) {
            // A bounded preview cannot show all lines, so obtain the complete count separately.
            AggregateResult totals = [
                SELECT SUM(Quantity) units FROM OpportunityLineItem WHERE OpportunityId = :sale.Id WITH USER_MODE
            ];
            result.unitCount = (Decimal)totals.get('units');
        }
        try {
            validateSale(sale);
            validateLines(result.lines);
        } catch (DeliveryException ex) {
            result.blocker = ex.getMessage();
        }
        return result;
    }

    public static AssetDeliveryResult confirm(AssetDeliveryRequest request) {
        checkPermissions();
        if (request == null || request.opportunityId == null ||
            request.opportunityId.getSObjectType() != Opportunity.SObjectType) {
            throw new DeliveryException('Select an opportunity.');
        }
        if (request.deliveryDate == null || request.deliveryDate > Date.today()) {
            throw new DeliveryException('Enter a delivery date on or before today.');
        }
        if (request.lines == null || request.lines.isEmpty() || request.lines.size() > MAX_UNITS) {
            throw new DeliveryException('Submit all sales lines for a delivery of 1 to 200 units.');
        }
        if (confirmingId != null || !registering.isEmpty()) {
            throw new DeliveryException('A delivery is already being processed.');
        }
        try {
            Opportunity sale = loadSale(request.opportunityId, true);
            validateSale(sale);
            List<OpportunityLineItem> sold = loadLines(sale.Id);
            validateLines(sold);
            List<Asset> units = prepareUnits(sale, request, sold);
            return saveDelivery(sale.Id, request.deliveryDate, units);
        } catch (QueryException ex) {
            throw new DeliveryException('Check sales and product access, or retry if the sale is busy.');
        }
    }

    private static void checkPermissions() {
        if (!FeatureManagement.checkPermission('Confirm_Asset_Delivery')) {
            throw new DeliveryException('Ask an administrator for the AssetCare Delivery permission set.');
        }
        if (!Opportunity.SObjectType.getDescribe().isUpdateable() ||
            !Asset.SObjectType.getDescribe().isCreateable()) {
            throw new DeliveryException('Delivery requires opportunity edit and asset create access.');
        }
        for (Schema.SObjectField field : new List<Schema.SObjectField>{
            Asset.Name, Asset.AccountId, Asset.Product2Id, Asset.SerialNumber,
            Asset.Quantity, Asset.PurchaseDate, Asset.Status
        }) {
            if (!field.getDescribe().isCreateable()) {
                throw new DeliveryException('Check create access to standard asset fields.');
            }
        }
        // Managed fields are written only by this service and the serial trigger.
        for (Schema.SObjectField field : new List<Schema.SObjectField>{
            Asset.Sales_Opportunity__c, Asset.Sales_Line__c, Asset.Serial_Key__c,
            Asset.Warranty_Start_Date__c, Asset.Warranty_End_Date__c
        }) {
            if (!field.getDescribe().isAccessible()) {
                throw new DeliveryException('Check read access to delivery and registration fields.');
            }
        }
    }

    private static Opportunity loadSale(Id saleId, Boolean lockForDelivery) {
        if (saleId == null || saleId.getSObjectType() != Opportunity.SObjectType) {
            throw new DeliveryException('Select an opportunity.');
        }
        List<Opportunity> sales;
        if (lockForDelivery) {
            sales = [
                SELECT Id, AccountId, StageName, CloseDate, Delivery_Status__c, Delivery_Date__c
                FROM Opportunity WHERE Id = :saleId WITH USER_MODE FOR UPDATE
            ];
        } else {
            sales = [
                SELECT Id, Name, AccountId, Account.Name, StageName, Delivery_Status__c, Delivery_Date__c
                FROM Opportunity WHERE Id = :saleId WITH USER_MODE
            ];
        }
        if (sales.isEmpty()) {
            throw new DeliveryException('The opportunity is missing or unavailable.');
        }
        List<UserRecordAccess> access = [
            SELECT RecordId, HasEditAccess FROM UserRecordAccess
            WHERE UserId = :UserInfo.getUserId() AND RecordId = :saleId
        ];
        if (access.isEmpty() || !access[0].HasEditAccess) {
            throw new DeliveryException('You need edit access to this opportunity.');
        }
        return sales[0];
    }

    private static void validateSale(Opportunity sale) {
        if (sale.StageName != 'Closed Won' || sale.AccountId == null) {
            throw new DeliveryException('Select a Closed Won opportunity with a customer account.');
        }
        if ((!String.isBlank(sale.Delivery_Status__c) && sale.Delivery_Status__c != 'Pending') ||
            sale.Delivery_Date__c != null) {
            throw new DeliveryException('Delivery is already confirmed or the delivery state is inconsistent.');
        }
    }

    private static List<OpportunityLineItem> loadLines(Id saleId) {
        return [
            SELECT Id, Quantity, Product2Id, Product2.Name, Product2.ProductCode,
                Product2.Item_Type__c, Product2.Warranty_Months__c
            FROM OpportunityLineItem WHERE OpportunityId = :saleId WITH USER_MODE
            ORDER BY CreatedDate, Id LIMIT 201
        ];
    }

    private static void validateLines(List<OpportunityLineItem> sold) {
        if (sold.isEmpty()) {
            throw new DeliveryException('Add equipment products before confirming delivery.');
        }
        if (sold.size() > MAX_UNITS) {
            throw new DeliveryException('V1 supports at most 200 units per delivery.');
        }
        Integer totalUnits = 0;
        for (OpportunityLineItem line : sold) {
            if (line.Product2 == null || line.Product2.Item_Type__c != 'Equipment') {
                throw new DeliveryException('Every sales line must be classified as Equipment.');
            }
            if (line.Quantity == null || line.Quantity <= 0 || line.Quantity != line.Quantity.intValue()) {
                throw new DeliveryException('Each sold quantity must be a positive whole number.');
            }
            if (totalUnits + line.Quantity > MAX_UNITS) {
                throw new DeliveryException('V1 supports at most 200 units per delivery.');
            }
            totalUnits += line.Quantity.intValue();
            Decimal months = line.Product2.Warranty_Months__c;
            if (months == null || months <= 0 || months > 999 || months != months.intValue()) {
                throw new DeliveryException('Set a valid equipment warranty of 1 to 999 months.');
            }
        }
    }

    private static List<Asset> prepareUnits(Opportunity sale, AssetDeliveryRequest request,
        List<OpportunityLineItem> sold) {
        Map<Id, List<String>> submitted = new Map<Id, List<String>>();
        for (AssetDeliveryLine line : request.lines) {
            if (line == null || line.lineId == null || submitted.containsKey(line.lineId)) {
                throw new DeliveryException('Provide each sales line exactly once.');
            }
            submitted.put(line.lineId, line.serialNumbers);
        }
        if (submitted.size() != sold.size()) {
            throw new DeliveryException('Include every sales line from this opportunity.');
        }
        List<Asset> units = new List<Asset>();
        Set<String> keys = new Set<String>();
        for (OpportunityLineItem line : sold) {
            if (!submitted.containsKey(line.Id)) {
                throw new DeliveryException('Use only sales lines from this opportunity.');
            }
            List<String> serials = submitted.get(line.Id);
            if (serials == null || serials.size() != line.Quantity) {
                throw new DeliveryException('Provide one serial number per sold unit on each line.');
            }
            Decimal months = line.Product2.Warranty_Months__c;
            Date expiry = request.deliveryDate.addMonths(months.intValue());
            for (String serial : serials) {
                String key = AssetDeliveryGuard.normalize(serial);
                if (String.isBlank(key) || key.length() > 80 || serial.trim().length() > 80) {
                    throw new DeliveryException('Enter a nonblank serial of at most 80 characters.');
                }
                if (!keys.add(key)) {
                    throw new DeliveryException('Each serial number must be unique within the delivery.');
                }
                units.add(new Asset(
                    Name = line.Product2.Name, AccountId = sale.AccountId, Product2Id = line.Product2Id,
                    SerialNumber = serial.trim(), Quantity = 1, PurchaseDate = sale.CloseDate,
                    Status = 'Registered', Sales_Opportunity__c = sale.Id, Sales_Line__c = line.Id,
                    Warranty_Start_Date__c = request.deliveryDate, Warranty_End_Date__c = expiry
                ));
            }
        }
        return units;
    }

    private static AssetDeliveryResult saveDelivery(Id saleId, Date deliveredOn, List<Asset> units) {
        Savepoint beforeDelivery = Database.setSavepoint();
        try {
            for (Asset unit : units) {
                registering.put(AssetDeliveryGuard.normalize(unit.SerialNumber), unit);
            }
            // Standard field CRUD/FLS and sale edit access were checked above.
            // Only the validated registration snapshots and delivery state bypass write FLS.
            insert as system units;
            registering.clear();
            confirmingId = saleId;
            confirmingDate = deliveredOn;
            update as system new Opportunity(Id = saleId, Delivery_Status__c = 'Delivered',
                Delivery_Date__c = deliveredOn);
            AssetDeliveryResult result = new AssetDeliveryResult();
            result.opportunityId = saleId;
            result.deliveryDate = deliveredOn;
            result.assetIds = new List<Id>();
            for (Asset unit : units) {
                result.assetIds.add(unit.Id);
            }
            return result;
        } catch (Exception ex) {
            Database.rollback(beforeDelivery);
            if (ex instanceof DmlException &&
                ((DmlException)ex).getDmlType(0) == StatusCode.DUPLICATE_VALUE) {
                throw new DeliveryException('A serial number is already registered. Check all serials.');
            }
            throw new DeliveryException('Delivery was rolled back. Check serials, sales data and access before retrying.');
        } finally {
            registering.clear();
            confirmingId = null;
            confirmingDate = null;
        }
    }

    // Only the exact, pending service writes can pass the trigger guards.
    public static Boolean allowRegistration(Asset unit) {
        Asset expected = registering.remove(unit.Serial_Key__c);
        return expected != null && expected.AccountId == unit.AccountId &&
            expected.Product2Id == unit.Product2Id && expected.Sales_Opportunity__c == unit.Sales_Opportunity__c &&
            expected.Sales_Line__c == unit.Sales_Line__c && expected.Quantity == unit.Quantity &&
            expected.PurchaseDate == unit.PurchaseDate && expected.Warranty_Start_Date__c == unit.Warranty_Start_Date__c &&
            expected.Warranty_End_Date__c == unit.Warranty_End_Date__c;
    }

    public static Boolean allowConfirmation(Opportunity sale) {
        if (sale.Id != confirmingId || sale.Delivery_Status__c != 'Delivered' ||
            sale.Delivery_Date__c != confirmingDate) {
            return false;
        }
        confirmingId = null;
        confirmingDate = null;
        return true;
    }
}
