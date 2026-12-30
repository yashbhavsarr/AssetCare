trigger SparePartUsageTrigger on Spare_Part_Usage__c (before insert, before update, before delete) {
    SparePartConsumptionService.guardUsage(Trigger.isDelete ? Trigger.old : Trigger.new, Trigger.isInsert);
}
