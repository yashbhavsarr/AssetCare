public with sharing class TechnicianAssignmentResult {
    @AuraEnabled public Id caseId { get; set; }
    @AuraEnabled public Id technicianId { get; set; }
    @AuraEnabled public Datetime assignedAt { get; set; }
}
