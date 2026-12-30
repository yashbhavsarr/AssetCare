trigger SparePartProductTrigger on Product2 (before delete) {
    // Product2 lookups cannot restrict deletion. Check all usage, including hidden rows.
    for (AggregateResult row : [
        SELECT Product__c part FROM Spare_Part_Usage__c
        WHERE Product__c IN :Trigger.oldMap.keySet() GROUP BY Product__c
    ]) {
        Trigger.oldMap.get((Id)row.get('part')).addError('Products referenced by posted spare part usage cannot be deleted.');
    }
}
