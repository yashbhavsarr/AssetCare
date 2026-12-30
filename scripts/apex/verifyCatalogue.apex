// Exercise defaults and validation without retaining any test records.
List<Product2> cases = new List<Product2>{
    new Product2(Name='Valid equipment', Item_Type__c='Equipment', Warranty_Months__c=1),
    new Product2(Name='Valid spare', Item_Type__c='Spare Part'),
    new Product2(Name='Zero warranty', Item_Type__c='Equipment', Warranty_Months__c=0),
    new Product2(Name='Negative warranty', Item_Type__c='Equipment', Warranty_Months__c=-1),
    new Product2(Name='Negative stock', Item_Type__c='Spare Part', Stock_Quantity__c=-1),
    new Product2(Name='Spare warranty', Item_Type__c='Spare Part', Warranty_Months__c=1)
};
List<String> expected = new List<String>{
    'Enter at least one warranty month for equipment.',
    'Enter at least one warranty month for equipment.',
    'Stock quantity must be zero or greater.',
    'Set warranty months to zero for spare parts.'
};
Savepoint beforeTest = Database.setSavepoint();
try {
    List<Database.SaveResult> results = Database.insert(cases, false, AccessLevel.USER_MODE);
    System.assert(results[0].isSuccess() && results[1].isSuccess(), 'Valid products must save.');
    Id spareId = results[1].getId();
    Product2 spare = [SELECT Warranty_Months__c, Stock_Quantity__c FROM Product2 WHERE Id = :spareId WITH USER_MODE];
    System.assertEquals(0, spare.Warranty_Months__c);
    System.assertEquals(0, spare.Stock_Quantity__c);
    for (Integer i = 0; i < expected.size(); i++) {
        Database.SaveResult result = results[i + 2];
        System.assert(!result.isSuccess(), cases[i + 2].Name);
        Database.Error failure = result.getErrors()[0];
        System.assertEquals(StatusCode.FIELD_CUSTOM_VALIDATION_EXCEPTION, failure.getStatusCode());
        System.assertEquals(expected[i], failure.getMessage());
    }
} finally {
    Database.rollback(beforeTest);
}
