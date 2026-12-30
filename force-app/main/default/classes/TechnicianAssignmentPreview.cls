public with sharing class TechnicianAssignmentPreview {
    @AuraEnabled public String caseNumber { get; set; }
    @AuraEnabled public String subject { get; set; }
    @AuraEnabled public String status { get; set; }
    @AuraEnabled public String warrantyEligibility { get; set; }
    @AuraEnabled public String specialization { get; set; }
    @AuraEnabled public String blocker { get; set; }
    @AuraEnabled public List<TechnicianCandidate> candidates { get; set; }
    @AuraEnabled public Id recommendedId { get; set; }
}
