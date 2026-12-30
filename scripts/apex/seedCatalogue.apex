// Run with sf apex run --file scripts/apex/seedCatalogue.apex --target-org AssetCareDev
System.assert(!UserInfo.isMultiCurrencyOrganization() && UserInfo.getDefaultCurrency() == 'USD',
    'Currency mismatch. This catalogue expects single-currency USD. Check prices before proceeding.');

List<Product2> products = new List<Product2>{
    new Product2(Name='Air Compressor AC-100', ProductCode='AC-100', Item_Type__c='Equipment',
        Warranty_Months__c=12, Stock_Quantity__c=0),
    new Product2(Name='Industrial Pump IP-200', ProductCode='IP-200', Item_Type__c='Equipment',
        Warranty_Months__c=12, Stock_Quantity__c=0),
    new Product2(Name='Power Generator PG-500', ProductCode='PG-500', Item_Type__c='Equipment',
        Warranty_Months__c=24, Stock_Quantity__c=0),
    new Product2(Name='Compressor Motor', ProductCode='SP-001', Item_Type__c='Spare Part',
        Warranty_Months__c=0, Stock_Quantity__c=10),
    new Product2(Name='Oil Filter', ProductCode='SP-002', Item_Type__c='Spare Part',
        Warranty_Months__c=0, Stock_Quantity__c=25),
    new Product2(Name='Pressure Valve', ProductCode='SP-003', Item_Type__c='Spare Part',
        Warranty_Months__c=0, Stock_Quantity__c=15)
};
Map<String, Decimal> prices = new Map<String, Decimal>{
    'AC-100'=>85000, 'IP-200'=>45000, 'PG-500'=>250000,
    'SP-001'=>8500, 'SP-002'=>750, 'SP-003'=>1200
};
Pricebook2 standardBook = [SELECT Id, IsActive FROM Pricebook2 WHERE IsStandard = true WITH USER_MODE FOR UPDATE];
Set<String> codes = prices.keySet();
Map<String, Id> existingIds = new Map<String, Id>();
for (Product2 existing : [SELECT Id, ProductCode FROM Product2 WHERE ProductCode IN :codes WITH USER_MODE]) {
    String code = existing.ProductCode.toUpperCase();
    System.assert(!existingIds.containsKey(code), 'Duplicate product code: ' + code);
    existingIds.put(code, existing.Id);
}
List<Product2> catalogue = new List<Product2>();
for (Product2 product : products) {
    Id existingId = existingIds.get(product.ProductCode);
    if (existingId == null) {
        product.IsActive = true;
        catalogue.add(product);
    } else {
        // Omit stock entirely on updates, even if a consumption commits during reseeding.
        catalogue.add(new Product2(Id=existingId, Name=product.Name, ProductCode=product.ProductCode,
            Item_Type__c=product.Item_Type__c, Warranty_Months__c=product.Warranty_Months__c, IsActive=true));
    }
}
upsert as user catalogue;

if (!standardBook.IsActive) {
    standardBook.IsActive = true;
    update as user standardBook;
}
Map<Id, Id> entryIds = new Map<Id, Id>();
for (PricebookEntry entry : [
    SELECT Id, Product2Id FROM PricebookEntry
    WHERE Pricebook2Id = :standardBook.Id AND Product2Id IN :catalogue WITH USER_MODE
]) {
    entryIds.put(entry.Product2Id, entry.Id);
}
List<PricebookEntry> entries = new List<PricebookEntry>();
for (Product2 product : catalogue) {
    PricebookEntry entry = new PricebookEntry(Id=entryIds.get(product.Id),
        UnitPrice=prices.get(product.ProductCode), IsActive=true);
    if (entry.Id == null) {
        entry.Product2Id = product.Id;
        entry.Pricebook2Id = standardBook.Id;
    }
    entries.add(entry);
}
upsert as user entries;
