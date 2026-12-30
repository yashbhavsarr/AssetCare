public with sharing class AssetDeliveryPreview {
    @AuraEnabled public String opportunityName { get; set; }
    @AuraEnabled public String customerName { get; set; }
    @AuraEnabled public String stage { get; set; }
    @AuraEnabled public String deliveryStatus { get; set; }
    @AuraEnabled public Date today { get; set; }
    @AuraEnabled public Decimal unitCount { get; set; }
    @AuraEnabled public List<OpportunityLineItem> lines { get; set; }
    @AuraEnabled public String blocker { get; set; }
}
