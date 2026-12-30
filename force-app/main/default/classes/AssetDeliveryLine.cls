public with sharing class AssetDeliveryLine {
    @AuraEnabled public Id lineId { get; set; }
    @AuraEnabled public List<String> serialNumbers { get; set; }
}
