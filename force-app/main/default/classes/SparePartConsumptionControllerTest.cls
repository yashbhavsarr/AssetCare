@IsTest(SeeAllData=false)
private with sharing class SparePartConsumptionControllerTest {
    @TestSetup
    static void setup() {
        SparePartConsumptionServiceTest.createFixtures();
    }

    @IsTest
    static void previewsAndPostsMultiplePartsOnce() {
        System.runAs(SparePartConsumptionServiceTest.consumer()) {
            Id caseId = [SELECT Id FROM Case WHERE Subject='Covered'].Id;
            Integer writes = Limits.getDmlStatements();
            List<SparePartPreview> parts = SparePartConsumptionController.preview(caseId);
            Assert.areEqual(writes, Limits.getDmlStatements());
            Assert.areEqual(2, parts.size());
            List<SparePartLine> lines = new List<SparePartLine>();
            for (SparePartPreview part : parts) {
                SparePartLine item = new SparePartLine();
                item.productId = part.productId;
                item.quantity = 2;
                lines.add(item);
            }
            Map<String, Object> posted = SparePartConsumptionController.consume(caseId, 'ui-request', lines);
            Assert.areEqual(2, ((List<Id>)posted.get('usageIds')).size());
            Map<String, Object> replay = SparePartConsumptionController.consume(caseId, 'ui-request', lines);
            Assert.isTrue(((String)replay.get('rejection')).contains('already been used'));
            Assert.areEqual(2, [SELECT COUNT() FROM Spare_Part_Usage__c WHERE Case__c=:caseId]);
            Assert.areEqual(8, SparePartConsumptionController.preview(caseId)[0].stock);
            lines[0].quantity = 9;
            Map<String, Object> rejected = SparePartConsumptionController.consume(caseId, 'ui-stock', lines);
            Assert.isTrue(((String)rejected.get('rejection')).contains('Insufficient stock'));
            Assert.areEqual(4, SparePartConsumptionController.preview(caseId)[1].stock);
        }
    }

    @IsTest
    static void rejectsInvalidStageAndMissingPermission() {
        Id caseId = [SELECT Id FROM Case WHERE Subject='New'].Id;
        System.runAs(SparePartConsumptionServiceTest.consumer()) {
            checkBlocked(caseId, 'In Repair');
        }
        Id repair = [SELECT Id FROM Case WHERE Subject='Approved'].Id;
        System.runAs(TechnicianAssignmentServiceTest.operator(true)) {
            checkBlocked(repair, 'Consumption access');
        }
        Assert.areEqual(0, [SELECT COUNT() FROM Spare_Part_Usage__c]);
    }

    private static void checkBlocked(Id caseId, String message) {
        try {
            SparePartConsumptionController.preview(caseId);
            Assert.fail('Expected blocked preview.');
        } catch (AuraHandledException ex) {
            Assert.isTrue(ex.getMessage().contains(message));
        }
        Map<String, Object> result = SparePartConsumptionController.consume(caseId, 'blocked', null);
        Assert.isTrue(((String)result.get('rejection')).contains(message));
    }
}
