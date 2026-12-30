@IsTest(SeeAllData=false)
private with sharing class TechnicianAssignmentControllerTest {
    @TestSetup
    static void setup() {
        TechnicianAssignmentServiceTest.createFixtures();
    }

    @IsTest
    static void previewsAndConfirmsExplicitSelection() {
        System.runAs(TechnicianAssignmentServiceTest.operator(true)) {
            Case ticket = [SELECT Id, CaseNumber FROM Case WHERE Subject='Covered'];
            Integer writes = Limits.getDmlStatements();
            TechnicianAssignmentPreview details = TechnicianAssignmentController.preview(ticket.Id);
            Assert.areEqual(writes, Limits.getDmlStatements());
            Assert.areEqual(ticket.CaseNumber, details.caseNumber);
            Assert.areEqual('Covered', details.subject);
            Assert.areEqual('Ready for Assignment', details.status);
            Assert.areEqual('Covered', details.warrantyEligibility);
            Assert.areEqual('Air Compressors', details.specialization);
            Assert.isNull(details.blocker);
            Assert.areEqual(2, details.candidates.size());
            Assert.areEqual(details.candidates[0].technicianId, details.recommendedId);
            Id chosen = details.candidates[1].technicianId;
            TechnicianAssignmentResult result = TechnicianAssignmentController.confirm(ticket.Id, chosen);
            Assert.areEqual(chosen, result.technicianId);
            TechnicianAssignmentPreview assigned = TechnicianAssignmentController.preview(ticket.Id);
            Assert.areEqual('Assigned', assigned.status);
            Assert.isTrue(assigned.blocker.contains('already has an assignment'));
            Assert.areEqual(0, assigned.candidates.size());
        }
    }

    @IsTest
    static void handlesBlockedEmptyAndStaleResults() {
        System.runAs(TechnicianAssignmentServiceTest.operator(true)) {
            Id openId = [SELECT Id FROM Case WHERE Subject='New'].Id;
            Assert.isTrue(TechnicianAssignmentController.preview(openId).blocker.contains('Ready for Assignment'));
            Id target = [SELECT Id FROM Case WHERE Subject='Approved'].Id;
            TechnicianAssignmentPreview initial = TechnicianAssignmentController.preview(target);
            Assert.areEqual('Not Covered', initial.warrantyEligibility);
            List<Technician__c> changes = new List<Technician__c>();
            for (TechnicianCandidate candidate : initial.candidates) {
                changes.add(new Technician__c(Id=candidate.technicianId, Available__c=false));
            }
            update changes;
            TechnicianAssignmentPreview empty = TechnicianAssignmentController.preview(target);
            Assert.isNull(empty.recommendedId);
            Assert.areEqual(0, empty.candidates.size());
            try {
                TechnicianAssignmentController.confirm(target, initial.recommendedId);
                Assert.fail('Stale selection must fail.');
            } catch (AuraHandledException ex) {
                Assert.isTrue(ex.getMessage().contains('active, available'));
            }
            Assert.areEqual(0, [SELECT COUNT() FROM Case WHERE Assigned_Technician__c != null]);
        }
    }

    @IsTest
    static void rejectsUnauthorizedAccess() {
        Id target = [SELECT Id FROM Case WHERE Subject='Covered'].Id;
        System.runAs(TechnicianAssignmentServiceTest.operator(false)) {
            try {
                TechnicianAssignmentController.preview(target);
                Assert.fail('Unauthorized preview.');
            } catch (AuraHandledException ex) {
                Assert.isTrue(ex.getMessage().contains('Assignment access'));
            }
            try {
                TechnicianAssignmentController.confirm(target, null);
                Assert.fail('Unauthorized confirmation.');
            } catch (AuraHandledException ex) {
                Assert.isTrue(ex.getMessage().contains('Assignment access'));
            }
        }
    }
}
