trigger OpportunityDeliveryTrigger on Opportunity (before insert, before update, before delete) {
    AssetDeliveryGuard.checkSales(Trigger.isDelete ? Trigger.old : Trigger.new, Trigger.oldMap, Trigger.isDelete);
}
