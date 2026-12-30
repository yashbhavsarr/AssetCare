public with sharing class TechnicianCandidate {
    @AuraEnabled public Id technicianId { get; set; }
    @AuraEnabled public String name { get; set; }
    @AuraEnabled public String code { get; set; }
    @AuraEnabled public String specialization { get; set; }
    @AuraEnabled public Integer workload { get; set; }
    @AuraEnabled public Integer capacity { get; set; }
}
