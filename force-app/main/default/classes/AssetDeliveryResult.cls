public with sharing class AssetDeliveryResult {
    @AuraEnabled public Id opportunityId { get; set; }
    @AuraEnabled public Date deliveryDate { get; set; }
    @AuraEnabled public List<Id> assetIds { get; set; }
}
