public with sharing class AssetDeliveryRequest {
    @AuraEnabled public Id opportunityId { get; set; }
    @AuraEnabled public Date deliveryDate { get; set; }
    @AuraEnabled public List<AssetDeliveryLine> lines { get; set; }
}
