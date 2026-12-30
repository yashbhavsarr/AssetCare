public with sharing class SparePartLine {
    @AuraEnabled public Id productId { get; set; }
    @AuraEnabled public Decimal quantity { get; set; }
}
