// Check the deployed rules in one transaction. Roll back successful writes too.
Map<String, PricebookEntry> prices = new Map<String, PricebookEntry>();
for (PricebookEntry entry : [
    SELECT Id, UnitPrice, Pricebook2Id, Product2.ProductCode FROM PricebookEntry
    WHERE Pricebook2.IsStandard = true AND Product2.ProductCode IN ('AC-100', 'SP-001') WITH USER_MODE
]) {
    prices.put(entry.Product2.ProductCode, entry);
}
PricebookEntry equipment = prices.get('AC-100');
PricebookEntry spare = prices.get('SP-001');
Savepoint beforeTest = Database.setSavepoint();
try {
    Account customer = new Account(Name='AssetCare sales verification');
    insert as user customer;
    Opportunity sale = new Opportunity(Name='AssetCare sales verification', AccountId=customer.Id,
        Pricebook2Id=equipment.Pricebook2Id, StageName='Prospecting', CloseDate=Date.today().addDays(30));
    insert as user sale;
    sale.StageName = 'Closed Won';
    Database.SaveResult emptySale = Database.update(sale, false, AccessLevel.USER_MODE);
    System.assert(!emptySale.isSuccess(), 'An empty sale must not close as won.');
    System.assertEquals('Add at least one equipment product before closing this opportunity as won.',
        emptySale.getErrors()[0].getMessage());

    List<OpportunityLineItem> lines = new List<OpportunityLineItem>{
        new OpportunityLineItem(OpportunityId=sale.Id, PricebookEntryId=equipment.Id, UnitPrice=equipment.UnitPrice, Quantity=2),
        new OpportunityLineItem(OpportunityId=sale.Id, PricebookEntryId=spare.Id, UnitPrice=spare.UnitPrice, Quantity=1),
        new OpportunityLineItem(OpportunityId=sale.Id, PricebookEntryId=equipment.Id, UnitPrice=equipment.UnitPrice, Quantity=1.5),
        new OpportunityLineItem(OpportunityId=sale.Id, PricebookEntryId=equipment.Id, UnitPrice=equipment.UnitPrice, Quantity=0),
        new OpportunityLineItem(OpportunityId=sale.Id, PricebookEntryId=equipment.Id, UnitPrice=equipment.UnitPrice, Quantity=-1)
    };
    List<Database.SaveResult> results = Database.insert(lines, false, AccessLevel.USER_MODE);
    System.assert(results[0].isSuccess(), 'Whole equipment quantity must save.');
    System.assert(!results[1].isSuccess(), 'Spare parts must fail.');
    System.assertEquals('Choose a product classified as Equipment. Spare parts and unclassified products cannot be sold on this opportunity.',
        results[1].getErrors()[0].getMessage());
    System.assert(!results[2].isSuccess(), 'Fractional units must fail.');
    System.assertEquals('Enter a positive whole number of equipment units.', results[2].getErrors()[0].getMessage());
    System.assert(!results[3].isSuccess() && !results[4].isSuccess(), 'Zero and negative units must fail.');
    update as user sale;
    Opportunity won = [SELECT IsWon, HasOpportunityLineItem FROM Opportunity WHERE Id = :sale.Id WITH USER_MODE];
    System.assert(won.IsWon && won.HasOpportunityLineItem, 'A populated sale must close as won.');
    System.assertEquals(0, [SELECT COUNT() FROM Asset WHERE AccountId = :customer.Id WITH USER_MODE]);
} finally {
    Database.rollback(beforeTest);
}
