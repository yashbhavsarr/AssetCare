trigger TechnicianAssignmentTrigger on Case (before insert, before update) {
    TechnicianAssignmentService.guardAssignments(Trigger.new, Trigger.oldMap);
    SparePartConsumptionService.guardCosts(Trigger.new, Trigger.oldMap);
}
