trigger SalesLineDeliveryTrigger on OpportunityLineItem (before insert, before update, before delete) {
    AssetDeliveryGuard.checkLines(Trigger.isDelete ? Trigger.old : Trigger.new, Trigger.oldMap);
}
