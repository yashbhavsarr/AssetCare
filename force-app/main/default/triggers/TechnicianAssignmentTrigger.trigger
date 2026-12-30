trigger TechnicianAssignmentTrigger on Case (before insert, before update) {
    TechnicianAssignmentService.guardAssignments(Trigger.new, Trigger.oldMap);
}
