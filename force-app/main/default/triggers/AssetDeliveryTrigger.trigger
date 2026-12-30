trigger AssetDeliveryTrigger on Asset (before insert, before update, before delete) {
    AssetDeliveryGuard.checkAssets(Trigger.isDelete ? Trigger.old : Trigger.new, Trigger.oldMap, Trigger.isDelete);
}
