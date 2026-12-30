public with sharing class SparePartPreview {
    @AuraEnabled public Id productId { get; set; }
    @AuraEnabled public String name { get; set; }
    @AuraEnabled public String code { get; set; }
    @AuraEnabled public Decimal stock { get; set; }
    @AuraEnabled public Decimal unitPrice { get; set; }
}
