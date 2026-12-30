@IsTest(SeeAllData=false)
public with sharing class TechnicianAssignmentServiceTest {
    public static User operator(Boolean canAssign) {
        User person = new User(
            Username='tech.' + System.now().getTime() + '.' + Crypto.getRandomInteger() + '@example.invalid',
            Email='tech@example.invalid', Alias='tech', LastName='Assignment operator',
            ProfileId=UserInfo.getProfileId(), TimeZoneSidKey='GMT', LocaleSidKey='en_US',
            EmailEncodingKey='UTF-8', LanguageLocaleKey='en_US'
        );
        Set<String> names = new Set<String>{'AssetCare_Repair_Authorization'};
        if (canAssign) {
            names.add('AssetCare_Technician_Assignment');
            names.add('AssetCare_Repair_Management');
        }
        System.runAs(new User(Id=UserInfo.getUserId())) {
            insert person;
            List<PermissionSetAssignment> grants = new List<PermissionSetAssignment>();
            for (PermissionSet permission : [SELECT Id FROM PermissionSet WHERE Name IN :names]) {
                grants.add(new PermissionSetAssignment(AssigneeId=person.Id, PermissionSetId=permission.Id));
            }
            insert grants;
        }
        return person;
    }

    private static Technician__c technician(String code, Integer capacity, Boolean active, Boolean available) {
        return new Technician__c(Name=code, Technician_Code__c=code, Specialization__c='Air Compressors',
            Max_Concurrent_Cases__c=capacity, Active__c=active, Available__c=available);
    }

    @TestSetup
    static void setup() {
        createFixtures();
    }

    public static void createFixtures() {
        System.runAs(operator(true)) {
            Account customer = new Account(Name='Assignment customer');
            insert customer;
            Contact reporter = new Contact(LastName='Reporter', AccountId=customer.Id);
            insert reporter;
            Product2 product = new Product2(Name='Compressor', Family='Air Compressors',
                Item_Type__c='Equipment', Warranty_Months__c=12, IsActive=true);
            insert product;
            Asset unit = new Asset(Name='Test unit', AccountId=customer.Id, Product2Id=product.Id,
                SerialNumber='ASSIGN-1', Warranty_Start_Date__c=Date.today().addDays(-1),
                Warranty_End_Date__c=Date.today().addMonths(12));
            insert unit;
            Technician__c pump = technician('PUMP', 2, true, true);
            pump.Specialization__c = 'Industrial Pumps';
            insert new List<Technician__c>{
                technician('A', 2, true, true), technician('B', 3, true, true),
                technician('INACTIVE', 3, false, true), technician('BUSY', 3, true, false), pump
            };
            Id serviceType = Case.SObjectType.getDescribe().getRecordTypeInfosByDeveloperName()
                .get('Equipment_Service').getRecordTypeId();
            List<Case> tickets = new List<Case>();
            for (String subject : new List<String>{'Covered', 'Approved', 'Other', 'Spare', 'New'}) {
                tickets.add(new Case(Subject=subject, AccountId=customer.Id, ContactId=reporter.Id,
                    AssetId=unit.Id, RecordTypeId=serviceType, Origin='Phone', Status='New',
                    Fault_Category__c=subject == 'Approved' ? 'Misuse' : 'Manufacturing Defect'));
            }
            insert tickets;
            List<Case> ready = new List<Case>();
            for (Case ticket : tickets) {
                if (ticket.Subject == 'Approved') {
                    ready.add(new Case(Id=ticket.Id, Status='Awaiting Customer Approval',
                        Customer_Approval_Status__c='Pending', Repair_Estimate__c=100));
                } else if (ticket.Subject != 'New') {
                    ready.add(new Case(Id=ticket.Id, Status='Ready for Assignment',
                        Customer_Approval_Status__c='Not Required'));
                }
            }
            update ready;
            update new Case(Id=tickets[1].Id, Status='Ready for Assignment',
                Customer_Approval_Status__c='Approved', Customer_Approval_Date__c=Date.today(),
                Approval_Method__c='Phone', Approval_Notes__c='Fictional approval recorded.');
        }
    }

    private static Id ticketId(String subject) {
        return [SELECT Id FROM Case WHERE Subject=:subject].Id;
    }

    private static Id techId(String code) {
        return [SELECT Id FROM Technician__c WHERE Technician_Code__c=:code].Id;
    }

    private static void reject(Id caseId, Id technicianId, String expected) {
        try {
            TechnicianAssignmentService.confirm(caseId, technicianId);
            Assert.fail('Expected rejection: ' + expected);
        } catch (TechnicianAssignmentService.AssignmentException ex) {
            Assert.isTrue(ex.getMessage().contains(expected), ex.getMessage());
        }
    }

    @IsTest
    static void checksEligibilityAndRanksByUtilization() {
        System.runAs(operator(true)) {
            Id first = ticketId('Covered');
            Id second = ticketId('Approved');
            Id third = ticketId('Other');
            Id a = techId('A');
            Id b = techId('B');
            Test.startTest();
            List<TechnicianCandidate> choices = TechnicianAssignmentService.eligible(first);
            Assert.areEqual(2, choices.size());
            Assert.areEqual('A', choices[0].code);
            Assert.areEqual('B', choices[1].code);
            Assert.areEqual(0, choices[0].workload);
            Assert.areEqual(2, choices[0].capacity);
            Assert.areEqual(a, TechnicianAssignmentService.recommend(first).technicianId);
            TechnicianAssignmentService.confirm(first, a);
            Assert.areEqual(b, TechnicianAssignmentService.recommend(second).technicianId);
            TechnicianAssignmentService.confirm(second, b);
            Assert.areEqual(b, TechnicianAssignmentService.recommend(third).technicianId, 'One of three beats one of two.');
            TechnicianAssignmentService.confirm(third, a);
            reject(ticketId('Spare'), a, 'at capacity');
            choices = TechnicianAssignmentService.eligible(ticketId('Spare'));
            Assert.areEqual(1, choices.size());
            Assert.areEqual(1, choices[0].workload);
            update new Case(Id=first, Status='In Repair');
            update new Case(Id=first, Status='Closed', Repair_Notes__c='Replaced seal and verified operation.');
            Assert.areEqual(2, TechnicianAssignmentService.eligible(ticketId('Spare')).size());
            Test.stopTest();
        }
    }

    @IsTest
    static void preservesOwnerAndSlaAndRejectsReplay() {
        System.runAs(operator(true)) {
            Id target = ticketId('Approved');
            Id technicianId = techId('B');
            Case original = [SELECT OwnerId, Assignment_Ready_At__c, Assignment_Due_At__c,
                Assignment_Escalated_At__c FROM Case WHERE Id=:target];
            Assert.isNotNull(original.Assignment_Ready_At__c);
            Test.startTest();
            TechnicianAssignmentResult result = TechnicianAssignmentService.confirm(target, technicianId);
            reject(target, technicianId, 'already has an assignment');
            Test.stopTest();
            Case saved = [SELECT Assigned_Technician__c, Assigned_At__c, Status, OwnerId,
                Assignment_Ready_At__c, Assignment_Due_At__c, Assignment_Escalated_At__c,
                Customer_Approval_Status__c FROM Case WHERE Id=:target];
            Assert.areEqual(target, result.caseId);
            Assert.areEqual(technicianId, result.technicianId);
            Assert.areEqual(technicianId, saved.Assigned_Technician__c);
            Assert.isNotNull(saved.Assigned_At__c);
            Assert.areEqual(result.assignedAt, saved.Assigned_At__c);
            Assert.areEqual('Assigned', saved.Status);
            Assert.areEqual('Approved', saved.Customer_Approval_Status__c);
            Assert.areEqual(original.OwnerId, saved.OwnerId);
            Assert.areEqual(original.Assignment_Ready_At__c, saved.Assignment_Ready_At__c);
            Assert.areEqual(original.Assignment_Due_At__c, saved.Assignment_Due_At__c);
            Assert.areEqual(original.Assignment_Escalated_At__c, saved.Assignment_Escalated_At__c);
            update new Case(Id=target, Status='In Repair');
        }
    }

    @IsTest
    static void rejectsInvalidSelectionAndStage() {
        System.runAs(operator(true)) {
            Id target = ticketId('Covered');
            Id a = techId('A');
            reject(ticketId('New'), a, 'Ready for Assignment');
            reject(null, a, 'Select a service case');
            reject(a, a, 'Select a service case');
            reject(target, null, 'Select a technician');
            reject(target, target, 'Select a technician');
            Id removed = ticketId('Spare');
            delete new Case(Id=removed);
            reject(removed, a, 'missing or unavailable');
            Id removedTech = techId('PUMP');
            reject(target, removedTech, 'active, available');
            delete new Technician__c(Id=removedTech);
            reject(target, removedTech, 'active, available');
            for (Technician__c invalid : [SELECT Id FROM Technician__c WHERE Technician_Code__c IN ('BUSY','INACTIVE')]) {
                reject(target, invalid.Id, 'active, available');
            }
            update new Technician__c(Id=a, Available__c=false);
            update new Technician__c(Id=techId('B'), Active__c=false);
            Assert.isNull(TechnicianAssignmentService.recommend(target));
            Assert.areEqual(0, [SELECT COUNT() FROM Case WHERE Assigned_Technician__c != null]);
            update new Product2(Id=[SELECT Id FROM Product2 LIMIT 1].Id, Family=null);
            reject(target, a, 'product family');
        }
    }

    @IsTest
    static void requiresPermissionAndValidEvidence() {
        Id target = ticketId('Covered');
        Id a = techId('A');
        System.runAs(operator(false)) {
            reject(target, a, 'AssetCare Technician Assignment');
            try {
                TechnicianAssignmentService.eligible(target);
                Assert.fail('Preview requires permission.');
            } catch (TechnicianAssignmentService.AssignmentException ex) {
                Assert.isTrue(ex.getMessage().contains('Assignment access'));
            }
        }
        Case invalid = new Case(Warranty_Eligibility__c='Not Covered', Customer_Approval_Status__c='Approved',
            Repair_Estimate__c=100, Customer_Approval_Date__c=Date.today(), Approval_Method__c='Phone');
        Assert.isFalse(TechnicianAssignmentService.authorizedRepair(invalid));
        invalid.Approval_Notes__c = 'Recorded';
        Assert.isTrue(TechnicianAssignmentService.authorizedRepair(invalid));
        invalid.Customer_Approval_Date__c = Date.today().addDays(1);
        Assert.isFalse(TechnicianAssignmentService.authorizedRepair(invalid));
        Assert.areEqual(0, [SELECT COUNT() FROM Case WHERE Assigned_Technician__c != null]);
    }

    @IsTest
    static void blocksDirectWritesAndPreservesTransactionIntegrity() {
        System.runAs(operator(true)) {
            Id target = ticketId('Covered');
            Id a = techId('A');
            Id b = techId('B');
            Case forged = new Case(Id=target, Assigned_Technician__c=a, Assigned_At__c=System.now(), Status='Assigned');
            Assert.isFalse(Database.update(forged, false).isSuccess());
            Assert.isFalse(Database.update(new Case(Id=target, Status='Assigned'), false).isSuccess());
            Assert.isFalse(Database.update(new Case(Id=target, Status='In Repair'), false).isSuccess());
            Assert.isFalse(Database.insert(new Case(Assigned_Technician__c=a, Status='New'), false).isSuccess());
            Savepoint beforeAssignment = Database.setSavepoint();
            TechnicianAssignmentService.confirm(target, a);
            Assert.isFalse(Database.update(new Case(Id=target, Assigned_Technician__c=b), false).isSuccess());
            Assert.isFalse(Database.update(new Case(Id=target, Assigned_Technician__c=null), false).isSuccess());
            Assert.isFalse(Database.update(new Case(Id=target, Assigned_At__c=null), false).isSuccess());
            Database.rollback(beforeAssignment);
            Case restored = [SELECT Status, Assigned_Technician__c, Assigned_At__c FROM Case WHERE Id=:target];
            Assert.areEqual('Ready for Assignment', restored.Status);
            Assert.isNull(restored.Assigned_Technician__c);
            Assert.isNull(restored.Assigned_At__c);
            Assert.areEqual(0, TechnicianAssignmentService.recommend(target).workload);
        }
    }

    @IsTest
    static void checksRepairProgressAndFollowUp() {
        Id target = ticketId('Covered');
        System.runAs(operator(true)) {
            TechnicianAssignmentService.confirm(target, techId('A'));
            Assert.isFalse(Database.update(new Case(Id=target, Status='Closed',
                Repair_Notes__c='Skipped the repair stage.'), false).isSuccess());
            Assert.isFalse(Database.update(new Case(Id=target, Repair_Started_At__c=System.now()), false).isSuccess());
            Assert.isFalse(Database.update(new Case(Id=target, Status='In Repair',
                Repair_Started_At__c=System.now().addDays(-1)), false).isSuccess());
        }
        System.runAs(operator(false)) {
            Assert.isFalse(Database.update(new Case(Id=target, Status='In Repair'), false).isSuccess());
        }
        System.runAs(operator(true)) {
            Test.startTest();
            update new Case(Id=target, Status='In Repair');
            Case started = [SELECT Repair_Started_At__c, Repair_Completed_At__c, OwnerId FROM Case WHERE Id=:target];
            Assert.isNotNull(started.Repair_Started_At__c);
            Assert.isNull(started.Repair_Completed_At__c);
            Assert.isFalse(Database.update(new Case(Id=target, Status='Assigned'), false).isSuccess());
            Assert.isFalse(Database.update(new Case(Id=target, Status='Closed', Repair_Notes__c='Done'), false).isSuccess());
            update new Case(Id=target, Repair_Notes__c='Inspected compressor and replaced the seal.');
            Assert.areEqual(0, [SELECT COUNT() FROM Task WHERE WhatId=:target]);
            update new Case(Id=target, Status='Closed');
            Case completed = [SELECT IsClosed, Repair_Started_At__c, Repair_Completed_At__c FROM Case WHERE Id=:target];
            Assert.isTrue(completed.IsClosed);
            Assert.areEqual(started.Repair_Started_At__c, completed.Repair_Started_At__c);
            Assert.isNotNull(completed.Repair_Completed_At__c);
            Assert.isTrue(completed.Repair_Completed_At__c >= completed.Repair_Started_At__c);
            Assert.isFalse(Database.update(new Case(Id=target, Status='In Repair'), false).isSuccess());
            Assert.isFalse(Database.update(new Case(Id=target, Repair_Completed_At__c=null), false).isSuccess());
            update new Case(Id=target, Subject='Follow-up verified');
            Test.stopTest();
            Case saved = [SELECT Repair_Started_At__c, Repair_Completed_At__c FROM Case WHERE Id=:target];
            Assert.areEqual(started.Repair_Started_At__c, saved.Repair_Started_At__c);
            Assert.areEqual(completed.Repair_Completed_At__c, saved.Repair_Completed_At__c);
            List<Task> tasks = [SELECT Subject, OwnerId FROM Task WHERE WhatId=:target];
            Assert.areEqual(1, tasks.size());
            Assert.areEqual('Customer repair follow-up', tasks[0].Subject);
            Assert.areEqual(started.OwnerId, tasks[0].OwnerId);
        }
    }

    @IsTest
    static void preservesCancellationAndAvoidsDuplicateTasks() {
        System.runAs(operator(true)) {
            Id target = ticketId('Covered');
            Id cancelled = ticketId('Other');
            Id a = techId('A');
            TechnicianAssignmentService.confirm(target, a);
            TechnicianAssignmentService.confirm(cancelled, a);
            update new List<Case>{new Case(Id=target, Status='In Repair'), new Case(Id=cancelled, Status='Cancelled')};
            insert new Task(Subject='Customer repair follow-up', WhatId=target, Status='Not Started', Priority='Normal');
            update new Case(Id=target, Status='Closed', Repair_Notes__c='Repaired and tested the motor.');
            Assert.areEqual(1, [SELECT COUNT() FROM Task WHERE WhatId=:target]);
            Assert.areEqual(0, [SELECT COUNT() FROM Task WHERE WhatId=:cancelled]);
            Assert.areEqual(0, TechnicianAssignmentService.recommend(ticketId('Spare')).workload);
        }
    }

    @IsTest
    static void guardsBulkWrites() {
        System.runAs(operator(true)) {
            Case template = [SELECT RecordTypeId, AccountId, ContactId, AssetId, Origin, Fault_Category__c
                FROM Case WHERE Subject='Covered'];
            List<Case> tickets = new List<Case>();
            for (Integer i=0; i<200; i++) {
                Case ticket = template.clone(false, false, false, false);
                ticket.Subject = 'Bulk ' + i;
                ticket.Status = 'Ready for Assignment';
                ticket.Customer_Approval_Status__c = 'Not Required';
                tickets.add(ticket);
            }
            Test.startTest();
            insert tickets;
            for (Case ticket : tickets) {
                ticket.Status = 'Assigned';
            }
            List<Database.SaveResult> results = Database.update(tickets, false);
            Test.stopTest();
            Assert.areEqual(200, results.size());
            for (Database.SaveResult result : results) {
                Assert.isFalse(result.isSuccess());
                Assert.isTrue(result.getErrors()[0].getMessage().contains('Assign a technician'));
            }
            Assert.areEqual(200, [SELECT COUNT() FROM Case WHERE Subject LIKE 'Bulk %' AND Status='Ready for Assignment']);
        }
    }
}
